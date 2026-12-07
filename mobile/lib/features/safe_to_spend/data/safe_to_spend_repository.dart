import 'package:drift/drift.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/atomic_mutation_writer.dart';
import '../../../core/database/financial_queries.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../../wallets/domain/wallet_models.dart';
import '../domain/safe_to_spend_models.dart';

abstract interface class SafeToSpendRepository {
  Future<SafeToSpendConfigRecord?> getConfiguration();
  Stream<SafeToSpendConfigRecord?> watchConfiguration();
  Future<SafeToSpendConfigRecord> saveConfiguration(
    SaveSafeToSpendConfigCommand command,
  );
  Future<void> resetConfiguration(ResetSafeToSpendConfigCommand command);
  Future<List<WalletRecord>> getEligibleWallets();
  Future<SafeToSpendCalculation> calculateSafeToSpend({
    JakartaDate? todayOverride,
  });
  Stream<SafeToSpendCalculation> watchSafeToSpend({JakartaDate? todayOverride});
}

class DriftSafeToSpendRepository implements SafeToSpendRepository {
  DriftSafeToSpendRepository({
    required this._db,
    required AtomicMutationWriter mutationWriter,
    required FinancialQueryService queryService,
    required this._clock,
    required this._idGenerator,
  }) : _writer = mutationWriter,
       _queries = queryService;

  final AppDatabase _db;
  final AtomicMutationWriter _writer;
  final FinancialQueryService _queries;
  final CashFlowClock _clock;
  final IdGenerator _idGenerator;

  String get _ownerId => _db.owner.userId;

  @override
  Future<SafeToSpendConfigRecord?> getConfiguration() async {
    _writer.assertActiveOwner();
    final row =
        await (_db.select(_db.safeToSpendConfigs)
              ..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (row == null) return null;
    return _hydrateConfig(row);
  }

  @override
  Stream<SafeToSpendConfigRecord?> watchConfiguration() {
    _writer.assertActiveOwner();
    final trigger = _db.customSelect(
      'SELECT 1 AS sts_config_trigger',
      readsFrom: {_db.safeToSpendConfigs, _db.safeToSpendWallets},
    );
    return trigger.watch().asyncMap((_) => getConfiguration());
  }

  @override
  Future<SafeToSpendConfigRecord> saveConfiguration(
    SaveSafeToSpendConfigCommand command,
  ) {
    return _writer.runAtomic(() async {
      if (!SafeToSpendSelectionModeValues.all.contains(command.selectionMode)) {
        throw const InvalidInputFailure(
          'Mode pemilihan dompet Safe-to-Spend tidak valid.',
        );
      }
      MoneyMath.validateNonNegativeAmount(
        command.plannedObligations,
        fieldName: 'Kewajiban terencana',
      );
      MoneyMath.validateNonNegativeAmount(
        command.emergencyReserve,
        fieldName: 'Dana darurat',
      );

      final List<String> sortedWalletIds;
      if (command.selectionMode == SafeToSpendSelectionModeValues.allActive) {
        if (command.selectedWalletIds.isNotEmpty) {
          throw const InvalidInputFailure(
            'Mode semua dompet aktif tidak menggunakan daftar dompet pilihan.',
          );
        }
        sortedWalletIds = const [];
      } else {
        final uniqueIds = command.selectedWalletIds.toSet().toList()..sort();
        if (uniqueIds.isEmpty) {
          throw const InvalidInputFailure(
            'Pilih minimal satu dompet aktif untuk perhitungan Safe-to-Spend.',
          );
        }
        for (final walletId in uniqueIds) {
          if (!isValidCanonicalUuid(walletId)) {
            throw const InvalidInputFailure('ID dompet pilihan tidak valid.');
          }
          final wallet =
              await (_db.select(_db.wallets)..where(
                    (t) =>
                        t.userId.equals(_ownerId) &
                        t.id.equals(walletId) &
                        t.deletedAt.isNull(),
                  ))
                  .getSingleOrNull();
          if (wallet == null) {
            throw const EntityNotFoundFailure(
              'Dompet yang dipilih tidak ditemukan.',
            );
          }
          if (wallet.archivedAt != null) {
            throw const ArchivedEntityFailure(
              'Dompet yang sudah diarsipkan tidak dapat dipilih untuk Safe-to-Spend.',
            );
          }
        }
        sortedWalletIds = uniqueIds;
      }

      // One stable root per owner (reusing existing root even if previously reset).
      final existingRoot = await (_db.select(
        _db.safeToSpendConfigs,
      )..where((t) => t.userId.equals(_ownerId))).getSingleOrNull();

      final bool isCreate = existingRoot == null;
      final existingByOp = await _findExistingOutboxConfig(command.operationId);
      final configId = isCreate
          ? (command.configId ?? existingByOp ?? _idGenerator.newUuid())
          : existingRoot.id;
      if (!isValidCanonicalUuid(configId)) {
        throw const InvalidInputFailure(
          'ID konfigurasi Safe-to-Spend tidak valid.',
        );
      }

      final action = isCreate
          ? OutboxActionValues.create
          : OutboxActionValues.update;
      final payload = _canonicalConfigPayload(
        id: configId,
        selectionMode: command.selectionMode,
        walletIds: sortedWalletIds,
        plannedObligations: command.plannedObligations,
        emergencyReserve: command.emergencyReserve,
        nextIncomeOn: command.nextIncomeOn.toIsoDate(),
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.safeToSpendConfigs,
        entityId: configId,
        action: action,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final current = await getConfiguration();
        if (current == null) throw const EntityNotFoundFailure();
        return current;
      }

      final nowMs = _clock.nowEpochMs();
      if (isCreate) {
        await _db
            .into(_db.safeToSpendConfigs)
            .insert(
              SafeToSpendConfigsCompanion.insert(
                id: configId,
                userId: _ownerId,
                selectionMode: command.selectionMode,
                plannedObligations: Value(command.plannedObligations),
                emergencyReserve: Value(command.emergencyReserve),
                nextIncomeOn: command.nextIncomeOn.toIsoDate(),
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
      } else {
        await (_db.update(_db.safeToSpendConfigs)
              ..where((t) => t.userId.equals(_ownerId) & t.id.equals(configId)))
            .write(
              SafeToSpendConfigsCompanion(
                selectionMode: Value(command.selectionMode),
                plannedObligations: Value(command.plannedObligations),
                emergencyReserve: Value(command.emergencyReserve),
                nextIncomeOn: Value(command.nextIncomeOn.toIsoDate()),
                deletedAt: const Value(null),
                updatedAt: Value(nowMs),
              ),
            );
      }

      // Atomically replace child wallet membership for this aggregate root.
      await (_db.delete(_db.safeToSpendWallets)..where(
            (t) => t.userId.equals(_ownerId) & t.configId.equals(configId),
          ))
          .go();
      for (final walletId in sortedWalletIds) {
        await _db
            .into(_db.safeToSpendWallets)
            .insert(
              SafeToSpendWalletsCompanion.insert(
                userId: _ownerId,
                configId: configId,
                walletId: walletId,
              ),
            );
      }

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.safeToSpendConfigs,
        entityId: configId,
        action: action,
        expectedLocalRevision: isCreate ? null : command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
        parentEntities: [
          for (final walletId in sortedWalletIds)
            ParentEntityRef(
              entityType: SyncEntityTypeValues.wallets,
              entityId: walletId,
            ),
        ],
      );

      final saved =
          await (_db.select(_db.safeToSpendConfigs)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(configId),
              ))
              .getSingle();
      return SafeToSpendConfigRecord(
        id: saved.id,
        userId: saved.userId,
        selectionMode: saved.selectionMode,
        selectedWalletIds: sortedWalletIds,
        plannedObligations: saved.plannedObligations,
        emergencyReserve: saved.emergencyReserve,
        nextIncomeOn: JakartaDate.parse(saved.nextIncomeOn),
        createdAt: saved.createdAt,
        updatedAt: saved.updatedAt,
        deletedAt: saved.deletedAt,
        version: saved.version,
        localRevision: recorded.localRevision,
      );
    });
  }

  @override
  Future<void> resetConfiguration(ResetSafeToSpendConfigCommand command) {
    return _writer.runAtomic(() async {
      final existing = await (_db.select(
        _db.safeToSpendConfigs,
      )..where((t) => t.userId.equals(_ownerId))).getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure(
          'Konfigurasi Safe-to-Spend belum tersedia.',
        );
      }

      final walletIds = await _fetchSelectedWalletIds(existing.id);

      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalConfigPayload(
          id: existing.id,
          selectionMode: existing.selectionMode,
          walletIds: walletIds,
          plannedObligations: existing.plannedObligations,
          emergencyReserve: existing.emergencyReserve,
          nextIncomeOn: existing.nextIncomeOn,
          deletedAt: existing.deletedAt,
        );
        final status = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.safeToSpendConfigs,
          entityId: existing.id,
          action: OutboxActionValues.delete,
          canonicalPayload: expectedPayload,
        );
        if (status == IdempotencyCheckResult.alreadyApplied) {
          return;
        }
      }

      if (existing.deletedAt != null) {
        throw const EntityNotFoundFailure(
          'Konfigurasi Safe-to-Spend sudah diatur ulang.',
        );
      }

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalConfigPayload(
        id: existing.id,
        selectionMode: existing.selectionMode,
        walletIds: walletIds,
        plannedObligations: existing.plannedObligations,
        emergencyReserve: existing.emergencyReserve,
        nextIncomeOn: existing.nextIncomeOn,
        deletedAt: nowMs,
      );

      // Tombstone the stable root without physically deleting historical
      // membership ownership rows.
      await (_db.update(
            _db.safeToSpendConfigs,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            SafeToSpendConfigsCompanion(
              deletedAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );

      await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.safeToSpendConfigs,
        entityId: existing.id,
        action: OutboxActionValues.delete,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );
    });
  }

  @override
  Future<List<WalletRecord>> getEligibleWallets() async {
    _writer.assertActiveOwner();
    final config = await getConfiguration();
    if (config == null) return const [];

    final activeRows =
        await (_db.select(_db.wallets)
              ..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.deletedAt.isNull() &
                    t.archivedAt.isNull(),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();

    final eligibleRows =
        config.selectionMode == SafeToSpendSelectionModeValues.allActive
        ? activeRows
        : activeRows
              .where((w) => config.selectedWalletIds.contains(w.id))
              .toList();

    final result = <WalletRecord>[];
    for (final row in eligibleRows) {
      final rev =
          await _writer.getLocalRevision(
            entityType: SyncEntityTypeValues.wallets,
            entityId: row.id,
          ) ??
          1;
      result.add(
        WalletRecord(
          id: row.id,
          userId: row.userId,
          name: row.name,
          type: row.type,
          initialBalance: row.initialBalance,
          openedOn: JakartaDate.parse(row.openedOn),
          iconKey: row.iconKey,
          colorKey: row.colorKey,
          archivedAt: row.archivedAt,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          version: row.version,
          localRevision: rev,
        ),
      );
    }
    return result;
  }

  @override
  Future<SafeToSpendCalculation> calculateSafeToSpend({
    JakartaDate? todayOverride,
  }) async {
    _writer.assertActiveOwner();
    final today = todayOverride ?? _clock.todayJakarta();
    final config = await getConfiguration();
    if (config == null) {
      return SafeToSpendCalculation(
        status: SafeToSpendStatus.unconfigured,
        config: null,
        today: today,
        eligibleWalletIds: const [],
        excludedArchivedWalletIds: const [],
        eligibleBalance: 0,
        plannedObligations: 0,
        emergencyReserve: 0,
        availableFunds: 0,
        remainingDays: 0,
        dailyAllowance: 0,
        remainder: 0,
      );
    }

    final allWallets = await (_db.select(
      _db.wallets,
    )..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull())).get();
    final walletById = {for (final w in allWallets) w.id: w};

    final eligibleIds = <String>[];
    final excludedArchivedIds = <String>[];

    if (config.selectionMode == SafeToSpendSelectionModeValues.allActive) {
      for (final w in allWallets) {
        if (w.archivedAt == null) {
          eligibleIds.add(w.id);
        }
      }
      eligibleIds.sort();
    } else {
      for (final id in config.selectedWalletIds) {
        final wallet = walletById[id];
        if (wallet == null) continue;
        if (wallet.archivedAt != null) {
          excludedArchivedIds.add(id);
        } else {
          eligibleIds.add(id);
        }
      }
    }

    if (eligibleIds.isEmpty) {
      return SafeToSpendCalculation(
        status: SafeToSpendStatus.unconfigured,
        config: config,
        today: today,
        eligibleWalletIds: const [],
        excludedArchivedWalletIds: excludedArchivedIds,
        eligibleBalance: 0,
        plannedObligations: config.plannedObligations,
        emergencyReserve: config.emergencyReserve,
        availableFunds: 0,
        remainingDays: today.daysUntil(config.nextIncomeOn),
        dailyAllowance: 0,
        remainder: 0,
      );
    }

    final balances = await _queries.getAllWalletBalances(
      includeArchived: false,
    );
    final eligibleBalance = MoneyMath.checkedSum([
      for (final id in eligibleIds) balances[id] ?? 0,
    ]);

    final afterObligations = MoneyMath.checkedSubtract(
      eligibleBalance,
      config.plannedObligations,
    );
    final availableFunds = MoneyMath.checkedSubtract(
      afterObligations,
      config.emergencyReserve,
    );
    final remainingDays = today.daysUntil(config.nextIncomeOn);

    if (remainingDays <= 0) {
      return SafeToSpendCalculation(
        status: SafeToSpendStatus.expiredDate,
        config: config,
        today: today,
        eligibleWalletIds: eligibleIds,
        excludedArchivedWalletIds: excludedArchivedIds,
        eligibleBalance: eligibleBalance,
        plannedObligations: config.plannedObligations,
        emergencyReserve: config.emergencyReserve,
        availableFunds: availableFunds,
        remainingDays: remainingDays,
        dailyAllowance: 0,
        remainder: 0,
      );
    }

    if (availableFunds < 0) {
      return SafeToSpendCalculation(
        status: SafeToSpendStatus.deficit,
        config: config,
        today: today,
        eligibleWalletIds: eligibleIds,
        excludedArchivedWalletIds: excludedArchivedIds,
        eligibleBalance: eligibleBalance,
        plannedObligations: config.plannedObligations,
        emergencyReserve: config.emergencyReserve,
        availableFunds: availableFunds,
        remainingDays: remainingDays,
        dailyAllowance: 0,
        remainder: 0,
      );
    }

    final dailyAllowance = MoneyMath.calculateSafeToSpendDaily(
      availableFunds: availableFunds,
      remainingDays: remainingDays,
    );
    final remainder = availableFunds % remainingDays;

    return SafeToSpendCalculation(
      status: SafeToSpendStatus.ok,
      config: config,
      today: today,
      eligibleWalletIds: eligibleIds,
      excludedArchivedWalletIds: excludedArchivedIds,
      eligibleBalance: eligibleBalance,
      plannedObligations: config.plannedObligations,
      emergencyReserve: config.emergencyReserve,
      availableFunds: availableFunds,
      remainingDays: remainingDays,
      dailyAllowance: dailyAllowance,
      remainder: remainder,
    );
  }

  @override
  Stream<SafeToSpendCalculation> watchSafeToSpend({
    JakartaDate? todayOverride,
  }) {
    _writer.assertActiveOwner();
    final trigger = _db.customSelect(
      'SELECT 1 AS sts_calc_trigger',
      readsFrom: {
        _db.safeToSpendConfigs,
        _db.safeToSpendWallets,
        _db.wallets,
        _db.transactions,
        _db.transfers,
      },
    );
    return trigger.watch().asyncMap(
      (_) => calculateSafeToSpend(todayOverride: todayOverride),
    );
  }

  Future<SafeToSpendConfigRecord> _hydrateConfig(SafeToSpendConfig row) async {
    final walletIds = await _fetchSelectedWalletIds(row.id);
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.safeToSpendConfigs,
          entityId: row.id,
        ) ??
        1;
    return SafeToSpendConfigRecord(
      id: row.id,
      userId: row.userId,
      selectionMode: row.selectionMode,
      selectedWalletIds: walletIds,
      plannedObligations: row.plannedObligations,
      emergencyReserve: row.emergencyReserve,
      nextIncomeOn: JakartaDate.parse(row.nextIncomeOn),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      version: row.version,
      localRevision: rev,
    );
  }

  Future<List<String>> _fetchSelectedWalletIds(String configId) async {
    final rows =
        await (_db.select(_db.safeToSpendWallets)
              ..where(
                (t) => t.userId.equals(_ownerId) & t.configId.equals(configId),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.walletId)]))
            .get();
    return [for (final r in rows) r.walletId];
  }

  Future<String?> _findExistingOutboxConfig(String operationId) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == SyncEntityTypeValues.safeToSpendConfigs
        ? row?.entityId
        : null;
  }

  Map<String, Object?> _canonicalConfigPayload({
    required String id,
    required String selectionMode,
    required List<String> walletIds,
    required int plannedObligations,
    required int emergencyReserve,
    required String nextIncomeOn,
    required int? deletedAt,
  }) => <String, Object?>{
    'deleted_at': deletedAt,
    'emergency_reserve': emergencyReserve,
    'id': id,
    'next_income_on': nextIncomeOn,
    'planned_obligations': plannedObligations,
    'selection_mode': selectionMode,
    'wallet_ids': walletIds,
  };
}
