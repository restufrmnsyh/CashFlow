import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_exceptions.dart';
import '../../../core/database/financial_queries.dart';
import '../../../core/sync/sync_crypto.dart';
import '../../../core/sync/sync_protocol.dart';
import '../../../core/utils/jakarta_date.dart';

/// User-selected conflict resolution direction (explicitly chosen, never
/// defaulted).
enum ConflictResolutionChoice { keepLocal, acceptRemote }

/// Durable result of queueing a conflict resolution operation.
///
/// The conflict transitions to `resolution_pending` (NEVER `resolved`) until
/// the server acknowledges [resolutionOperationId].
@immutable
final class ConflictResolutionOutcome {
  const ConflictResolutionOutcome({
    required this.conflictId,
    required this.resolutionOperationId,
    required this.choice,
    required this.targetEntityId,
    this.remappedDependentOperationIds = const <String>[],
  });

  final String conflictId;
  final String resolutionOperationId;
  final ConflictResolutionChoice choice;
  final String targetEntityId;
  final List<String> remappedDependentOperationIds;
}

/// Typed exception hierarchy for manual M6C conflict resolution guards.
sealed class ConflictResolutionException implements Exception {
  const ConflictResolutionException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$runtimeType($code: $message)';
}

final class ConflictNotFoundFailure extends ConflictResolutionException {
  const ConflictNotFoundFailure([
    String message = 'Data konflik tidak ditemukan untuk akun ini.',
  ]) : super('conflict_not_found', message);
}

final class ConflictAlreadyPendingFailure extends ConflictResolutionException {
  const ConflictAlreadyPendingFailure([
    String message =
        'Penyelesaian konflik sedang menunggu konfirmasi dari server.',
  ]) : super('conflict_already_pending', message);
}

final class ConflictStaleReviewFailure extends ConflictResolutionException {
  const ConflictStaleReviewFailure([
    String message = 'Data perangkat atau versi cloud telah berubah. Tinjau ulang konflik sebelum memilih.',
  ]) : super('conflict_stale_review', message);
}

final class ConflictRestoreValidationFailure
    extends ConflictResolutionException {
  const ConflictRestoreValidationFailure(String message)
    : super('conflict_restore_invalid', message);
}

final class ConflictReferenceBlockedFailure
    extends ConflictResolutionException {
  const ConflictReferenceBlockedFailure({
    required this.dependentCount,
    String message = 'Masih ada catatan lokal yang merujuk ke entitas duplikat ini. Konfirmasi pemetaan ulang referensi sebelum melanjutkan.',
  }) : super('conflict_reference_blocked', message);

  final int dependentCount;
}

/// Sanitized owner-scoped structural pull conflict evidence loaded from
/// `<ownerDbPath>.pull-conflicts/<cursor>-<highWater>.json`.
@immutable
final class PullConflictEvidence {
  const PullConflictEvidence({
    required this.fileName,
    required this.ownerId,
    required this.cursor,
    required this.highWater,
    required this.entries,
  });

  final String fileName;
  final String ownerId;
  final int cursor;
  final int highWater;
  final List<PullConflictEvidenceEntry> entries;
}

@immutable
final class PullConflictEvidenceEntry {
  const PullConflictEvidenceEntry({
    required this.seq,
    required this.entityType,
    required this.entityId,
    required this.version,
  });

  final int seq;
  final String entityType;
  final String entityId;
  final int version;
}

/// Allowlisted column names per domain root for validated server snapshot
/// application (`accept_remote` acknowledgement and pull replay).
const Map<String, Set<String>> kSyncDomainSnapshotColumns =
    <String, Set<String>>{
      SyncEntityTypeValues.profiles: <String>{
        'id',
        'display_name',
        'currency',
        'accounting_timezone',
        'appearance',
        'onboarding_completed_at',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
      SyncEntityTypeValues.wallets: <String>{
        'id',
        'name',
        'type',
        'initial_balance',
        'opened_on',
        'icon_key',
        'color_key',
        'archived_at',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
      SyncEntityTypeValues.categories: <String>{
        'id',
        'name',
        'kind',
        'icon_key',
        'color_key',
        'system_key',
        'archived_at',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
      SyncEntityTypeValues.transactions: <String>{
        'id',
        'wallet_id',
        'category_id',
        'kind',
        'amount',
        'occurred_at',
        'occurred_on',
        'note',
        'negative_balance_confirmed',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
      SyncEntityTypeValues.transfers: <String>{
        'id',
        'source_wallet_id',
        'destination_wallet_id',
        'amount',
        'fee_amount',
        'fee_category_id',
        'occurred_at',
        'occurred_on',
        'note',
        'negative_balance_confirmed',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
      SyncEntityTypeValues.budgets: <String>{
        'id',
        'category_id',
        'period_start',
        'limit_amount',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
      SyncEntityTypeValues.safeToSpendConfigs: <String>{
        'id',
        'selection_mode',
        'planned_obligations',
        'emergency_reserve',
        'next_income_on',
        'created_at',
        'updated_at',
        'deleted_at',
        'version',
      },
    };

/// Domain roots that permit explicit version-matched tombstone restoration in
/// M6C (`transactions`, `budgets`, and `safe_to_spend_configs`).
const Set<String> kRestorableSyncEntityTypes = <String>{
  SyncEntityTypeValues.transactions,
  SyncEntityTypeValues.budgets,
  SyncEntityTypeValues.safeToSpendConfigs,
};

/// Applies a validated server snapshot to the owner's local SQLite domain
/// table, atomically replacing `safe_to_spend_wallets` membership when
/// applicable, validating aggregate bounds, and invalidating Drift streams.
Future<void> applyServerSnapshotToLocalDomain({
  required AppDatabase db,
  required String ownerId,
  required String entityType,
  required String entityId,
  required Map<String, Object?> snapshot,
}) async {
  final allowedColumns = kSyncDomainSnapshotColumns[entityType];
  if (allowedColumns == null || snapshot['id'] != entityId) {
    throw const SyncProtocolFailure(
      'Snapshot server tidak valid untuk diterapkan ke database lokal.',
    );
  }
  final ResultSetImplementation<dynamic, dynamic> table = switch (entityType) {
    SyncEntityTypeValues.profiles => db.profiles,
    SyncEntityTypeValues.wallets => db.wallets,
    SyncEntityTypeValues.categories => db.categories,
    SyncEntityTypeValues.transactions => db.transactions,
    SyncEntityTypeValues.transfers => db.transfers,
    SyncEntityTypeValues.budgets => db.budgets,
    SyncEntityTypeValues.safeToSpendConfigs => db.safeToSpendConfigs,
    _ => throw const SyncProtocolFailure('Tipe entitas snapshot tidak valid.'),
  };

  final fields = <String, Object?>{'user_id': ownerId};
  for (final column in allowedColumns) {
    if (!snapshot.containsKey(column)) {
      throw SyncProtocolFailure('Kolom snapshot $column hilang.');
    }
    fields[column] = snapshot[column];
  }

  final columns = fields.keys.map((name) => '"$name"').join(', ');
  final placeholders = List.filled(fields.length, '?').join(', ');
  final updates = fields.keys
      .where((k) => k != 'id' && k != 'user_id')
      .map((k) => '"$k"=excluded."$k"')
      .join(', ');

  final affected = await db.customUpdate(
    'INSERT INTO "$entityType" ($columns) VALUES ($placeholders) '
    'ON CONFLICT(id) DO UPDATE SET $updates '
    'WHERE "$entityType".user_id=excluded.user_id',
    variables: [
      for (final value in fields.values)
        switch (value) {
          int() => Variable<int>(value),
          String() => Variable<String>(value),
          bool() => Variable<bool>(value),
          null => const Variable<String>(null),
          _ => throw const SyncProtocolFailure(
            'Tipe nilai snapshot server tidak didukung.',
          ),
        },
    ],
    updates: {table},
  );
  if (affected != 1) {
    throw const SyncProtocolFailure(
      'Gagal menerapkan snapshot server ke baris domain pemilik.',
    );
  }

  if (entityType == SyncEntityTypeValues.safeToSpendConfigs) {
    final rawWalletIds = snapshot['wallet_ids'];
    if (rawWalletIds is! List) {
      throw const SyncProtocolFailure(
        'Snapshot safe_to_spend_configs tidak memuat wallet_ids.',
      );
    }
    final walletIds = <String>[
      for (final item in rawWalletIds)
        if (item is String && isValidCanonicalUuid(item))
          item
        else
          throw const SyncProtocolFailure(
            'wallet_ids pada snapshot safe_to_spend_configs tidak valid.',
          ),
    ];
    await (db.delete(
          db.safeToSpendWallets,
        )..where((t) => t.userId.equals(ownerId) & t.configId.equals(entityId)))
        .go();
    for (final walletId in walletIds) {
      await db
          .into(db.safeToSpendWallets)
          .insert(
            SafeToSpendWalletsCompanion.insert(
              userId: ownerId,
              configId: entityId,
              walletId: walletId,
            ),
          );
    }
  }

  // Re-check financial aggregate bounds inside the same transaction.
  if (entityType == SyncEntityTypeValues.wallets ||
      entityType == SyncEntityTypeValues.transactions ||
      entityType == SyncEntityTypeValues.transfers) {
    final finance = FinancialQueryService(db);
    await finance.getTotalBalance();
    if (snapshot['occurred_on'] case final String occurredOn) {
      final period = JakartaDate.parse(occurredOn).toMonthPeriod();
      await finance.getMonthlyIncome(period);
      await finance.getMonthlyExpense(period);
    }
  }
}

/// Releases unique constraints on a local-only duplicate draft (`version == 0`)
/// before inserting the authoritative server entity on distinct-ID `unique`
/// conflict acknowledgement.
Future<void> prepareRetireLocalDuplicateDraft({
  required AppDatabase db,
  required String ownerId,
  required String entityType,
  required String entityId,
  required int nowMs,
}) async {
  switch (entityType) {
    case SyncEntityTypeValues.profiles:
      await (db.delete(db.profiles)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.id.equals(entityId) &
                t.version.equals(0),
          ))
          .go();
    case SyncEntityTypeValues.categories:
      await (db.update(
        db.categories,
      )..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId))).write(
        CategoriesCompanion(
          systemKey: const Value(null),
          updatedAt: Value(nowMs),
        ),
      );
    case SyncEntityTypeValues.budgets:
      await (db.update(
        db.budgets,
      )..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId))).write(
        BudgetsCompanion(deletedAt: Value(nowMs), updatedAt: Value(nowMs)),
      );
    case SyncEntityTypeValues.safeToSpendConfigs:
      await (db.delete(db.safeToSpendWallets)..where(
            (t) => t.userId.equals(ownerId) & t.configId.equals(entityId),
          ))
          .go();
      await (db.delete(db.safeToSpendConfigs)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.id.equals(entityId) &
                t.version.equals(0),
          ))
          .go();
    default:
      throw SyncProtocolFailure(
        'Penarikan draf duplikat tidak didukung untuk tipe entitas $entityType.',
      );
  }
}

/// Finalizes retirement of a local duplicate draft after the authoritative
/// server row is present and any dependent references have been remapped.
Future<void> finalizeRetireLocalDuplicateDraft({
  required AppDatabase db,
  required String ownerId,
  required String entityType,
  required String entityId,
  required int nowMs,
}) async {
  if (entityType == SyncEntityTypeValues.categories) {
    await (db.update(
      db.categories,
    )..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId))).write(
      CategoriesCompanion(
        systemKey: const Value(null),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      ),
    );
  }

  final syncState =
      await (db.select(db.entitySyncState)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.entityType.equals(entityType) &
                t.entityId.equals(entityId),
          ))
          .getSingleOrNull();
  if (syncState != null) {
    await (db.update(db.entitySyncState)..where(
          (t) =>
              t.userId.equals(ownerId) &
              t.entityType.equals(entityType) &
              t.entityId.equals(entityId),
        ))
        .write(
          EntitySyncStateCompanion(
            acknowledgedLocalRevision: Value(syncState.localRevision),
            dirty: const Value(false),
          ),
        );
  }
}

/// Atomically remaps live local `transfers` referencing a duplicate local
/// `transfer_fee` category ([oldCategoryId]) onto the newly applied
/// authoritative [newCategoryId], superseding prior unacknowledged transfer
/// outbox ops and enqueueing fresh replacement `operation_id`s (never mutating
/// sealed envelopes).
Future<List<String>> remapDependentTransferFeeReferencesOnAck({
  required AppDatabase db,
  required String ownerId,
  required String oldCategoryId,
  required String newCategoryId,
  required int nowMs,
  required String Function() nextOperationId,
}) async {
  final dependentTransfers =
      await (db.select(db.transfers)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.feeCategoryId.equals(oldCategoryId) &
                t.deletedAt.isNull(),
          ))
          .get();
  if (dependentTransfers.isEmpty) return const <String>[];

  final createdOpIds = <String>[];
  for (final transfer in dependentTransfers) {
    await (db.update(
      db.transfers,
    )..where((t) => t.userId.equals(ownerId) & t.id.equals(transfer.id))).write(
      TransfersCompanion(
        feeCategoryId: Value(newCategoryId),
        updatedAt: Value(nowMs),
      ),
    );

    final priorOps =
        await (db.select(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(SyncEntityTypeValues.transfers) &
                  t.entityId.equals(transfer.id) &
                  t.status.isNotIn([
                    OutboxStatusValues.acknowledged,
                    OutboxStatusValues.superseded,
                  ]),
            ))
            .get();
    for (final oldOp in priorOps) {
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(oldOp.operationId),
          ))
          .write(
            const SyncOutboxCompanion(
              status: Value(OutboxStatusValues.superseded),
              leaseUntil: Value(null),
              nextAttemptAt: Value(null),
            ),
          );
    }

    final existingState =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(SyncEntityTypeValues.transfers) &
                  t.entityId.equals(transfer.id),
            ))
            .getSingleOrNull();
    final maxOutboxRevRow = await db
        .customSelect(
          'SELECT MAX(local_revision) AS max_rev FROM sync_outbox '
          'WHERE user_id = ?1 AND entity_type = ?2 AND entity_id = ?3',
          variables: [
            Variable<String>(ownerId),
            const Variable<String>(SyncEntityTypeValues.transfers),
            Variable<String>(transfer.id),
          ],
        )
        .getSingle();
    final maxOutboxRev = (maxOutboxRevRow.data['max_rev'] as int?) ?? 0;
    final currentRev = existingState?.localRevision ?? 0;
    final nextRev = (currentRev > maxOutboxRev ? currentRev : maxOutboxRev) + 1;

    if (existingState == null) {
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: ownerId,
              entityType: SyncEntityTypeValues.transfers,
              entityId: transfer.id,
              localRevision: nextRev,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: Value(transfer.version),
              dirty: const Value(true),
            ),
          );
    } else {
      await (db.update(db.entitySyncState)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.entityType.equals(SyncEntityTypeValues.transfers) &
                t.entityId.equals(transfer.id),
          ))
          .write(
            EntitySyncStateCompanion(
              localRevision: Value(nextRev),
              dirty: const Value(true),
            ),
          );
    }

    final newOpId = nextOperationId();
    final payload = encodeSyncCanonicalJson(<String, Object?>{
      'id': transfer.id,
      'source_wallet_id': transfer.sourceWalletId,
      'destination_wallet_id': transfer.destinationWalletId,
      'amount': transfer.amount,
      'fee_amount': transfer.feeAmount,
      'fee_category_id': newCategoryId,
      'occurred_at': transfer.occurredAt,
      'occurred_on': transfer.occurredOn,
      'note': transfer.note,
      'negative_balance_confirmed': transfer.negativeBalanceConfirmed,
      'deleted_at': transfer.deletedAt,
    });

    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            operationId: newOpId,
            userId: ownerId,
            entityType: SyncEntityTypeValues.transfers,
            entityId: transfer.id,
            action: transfer.version == 0
                ? OutboxActionValues.create
                : OutboxActionValues.update,
            localRevision: nextRev,
            predecessorOperationId: const Value(null),
            baseVersion: Value(transfer.version == 0 ? 0 : transfer.version),
            payload: payload,
            status: OutboxStatusValues.ready,
            createdAt: nowMs,
          ),
        );
    createdOpIds.add(newOpId);
  }
  return createdOpIds;
}

/// Extracts `_existing_entity_id` metadata stored inside a `unique` conflict's
/// `server_payload` JSON (if present and canonical UUID).
String? extractExistingEntityIdFromConflictPayload(String? serverPayloadJson) {
  if (serverPayloadJson == null) return null;
  try {
    final decoded = jsonDecode(serverPayloadJson);
    if (decoded is! Map) return null;
    final raw = decoded['_existing_entity_id'];
    if (raw is String && isValidCanonicalUuid(raw)) {
      return raw;
    }
  } on Object {
    return null;
  }
  return null;
}

/// Strips local-only metadata keys (e.g., `_existing_entity_id`) from a stored
/// conflict `server_payload` JSON string.
Map<String, Object?> decodeCleanConflictPayload(String rawJson) {
  final decoded = jsonDecode(rawJson);
  if (decoded is! Map) {
    throw const SyncProtocolFailure('Payload konflik harus berupa objek JSON.');
  }
  final result = <String, Object?>{};
  for (final entry in decoded.entries) {
    final key = entry.key;
    if (key is! String) continue;
    if (key.startsWith('_')) continue;
    result[key] = entry.value;
  }
  return result;
}

/// Owner-scoped atomic SQLite conflict resolution engine for M6C.
///
/// Guarantees:
/// - Never rewrites already-sealed outbox envelopes.
/// - Never marks a conflict `resolved` on tap; only transitions `open` ->
///   `resolution_pending` with a new `resolution_operation_id`.
/// - Rejects stale review screens whenever `local_revision` or `server_version`
///   moved since the user opened the conflict.
/// - Revalidates live local FKs & partial uniqueness before queueing explicit
///   tombstone restoration (`transactions`, `budgets`, `safe_to_spend_configs`).
/// - Handles distinct-ID `unique` conflicts against `existing_entity_id`,
///   blocking/remapping dependent local references cleanly.
final class ConflictResolutionStore {
  ConflictResolutionStore(this.db);

  final AppDatabase db;

  String get ownerId => db.owner.userId;

  void _assertOpen() {
    if (db.isClosed) {
      throw const DatabaseLifecycleException(
        'Database lokal pemilik telah ditutup.',
      );
    }
  }

  /// Reads one owner-scoped conflict by UUID, or `null` if absent/foreign.
  Future<SyncConflict?> getConflictById(String conflictId) async {
    _assertOpen();
    if (!isValidCanonicalUuid(conflictId)) return null;
    return (db.select(db.syncConflicts)
          ..where((t) => t.userId.equals(ownerId) & t.id.equals(conflictId)))
        .getSingleOrNull();
  }

  /// Lists all unresolved conflicts (`open` and `resolution_pending`) for the
  /// active owner.
  Future<List<SyncConflict>> listActiveConflicts() async {
    _assertOpen();
    return (db.select(db.syncConflicts)
          ..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.status.isIn([
                  ConflictStatusValues.open,
                  ConflictStatusValues.resolutionPending,
                ]),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  /// Counts live local records that still reference [duplicateEntityId] (for
  /// distinct-ID `unique` conflict reference safety, e.g., `transfer_fee`
  /// category referenced by local `transfers`).
  Future<int> countDependentLocalReferences({
    required String entityType,
    required String duplicateEntityId,
  }) async {
    _assertOpen();
    if (entityType != SyncEntityTypeValues.categories) {
      return 0;
    }
    final rows =
        await (db.select(db.transfers)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.feeCategoryId.equals(duplicateEntityId) &
                  t.deletedAt.isNull(),
            ))
            .get();
    return rows.length;
  }

  /// Atomically queues a `keep_local` resolution (`resolution = 'local'`).
  ///
  /// - Creates a brand-new `sync_outbox` operation with
  ///   `base_version = conflict.serverVersion`, `predecessor_operation_id = null`,
  ///   and `status = 'ready'`.
  /// - Never mutates any existing sealed outbox row.
  /// - Transitions `sync_conflicts.status` to `resolution_pending`.
  Future<ConflictResolutionOutcome> resolveKeepLocal({
    required String conflictId,
    required int reviewedLocalRevision,
    required int reviewedServerVersion,
    required int nowMs,
    required String Function() nextOperationId,
    bool confirmedTombstoneRestore = false,
    bool allowReferenceRemap = false,
  }) async {
    _assertOpen();
    return db.transaction(() async {
      _assertOpen();
      final conflict = await _loadValidatedOpenConflict(
        conflictId: conflictId,
        reviewedLocalRevision: reviewedLocalRevision,
        reviewedServerVersion: reviewedServerVersion,
      );

      final isUnique = conflict.reason == ConflictReasonValues.unique;
      final isDeleted = conflict.reason == ConflictReasonValues.deleted;

      if (isDeleted) {
        if (!kRestorableSyncEntityTypes.contains(conflict.entityType)) {
          throw const ConflictRestoreValidationFailure(
            'Catatan ini telah dihapus di cloud dan tidak dapat dipulihkan. Pilih versi cloud untuk menyelaraskan.',
          );
        }
        if (!confirmedTombstoneRestore) {
          throw const ConflictRestoreValidationFailure(
            'Konfirmasi pemulihan catatan yang dihapus diperlukan sebelum menyimpan versi perangkat.',
          );
        }
      }

      final reviewedLocalMap = decodeCleanConflictPayload(
        conflict.localPayload,
      );

      if (isDeleted) {
        await _revalidateRestoreReferences(
          entityType: conflict.entityType,
          entityId: conflict.entityId,
          payload: reviewedLocalMap,
        );
      }

      final String targetEntityId;
      final Map<String, Object?> wirePayloadMap;
      final String resolvedAction;

      if (isUnique) {
        final existingId = extractExistingEntityIdFromConflictPayload(
          conflict.serverPayload,
        );
        if (existingId == null) {
          throw const SyncProtocolFailure(
            'Konflik duplikat tidak memuat existing_entity_id server.',
          );
        }
        targetEntityId = existingId;
        wirePayloadMap = <String, Object?>{
          ...reviewedLocalMap,
          'id': existingId,
          'deleted_at': null,
        };
        resolvedAction = OutboxActionValues.update;

        final dependentCount = await countDependentLocalReferences(
          entityType: conflict.entityType,
          duplicateEntityId: conflict.entityId,
        );
        if (dependentCount > 0 && !allowReferenceRemap) {
          throw ConflictReferenceBlockedFailure(dependentCount: dependentCount);
        }
      } else {
        targetEntityId = conflict.entityId;
        wirePayloadMap = <String, Object?>{
          ...reviewedLocalMap,
          if (isDeleted) 'deleted_at': null,
        };
        resolvedAction = wirePayloadMap['deleted_at'] != null
            ? OutboxActionValues.delete
            : OutboxActionValues.update;
      }

      // Normalize and validate payload strictly before writing outbox.
      final validatedPayload = parseAndValidateSyncPayload(
        entityType: conflict.entityType,
        entityId: targetEntityId,
        rawPayloadJson: encodeSyncCanonicalJson(wirePayloadMap),
      );
      final canonicalPayloadJson = encodeSyncCanonicalJson(validatedPayload);

      final int nextRevision = await _allocateResolutionLocalRevision(
        entityType: conflict.entityType,
        targetEntityId: targetEntityId,
        serverVersion: conflict.serverVersion,
        remotePayloadJson: conflict.serverPayload == null
            ? null
            : encodeSyncCanonicalJson(
                decodeCleanConflictPayload(conflict.serverPayload!),
              ),
      );

      final resolutionOpId = nextOperationId();
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: resolutionOpId,
              userId: ownerId,
              entityType: conflict.entityType,
              entityId: targetEntityId,
              action: resolvedAction,
              localRevision: nextRevision,
              predecessorOperationId: const Value(null),
              baseVersion: Value(conflict.serverVersion),
              payload: canonicalPayloadJson,
              status: OutboxStatusValues.ready,
              createdAt: nowMs,
            ),
          );

      await (db.update(db.syncConflicts)
            ..where((t) => t.userId.equals(ownerId) & t.id.equals(conflict.id)))
          .write(
            SyncConflictsCompanion(
              status: const Value(ConflictStatusValues.resolutionPending),
              resolution: const Value(ConflictResolutionValues.local),
              resolutionOperationId: Value(resolutionOpId),
              updatedAt: Value(nowMs),
            ),
          );

      return ConflictResolutionOutcome(
        conflictId: conflict.id,
        resolutionOperationId: resolutionOpId,
        choice: ConflictResolutionChoice.keepLocal,
        targetEntityId: targetEntityId,
      );
    });
  }

  /// Atomically queues an idempotent `accept_remote` resolution
  /// (`resolution = 'server'`).
  ///
  /// - Keeps the visible local domain row completely untouched until the
  ///   server acknowledges `accept_remote` at [reviewedServerVersion].
  /// - Never rewrites any existing sealed outbox row.
  /// - Transitions `sync_conflicts.status` to `resolution_pending`.
  Future<ConflictResolutionOutcome> resolveAcceptRemote({
    required String conflictId,
    required int reviewedLocalRevision,
    required int reviewedServerVersion,
    required int nowMs,
    required String Function() nextOperationId,
    bool allowReferenceRemap = false,
  }) async {
    _assertOpen();
    return db.transaction(() async {
      _assertOpen();
      final conflict = await _loadValidatedOpenConflict(
        conflictId: conflictId,
        reviewedLocalRevision: reviewedLocalRevision,
        reviewedServerVersion: reviewedServerVersion,
      );

      if (conflict.serverPayload == null) {
        throw const SyncProtocolFailure(
          'Konflik tidak memuat snapshot cloud untuk diterapkan.',
        );
      }
      if (conflict.serverVersion < 1) {
        throw const SyncProtocolFailure(
          'Versi server konflik tidak valid untuk accept_remote.',
        );
      }

      final isUnique = conflict.reason == ConflictReasonValues.unique;
      final cleanRemoteMap = decodeCleanConflictPayload(
        conflict.serverPayload!,
      );
      final String targetEntityId;

      if (isUnique) {
        final existingId = extractExistingEntityIdFromConflictPayload(
          conflict.serverPayload,
        );
        if (existingId == null) {
          throw const SyncProtocolFailure(
            'Konflik duplikat tidak memuat existing_entity_id server.',
          );
        }
        targetEntityId = existingId;
        final dependentCount = await countDependentLocalReferences(
          entityType: conflict.entityType,
          duplicateEntityId: conflict.entityId,
        );
        if (dependentCount > 0 && !allowReferenceRemap) {
          throw ConflictReferenceBlockedFailure(dependentCount: dependentCount);
        }
      } else {
        targetEntityId = conflict.entityId;
      }

      final validatedRemote = parseAndValidateSyncPayload(
        entityType: conflict.entityType,
        entityId: targetEntityId,
        rawPayloadJson: encodeSyncCanonicalJson(cleanRemoteMap),
      );
      final canonicalRemoteJson = encodeSyncCanonicalJson(validatedRemote);

      final int nextRevision = await _allocateResolutionLocalRevision(
        entityType: conflict.entityType,
        targetEntityId: targetEntityId,
        serverVersion: conflict.serverVersion,
        remotePayloadJson: canonicalRemoteJson,
      );

      final resolutionOpId = nextOperationId();
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: resolutionOpId,
              userId: ownerId,
              entityType: conflict.entityType,
              entityId: targetEntityId,
              action: OutboxActionValues.acceptRemote,
              localRevision: nextRevision,
              predecessorOperationId: const Value(null),
              baseVersion: Value(conflict.serverVersion),
              payload: canonicalRemoteJson,
              status: OutboxStatusValues.ready,
              createdAt: nowMs,
            ),
          );

      await (db.update(db.syncConflicts)
            ..where((t) => t.userId.equals(ownerId) & t.id.equals(conflict.id)))
          .write(
            SyncConflictsCompanion(
              status: const Value(ConflictStatusValues.resolutionPending),
              resolution: const Value(ConflictResolutionValues.server),
              resolutionOperationId: Value(resolutionOpId),
              updatedAt: Value(nowMs),
            ),
          );

      return ConflictResolutionOutcome(
        conflictId: conflict.id,
        resolutionOperationId: resolutionOpId,
        choice: ConflictResolutionChoice.acceptRemote,
        targetEntityId: targetEntityId,
      );
    });
  }

  Future<SyncConflict> _loadValidatedOpenConflict({
    required String conflictId,
    required int reviewedLocalRevision,
    required int reviewedServerVersion,
  }) async {
    if (!isValidCanonicalUuid(conflictId)) {
      throw const ConflictNotFoundFailure();
    }
    final conflict =
        await (db.select(
              db.syncConflicts,
            )..where((t) => t.userId.equals(ownerId) & t.id.equals(conflictId)))
            .getSingleOrNull();
    if (conflict == null) {
      throw const ConflictNotFoundFailure();
    }
    if (conflict.status == ConflictStatusValues.resolutionPending) {
      throw const ConflictAlreadyPendingFailure();
    }
    if (conflict.status != ConflictStatusValues.open) {
      throw const ConflictStaleReviewFailure('Konflik ini sudah diselesaikan.');
    }
    if (conflict.serverVersion != reviewedServerVersion ||
        conflict.localRevision != reviewedLocalRevision) {
      throw const ConflictStaleReviewFailure();
    }

    // Re-check live entity_sync_state so a local edit committed after the user
    // opened the conflict screen cannot be silently discarded.
    final syncState =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(conflict.entityType) &
                  t.entityId.equals(conflict.entityId),
            ))
            .getSingleOrNull();
    if (syncState == null || syncState.localRevision != reviewedLocalRevision) {
      throw const ConflictStaleReviewFailure();
    }
    return conflict;
  }

  Future<int> _allocateResolutionLocalRevision({
    required String entityType,
    required String targetEntityId,
    required int serverVersion,
    required String? remotePayloadJson,
  }) async {
    final existingState =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(entityType) &
                  t.entityId.equals(targetEntityId),
            ))
            .getSingleOrNull();
    final maxOutboxRevRow = await db
        .customSelect(
          'SELECT MAX(local_revision) AS max_rev FROM sync_outbox '
          'WHERE user_id = ?1 AND entity_type = ?2 AND entity_id = ?3',
          variables: [
            Variable<String>(ownerId),
            Variable<String>(entityType),
            Variable<String>(targetEntityId),
          ],
        )
        .getSingle();
    final maxOutboxRev = (maxOutboxRevRow.data['max_rev'] as int?) ?? 0;
    final currentRev = existingState?.localRevision ?? 0;
    final nextRev = (currentRev > maxOutboxRev ? currentRev : maxOutboxRev) + 1;

    if (existingState == null) {
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: ownerId,
              entityType: entityType,
              entityId: targetEntityId,
              localRevision: nextRev,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: Value(serverVersion),
              remotePayload: Value(remotePayloadJson),
              dirty: const Value(true),
            ),
          );
    } else {
      await (db.update(db.entitySyncState)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.entityType.equals(entityType) &
                t.entityId.equals(targetEntityId),
          ))
          .write(EntitySyncStateCompanion(localRevision: Value(nextRev)));
    }
    return nextRev;
  }

  Future<void> _revalidateRestoreReferences({
    required String entityType,
    required String entityId,
    required Map<String, Object?> payload,
  }) async {
    switch (entityType) {
      case SyncEntityTypeValues.transactions:
        final walletId = payload['wallet_id'] as String?;
        final categoryId = payload['category_id'] as String?;
        final kind = payload['kind'] as String?;
        final occurredOn = payload['occurred_on'] as String?;
        if (walletId == null ||
            categoryId == null ||
            kind == null ||
            occurredOn == null) {
          throw const ConflictRestoreValidationFailure(
            'Data transaksi lokal tidak lengkap untuk dipulihkan.',
          );
        }
        final wallet =
            await (db.select(db.wallets)..where(
                  (t) => t.userId.equals(ownerId) & t.id.equals(walletId),
                ))
                .getSingleOrNull();
        if (wallet == null || wallet.deletedAt != null) {
          throw const ConflictRestoreValidationFailure(
            'Dompet transaksi ini sudah dihapus. Pilih versi cloud atau perbaiki dompet terlebih dahulu.',
          );
        }
        if (occurredOn.compareTo(wallet.openedOn) < 0) {
          throw const ConflictRestoreValidationFailure(
            'Tanggal transaksi mendahului tanggal pembukaan dompet.',
          );
        }
        final category =
            await (db.select(db.categories)..where(
                  (t) => t.userId.equals(ownerId) & t.id.equals(categoryId),
                ))
                .getSingleOrNull();
        if (category == null || category.deletedAt != null) {
          throw const ConflictRestoreValidationFailure(
            'Kategori transaksi ini sudah dihapus. Pilih versi cloud terlebih dahulu.',
          );
        }
        if (category.kind != kind) {
          throw const ConflictRestoreValidationFailure(
            'Jenis kategori tidak lagi cocok dengan jenis transaksi.',
          );
        }
      case SyncEntityTypeValues.budgets:
        final categoryId = payload['category_id'] as String?;
        final periodStart = payload['period_start'] as String?;
        if (categoryId == null || periodStart == null) {
          throw const ConflictRestoreValidationFailure(
            'Data anggaran lokal tidak lengkap untuk dipulihkan.',
          );
        }
        final category =
            await (db.select(db.categories)..where(
                  (t) => t.userId.equals(ownerId) & t.id.equals(categoryId),
                ))
                .getSingleOrNull();
        if (category == null ||
            category.deletedAt != null ||
            category.kind != CategoryKindValues.expense) {
          throw const ConflictRestoreValidationFailure(
            'Kategori pengeluaran untuk anggaran ini tidak lagi tersedia.',
          );
        }
        final activeSibling =
            await (db.select(db.budgets)..where(
                  (t) =>
                      t.userId.equals(ownerId) &
                      t.categoryId.equals(categoryId) &
                      t.periodStart.equals(periodStart) &
                      t.deletedAt.isNull() &
                      t.id.isNotValue(entityId),
                ))
                .getSingleOrNull();
        if (activeSibling != null) {
          throw const ConflictRestoreValidationFailure(
            'Sudah ada anggaran aktif lain untuk kategori dan bulan yang sama.',
          );
        }
      case SyncEntityTypeValues.safeToSpendConfigs:
        final rawWalletIds = payload['wallet_ids'];
        if (rawWalletIds is List) {
          for (final item in rawWalletIds) {
            if (item is! String) continue;
            final wallet =
                await (db.select(db.wallets)..where(
                      (t) => t.userId.equals(ownerId) & t.id.equals(item),
                    ))
                    .getSingleOrNull();
            if (wallet == null || wallet.deletedAt != null) {
              throw const ConflictRestoreValidationFailure(
                'Salah satu dompet pilihan Aman Dibelanjakan sudah dihapus.',
              );
            }
          }
        }
    }
  }
}

/// Owner-scoped reader & post-commit cleaner for structural pull conflict
/// evidence persisted under `<ownerDbPath>.pull-conflicts/<cursor>-<highWater>.json`.
///
/// Guarantees:
/// - Validates `owner_id` inside every file and ignores `.tmp` files.
/// - NEVER deletes evidence files before a blocked `cursor -> highWater` page
///   actually commits cleanly to `sync_checkpoints`.
final class PullConflictEvidenceStore {
  PullConflictEvidenceStore(
    this.db, {
    this.evidenceDirectory = getApplicationSupportDirectory,
  });

  final AppDatabase db;
  final Future<Directory> Function() evidenceDirectory;

  String get _ownerId => db.owner.userId;

  Future<Directory> _resolveFolder() async {
    final parent = await evidenceDirectory();
    final ownerDbPath = db.owner.resolveDatabaseFilePath(parent);
    return Directory('$ownerDbPath.pull-conflicts');
  }

  /// Lists all valid owner-scoped structural pull conflict evidence files.
  Future<List<PullConflictEvidence>> listEvidence() async {
    if (db.isClosed) return const <PullConflictEvidence>[];
    final folder = await _resolveFolder();
    if (!await folder.exists()) return const <PullConflictEvidence>[];
    final results = <PullConflictEvidence>[];
    final entities = await folder.list().toList();
    for (final entity in entities) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.isEmpty
          ? ''
          : entity.uri.pathSegments.last;
      if (!name.endsWith('.json') || name.endsWith('.tmp')) continue;
      try {
        final raw = await entity.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        if (decoded['owner_id'] != _ownerId) continue;
        final cursor = decoded['cursor'];
        final highWater = decoded['high_water'];
        final rawEntries = decoded['entries'];
        if (cursor is! int || highWater is! int || rawEntries is! List) {
          continue;
        }
        final parsedEntries = <PullConflictEvidenceEntry>[];
        for (final item in rawEntries) {
          if (item is! Map) continue;
          final seq = item['seq'];
          final entityType = item['entity_type'];
          final entityId = item['entity_id'];
          final version = item['version'];
          if (seq is int &&
              entityType is String &&
              entityId is String &&
              version is int) {
            parsedEntries.add(
              PullConflictEvidenceEntry(
                seq: seq,
                entityType: entityType,
                entityId: entityId,
                version: version,
              ),
            );
          }
        }
        results.add(
          PullConflictEvidence(
            fileName: name,
            ownerId: _ownerId,
            cursor: cursor,
            highWater: highWater,
            entries: List<PullConflictEvidenceEntry>.unmodifiable(
              parsedEntries,
            ),
          ),
        );
      } on Object {
        // Ignore malformed/partial files without crashing sync center.
      }
    }
    results.sort((a, b) {
      final c = a.cursor.compareTo(b.cursor);
      if (c != 0) return c;
      return a.highWater.compareTo(b.highWater);
    });
    return results;
  }

  /// Removes structural pull conflict evidence files ONLY after the blocked
  /// cursor range has durably advanced (`file.cursor < committedCursor` or
  /// matching `file.cursor == pageCursor && committedCursor >= pageNextCursor`).
  Future<int> clearCommittedEvidence({
    required int committedCursor,
    int? pageStartCursor,
    int? pageHighWater,
  }) async {
    if (db.isClosed) return 0;
    try {
      final folder = await _resolveFolder();
      if (!await folder.exists()) return 0;
      var removed = 0;
      final items = await listEvidence();
      for (final item in items) {
        final exactPageCommitted =
            pageStartCursor != null &&
            pageHighWater != null &&
            item.cursor == pageStartCursor &&
            item.highWater == pageHighWater &&
            committedCursor > pageStartCursor;
        final surpassed = item.cursor < committedCursor;
        if (!exactPageCommitted && !surpassed) continue;
        final file = File(
          [folder.path, item.fileName].join(Platform.pathSeparator),
        );
        try {
          if (await file.exists()) {
            await file.delete();
            removed++;
          }
        } on Object {
          // Best-effort post-commit cleanup; never fail a committed pull pass.
        }
      }
      return removed;
    } on Object {
      // Never fail an already-committed pull page if path_provider or storage
      // is unavailable (e.g., headless unit tests or transient IO error).
      return 0;
    }
  }
}
