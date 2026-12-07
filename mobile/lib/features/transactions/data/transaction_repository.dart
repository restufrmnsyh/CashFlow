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
import '../domain/transaction_models.dart';

abstract interface class TransactionRepository {
  Future<TransactionRecord?> getTransaction(String transactionId);
  Stream<List<TransactionRecord>> watchTransactions({
    MonthPeriod? period,
    String? walletId,
    String? categoryId,
    String? kind,
  });
  Future<TransactionRecord> createIncome(CreateTransactionCommand command);
  Future<TransactionRecord> createExpense(CreateTransactionCommand command);
  Future<TransactionRecord> createTransaction(CreateTransactionCommand command);
  Future<TransactionRecord> updateTransaction(UpdateTransactionCommand command);
  Future<TransactionRecord> deleteTransaction(DeleteTransactionCommand command);
}

class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository({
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
  Future<TransactionRecord?> getTransaction(String transactionId) async {
    _writer.assertActiveOwner();
    if (!isValidCanonicalUuid(transactionId)) return null;
    final row =
        await (_db.select(_db.transactions)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.id.equals(transactionId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.transactions,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Stream<List<TransactionRecord>> watchTransactions({
    MonthPeriod? period,
    String? walletId,
    String? categoryId,
    String? kind,
  }) {
    _writer.assertActiveOwner();
    if (kind != null && !TransactionKindValues.all.contains(kind)) {
      throw const InvalidInputFailure('Jenis transaksi tidak valid.');
    }

    final query = _db.select(_db.transactions)
      ..where((t) {
        var predicate = t.userId.equals(_ownerId) & t.deletedAt.isNull();
        if (period != null) {
          predicate =
              predicate &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso);
        }
        if (walletId != null) {
          predicate = predicate & t.walletId.equals(walletId);
        }
        if (categoryId != null) {
          predicate = predicate & t.categoryId.equals(categoryId);
        }
        if (kind != null) {
          predicate = predicate & t.kind.equals(kind);
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.occurredOn),
        (t) => OrderingTerm.desc(t.occurredAt),
        (t) => OrderingTerm.asc(t.id),
      ]);

    return query.watch().asyncMap((rows) async {
      final result = <TransactionRecord>[];
      for (final row in rows) {
        final rev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.transactions,
              entityId: row.id,
            ) ??
            1;
        result.add(_toRecord(row, rev));
      }
      return result;
    });
  }

  @override
  Future<TransactionRecord> createIncome(CreateTransactionCommand command) {
    if (command.kind != TransactionKindValues.income) {
      throw const InvalidInputFailure(
        'Jenis transaksi harus pemasukan (income).',
      );
    }
    return createTransaction(command);
  }

  @override
  Future<TransactionRecord> createExpense(CreateTransactionCommand command) {
    if (command.kind != TransactionKindValues.expense) {
      throw const InvalidInputFailure(
        'Jenis transaksi harus pengeluaran (expense).',
      );
    }
    return createTransaction(command);
  }

  @override
  Future<TransactionRecord> createTransaction(
    CreateTransactionCommand command,
  ) {
    return _writer.runAtomic(() async {
      _validateKind(command.kind);
      MoneyMath.validatePositiveAmount(
        command.amount,
        fieldName: 'Nominal transaksi',
      );
      _validateNote(command.note);
      final occurredOn = _validateAndResolveDate(
        occurredAt: command.occurredAt,
        explicitOccurredOn: command.occurredOn,
      );

      final existingByOp = await _findExistingOutboxTransaction(
        command.operationId,
      );
      final txId =
          command.transactionId ?? existingByOp ?? _idGenerator.newUuid();
      if (!isValidCanonicalUuid(txId)) {
        throw const InvalidInputFailure('ID transaksi tidak valid.');
      }

      final payload = _canonicalTransactionPayload(
        id: txId,
        walletId: command.walletId,
        categoryId: command.categoryId,
        kind: command.kind,
        amount: command.amount,
        occurredAt: command.occurredAt,
        occurredOn: occurredOn.toIsoDate(),
        note: command.note,
        negativeBalanceConfirmed: false,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: txId,
        action: OutboxActionValues.create,
        canonicalPayload: payload,
        compareWithoutConsentMetadata: true,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final existing = await getTransaction(txId);
        if (existing == null) throw const EntityNotFoundFailure();
        return existing;
      }

      // Validate active owner-scoped wallet & opening date.
      final wallet = await _requireWallet(
        command.walletId,
        allowArchived: false,
      );
      final walletOpenedOn = JakartaDate.parse(wallet.openedOn);
      if (occurredOn.isBefore(walletOpenedOn)) {
        throw const InvalidDateFailure(
          'Tanggal transaksi tidak boleh mendahului tanggal pembukaan dompet.',
        );
      }

      // Validate active owner-scoped category matching transaction kind.
      await _requireCategory(
        command.categoryId,
        expectedKind: command.kind,
        allowArchived: false,
      );

      // Checked balance projection and negative balance consent check.
      final delta = command.kind == TransactionKindValues.income
          ? command.amount
          : -command.amount;
      final currentWalletBalance = await _queries.getWalletBalance(wallet.id);
      final projectedWalletBalance = MoneyMath.checkedAdd(
        currentWalletBalance,
        delta,
      );
      final currentTotal = await _queries.getTotalBalance();
      MoneyMath.checkedAdd(currentTotal, delta);

      final confirmedNegative = await _writer.requireNegativeBalanceConsent(
        operationId: command.operationId,
        commandFingerprint: encodeCanonicalJson([
          'transactions/create',
          {...payload, 'id': command.transactionId},
        ]),
        impacts: [
          (
            walletId: wallet.id,
            current: currentWalletBalance,
            projected: projectedWalletBalance,
          ),
        ],
        consent: command.negativeBalanceConsent,
      );
      payload['negative_balance_confirmed'] = confirmedNegative;

      final nowMs = _clock.nowEpochMs();
      await _db
          .into(_db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: txId,
              userId: _ownerId,
              walletId: wallet.id,
              categoryId: command.categoryId,
              kind: command.kind,
              amount: command.amount,
              occurredAt: command.occurredAt,
              occurredOn: occurredOn.toIsoDate(),
              note: Value(command.note),
              negativeBalanceConfirmed: Value(confirmedNegative),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: txId,
        action: OutboxActionValues.create,
        expectedLocalRevision: null,
        canonicalPayload: payload,
        nowMs: nowMs,
        parentEntities: [
          ParentEntityRef(
            entityType: SyncEntityTypeValues.wallets,
            entityId: wallet.id,
          ),
          ParentEntityRef(
            entityType: SyncEntityTypeValues.categories,
            entityId: command.categoryId,
          ),
        ],
      );

      final created =
          await (_db.select(_db.transactions)
                ..where((t) => t.userId.equals(_ownerId) & t.id.equals(txId)))
              .getSingle();
      return _toRecord(created, recorded.localRevision);
    });
  }

  @override
  Future<TransactionRecord> updateTransaction(
    UpdateTransactionCommand command,
  ) {
    return _writer.runAtomic(() async {
      _validateKind(command.kind);
      MoneyMath.validatePositiveAmount(
        command.amount,
        fieldName: 'Nominal transaksi',
      );
      _validateNote(command.note);
      final occurredOn = _validateAndResolveDate(
        occurredAt: command.occurredAt,
        explicitOccurredOn: command.occurredOn,
      );

      final existing =
          await (_db.select(_db.transactions)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.transactionId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Transaksi tidak ditemukan.');
      }

      final payload = _canonicalTransactionPayload(
        id: existing.id,
        walletId: command.walletId,
        categoryId: command.categoryId,
        kind: command.kind,
        amount: command.amount,
        occurredAt: command.occurredAt,
        occurredOn: occurredOn.toIsoDate(),
        note: command.note,
        negativeBalanceConfirmed: false,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: existing.id,
        action: OutboxActionValues.update,
        canonicalPayload: payload,
        compareWithoutConsentMetadata: true,
        expectedLocalRevision: command.expectedLocalRevision,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final current = await getTransaction(existing.id);
        if (current == null) throw const EntityNotFoundFailure();
        return current;
      }

      // Existing archived wallet/category may be retained when unchanged, but
      // newly selected references must be active.
      final retainWallet = command.walletId == existing.walletId;
      final retainCategory = command.categoryId == existing.categoryId;

      final targetWallet = await _requireWallet(
        command.walletId,
        allowArchived: retainWallet,
      );
      final walletOpenedOn = JakartaDate.parse(targetWallet.openedOn);
      if (occurredOn.isBefore(walletOpenedOn)) {
        throw const InvalidDateFailure(
          'Tanggal transaksi tidak boleh mendahului tanggal pembukaan dompet.',
        );
      }

      await _requireCategory(
        command.categoryId,
        expectedKind: command.kind,
        allowArchived: retainCategory,
      );

      // Recompute projected wallet balances after reversing old effect and
      // applying new effect.
      final oldDelta = existing.kind == TransactionKindValues.income
          ? existing.amount
          : -existing.amount;
      final newDelta = command.kind == TransactionKindValues.income
          ? command.amount
          : -command.amount;

      final currentTotal = await _queries.getTotalBalance();
      MoneyMath.checkedAdd(
        MoneyMath.checkedSubtract(currentTotal, oldDelta),
        newDelta,
      );

      await _writer.requireLocalRevision(
        entityType: SyncEntityTypeValues.transactions,
        entityId: existing.id,
        expected: command.expectedLocalRevision,
      );
      final impacts = <({String walletId, int current, int projected})>[];
      final targetBalance = await _queries.getWalletBalance(targetWallet.id);
      if (retainWallet) {
        impacts.add((
          walletId: targetWallet.id,
          current: targetBalance,
          projected: MoneyMath.checkedAdd(
            MoneyMath.checkedSubtract(targetBalance, oldDelta),
            newDelta,
          ),
        ));
      } else {
        final oldBalance = await _queries.getWalletBalance(existing.walletId);
        impacts.add((
          walletId: existing.walletId,
          current: oldBalance,
          projected: MoneyMath.checkedSubtract(oldBalance, oldDelta),
        ));
        impacts.add((
          walletId: targetWallet.id,
          current: targetBalance,
          projected: MoneyMath.checkedAdd(targetBalance, newDelta),
        ));
      }
      final confirmedNegative = await _writer.requireNegativeBalanceConsent(
        operationId: command.operationId,
        commandFingerprint: encodeCanonicalJson([
          'transactions/update',
          payload,
          command.expectedLocalRevision,
        ]),
        impacts: impacts,
        consent: command.negativeBalanceConsent,
      );
      payload['negative_balance_confirmed'] = confirmedNegative;

      final nowMs = _clock.nowEpochMs();
      await (_db.update(
            _db.transactions,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            TransactionsCompanion(
              walletId: Value(targetWallet.id),
              categoryId: Value(command.categoryId),
              kind: Value(command.kind),
              amount: Value(command.amount),
              occurredAt: Value(command.occurredAt),
              occurredOn: Value(occurredOn.toIsoDate()),
              note: Value(command.note),
              negativeBalanceConfirmed: Value(confirmedNegative),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
        parentEntities: [
          ParentEntityRef(
            entityType: SyncEntityTypeValues.wallets,
            entityId: targetWallet.id,
          ),
          ParentEntityRef(
            entityType: SyncEntityTypeValues.categories,
            entityId: command.categoryId,
          ),
        ],
      );

      final updated =
          await (_db.select(_db.transactions)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<TransactionRecord> deleteTransaction(
    DeleteTransactionCommand command,
  ) {
    return _writer.runAtomic(() async {
      final existing =
          await (_db.select(_db.transactions)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.transactionId),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Transaksi tidak ditemukan.');
      }

      // Check duplicate delete submission idempotently before rejecting deleted row.
      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalTransactionPayload(
          id: existing.id,
          walletId: existing.walletId,
          categoryId: existing.categoryId,
          kind: existing.kind,
          amount: existing.amount,
          occurredAt: existing.occurredAt,
          occurredOn: existing.occurredOn,
          note: existing.note,
          negativeBalanceConfirmed: existing.negativeBalanceConfirmed,
          deletedAt: existing.deletedAt,
        );
        final status = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: existing.id,
          action: OutboxActionValues.delete,
          canonicalPayload: expectedPayload,
          expectedLocalRevision: command.expectedLocalRevision,
        );
        if (status == IdempotencyCheckResult.alreadyApplied) {
          final rev =
              await _writer.getLocalRevision(
                entityType: SyncEntityTypeValues.transactions,
                entityId: existing.id,
              ) ??
              1;
          return _toRecord(existing, rev);
        }
      }

      if (existing.deletedAt != null) {
        throw const EntityNotFoundFailure('Transaksi sudah dihapus.');
      }

      await _writer.requireLocalRevision(
        entityType: SyncEntityTypeValues.transactions,
        entityId: existing.id,
        expected: command.expectedLocalRevision,
      );
      // Reversing an income may push the wallet below zero.
      if (existing.kind == TransactionKindValues.income) {
        final walletBal = await _queries.getWalletBalance(existing.walletId);
        await _writer.requireNegativeBalanceConsent(
          operationId: command.operationId,
          commandFingerprint: encodeCanonicalJson([
            'transactions/delete',
            existing.id,
            command.expectedLocalRevision,
          ]),
          impacts: [
            (
              walletId: existing.walletId,
              current: walletBal,
              projected: MoneyMath.checkedSubtract(walletBal, existing.amount),
            ),
          ],
          consent: command.negativeBalanceConsent,
        );
      }

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalTransactionPayload(
        id: existing.id,
        walletId: existing.walletId,
        categoryId: existing.categoryId,
        kind: existing.kind,
        amount: existing.amount,
        occurredAt: existing.occurredAt,
        occurredOn: existing.occurredOn,
        note: existing.note,
        negativeBalanceConfirmed: existing.negativeBalanceConfirmed,
        deletedAt: nowMs,
      );

      // Tombstone update retains all financial fields and foreign keys.
      await (_db.update(
            _db.transactions,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            TransactionsCompanion(
              deletedAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: existing.id,
        action: OutboxActionValues.delete,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final tombstoned =
          await (_db.select(_db.transactions)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(tombstoned, recorded.localRevision);
    });
  }

  Future<Wallet> _requireWallet(
    String walletId, {
    required bool allowArchived,
  }) async {
    if (!isValidCanonicalUuid(walletId)) {
      throw const InvalidInputFailure('ID dompet tidak valid.');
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
      throw const EntityNotFoundFailure('Dompet tidak ditemukan.');
    }
    if (!allowArchived && wallet.archivedAt != null) {
      throw const ArchivedEntityFailure(
        'Dompet yang sudah diarsipkan tidak dapat dipilih untuk transaksi baru.',
      );
    }
    return wallet;
  }

  Future<Category> _requireCategory(
    String categoryId, {
    required String expectedKind,
    required bool allowArchived,
  }) async {
    if (!isValidCanonicalUuid(categoryId)) {
      throw const InvalidInputFailure('ID kategori tidak valid.');
    }
    final category =
        await (_db.select(_db.categories)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.id.equals(categoryId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (category == null) {
      throw const EntityNotFoundFailure('Kategori tidak ditemukan.');
    }
    if (category.systemKey != null) {
      throw const ConstraintViolationFailure(
        'Kategori sistem biaya transfer hanya digunakan untuk biaya transfer.',
      );
    }
    if (category.kind != expectedKind) {
      throw const ConstraintViolationFailure(
        'Jenis kategori tidak sesuai dengan jenis transaksi.',
      );
    }
    if (!allowArchived && category.archivedAt != null) {
      throw const ArchivedEntityFailure(
        'Kategori yang sudah diarsipkan tidak dapat dipilih untuk transaksi baru.',
      );
    }
    return category;
  }

  Future<String?> _findExistingOutboxTransaction(String operationId) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == SyncEntityTypeValues.transactions
        ? row?.entityId
        : null;
  }

  void _validateKind(String kind) {
    if (!TransactionKindValues.all.contains(kind)) {
      throw const InvalidInputFailure(
        'Jenis transaksi harus income atau expense.',
      );
    }
  }

  void _validateNote(String note) {
    if (note.length > kMaxNoteLength) {
      throw const InvalidInputFailure(
        'Catatan tidak boleh lebih dari 500 karakter.',
      );
    }
  }

  JakartaDate _validateAndResolveDate({
    required int occurredAt,
    required JakartaDate? explicitOccurredOn,
  }) {
    final derived = JakartaDate.fromUtcEpochMs(occurredAt);
    if (explicitOccurredOn != null && explicitOccurredOn != derived) {
      throw const InvalidDateFailure(
        'Tanggal transaksi tidak konsisten dengan waktu Asia/Jakarta.',
      );
    }
    final nowMs = _clock.nowEpochMs();
    final today = _clock.todayJakarta();
    if (occurredAt > nowMs || derived.isAfter(today)) {
      throw const InvalidDateFailure(
        'Tanggal transaksi tidak boleh berada di masa depan.',
      );
    }
    return derived;
  }

  Map<String, Object?> _canonicalTransactionPayload({
    required String id,
    required String walletId,
    required String categoryId,
    required String kind,
    required int amount,
    required int occurredAt,
    required String occurredOn,
    required String note,
    required bool negativeBalanceConfirmed,
    required int? deletedAt,
  }) => <String, Object?>{
    'amount': amount,
    'category_id': categoryId,
    'deleted_at': deletedAt,
    'id': id,
    'kind': kind,
    'negative_balance_confirmed': negativeBalanceConfirmed,
    'note': note,
    'occurred_at': occurredAt,
    'occurred_on': occurredOn,
    'wallet_id': walletId,
  };

  TransactionRecord _toRecord(Transaction row, int localRevision) =>
      TransactionRecord(
        id: row.id,
        userId: row.userId,
        walletId: row.walletId,
        categoryId: row.categoryId,
        kind: row.kind,
        amount: row.amount,
        occurredAt: row.occurredAt,
        occurredOn: JakartaDate.parse(row.occurredOn),
        note: row.note,
        negativeBalanceConfirmed: row.negativeBalanceConfirmed,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        deletedAt: row.deletedAt,
        version: row.version,
        localRevision: localRevision,
      );
}
