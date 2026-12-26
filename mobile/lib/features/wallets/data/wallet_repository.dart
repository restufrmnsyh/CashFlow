import 'package:drift/drift.dart';

import '../../../core/database/canonical_json.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/atomic_mutation_writer.dart';
import '../../../core/database/financial_queries.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../domain/wallet_models.dart';

abstract interface class WalletRepository {
  Future<WalletRecord?> getWallet(String walletId);
  Stream<List<WalletRecord>> watchWallets({bool includeArchived = false});
  Future<WalletRecord> createWallet(CreateWalletCommand command);
  Future<WalletRecord> updateWallet(UpdateWalletCommand command);
  Future<WalletRecord> archiveWallet(ArchiveWalletCommand command);
  Future<WalletRecord> unarchiveWallet(UnarchiveWalletCommand command);
  Future<int> getWalletBalance(String walletId);
  Future<int> getHistoricalBalance(String walletId, JakartaDate asOf);
  Future<int> getTotalWalletBalance({JakartaDate? asOf});
  Stream<int> watchWalletBalance(String walletId, {JakartaDate? asOf});
  Stream<int> watchTotalWalletBalance({JakartaDate? asOf});
}

class DriftWalletRepository implements WalletRepository {
  DriftWalletRepository({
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
  Future<WalletRecord?> getWallet(String walletId) async {
    _writer.assertActiveOwner();
    if (!isValidCanonicalUuid(walletId)) return null;
    final row =
        await (_db.select(_db.wallets)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.id.equals(walletId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.wallets,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Stream<List<WalletRecord>> watchWallets({bool includeArchived = false}) {
    _writer.assertActiveOwner();
    final query = _db.select(_db.wallets)
      ..where((t) {
        var predicate = t.userId.equals(_ownerId) & t.deletedAt.isNull();
        if (!includeArchived) {
          predicate = predicate & t.archivedAt.isNull();
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ]);

    return query.watch().asyncMap((rows) async {
      final result = <WalletRecord>[];
      for (final row in rows) {
        final rev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.wallets,
              entityId: row.id,
            ) ??
            1;
        result.add(_toRecord(row, rev));
      }
      return result;
    });
  }

  @override
  Future<WalletRecord> createWallet(CreateWalletCommand command) {
    return _writer.runAtomic(() async {
      final name = _validateName(command.name);
      _validateWalletEnums(
        type: command.type,
        iconKey: command.iconKey,
        colorKey: command.colorKey,
      );
      MoneyMath.validateNonNegativeAmount(
        command.initialBalance,
        fieldName: 'Saldo awal',
      );

      final today = _clock.todayJakarta();
      final openedOn = command.openedOn ?? today;
      if (openedOn.isAfter(today)) {
        throw const InvalidDateFailure(
          'Tanggal pembukaan dompet tidak boleh di masa depan.',
        );
      }

      final existingByOp = await _findExistingOutboxWallet(command.operationId);
      final walletId =
          command.walletId ?? existingByOp ?? _idGenerator.newUuid();
      if (!isValidCanonicalUuid(walletId)) {
        throw const InvalidInputFailure('ID dompet tidak valid.');
      }

      final payload = _canonicalWalletPayload(
        id: walletId,
        name: name,
        type: command.type,
        initialBalance: command.initialBalance,
        openedOn: openedOn.toIsoDate(),
        iconKey: command.iconKey,
        colorKey: command.colorKey,
        archivedAt: null,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: walletId,
        action: OutboxActionValues.create,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final existing = await getWallet(walletId);
        if (existing == null) throw const EntityNotFoundFailure();
        return existing;
      }

      // Guard total aggregate balance bounds before committing opening balance.
      final currentTotal = await _queries.getTotalBalance();
      MoneyMath.checkedAdd(currentTotal, command.initialBalance);

      final nowMs = _clock.nowEpochMs();
      await _db
          .into(_db.wallets)
          .insert(
            WalletsCompanion.insert(
              id: walletId,
              userId: _ownerId,
              name: name,
              type: command.type,
              initialBalance: Value(command.initialBalance),
              openedOn: openedOn.toIsoDate(),
              iconKey: command.iconKey,
              colorKey: command.colorKey,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: walletId,
        action: OutboxActionValues.create,
        expectedLocalRevision: null,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final row =
          await (_db.select(_db.wallets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(walletId),
              ))
              .getSingle();
      return _toRecord(row, recorded.localRevision);
    });
  }

  @override
  Future<WalletRecord> updateWallet(UpdateWalletCommand command) {
    return _writer.runAtomic(() async {
      final name = _validateName(command.name);
      _validateWalletEnums(
        type: command.type,
        iconKey: command.iconKey,
        colorKey: command.colorKey,
      );
      MoneyMath.validateNonNegativeAmount(
        command.initialBalance,
        fieldName: 'Saldo awal',
      );
      final today = _clock.todayJakarta();
      if (command.openedOn.isAfter(today)) {
        throw const InvalidDateFailure(
          'Tanggal pembukaan dompet tidak boleh di masa depan.',
        );
      }

      final existing =
          await (_db.select(_db.wallets)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.walletId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Dompet tidak ditemukan.');
      }

      final payload = _canonicalWalletPayload(
        id: existing.id,
        name: name,
        type: command.type,
        initialBalance: command.initialBalance,
        openedOn: command.openedOn.toIsoDate(),
        iconKey: command.iconKey,
        colorKey: command.colorKey,
        archivedAt: existing.archivedAt,
        deletedAt: existing.deletedAt,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: existing.id,
        action: OutboxActionValues.update,
        canonicalPayload: payload,
        expectedLocalRevision: command.expectedLocalRevision,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final current = await getWallet(existing.id);
        if (current == null) throw const EntityNotFoundFailure();
        return current;
      }

      // Opening date cannot be moved after any existing movement on this wallet.
      final earliestMove =
          await (_db.select(_db.walletMovements)
                ..where(
                  (t) =>
                      t.userId.equals(_ownerId) &
                      t.walletId.equals(existing.id),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.occurredOn)])
                ..limit(1))
              .getSingleOrNull();
      if (earliestMove != null) {
        final earliestDate = JakartaDate.parse(earliestMove.occurredOn);
        if (command.openedOn.isAfter(earliestDate)) {
          throw const InvalidDateFailure(
            'Tanggal pembukaan dompet tidak boleh lebih baru dari transaksi yang sudah ada.',
          );
        }
      }

      await _writer.requireLocalRevision(
        entityType: SyncEntityTypeValues.wallets,
        entityId: existing.id,
        expected: command.expectedLocalRevision,
      );

      // Opening-balance edits are financial corrections requiring confirmation.
      final delta = MoneyMath.checkedSubtract(
        command.initialBalance,
        existing.initialBalance,
      );
      if (delta != 0) {
        if (!command.initialBalanceChangeConfirmed) {
          throw const InvalidInputFailure(
            'Perubahan saldo awal memerlukan konfirmasi koreksi finansial.',
          );
        }
        final currentBalance = await _queries.getWalletBalance(existing.id);
        final projectedBalance = MoneyMath.checkedAdd(currentBalance, delta);
        final currentTotal = await _queries.getTotalBalance();
        MoneyMath.checkedAdd(currentTotal, delta);

        await _writer.requireNegativeBalanceConsent(
          operationId: command.operationId,
          commandFingerprint: encodeCanonicalJson([
            'wallets/update',
            payload,
            command.expectedLocalRevision,
            command.initialBalanceChangeConfirmed,
          ]),
          impacts: [
            (
              walletId: existing.id,
              current: currentBalance,
              projected: projectedBalance,
            ),
          ],
          consent: command.negativeBalanceConsent,
        );
      }

      final nowMs = _clock.nowEpochMs();
      await (_db.update(
            _db.wallets,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            WalletsCompanion(
              name: Value(name),
              type: Value(command.type),
              initialBalance: Value(command.initialBalance),
              openedOn: Value(command.openedOn.toIsoDate()),
              iconKey: Value(command.iconKey),
              colorKey: Value(command.colorKey),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.wallets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<WalletRecord> archiveWallet(ArchiveWalletCommand command) {
    return _writer.runAtomic(() async {
      final existing =
          await (_db.select(_db.wallets)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.walletId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Dompet tidak ditemukan.');
      }

      // Handle duplicate submit for an already-applied archive operation.
      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalWalletPayload(
          id: existing.id,
          name: existing.name,
          type: existing.type,
          initialBalance: existing.initialBalance,
          openedOn: existing.openedOn,
          iconKey: existing.iconKey,
          colorKey: existing.colorKey,
          archivedAt: existing.archivedAt,
          deletedAt: existing.deletedAt,
        );
        final idempotency = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: existing.id,
          action: OutboxActionValues.update,
          canonicalPayload: expectedPayload,
        );
        if (idempotency == IdempotencyCheckResult.alreadyApplied) {
          final current = await getWallet(existing.id);
          if (current == null) throw const EntityNotFoundFailure();
          return current;
        }
      }

      if (existing.archivedAt != null) {
        throw const ArchivedEntityFailure('Dompet sudah diarsipkan.');
      }

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalWalletPayload(
        id: existing.id,
        name: existing.name,
        type: existing.type,
        initialBalance: existing.initialBalance,
        openedOn: existing.openedOn,
        iconKey: existing.iconKey,
        colorKey: existing.colorKey,
        archivedAt: nowMs,
        deletedAt: existing.deletedAt,
      );

      await (_db.update(
            _db.wallets,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            WalletsCompanion(archivedAt: Value(nowMs), updatedAt: Value(nowMs)),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.wallets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<WalletRecord> unarchiveWallet(UnarchiveWalletCommand command) {
    return _writer.runAtomic(() async {
      final existing =
          await (_db.select(_db.wallets)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.walletId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Dompet tidak ditemukan.');
      }

      // Handle duplicate submit for an already-applied unarchive operation.
      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalWalletPayload(
          id: existing.id,
          name: existing.name,
          type: existing.type,
          initialBalance: existing.initialBalance,
          openedOn: existing.openedOn,
          iconKey: existing.iconKey,
          colorKey: existing.colorKey,
          archivedAt: existing.archivedAt,
          deletedAt: existing.deletedAt,
        );
        final idempotency = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: existing.id,
          action: OutboxActionValues.update,
          canonicalPayload: expectedPayload,
        );
        if (idempotency == IdempotencyCheckResult.alreadyApplied) {
          final current = await getWallet(existing.id);
          if (current == null) throw const EntityNotFoundFailure();
          return current;
        }
      }

      // No-op cleanly when the wallet is already active.
      if (existing.archivedAt == null) {
        final currentRev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.wallets,
              entityId: existing.id,
            ) ??
            1;
        return _toRecord(existing, currentRev);
      }

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalWalletPayload(
        id: existing.id,
        name: existing.name,
        type: existing.type,
        initialBalance: existing.initialBalance,
        openedOn: existing.openedOn,
        iconKey: existing.iconKey,
        colorKey: existing.colorKey,
        archivedAt: null,
        deletedAt: existing.deletedAt,
      );

      await (_db.update(
            _db.wallets,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            WalletsCompanion(
              archivedAt: const Value(null),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.wallets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<int> getWalletBalance(String walletId) =>
      _queries.getWalletBalance(walletId);

  @override
  Future<int> getHistoricalBalance(String walletId, JakartaDate asOf) =>
      _queries.getWalletBalance(walletId, asOf: asOf);

  @override
  Future<int> getTotalWalletBalance({JakartaDate? asOf}) =>
      _queries.getTotalBalance(asOf: asOf);

  @override
  Stream<int> watchWalletBalance(String walletId, {JakartaDate? asOf}) =>
      _queries.watchWalletBalance(walletId, asOf: asOf);

  @override
  Stream<int> watchTotalWalletBalance({JakartaDate? asOf}) =>
      _queries.watchTotalBalance(asOf: asOf);

  Future<String?> _findExistingOutboxWallet(String operationId) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == SyncEntityTypeValues.wallets
        ? row?.entityId
        : null;
  }

  String _validateName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > kMaxNameLength) {
      throw const InvalidInputFailure(
        'Nama dompet wajib diisi (1–80 karakter).',
      );
    }
    return trimmed;
  }

  void _validateWalletEnums({
    required String type,
    required String iconKey,
    required String colorKey,
  }) {
    if (!WalletTypeValues.all.contains(type)) {
      throw const InvalidInputFailure('Jenis dompet tidak valid.');
    }
    if (!WalletIconKeyValues.all.contains(iconKey)) {
      throw const InvalidInputFailure('Ikon dompet tidak valid.');
    }
    if (!ColorKeyValues.all.contains(colorKey)) {
      throw const InvalidInputFailure('Warna dompet tidak valid.');
    }
  }

  Map<String, Object?> _canonicalWalletPayload({
    required String id,
    required String name,
    required String type,
    required int initialBalance,
    required String openedOn,
    required String iconKey,
    required String colorKey,
    required int? archivedAt,
    required int? deletedAt,
  }) => <String, Object?>{
    'archived_at': archivedAt,
    'color_key': colorKey,
    'deleted_at': deletedAt,
    'icon_key': iconKey,
    'id': id,
    'initial_balance': initialBalance,
    'name': name,
    'opened_on': openedOn,
    'type': type,
  };

  WalletRecord _toRecord(Wallet row, int localRevision) => WalletRecord(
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
    localRevision: localRevision,
  );
}
