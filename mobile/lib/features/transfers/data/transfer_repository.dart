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
import '../../categories/data/category_repository.dart';
import '../domain/transfer_models.dart';

abstract interface class TransferRepository {
  Future<TransferRecord?> getTransfer(String transferId);
  Stream<List<TransferRecord>> watchTransfers({
    MonthPeriod? period,
    String? walletId,
  });
  Future<TransferRecord> createTransfer(CreateTransferCommand command);

  /// Internal tombstone handler matching `BUSINESS_RULES.md` & replication
  /// contracts. Not exposed as an MVP UI action.
  Future<TransferRecord> tombstoneTransferInternal(
    TombstoneTransferCommand command,
  );
}

class DriftTransferRepository implements TransferRepository {
  DriftTransferRepository({
    required this._db,
    required AtomicMutationWriter mutationWriter,
    required FinancialQueryService queryService,
    required this._categoryRepository,
    required this._clock,
    required this._idGenerator,
  }) : _writer = mutationWriter,
       _queries = queryService;

  final AppDatabase _db;
  final AtomicMutationWriter _writer;
  final FinancialQueryService _queries;
  final DriftCategoryRepository _categoryRepository;
  final CashFlowClock _clock;
  final IdGenerator _idGenerator;

  String get _ownerId => _db.owner.userId;

  @override
  Future<TransferRecord?> getTransfer(String transferId) async {
    _writer.assertActiveOwner();
    if (!isValidCanonicalUuid(transferId)) return null;
    final row =
        await (_db.select(_db.transfers)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.id.equals(transferId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.transfers,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Stream<List<TransferRecord>> watchTransfers({
    MonthPeriod? period,
    String? walletId,
  }) {
    _writer.assertActiveOwner();
    final query = _db.select(_db.transfers)
      ..where((t) {
        var predicate = t.userId.equals(_ownerId) & t.deletedAt.isNull();
        if (period != null) {
          predicate =
              predicate &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso);
        }
        if (walletId != null) {
          predicate =
              predicate &
              (t.sourceWalletId.equals(walletId) |
                  t.destinationWalletId.equals(walletId));
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.occurredOn),
        (t) => OrderingTerm.desc(t.occurredAt),
        (t) => OrderingTerm.asc(t.id),
      ]);

    return query.watch().asyncMap((rows) async {
      final result = <TransferRecord>[];
      for (final row in rows) {
        final rev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.transfers,
              entityId: row.id,
            ) ??
            1;
        result.add(_toRecord(row, rev));
      }
      return result;
    });
  }

  @override
  Future<TransferRecord> createTransfer(CreateTransferCommand command) {
    return _writer.runAtomic(() async {
      MoneyMath.validatePositiveAmount(
        command.amount,
        fieldName: 'Nominal transfer',
      );
      MoneyMath.validateNonNegativeAmount(
        command.feeAmount,
        fieldName: 'Biaya transfer',
      );
      if (command.note.length > kMaxNoteLength) {
        throw const InvalidInputFailure(
          'Catatan tidak boleh lebih dari 500 karakter.',
        );
      }
      if (!isValidCanonicalUuid(command.sourceWalletId) ||
          !isValidCanonicalUuid(command.destinationWalletId)) {
        throw const InvalidInputFailure('ID dompet transfer tidak valid.');
      }
      if (command.sourceWalletId == command.destinationWalletId) {
        throw const InvalidInputFailure(
          'Dompet asal dan dompet tujuan harus berbeda.',
        );
      }
      if (command.feeAmount == 0 && command.feeCategoryId != null) {
        throw const InvalidInputFailure(
          'Kategori biaya transfer tidak boleh diisi jika biaya Rp0.',
        );
      }

      final occurredOn = _validateAndResolveDate(
        occurredAt: command.occurredAt,
        explicitOccurredOn: command.occurredOn,
      );

      // Early idempotency check if this exact transfer operation already exists.
      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();

      // Validate source and destination wallets belong to owner and are active.
      final sourceWallet = await _requireActiveWallet(command.sourceWalletId);
      final destWallet = await _requireActiveWallet(
        command.destinationWalletId,
      );

      final sourceOpenedOn = JakartaDate.parse(sourceWallet.openedOn);
      final destOpenedOn = JakartaDate.parse(destWallet.openedOn);
      if (occurredOn.isBefore(sourceOpenedOn) ||
          occurredOn.isBefore(destOpenedOn)) {
        throw const InvalidDateFailure(
          'Tanggal transfer tidak boleh mendahului tanggal pembukaan dompet.',
        );
      }

      final existingFeeCategory = command.feeAmount > 0
          ? await _categoryRepository.getTransferFeeCategory()
          : null;
      if (command.feeCategoryId != null &&
          (existingFeeCategory == null
              ? !isValidCanonicalUuid(command.feeCategoryId!)
              : existingFeeCategory.id != command.feeCategoryId)) {
        throw const ConstraintViolationFailure(
          'Kategori biaya transfer harus menggunakan kategori sistem biaya transfer.',
        );
      }
      var resolvedFeeCategoryId = existingFeeCategory?.id;

      final transferId =
          command.transferId ??
          (existingOutbox?.entityType == SyncEntityTypeValues.transfers
              ? existingOutbox?.entityId
              : null) ??
          _idGenerator.newUuid();
      if (!isValidCanonicalUuid(transferId)) {
        throw const InvalidInputFailure('ID transfer tidak valid.');
      }

      final payload = _canonicalTransferPayload(
        id: transferId,
        sourceWalletId: sourceWallet.id,
        destinationWalletId: destWallet.id,
        amount: command.amount,
        feeAmount: command.feeAmount,
        feeCategoryId: resolvedFeeCategoryId,
        occurredAt: command.occurredAt,
        occurredOn: occurredOn.toIsoDate(),
        note: command.note,
        negativeBalanceConfirmed: false,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transfers,
        entityId: transferId,
        action: OutboxActionValues.create,
        canonicalPayload: payload,
        compareWithoutConsentMetadata: true,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final existing = await getTransfer(transferId);
        if (existing == null) throw const EntityNotFoundFailure();
        return existing;
      }

      // Checked balance projection: source -= (principal + fee), dest += principal.
      final sourceOutflow = MoneyMath.checkedAdd(
        command.amount,
        command.feeAmount,
      );
      final sourceBal = await _queries.getWalletBalance(sourceWallet.id);
      final destBal = await _queries.getWalletBalance(destWallet.id);
      final projectedSource = MoneyMath.checkedSubtract(
        sourceBal,
        sourceOutflow,
      );
      MoneyMath.checkedAdd(destBal, command.amount);

      final totalBal = await _queries.getTotalBalance();
      MoneyMath.checkedSubtract(totalBal, command.feeAmount);

      final confirmedNegative = await _writer.requireNegativeBalanceConsent(
        operationId: command.operationId,
        commandFingerprint: encodeCanonicalJson([
          'transfers/create',
          {
            ...payload,
            'id': command.transferId,
            'fee_category_id': command.feeCategoryId,
          },
          command.feeCategoryProvisionOperationId,
        ]),
        impacts: [
          (
            walletId: sourceWallet.id,
            current: sourceBal,
            projected: projectedSource,
          ),
        ],
        consent: command.negativeBalanceConsent,
      );
      payload['negative_balance_confirmed'] = confirmedNegative;
      if (command.feeAmount > 0 && resolvedFeeCategoryId == null) {
        final provisioned = await _categoryRepository
            .ensureTransferFeeCategoryInTransaction(
              operationId:
                  command.feeCategoryProvisionOperationId ??
                  _idGenerator.newUuid(),
              categoryId: command.feeCategoryId,
            );
        resolvedFeeCategoryId = provisioned.id;
        payload['fee_category_id'] = resolvedFeeCategoryId;
      }

      final nowMs = _clock.nowEpochMs();
      await _db
          .into(_db.transfers)
          .insert(
            TransfersCompanion.insert(
              id: transferId,
              userId: _ownerId,
              sourceWalletId: sourceWallet.id,
              destinationWalletId: destWallet.id,
              amount: command.amount,
              feeAmount: Value(command.feeAmount),
              feeCategoryId: Value(resolvedFeeCategoryId),
              occurredAt: command.occurredAt,
              occurredOn: occurredOn.toIsoDate(),
              note: Value(command.note),
              negativeBalanceConfirmed: Value(confirmedNegative),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final parentEntities = <ParentEntityRef>[
        ParentEntityRef(
          entityType: SyncEntityTypeValues.wallets,
          entityId: sourceWallet.id,
        ),
        ParentEntityRef(
          entityType: SyncEntityTypeValues.wallets,
          entityId: destWallet.id,
        ),
        if (resolvedFeeCategoryId != null)
          ParentEntityRef(
            entityType: SyncEntityTypeValues.categories,
            entityId: resolvedFeeCategoryId,
          ),
      ];

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transfers,
        entityId: transferId,
        action: OutboxActionValues.create,
        expectedLocalRevision: null,
        canonicalPayload: payload,
        nowMs: nowMs,
        parentEntities: parentEntities,
      );

      final created =
          await (_db.select(_db.transfers)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(transferId),
              ))
              .getSingle();
      return _toRecord(created, recorded.localRevision);
    });
  }

  @override
  Future<TransferRecord> tombstoneTransferInternal(
    TombstoneTransferCommand command,
  ) {
    return _writer.runAtomic(() async {
      final existing =
          await (_db.select(_db.transfers)..where(
                (t) =>
                    t.userId.equals(_ownerId) & t.id.equals(command.transferId),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Transfer tidak ditemukan.');
      }

      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalTransferPayload(
          id: existing.id,
          sourceWalletId: existing.sourceWalletId,
          destinationWalletId: existing.destinationWalletId,
          amount: existing.amount,
          feeAmount: existing.feeAmount,
          feeCategoryId: existing.feeCategoryId,
          occurredAt: existing.occurredAt,
          occurredOn: existing.occurredOn,
          note: existing.note,
          negativeBalanceConfirmed: existing.negativeBalanceConfirmed,
          deletedAt: existing.deletedAt,
        );
        final status = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.transfers,
          entityId: existing.id,
          action: OutboxActionValues.delete,
          canonicalPayload: expectedPayload,
          expectedLocalRevision: command.expectedLocalRevision,
        );
        if (status == IdempotencyCheckResult.alreadyApplied) {
          final rev =
              await _writer.getLocalRevision(
                entityType: SyncEntityTypeValues.transfers,
                entityId: existing.id,
              ) ??
              1;
          return _toRecord(existing, rev);
        }
      }

      if (existing.deletedAt != null) {
        throw const EntityNotFoundFailure('Transfer sudah dihapus.');
      }

      await _writer.requireLocalRevision(
        entityType: SyncEntityTypeValues.transfers,
        entityId: existing.id,
        expected: command.expectedLocalRevision,
      );
      // Reversing the credit can make the destination balance negative.
      final destBal = await _queries.getWalletBalance(
        existing.destinationWalletId,
      );
      final projectedDest = MoneyMath.checkedSubtract(destBal, existing.amount);
      final sourceBal = await _queries.getWalletBalance(
        existing.sourceWalletId,
      );
      MoneyMath.checkedAdd(
        sourceBal,
        MoneyMath.checkedAdd(existing.amount, existing.feeAmount),
      );
      MoneyMath.checkedAdd(
        await _queries.getTotalBalance(),
        existing.feeAmount,
      );
      await _writer.requireNegativeBalanceConsent(
        operationId: command.operationId,
        commandFingerprint: encodeCanonicalJson([
          'transfers/delete',
          existing.id,
          command.expectedLocalRevision,
        ]),
        impacts: [
          (
            walletId: existing.destinationWalletId,
            current: destBal,
            projected: projectedDest,
          ),
        ],
        consent: command.negativeBalanceConsent,
      );

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalTransferPayload(
        id: existing.id,
        sourceWalletId: existing.sourceWalletId,
        destinationWalletId: existing.destinationWalletId,
        amount: existing.amount,
        feeAmount: existing.feeAmount,
        feeCategoryId: existing.feeCategoryId,
        occurredAt: existing.occurredAt,
        occurredOn: existing.occurredOn,
        note: existing.note,
        negativeBalanceConfirmed: existing.negativeBalanceConfirmed,
        deletedAt: nowMs,
      );

      await (_db.update(
            _db.transfers,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            TransfersCompanion(
              deletedAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.transfers,
        entityId: existing.id,
        action: OutboxActionValues.delete,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final tombstoned =
          await (_db.select(_db.transfers)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(tombstoned, recorded.localRevision);
    });
  }

  Future<Wallet> _requireActiveWallet(String walletId) async {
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
    if (wallet.archivedAt != null) {
      throw const ArchivedEntityFailure(
        'Dompet yang sudah diarsipkan tidak dapat digunakan untuk transfer baru.',
      );
    }
    return wallet;
  }

  JakartaDate _validateAndResolveDate({
    required int occurredAt,
    required JakartaDate? explicitOccurredOn,
  }) {
    final derived = JakartaDate.fromUtcEpochMs(occurredAt);
    if (explicitOccurredOn != null && explicitOccurredOn != derived) {
      throw const InvalidDateFailure(
        'Tanggal transfer tidak konsisten dengan waktu Asia/Jakarta.',
      );
    }
    final nowMs = _clock.nowEpochMs();
    final today = _clock.todayJakarta();
    if (occurredAt > nowMs || derived.isAfter(today)) {
      throw const InvalidDateFailure(
        'Tanggal transfer tidak boleh berada di masa depan.',
      );
    }
    return derived;
  }

  Map<String, Object?> _canonicalTransferPayload({
    required String id,
    required String sourceWalletId,
    required String destinationWalletId,
    required int amount,
    required int feeAmount,
    required String? feeCategoryId,
    required int occurredAt,
    required String occurredOn,
    required String note,
    required bool negativeBalanceConfirmed,
    required int? deletedAt,
  }) => <String, Object?>{
    'amount': amount,
    'deleted_at': deletedAt,
    'destination_wallet_id': destinationWalletId,
    'fee_amount': feeAmount,
    'fee_category_id': feeCategoryId,
    'id': id,
    'negative_balance_confirmed': negativeBalanceConfirmed,
    'note': note,
    'occurred_at': occurredAt,
    'occurred_on': occurredOn,
    'source_wallet_id': sourceWalletId,
  };

  TransferRecord _toRecord(Transfer row, int localRevision) => TransferRecord(
    id: row.id,
    userId: row.userId,
    sourceWalletId: row.sourceWalletId,
    destinationWalletId: row.destinationWalletId,
    amount: row.amount,
    feeAmount: row.feeAmount,
    feeCategoryId: row.feeCategoryId,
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
