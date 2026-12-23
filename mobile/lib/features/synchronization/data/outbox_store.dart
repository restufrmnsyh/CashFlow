import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/sync_push_policy.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_exceptions.dart';
import '../../../core/sync/sync_crypto.dart';
import '../../../core/sync/sync_protocol.dart';
import '../../../core/utils/id_generator.dart';
import 'conflict_resolution_store.dart';

/// Persisted snapshot of the active owner's local outbox & checkpoint state.
@immutable
final class OutboxQueueSummary {
  const OutboxQueueSummary({
    required this.waitingCount,
    required this.readyCount,
    required this.sendingCount,
    required this.retryCount,
    required this.conflictCount,
    required this.rejectedCount,
    required this.acknowledgedCount,
    required this.supersededCount,
    required this.openConflictCount,
    this.resolutionPendingConflictCount = 0,
    required this.nextRetryAtMs,
    this.latestPendingCreatedAtMs,
    required this.lastPushAtMs,
    this.lastPullAtMs,
    required this.cloudBootstrapInitialized,
    required this.lastPullCursor,
    this.hasServerAuthorizationDenial = false,
  });

  const OutboxQueueSummary.empty()
    : waitingCount = 0,
      readyCount = 0,
      sendingCount = 0,
      retryCount = 0,
      conflictCount = 0,
      rejectedCount = 0,
      acknowledgedCount = 0,
      supersededCount = 0,
      openConflictCount = 0,
      resolutionPendingConflictCount = 0,
      nextRetryAtMs = null,
      latestPendingCreatedAtMs = null,
      lastPushAtMs = null,
      lastPullAtMs = null,
      cloudBootstrapInitialized = false,
      lastPullCursor = 0,
      hasServerAuthorizationDenial = false;

  final int waitingCount;
  final int readyCount;
  final int sendingCount;
  final int retryCount;
  final int conflictCount;
  final int rejectedCount;
  final int acknowledgedCount;
  final int supersededCount;
  final int openConflictCount;
  final int resolutionPendingConflictCount;
  final int? nextRetryAtMs;
  final int? latestPendingCreatedAtMs;
  final int? lastPushAtMs;
  final int? lastPullAtMs;
  final bool cloudBootstrapInitialized;
  final int lastPullCursor;
  final bool hasServerAuthorizationDenial;

  /// Earliest persisted `sync_outbox.next_attempt_at` (epoch ms) among active
  /// `retry` operations for this owner, or `null` when no retry backoff is
  /// scheduled.
  int? get earliestNextRetryAtMs => nextRetryAtMs;

  int get totalPendingCount =>
      waitingCount +
      readyCount +
      sendingCount +
      retryCount +
      conflictCount +
      rejectedCount;

  int get pushableCount => waitingCount + readyCount + retryCount;

  int get activeConflictCount =>
      openConflictCount + resolutionPendingConflictCount;

  bool get hasAttentionRequired =>
      conflictCount > 0 ||
      rejectedCount > 0 ||
      openConflictCount > 0 ||
      resolutionPendingConflictCount > 0;

  CloudBootstrapReadiness get bootstrapReadiness => CloudBootstrapReadiness(
    cloudBootstrapInitialized: cloudBootstrapInitialized,
    lastPullCursor: lastPullCursor,
    lastPushAtMs: lastPushAtMs,
  );
}

/// An immutably sealed outbox operation claimed with a durable lease for push.
@immutable
final class ClaimedOutboxOperation {
  const ClaimedOutboxOperation({
    required this.envelope,
    required this.attemptCount,
    required this.leaseUntilMs,
    required this.sealedAtMs,
  });

  final SyncOperationEnvelope envelope;
  final int attemptCount;
  final int leaseUntilMs;
  final int sealedAtMs;

  String get operationId => envelope.operationId;
  String get entityType => envelope.entityType;
  String get entityId => envelope.entityId;
  String get action => envelope.action;
  int get baseVersion => envelope.baseVersion;
  int get localRevision => envelope.localRevision;
  String get payloadHash => envelope.payloadHash;
  String get canonicalPayloadJson => envelope.canonicalPayloadJson;
}

/// Result of attempting to claim the next eligible operation from `sync_outbox`.
@immutable
sealed class OutboxClaimResult {
  const OutboxClaimResult();
}

final class OutboxClaimed extends OutboxClaimResult {
  const OutboxClaimed(this.operation);

  final ClaimedOutboxOperation operation;
}

final class OutboxNoEligibleOperation extends OutboxClaimResult {
  const OutboxNoEligibleOperation({
    required this.nextRetryAtMs,
    required this.hasBlockedWork,
    required this.hasDependencyCycle,
  });

  final int? nextRetryAtMs;
  final bool hasBlockedWork;
  final bool hasDependencyCycle;
}

/// Durable owner-scoped outbox state machine, sealer, dependency resolver,
/// lease manager, and transactional acknowledgement/conflict/rejection writer.
///
/// Operates exclusively over existing Drift schema v1 tables (`sync_outbox`,
/// `entity_sync_state`, `outbox_dependencies`, `sync_conflicts`,
/// `sync_checkpoints`, and the 7 domain roots). Never modifies `initialized`
/// on `sync_checkpoints` (reserved for M6B initial cloud replay).
final class OutboxStore {
  OutboxStore(this.db);

  final AppDatabase db;

  String get ownerId => db.owner.userId;

  void _assertOpen() {
    if (db.isClosed) {
      throw const DatabaseLifecycleException(
        'Database lokal pemilik telah ditutup.',
      );
    }
  }

  /// Reads the current owner's outbox & checkpoint summary.
  Future<OutboxQueueSummary> readSummary() async {
    _assertOpen();
    final rows = await (db.select(
      db.syncOutbox,
    )..where((t) => t.userId.equals(ownerId))).get();
    final conflicts =
        await (db.select(db.syncConflicts)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.status.isIn([
                    ConflictStatusValues.open,
                    ConflictStatusValues.resolutionPending,
                  ]),
            ))
            .get();
    var openCount = 0;
    var pendingResolutionCount = 0;
    for (final c in conflicts) {
      if (c.status == ConflictStatusValues.open) {
        openCount++;
      } else if (c.status == ConflictStatusValues.resolutionPending) {
        pendingResolutionCount++;
      }
    }
    final checkpoint =
        await (db.select(db.syncCheckpoints)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.stream.equals(SyncStreamValues.domain),
            ))
            .getSingleOrNull();
    return _buildSummary(rows, openCount, pendingResolutionCount, checkpoint);
  }

  /// Reactive stream of the active owner's outbox & checkpoint summary.
  Stream<OutboxQueueSummary> watchSummary() {
    _assertOpen();
    final trigger = db.customSelect(
      'SELECT 1 AS sync_summary_trigger',
      readsFrom: {db.syncOutbox, db.syncConflicts, db.syncCheckpoints},
    );
    return trigger.watch().asyncMap((_) => readSummary());
  }

  OutboxQueueSummary _buildSummary(
    List<SyncOutboxData> rows,
    int openConflictCount,
    int resolutionPendingConflictCount,
    SyncCheckpoint? checkpoint,
  ) {
    var waiting = 0;
    var ready = 0;
    var sending = 0;
    var retry = 0;
    var conflict = 0;
    var rejected = 0;
    var acknowledged = 0;
    var superseded = 0;
    var hasServerAuthDenial = false;
    int? earliestRetry;
    int? latestPendingCreatedAt;

    for (final row in rows) {
      if ((row.status == OutboxStatusValues.ready ||
              row.status == OutboxStatusValues.retry ||
              row.status == OutboxStatusValues.waiting) &&
          row.lastErrorCode == kSyncOwnerNotAuthorizedReason) {
        hasServerAuthDenial = true;
      }
      switch (row.status) {
        case OutboxStatusValues.waiting:
          waiting++;
          if (latestPendingCreatedAt == null ||
              row.createdAt > latestPendingCreatedAt) {
            latestPendingCreatedAt = row.createdAt;
          }
        case OutboxStatusValues.ready:
          ready++;
          if (latestPendingCreatedAt == null ||
              row.createdAt > latestPendingCreatedAt) {
            latestPendingCreatedAt = row.createdAt;
          }
        case OutboxStatusValues.sending:
          sending++;
        case OutboxStatusValues.retry:
          retry++;
          if (row.nextAttemptAt != null &&
              (earliestRetry == null || row.nextAttemptAt! < earliestRetry)) {
            earliestRetry = row.nextAttemptAt;
          }
        case OutboxStatusValues.conflict:
          conflict++;
        case OutboxStatusValues.rejected:
          rejected++;
        case OutboxStatusValues.acknowledged:
          acknowledged++;
        case OutboxStatusValues.superseded:
          superseded++;
      }
    }

    return OutboxQueueSummary(
      waitingCount: waiting,
      readyCount: ready,
      sendingCount: sending,
      retryCount: retry,
      conflictCount: conflict,
      rejectedCount: rejected,
      acknowledgedCount: acknowledged,
      supersededCount: superseded,
      openConflictCount: openConflictCount,
      resolutionPendingConflictCount: resolutionPendingConflictCount,
      nextRetryAtMs: earliestRetry,
      latestPendingCreatedAtMs: latestPendingCreatedAt,
      lastPushAtMs: checkpoint?.lastPushAt,
      lastPullAtMs: checkpoint?.lastPullAt,
      cloudBootstrapInitialized: checkpoint?.initialized ?? false,
      lastPullCursor: checkpoint?.cursor ?? 0,
      hasServerAuthorizationDenial: hasServerAuthDenial,
    );
  }

  /// Recovers abandoned `sending` leases back to `retry` (preserving sealed
  /// `operation_id`, `base_version`, `payload`, `payload_hash`, and `sealed_at`).
  ///
  /// When [recoverAllInFlight] is `true` (used when starting a fresh manual push
  /// worker pass after process restart), all `sending` rows for this owner are
  /// recovered immediately; otherwise only rows with expired/null `lease_until`.
  Future<int> recoverAbandonedLeases({
    required int nowMs,
    bool recoverAllInFlight = false,
  }) async {
    _assertOpen();
    return db.transaction(() async {
      _assertOpen();
      final sendingRows =
          await (db.select(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.status.equals(OutboxStatusValues.sending),
              ))
              .get();
      var recovered = 0;
      for (final row in sendingRows) {
        final expired = row.leaseUntil == null || row.leaseUntil! <= nowMs;
        if (!recoverAllInFlight && !expired) continue;
        await (db.update(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.operationId.equals(row.operationId),
            ))
            .write(
              const SyncOutboxCompanion(
                status: Value(OutboxStatusValues.retry),
                leaseUntil: Value(null),
                nextAttemptAt: Value(null),
                lastErrorCode: Value('lease_recovered'),
              ),
            );
        recovered++;
      }
      return recovered;
    });
  }

  /// Schedules all `retry` operations for immediate manual retry without
  /// bypassing authentication, conflicts, rejected validation errors, or
  /// dependency ordering.
  Future<int> scheduleImmediateManualRetry() async {
    _assertOpen();
    return db.transaction(() async {
      _assertOpen();
      return (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.status.equals(OutboxStatusValues.retry),
          ))
          .write(const SyncOutboxCompanion(nextAttemptAt: Value(null)));
    });
  }

  /// Detects cycles in the owner's unresolved outbox dependency graph
  /// (`predecessor_operation_id` + `outbox_dependencies`).
  Future<Set<String>> detectCyclicOperationIds() async {
    _assertOpen();
    final rows = await (db.select(
      db.syncOutbox,
    )..where((t) => t.userId.equals(ownerId))).get();
    final deps = await (db.select(
      db.outboxDependencies,
    )..where((t) => t.userId.equals(ownerId))).get();
    return _findCyclicOperations(rows, deps);
  }

  /// Atomically promotes newly-unblocked `waiting` operations, seals the next
  /// eligible operation immutably if not yet sealed, claims it with a persisted
  /// lease (`status = 'sending'`), and returns its [SyncOperationEnvelope].
  Future<OutboxClaimResult> claimNextEligibleOperation({
    required int nowMs,
    required Duration leaseDuration,
  }) async {
    _assertOpen();
    return db.transaction(() async {
      _assertOpen();
      final allRows =
          await (db.select(db.syncOutbox)
                ..where((t) => t.userId.equals(ownerId))
                ..orderBy([
                  (t) => OrderingTerm.asc(t.createdAt),
                  (t) => OrderingTerm.asc(t.localRevision),
                  (t) => OrderingTerm.asc(t.operationId),
                ]))
              .get();

      if (allRows.isEmpty) {
        return const OutboxNoEligibleOperation(
          nextRetryAtMs: null,
          hasBlockedWork: false,
          hasDependencyCycle: false,
        );
      }

      // 1. Recover any expired leases before evaluating eligibility.
      final byOpId = <String, SyncOutboxData>{
        for (final row in allRows) row.operationId: row,
      };
      for (final row in allRows) {
        if (row.status == OutboxStatusValues.sending &&
            (row.leaseUntil == null || row.leaseUntil! <= nowMs)) {
          await (db.update(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(row.operationId),
              ))
              .write(
                const SyncOutboxCompanion(
                  status: Value(OutboxStatusValues.retry),
                  leaseUntil: Value(null),
                  nextAttemptAt: Value(null),
                  lastErrorCode: Value('lease_expired'),
                ),
              );
          byOpId[row.operationId] = row.copyWith(
            status: OutboxStatusValues.retry,
            leaseUntil: const Value(null),
            nextAttemptAt: const Value(null),
            lastErrorCode: const Value('lease_expired'),
          );
        }
      }

      // 2. Load explicit dependency edges and detect cycles.
      final depRows = await (db.select(
        db.outboxDependencies,
      )..where((t) => t.userId.equals(ownerId))).get();
      final depsByOp = <String, List<String>>{};
      for (final dep in depRows) {
        (depsByOp[dep.operationId] ??= <String>[]).add(
          dep.dependsOnOperationId,
        );
      }
      final currentList = byOpId.values.toList()
        ..sort((a, b) {
          final c = a.createdAt.compareTo(b.createdAt);
          if (c != 0) return c;
          final r = a.localRevision.compareTo(b.localRevision);
          if (r != 0) return r;
          return a.operationId.compareTo(b.operationId);
        });
      final cyclicOps = _findCyclicOperations(currentList, depRows);

      // 3. Evaluate dependency readiness for every unresolved operation.
      bool allDepsAcknowledged(SyncOutboxData row) {
        if (cyclicOps.contains(row.operationId)) return false;
        if (row.predecessorOperationId != null) {
          final pred = byOpId[row.predecessorOperationId!];
          if (pred == null || pred.status != OutboxStatusValues.acknowledged) {
            return false;
          }
        }
        final explicitDeps = depsByOp[row.operationId];
        if (explicitDeps != null) {
          for (final depId in explicitDeps) {
            final depRow = byOpId[depId];
            if (depRow == null ||
                depRow.status != OutboxStatusValues.acknowledged) {
              return false;
            }
          }
        }
        return true;
      }

      // Promote `waiting` -> `ready` whenever all dependencies are acknowledged.
      for (var i = 0; i < currentList.length; i++) {
        final row = currentList[i];
        if (row.status == OutboxStatusValues.waiting &&
            allDepsAcknowledged(row)) {
          await (db.update(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(row.operationId),
              ))
              .write(
                const SyncOutboxCompanion(
                  status: Value(OutboxStatusValues.ready),
                ),
              );
          final promoted = row.copyWith(status: OutboxStatusValues.ready);
          currentList[i] = promoted;
          byOpId[row.operationId] = promoted;
        }
      }

      // 4. Find the next eligible `ready` or due `retry` operation.
      SyncOutboxData? candidate;
      int? earliestFutureRetry;
      var hasBlockedWork = false;

      for (final row in currentList) {
        if (row.status == OutboxStatusValues.acknowledged ||
            row.status == OutboxStatusValues.superseded) {
          continue;
        }
        if (row.status == OutboxStatusValues.conflict ||
            row.status == OutboxStatusValues.rejected ||
            row.status == OutboxStatusValues.waiting) {
          hasBlockedWork = true;
          continue;
        }
        if (row.status == OutboxStatusValues.sending) {
          // Another active lease still holds this row.
          continue;
        }
        if (!allDepsAcknowledged(row)) {
          hasBlockedWork = true;
          continue;
        }
        if (row.status == OutboxStatusValues.retry &&
            row.nextAttemptAt != null &&
            row.nextAttemptAt! > nowMs) {
          if (earliestFutureRetry == null ||
              row.nextAttemptAt! < earliestFutureRetry) {
            earliestFutureRetry = row.nextAttemptAt;
          }
          continue;
        }
        candidate = row;
        break;
      }

      if (candidate == null) {
        return OutboxNoEligibleOperation(
          nextRetryAtMs: earliestFutureRetry,
          hasBlockedWork: hasBlockedWork,
          hasDependencyCycle: cyclicOps.isNotEmpty,
        );
      }

      // 5. Seal immutably if unsealed, or strictly verify sealed integrity.
      final Map<String, Object?> payloadMap = parseAndValidateSyncPayload(
        entityType: candidate.entityType,
        entityId: candidate.entityId,
        rawPayloadJson: candidate.payload,
      );
      final canonicalPayloadJson = encodeSyncCanonicalJson(payloadMap);

      final int resolvedBaseVersion;
      final String resolvedHash;
      final int resolvedSealedAt;

      if (candidate.sealedAt == null) {
        final syncState =
            await (db.select(db.entitySyncState)..where(
                  (t) =>
                      t.userId.equals(ownerId) &
                      t.entityType.equals(candidate!.entityType) &
                      t.entityId.equals(candidate.entityId),
                ))
                .getSingleOrNull();
        if (syncState == null) {
          throw const SyncProtocolFailure(
            'Metadata entity_sync_state tidak ditemukan saat menyegel operasi.',
          );
        }
        if (candidate.action == OutboxActionValues.create) {
          resolvedBaseVersion = 0;
        } else {
          resolvedBaseVersion =
              candidate.baseVersion ?? syncState.serverVersion;
          if (resolvedBaseVersion < 1) {
            throw const SyncProtocolFailure(
              'Operasi update/delete/accept_remote tidak dapat disegel sebelum versi server >= 1 tersedia.',
            );
          }
        }
        resolvedHash = computeSyncOperationHash(
          entityType: candidate.entityType,
          entityId: candidate.entityId,
          action: candidate.action,
          baseVersion: resolvedBaseVersion,
          localRevision: candidate.localRevision,
          payload: payloadMap,
        );
        resolvedSealedAt = nowMs;
      } else {
        // Already sealed: NEVER rewrite operation_id, base_version, payload,
        // payload_hash, or sealed_at. Verify hash integrity before retry.
        if (candidate.baseVersion == null || candidate.payloadHash == null) {
          throw const SyncProtocolFailure(
            'Amplop outbox terkunci rusak (base_version/payload_hash hilang).',
          );
        }
        resolvedBaseVersion = candidate.baseVersion!;
        resolvedHash = candidate.payloadHash!;
        resolvedSealedAt = candidate.sealedAt!;
        final recomputed = computeSyncOperationHash(
          entityType: candidate.entityType,
          entityId: candidate.entityId,
          action: candidate.action,
          baseVersion: resolvedBaseVersion,
          localRevision: candidate.localRevision,
          payload: payloadMap,
        );
        if (recomputed != resolvedHash) {
          throw const SyncProtocolFailure(
            'Hash amplop outbox terkunci tidak cocok dengan payload tersimpan.',
          );
        }
      }

      final leaseUntilMs = nowMs + leaseDuration.inMilliseconds;
      final envelope = SyncOperationEnvelope(
        protocolVersion: kSyncProtocolVersion,
        operationId: candidate.operationId,
        ownerId: ownerId,
        entityType: candidate.entityType,
        entityId: candidate.entityId,
        action: candidate.action,
        baseVersion: resolvedBaseVersion,
        localRevision: candidate.localRevision,
        payload: payloadMap,
        payloadHash: resolvedHash,
      );

      if (candidate.sealedAt == null) {
        await (db.update(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.operationId.equals(candidate!.operationId),
            ))
            .write(
              SyncOutboxCompanion(
                baseVersion: Value(resolvedBaseVersion),
                payload: Value(canonicalPayloadJson),
                payloadHash: Value(resolvedHash),
                sealedAt: Value(resolvedSealedAt),
                status: const Value(OutboxStatusValues.sending),
                leaseUntil: Value(leaseUntilMs),
                nextAttemptAt: const Value(null),
              ),
            );
      } else {
        await (db.update(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.operationId.equals(candidate!.operationId),
            ))
            .write(
              SyncOutboxCompanion(
                status: const Value(OutboxStatusValues.sending),
                leaseUntil: Value(leaseUntilMs),
                nextAttemptAt: const Value(null),
              ),
            );
      }

      return OutboxClaimed(
        ClaimedOutboxOperation(
          envelope: envelope,
          attemptCount: candidate.attemptCount,
          leaseUntilMs: leaseUntilMs,
          sealedAtMs: resolvedSealedAt,
        ),
      );
    });
  }

  /// Atomically records an `accepted` server receipt for [claimed].
  ///
  /// - Marks the exact outbox row `acknowledged`.
  /// - Updates `entity_sync_state` (`server_version`, `acknowledged_local_revision`,
  ///   `remote_payload`, `remote_deleted_at`).
  /// - If no newer local edit exists (`local_revision == claimed.localRevision`),
  ///   clears `dirty = false` and applies canonical server metadata (`version`,
  ///   `created_at`, `updated_at`, `deleted_at`) to the domain row.
  /// - If a newer local edit exists (`local_revision > claimed.localRevision`),
  ///   preserves the newer visible local snapshot, keeps `dirty = true`, and
  ///   promotes its waiting successor once all dependencies are satisfied.
  /// - Updates `sync_checkpoints.last_push_at` WITHOUT ever setting
  ///   `initialized = true`.
  Future<void> recordAcceptedReceipt({
    required ClaimedOutboxOperation claimed,
    required SyncPushReceipt receipt,
    required int nowMs,
    String Function()? nextOperationId,
  }) async {
    _assertOpen();
    final opIdGenerator = nextOperationId ?? const UuidV4Generator().newUuid;
    if (receipt.outcome != SyncPushOutcome.accepted ||
        receipt.operationId != claimed.operationId ||
        receipt.entityType != claimed.entityType ||
        receipt.entityId != claimed.entityId ||
        receipt.payloadHash != claimed.payloadHash ||
        receipt.serverVersion < 1 ||
        receipt.serverSnapshot == null) {
      throw const SyncProtocolFailure(
        'Receipt accepted tidak valid untuk operasi yang diklaim.',
      );
    }

    await db.transaction(() async {
      _assertOpen();
      final outboxRow =
          await (db.select(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(claimed.operationId),
              ))
              .getSingleOrNull();
      if (outboxRow == null) {
        throw const SyncProtocolFailure(
          'Baris outbox tidak ditemukan saat menyimpan konfirmasi server.',
        );
      }
      if (outboxRow.status == OutboxStatusValues.acknowledged) {
        return;
      }

      final snapshot = receipt.serverSnapshot!;
      final remotePayloadJson = encodeSyncCanonicalJson(snapshot);
      final remoteDeletedAt = snapshot['deleted_at'] as int?;
      final serverCreatedAt = snapshot['created_at'] as int?;
      final serverUpdatedAt = snapshot['updated_at'] as int?;

      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(claimed.operationId),
          ))
          .write(
            SyncOutboxCompanion(
              status: const Value(OutboxStatusValues.acknowledged),
              acknowledgedAt: Value(nowMs),
              leaseUntil: const Value(null),
              nextAttemptAt: const Value(null),
              lastErrorCode: const Value(null),
            ),
          );

      final pendingConflict =
          await (db.select(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.status.equals(ConflictStatusValues.resolutionPending) &
                    t.resolutionOperationId.equals(claimed.operationId),
              ))
              .getSingleOrNull();

      final syncState =
          await (db.select(db.entitySyncState)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.entityType.equals(claimed.entityType) &
                    t.entityId.equals(claimed.entityId),
              ))
              .getSingle();

      final nextAckRev =
          syncState.acknowledgedLocalRevision > claimed.localRevision
          ? syncState.acknowledgedLocalRevision
          : claimed.localRevision;
      final hasNewerLocalEdit = syncState.localRevision > nextAckRev;

      if (pendingConflict != null &&
          pendingConflict.resolution == ConflictResolutionValues.server) {
        final isDistinctId = pendingConflict.entityId != claimed.entityId;
        var hasNewerEditOnConflictedEntity = hasNewerLocalEdit;
        if (isDistinctId) {
          final dupState =
              await (db.select(db.entitySyncState)..where(
                    (t) =>
                        t.userId.equals(ownerId) &
                        t.entityType.equals(pendingConflict.entityType) &
                        t.entityId.equals(pendingConflict.entityId),
                  ))
                  .getSingleOrNull();
          hasNewerEditOnConflictedEntity =
              hasNewerEditOnConflictedEntity ||
              (dupState != null &&
                  dupState.localRevision > pendingConflict.localRevision);
        }

        if (hasNewerEditOnConflictedEntity) {
          // A newer local edit was committed while accept_remote was in flight.
          // NEVER overwrite the newer local edit: update remote shadow and
          // re-open the conflict so the user reviews the latest state.
          await (db.update(db.entitySyncState)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.entityType.equals(claimed.entityType) &
                    t.entityId.equals(claimed.entityId),
              ))
              .write(
                EntitySyncStateCompanion(
                  serverVersion: Value(receipt.serverVersion),
                  remotePayload: Value(remotePayloadJson),
                  remoteDeletedAt: Value(remoteDeletedAt),
                  dirty: const Value(true),
                ),
              );

          final latestLocalOps =
              await (db.select(db.syncOutbox)
                    ..where(
                      (t) =>
                          t.userId.equals(ownerId) &
                          t.entityType.equals(pendingConflict.entityType) &
                          t.entityId.equals(pendingConflict.entityId) &
                          t.action.isNotValue(OutboxActionValues.acceptRemote) &
                          t.status.isNotIn([
                            OutboxStatusValues.acknowledged,
                            OutboxStatusValues.superseded,
                          ]),
                    )
                    ..orderBy([(t) => OrderingTerm.desc(t.localRevision)]))
                  .get();
          final latestLocal = latestLocalOps.isNotEmpty
              ? latestLocalOps.first
              : null;
          final enrichedServerPayload = isDistinctId
              ? encodeSyncCanonicalJson(<String, Object?>{
                  ...snapshot,
                  '_existing_entity_id': claimed.entityId,
                })
              : remotePayloadJson;
          await (db.update(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) & t.id.equals(pendingConflict.id),
              ))
              .write(
                SyncConflictsCompanion(
                  status: const Value(ConflictStatusValues.open),
                  resolution: const Value(null),
                  resolutionOperationId: const Value(null),
                  resolvedAt: const Value(null),
                  serverVersion: Value(receipt.serverVersion),
                  serverPayload: Value(enrichedServerPayload),
                  localRevision: Value(
                    latestLocal?.localRevision ?? syncState.localRevision,
                  ),
                  localPayload: Value(
                    latestLocal?.payload ?? pendingConflict.localPayload,
                  ),
                  updatedAt: Value(nowMs),
                ),
              );
        } else {
          // No newer local edit: release unique indexes on duplicate draft
          // first (if distinct-ID), apply authoritative server snapshot,
          // remap any dependent transfer fee references atomically, and
          // finalize retirement.
          if (isDistinctId) {
            await prepareRetireLocalDuplicateDraft(
              db: db,
              ownerId: ownerId,
              entityType: pendingConflict.entityType,
              entityId: pendingConflict.entityId,
              nowMs: nowMs,
            );
          }
          await applyServerSnapshotToLocalDomain(
            db: db,
            ownerId: ownerId,
            entityType: claimed.entityType,
            entityId: claimed.entityId,
            snapshot: snapshot,
          );
          if (isDistinctId) {
            if (pendingConflict.entityType == SyncEntityTypeValues.categories) {
              await remapDependentTransferFeeReferencesOnAck(
                db: db,
                ownerId: ownerId,
                oldCategoryId: pendingConflict.entityId,
                newCategoryId: claimed.entityId,
                nowMs: nowMs,
                nextOperationId: opIdGenerator,
              );
            }
            await finalizeRetireLocalDuplicateDraft(
              db: db,
              ownerId: ownerId,
              entityType: pendingConflict.entityType,
              entityId: pendingConflict.entityId,
              nowMs: nowMs,
            );
          }
          await (db.update(db.entitySyncState)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.entityType.equals(claimed.entityType) &
                    t.entityId.equals(claimed.entityId),
              ))
              .write(
                EntitySyncStateCompanion(
                  acknowledgedLocalRevision: Value(nextAckRev),
                  serverVersion: Value(receipt.serverVersion),
                  remotePayload: Value(remotePayloadJson),
                  remoteDeletedAt: Value(remoteDeletedAt),
                  dirty: const Value(false),
                ),
              );
          await _supersedeReviewedConflictChain(
            entityType: pendingConflict.entityType,
            entityId: pendingConflict.entityId,
            upToLocalRevision: pendingConflict.localRevision,
            excludeOperationId: claimed.operationId,
          );
          await (db.update(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) & t.id.equals(pendingConflict.id),
              ))
              .write(
                SyncConflictsCompanion(
                  status: const Value(ConflictStatusValues.resolved),
                  resolvedAt: Value(nowMs),
                  updatedAt: Value(nowMs),
                ),
              );
        }
      } else {
        await (db.update(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(claimed.entityType) &
                  t.entityId.equals(claimed.entityId),
            ))
            .write(
              EntitySyncStateCompanion(
                acknowledgedLocalRevision: Value(nextAckRev),
                serverVersion: Value(receipt.serverVersion),
                remotePayload: Value(remotePayloadJson),
                remoteDeletedAt: Value(remoteDeletedAt),
                dirty: Value(hasNewerLocalEdit),
              ),
            );

        if (pendingConflict != null &&
            pendingConflict.resolution == ConflictResolutionValues.local) {
          final isDistinctId = pendingConflict.entityId != claimed.entityId;
          if (isDistinctId) {
            await prepareRetireLocalDuplicateDraft(
              db: db,
              ownerId: ownerId,
              entityType: pendingConflict.entityType,
              entityId: pendingConflict.entityId,
              nowMs: nowMs,
            );
            if (!hasNewerLocalEdit) {
              await applyServerSnapshotToLocalDomain(
                db: db,
                ownerId: ownerId,
                entityType: claimed.entityType,
                entityId: claimed.entityId,
                snapshot: snapshot,
              );
            }
            if (pendingConflict.entityType == SyncEntityTypeValues.categories) {
              await remapDependentTransferFeeReferencesOnAck(
                db: db,
                ownerId: ownerId,
                oldCategoryId: pendingConflict.entityId,
                newCategoryId: claimed.entityId,
                nowMs: nowMs,
                nextOperationId: opIdGenerator,
              );
            }
            await finalizeRetireLocalDuplicateDraft(
              db: db,
              ownerId: ownerId,
              entityType: pendingConflict.entityType,
              entityId: pendingConflict.entityId,
              nowMs: nowMs,
            );
          } else if (!hasNewerLocalEdit) {
            await _applyCanonicalServerMetadataToDomainRow(
              entityType: claimed.entityType,
              entityId: claimed.entityId,
              serverVersion: receipt.serverVersion,
              createdAtMs: serverCreatedAt,
              updatedAtMs: serverUpdatedAt,
              deletedAtMs: remoteDeletedAt,
            );
          }
          await _supersedeReviewedConflictChain(
            entityType: pendingConflict.entityType,
            entityId: pendingConflict.entityId,
            upToLocalRevision: pendingConflict.localRevision,
            excludeOperationId: claimed.operationId,
          );
          await (db.update(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) & t.id.equals(pendingConflict.id),
              ))
              .write(
                SyncConflictsCompanion(
                  status: const Value(ConflictStatusValues.resolved),
                  resolvedAt: Value(nowMs),
                  updatedAt: Value(nowMs),
                ),
              );
        } else if (!hasNewerLocalEdit) {
          // Regular M6A acceptance: apply canonical server version & timestamps
          // to the visible domain row ONLY when no newer unacknowledged local
          // edit exists. Never replace a newer local edit with an older ack.
          await _applyCanonicalServerMetadataToDomainRow(
            entityType: claimed.entityType,
            entityId: claimed.entityId,
            serverVersion: receipt.serverVersion,
            createdAtMs: serverCreatedAt,
            updatedAtMs: serverUpdatedAt,
            deletedAtMs: remoteDeletedAt,
          );
        }
      }

      // Record last_push_at on sync_checkpoints while strictly preserving
      // `initialized` (never flips `false` -> `true` outside M6B initial replay).
      await _touchLastPushCheckpoint(nowMs);

      // Promote any waiting dependents/successors now unblocked.
      await _promoteEligibleWaitingOperations();
    });
  }

  Future<void> _supersedeReviewedConflictChain({
    required String entityType,
    required String entityId,
    required int upToLocalRevision,
    required String excludeOperationId,
  }) async {
    final rows =
        await (db.select(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(entityType) &
                  t.entityId.equals(entityId) &
                  t.localRevision.isSmallerOrEqualValue(upToLocalRevision) &
                  t.operationId.isNotValue(excludeOperationId) &
                  t.status.isNotIn([
                    OutboxStatusValues.acknowledged,
                    OutboxStatusValues.superseded,
                  ]),
            ))
            .get();
    for (final row in rows) {
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(row.operationId),
          ))
          .write(
            const SyncOutboxCompanion(
              status: Value(OutboxStatusValues.superseded),
              leaseUntil: Value(null),
              nextAttemptAt: Value(null),
            ),
          );
    }
  }

  /// Atomically records a durable `conflict` receipt into `sync_outbox` and
  /// `sync_conflicts`, blocking dependents while allowing independent work.
  Future<void> recordConflictReceipt({
    required ClaimedOutboxOperation claimed,
    required SyncPushReceipt receipt,
    required int nowMs,
    required String conflictId,
  }) async {
    _assertOpen();
    if (receipt.outcome != SyncPushOutcome.conflict ||
        receipt.operationId != claimed.operationId) {
      throw const SyncProtocolFailure(
        'Receipt conflict tidak valid untuk operasi yang diklaim.',
      );
    }

    final mappedReason =
        receipt.reason != null &&
            ConflictReasonValues.all.contains(receipt.reason)
        ? receipt.reason!
        : ConflictReasonValues.version;

    // Preserve structured conflict metadata (including existing_entity_id on
    // unique collisions) inside server_payload JSON without mutating Drift schema.
    String? serverPayloadJson;
    if (receipt.serverSnapshot != null) {
      final enriched = <String, Object?>{
        ...receipt.serverSnapshot!,
        if (receipt.existingEntityId != null)
          '_existing_entity_id': receipt.existingEntityId,
      };
      serverPayloadJson = encodeSyncCanonicalJson(enriched);
    } else if (receipt.existingEntityId != null) {
      serverPayloadJson = encodeSyncCanonicalJson(<String, Object?>{
        '_existing_entity_id': receipt.existingEntityId,
      });
    }

    await db.transaction(() async {
      _assertOpen();
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(claimed.operationId),
          ))
          .write(
            SyncOutboxCompanion(
              status: const Value(OutboxStatusValues.conflict),
              leaseUntil: const Value(null),
              nextAttemptAt: const Value(null),
              lastErrorCode: Value(
                _truncateErrorCode('conflict:$mappedReason'),
              ),
            ),
          );

      // For same-ID version/deleted conflicts, keep remote shadow current
      // without touching visible local domain rows or applying another UUID's
      // version on a `unique` or `reference` collision.
      if (mappedReason != ConflictReasonValues.unique &&
          mappedReason != ConflictReasonValues.reference &&
          receipt.existingEntityId == null &&
          receipt.serverSnapshot != null) {
        final remoteDeletedAt = receipt.serverSnapshot!['deleted_at'] as int?;
        await (db.update(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(claimed.entityType) &
                  t.entityId.equals(claimed.entityId),
            ))
            .write(
              EntitySyncStateCompanion(
                serverVersion: Value(receipt.serverVersion),
                remotePayload: Value(
                  encodeSyncCanonicalJson(receipt.serverSnapshot!),
                ),
                remoteDeletedAt: Value(remoteDeletedAt),
              ),
            );
      }

      // If this conflicted operation was a pending M6C conflict resolution,
      // re-open that same conflict row with the latest server version/snapshot
      // so the user reviews again without losing local payload evidence.
      final pendingResolutionConflict =
          await (db.select(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.status.equals(ConflictStatusValues.resolutionPending) &
                    t.resolutionOperationId.equals(claimed.operationId),
              ))
              .getSingleOrNull();

      if (pendingResolutionConflict != null) {
        final isDistinctId =
            pendingResolutionConflict.entityId != claimed.entityId;
        final currentLocalState =
            await (db.select(db.entitySyncState)..where(
                  (t) =>
                      t.userId.equals(ownerId) &
                      t.entityType.equals(
                        pendingResolutionConflict.entityType,
                      ) &
                      t.entityId.equals(pendingResolutionConflict.entityId),
                ))
                .getSingleOrNull();
        final latestLocalRev =
            currentLocalState?.localRevision ??
            pendingResolutionConflict.localRevision;

        if (isDistinctId) {
          // Distinct-ID unique resolution hit another server move on
          // existing_entity_id: supersede the stale resolution op and re-open
          // the original unique conflict with the latest server snapshot.
          await (db.update(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(claimed.operationId),
              ))
              .write(
                const SyncOutboxCompanion(
                  status: Value(OutboxStatusValues.superseded),
                ),
              );
          final refreshedServerPayload = receipt.serverSnapshot != null
              ? encodeSyncCanonicalJson(<String, Object?>{
                  ...receipt.serverSnapshot!,
                  '_existing_entity_id':
                      receipt.existingEntityId ?? claimed.entityId,
                })
              : serverPayloadJson;
          await (db.update(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.id.equals(pendingResolutionConflict.id),
              ))
              .write(
                SyncConflictsCompanion(
                  status: const Value(ConflictStatusValues.open),
                  resolution: const Value(null),
                  resolutionOperationId: const Value(null),
                  resolvedAt: const Value(null),
                  serverVersion: Value(receipt.serverVersion),
                  serverPayload: Value(refreshedServerPayload),
                  localRevision: Value(latestLocalRev),
                  updatedAt: Value(nowMs),
                ),
              );
        } else {
          // Same-ID resolution hit another server move: supersede the older
          // conflicted op and bind the re-opened conflict to the newer op
          // while preserving the user's true local payload (never replacing it
          // with an accept_remote payload).
          await (db.update(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(pendingResolutionConflict.operationId),
              ))
              .write(
                const SyncOutboxCompanion(
                  status: Value(OutboxStatusValues.superseded),
                ),
              );
          final preservedLocalPayload =
              claimed.action == OutboxActionValues.acceptRemote
              ? pendingResolutionConflict.localPayload
              : claimed.canonicalPayloadJson;
          await (db.update(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.id.equals(pendingResolutionConflict.id),
              ))
              .write(
                SyncConflictsCompanion(
                  operationId: Value(claimed.operationId),
                  reason: Value(mappedReason),
                  baseVersion: Value(claimed.baseVersion),
                  serverVersion: Value(receipt.serverVersion),
                  localRevision: Value(latestLocalRev),
                  localPayload: Value(preservedLocalPayload),
                  serverPayload: Value(serverPayloadJson),
                  status: const Value(ConflictStatusValues.open),
                  resolution: const Value(null),
                  resolutionOperationId: const Value(null),
                  resolvedAt: const Value(null),
                  updatedAt: Value(nowMs),
                ),
              );
        }
        return;
      }

      final existingConflict =
          await (db.select(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(claimed.operationId),
              ))
              .getSingleOrNull();
      if (existingConflict == null) {
        await db
            .into(db.syncConflicts)
            .insert(
              SyncConflictsCompanion.insert(
                id: conflictId,
                userId: ownerId,
                operationId: claimed.operationId,
                entityType: claimed.entityType,
                entityId: claimed.entityId,
                reason: mappedReason,
                baseVersion: claimed.baseVersion,
                serverVersion: receipt.serverVersion,
                localRevision: claimed.localRevision,
                localPayload: claimed.canonicalPayloadJson,
                serverPayload: Value(serverPayloadJson),
                status: ConflictStatusValues.open,
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
      } else {
        await (db.update(db.syncConflicts)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.operationId.equals(claimed.operationId),
            ))
            .write(
              SyncConflictsCompanion(
                reason: Value(mappedReason),
                serverVersion: Value(receipt.serverVersion),
                serverPayload: Value(serverPayloadJson),
                updatedAt: Value(nowMs),
              ),
            );
      }
    });
  }

  /// Atomically records a durable `rejected` receipt so invalid operations do
  /// not enter an infinite retry loop and block only their dependents.
  Future<void> recordRejectedReceipt({
    required ClaimedOutboxOperation claimed,
    required SyncPushReceipt receipt,
    required int nowMs,
  }) async {
    _assertOpen();
    final reasonCode = _truncateErrorCode(
      receipt.reason ?? 'validation_rejected',
    );
    await db.transaction(() async {
      _assertOpen();
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(claimed.operationId),
          ))
          .write(
            SyncOutboxCompanion(
              status: const Value(OutboxStatusValues.rejected),
              leaseUntil: const Value(null),
              nextAttemptAt: const Value(null),
              lastErrorCode: Value(reasonCode),
            ),
          );
    });
  }

  /// Atomically records a transient retryable failure (`retry`) with persisted
  /// `attempt_count` and `next_attempt_at`, keeping the sealed envelope intact.
  Future<void> recordRetryableFailure({
    required ClaimedOutboxOperation claimed,
    required int nowMs,
    required Duration backoffDelay,
    required String errorCode,
  }) async {
    _assertOpen();
    final nextAttemptAt = nowMs + backoffDelay.inMilliseconds;
    await db.transaction(() async {
      _assertOpen();
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(claimed.operationId),
          ))
          .write(
            SyncOutboxCompanion(
              status: const Value(OutboxStatusValues.retry),
              attemptCount: Value(claimed.attemptCount + 1),
              nextAttemptAt: Value(nextAttemptAt),
              leaseUntil: const Value(null),
              lastErrorCode: Value(_truncateErrorCode(errorCode)),
            ),
          );
    });
  }

  /// Releases the lease back to `ready` when paused by authentication expiry
  /// or clean worker cancellation (never mutating the sealed envelope).
  Future<void> releaseLeaseToReady({
    required ClaimedOutboxOperation claimed,
    String? errorCode,
  }) async {
    _assertOpen();
    await db.transaction(() async {
      _assertOpen();
      final current =
          await (db.select(db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.operationId.equals(claimed.operationId),
              ))
              .getSingleOrNull();
      if (current == null || current.status != OutboxStatusValues.sending) {
        return;
      }
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.operationId.equals(claimed.operationId),
          ))
          .write(
            SyncOutboxCompanion(
              status: const Value(OutboxStatusValues.ready),
              leaseUntil: const Value(null),
              nextAttemptAt: const Value(null),
              lastErrorCode: Value(
                errorCode == null ? null : _truncateErrorCode(errorCode),
              ),
            ),
          );
    });
  }

  /// Reads all currently open conflicts for the active owner.
  Future<List<SyncConflict>> listOpenConflicts() async {
    _assertOpen();
    return (db.select(db.syncConflicts)
          ..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.status.equals(ConflictStatusValues.open),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  /// Reads all unresolved conflicts (`open` and `resolution_pending`) for the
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

  /// Reads a single owner-scoped conflict by UUID, or `null` if absent/foreign.
  Future<SyncConflict?> getConflictById(String conflictId) async {
    _assertOpen();
    if (!isValidCanonicalUuid(conflictId)) return null;
    return (db.select(db.syncConflicts)
          ..where((t) => t.userId.equals(ownerId) & t.id.equals(conflictId)))
        .getSingleOrNull();
  }

  /// Reads all durably rejected outbox rows for the active owner.
  Future<List<SyncOutboxData>> listRejectedOperations() async {
    _assertOpen();
    return (db.select(db.syncOutbox)
          ..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.status.equals(OutboxStatusValues.rejected),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<void> _applyCanonicalServerMetadataToDomainRow({
    required String entityType,
    required String entityId,
    required int serverVersion,
    required int? createdAtMs,
    required int? updatedAtMs,
    required int? deletedAtMs,
  }) async {
    switch (entityType) {
      case SyncEntityTypeValues.profiles:
        await (db.update(db.profiles)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              ProfilesCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
      case SyncEntityTypeValues.wallets:
        await (db.update(db.wallets)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              WalletsCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
      case SyncEntityTypeValues.categories:
        await (db.update(db.categories)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              CategoriesCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
      case SyncEntityTypeValues.transactions:
        await (db.update(db.transactions)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              TransactionsCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
      case SyncEntityTypeValues.transfers:
        await (db.update(db.transfers)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              TransfersCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
      case SyncEntityTypeValues.budgets:
        await (db.update(db.budgets)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              BudgetsCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
      case SyncEntityTypeValues.safeToSpendConfigs:
        await (db.update(db.safeToSpendConfigs)
              ..where((t) => t.userId.equals(ownerId) & t.id.equals(entityId)))
            .write(
              SafeToSpendConfigsCompanion(
                version: Value(serverVersion),
                createdAt: createdAtMs != null
                    ? Value(createdAtMs)
                    : const Value.absent(),
                updatedAt: updatedAtMs != null
                    ? Value(updatedAtMs)
                    : const Value.absent(),
                deletedAt: Value(deletedAtMs),
              ),
            );
    }
  }

  Future<void> _touchLastPushCheckpoint(int nowMs) async {
    final existing =
        await (db.select(db.syncCheckpoints)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.stream.equals(SyncStreamValues.domain),
            ))
            .getSingleOrNull();
    if (existing == null) {
      await db
          .into(db.syncCheckpoints)
          .insert(
            SyncCheckpointsCompanion.insert(
              userId: ownerId,
              stream: const Value(SyncStreamValues.domain),
              cursor: const Value(0),
              initialized: const Value(false),
              lastPushAt: Value(nowMs),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
    } else {
      await (db.update(db.syncCheckpoints)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.stream.equals(SyncStreamValues.domain),
          ))
          .write(
            SyncCheckpointsCompanion(
              lastPushAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );
    }
  }

  Future<void> _promoteEligibleWaitingOperations() async {
    final allRows = await (db.select(
      db.syncOutbox,
    )..where((t) => t.userId.equals(ownerId))).get();
    final depRows = await (db.select(
      db.outboxDependencies,
    )..where((t) => t.userId.equals(ownerId))).get();
    final byOpId = <String, SyncOutboxData>{
      for (final row in allRows) row.operationId: row,
    };
    final depsByOp = <String, List<String>>{};
    for (final dep in depRows) {
      (depsByOp[dep.operationId] ??= <String>[]).add(dep.dependsOnOperationId);
    }
    final cyclicOps = _findCyclicOperations(allRows, depRows);

    for (final row in allRows) {
      if (row.status != OutboxStatusValues.waiting) continue;
      if (cyclicOps.contains(row.operationId)) continue;
      var ready = true;
      if (row.predecessorOperationId != null) {
        final pred = byOpId[row.predecessorOperationId!];
        if (pred == null || pred.status != OutboxStatusValues.acknowledged) {
          ready = false;
        }
      }
      if (ready) {
        for (final depId in depsByOp[row.operationId] ?? const <String>[]) {
          final dep = byOpId[depId];
          if (dep == null || dep.status != OutboxStatusValues.acknowledged) {
            ready = false;
            break;
          }
        }
      }
      if (ready) {
        await (db.update(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.operationId.equals(row.operationId),
            ))
            .write(
              const SyncOutboxCompanion(
                status: Value(OutboxStatusValues.ready),
              ),
            );
      }
    }
  }

  static Set<String> _findCyclicOperations(
    List<SyncOutboxData> rows,
    List<OutboxDependency> deps,
  ) {
    final edges = <String, Set<String>>{};
    for (final row in rows) {
      final list = edges[row.operationId] ??= <String>{};
      if (row.predecessorOperationId != null) {
        list.add(row.predecessorOperationId!);
      }
    }
    for (final dep in deps) {
      (edges[dep.operationId] ??= <String>{}).add(dep.dependsOnOperationId);
    }

    // 0 = unvisited, 1 = visiting (on stack), 2 = visited (cycle-free)
    final color = <String, int>{};
    final cyclic = <String>{};

    bool dfs(String node, List<String> stack) {
      color[node] = 1;
      stack.add(node);
      var leadsToCycle = false;
      for (final next in edges[node] ?? const <String>{}) {
        final c = color[next] ?? 0;
        if (c == 1) {
          final idx = stack.indexOf(next);
          if (idx >= 0) {
            cyclic.addAll(stack.sublist(idx));
          }
          leadsToCycle = true;
        } else if (c == 0) {
          if (dfs(next, stack)) {
            cyclic.add(node);
            leadsToCycle = true;
          }
        } else if (cyclic.contains(next)) {
          cyclic.add(node);
          leadsToCycle = true;
        }
      }
      stack.removeLast();
      color[node] = 2;
      return leadsToCycle;
    }

    for (final row in rows) {
      if ((color[row.operationId] ?? 0) == 0) {
        dfs(row.operationId, <String>[]);
      }
    }
    return cyclic;
  }

  static String _truncateErrorCode(String raw) {
    final cleaned = raw.trim();
    if (cleaned.length <= kMaxSyncErrorCodeLength) return cleaned;
    return cleaned.substring(0, kMaxSyncErrorCodeLength);
  }
}
