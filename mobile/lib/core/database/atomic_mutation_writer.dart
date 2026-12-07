import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../constants/cashflow_constants.dart';
import '../errors/financial_failure.dart';
import 'app_database.dart';
import 'canonical_json.dart';
import 'database_exceptions.dart';

/// Test-only rollback injection stages inside [AtomicMutationWriter].
enum MutationFaultStage {
  afterDomainMutation,
  afterSyncStateUpdate,
  beforeOutboxInsert,
  beforeDependencyInsert,
}

/// Result of checking whether an [operationId] was previously committed.
enum IdempotencyCheckResult { proceed, alreadyApplied }

/// Reference to a parent domain root whose unacknowledged creation must
/// precede a dependent child operation in `outbox_dependencies`.
class ParentEntityRef {
  const ParentEntityRef({required this.entityType, required this.entityId});

  final String entityType;
  final String entityId;
}

/// Result returned when an atomic outbox mutation is durably recorded.
class RecordedMutation {
  const RecordedMutation({
    required this.operationId,
    required this.localRevision,
    required this.serverVersion,
    required this.status,
  });

  final String operationId;
  final int localRevision;
  final int serverVersion;
  final String status;
}

/// Shared transactional mutation and durable outbox writer for all CashFlow
/// repositories.
///
/// Guarantees that every domain mutation commits atomically in a single Drift
/// transaction alongside:
/// 1. `entity_sync_state` (`local_revision` incremented, `server_version` untouched),
/// 2. an append-only `sync_outbox` operation (never mutating sealed rows), and
/// 3. `outbox_dependencies` edges for unacknowledged parent creates / multi-root commands.
class AtomicMutationWriter {
  AtomicMutationWriter(this.db, {this.faultInjector});

  final AppDatabase db;

  /// Optional test hook invoked at defined transaction checkpoints to verify
  /// complete SQLite rollback on failure. Always `null` in production.
  final void Function(MutationFaultStage stage)? faultInjector;

  String get ownerId => db.owner.userId;

  /// Validates that [db] is still open and matches the bound owner scope.
  void assertActiveOwner([String? candidateUserId]) {
    if (db.isClosed) {
      throw const DatabaseLifecycleFailure();
    }
    if (candidateUserId != null && candidateUserId != ownerId) {
      throw const OwnerMismatchFailure();
    }
  }

  /// Executes [action] inside a single SQLite transaction, enforcing lifecycle
  /// checks and translating SQLite exceptions into typed [CashFlowFailure]s.
  Future<T> runAtomic<T>(Future<T> Function() action) async {
    assertActiveOwner();
    try {
      return await db.transaction(() async {
        assertActiveOwner();
        final result = await action();
        assertActiveOwner();
        return result;
      });
    } on CashFlowFailure {
      rethrow;
    } on OwnerScopeViolationException {
      throw const OwnerMismatchFailure();
    } on DatabaseLifecycleException catch (error) {
      throw DatabaseLifecycleFailure(error.message, error);
    } on SqliteException catch (error) {
      throw _translateSqliteException(error);
    } catch (error) {
      if (db.isClosed) {
        throw DatabaseLifecycleFailure(
          'Database ditutup sebelum transaksi selesai.',
          error,
        );
      }
      throw DatabaseWriteFailure(
        'Gagal menyimpan perubahan ke database lokal.',
        error,
      );
    }
  }

  /// Validates [operationId] idempotency before applying a domain mutation.
  ///
  /// - If [operationId] has never been recorded for this owner, returns
  ///   [IdempotencyCheckResult.proceed].
  /// - If [operationId] already exists with the exact same target entity,
  ///   action, and canonical payload, returns
  ///   [IdempotencyCheckResult.alreadyApplied] so duplicate submits never
  ///   double-apply financial effects.
  /// - If [operationId] exists with a different entity, action, or payload,
  ///   throws [DuplicateCommandConflictFailure].
  Future<IdempotencyCheckResult> checkIdempotency({
    required String operationId,
    required String entityType,
    required String entityId,
    required String action,
    required Map<String, Object?> canonicalPayload,
    bool compareWithoutConsentMetadata = false,
    int? expectedLocalRevision,
  }) async {
    assertActiveOwner();
    _validateUuid(operationId, 'ID operasi');
    _validateUuid(entityId, 'ID entitas');

    final existing =
        await (db.select(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();

    if (existing == null) {
      return IdempotencyCheckResult.proceed;
    }

    final persistedPayload = compareWithoutConsentMetadata
        ? (jsonDecode(existing.payload) as Map<String, Object?>)
        : null;
    final encoded = encodeCanonicalJson(
      compareWithoutConsentMetadata
          ? ({...canonicalPayload}..remove('negative_balance_confirmed'))
          : canonicalPayload,
    );
    final matches =
        existing.entityType == entityType &&
        existing.entityId == entityId &&
        existing.action == action &&
        (expectedLocalRevision == null ||
            existing.localRevision == expectedLocalRevision + 1) &&
        (persistedPayload == null
                ? existing.payload
                : encodeCanonicalJson(
                    persistedPayload..remove('negative_balance_confirmed'),
                  )) ==
            encoded;

    if (!matches) {
      throw const DuplicateCommandConflictFailure();
    }
    return IdempotencyCheckResult.alreadyApplied;
  }

  /// Checks every negative projection before any write or fee provisioning.
  /// The wallet and movement revisions catch edits even if the net balance
  /// returns to its prior value while the sheet is open.
  Future<bool> requireNegativeBalanceConsent({
    required String operationId,
    required String commandFingerprint,
    required Iterable<({String walletId, int current, int projected})> impacts,
    required NegativeBalanceConsent? consent,
  }) async {
    final projections = <NegativeBalanceProjection>[];
    for (final impact in impacts) {
      if (impact.projected >= 0) continue;
      final wallet =
          await (db.select(db.wallets)..where(
                (row) =>
                    row.userId.equals(ownerId) & row.id.equals(impact.walletId),
              ))
              .getSingle();
      final ledger = await db
          .customSelect(
            'SELECT m.source_kind, m.source_id, m.signed_amount, m.occurred_at, '
            'm.occurred_on, e.local_revision FROM wallet_movements m '
            'LEFT JOIN entity_sync_state e ON e.user_id = m.user_id '
            "AND e.entity_type = CASE m.source_kind WHEN 'transfer' THEN 'transfers' ELSE 'transactions' END "
            'AND e.entity_id = m.source_id WHERE m.user_id = ? AND m.wallet_id = ? '
            'ORDER BY m.source_kind, m.source_id',
            variables: [
              Variable.withString(ownerId),
              Variable.withString(wallet.id),
            ],
          )
          .get();
      final revision = await getLocalRevision(
        entityType: SyncEntityTypeValues.wallets,
        entityId: wallet.id,
      );
      projections.add((
        walletId: wallet.id,
        walletName: wallet.name,
        currentBalance: impact.current,
        projectedBalance: impact.projected,
        ledgerSnapshot: encodeCanonicalJson([
          revision,
          wallet.initialBalance,
          for (final row in ledger) row.data,
        ]),
      ));
    }
    if (projections.isEmpty) return false;
    final requiredConsent = NegativeBalanceConsent(
      ownerId: ownerId,
      operationId: operationId,
      commandFingerprint: commandFingerprint,
      projections: projections,
    );
    if (consent == null || !consent.matches(requiredConsent)) {
      throw NegativeBalanceConfirmationRequiredFailure(requiredConsent);
    }
    return true;
  }

  /// Reads the current `local_revision` for an entity, or `null` if none exists.
  Future<int?> getLocalRevision({
    required String entityType,
    required String entityId,
  }) async {
    assertActiveOwner();
    final row =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(entityType) &
                  t.entityId.equals(entityId),
            ))
            .getSingleOrNull();
    return row?.localRevision;
  }

  Future<void> requireLocalRevision({
    required String entityType,
    required String entityId,
    required int expected,
  }) async {
    final current = await getLocalRevision(
      entityType: entityType,
      entityId: entityId,
    );
    if (current == null) throw const EntityNotFoundFailure();
    if (current != expected) {
      throw StaleRevisionFailure(
        expectedRevision: expected,
        actualRevision: current,
      );
    }
  }

  /// Records `entity_sync_state`, appends an unsealed `sync_outbox` operation,
  /// and inserts `outbox_dependencies` inside an already-active transaction.
  ///
  /// Call this immediately after applying the domain row write inside
  /// [runAtomic]. Never modifies or overwrites existing/sealed outbox rows, and
  /// never increments `server_version`.
  Future<RecordedMutation> recordMutation({
    required String operationId,
    required String entityType,
    required String entityId,
    required String action,
    required int? expectedLocalRevision,
    required Map<String, Object?> canonicalPayload,
    required int nowMs,
    List<ParentEntityRef> parentEntities = const [],
    List<String> explicitDependencyOperationIds = const [],
  }) async {
    assertActiveOwner();
    _validateUuid(operationId, 'ID operasi');
    _validateUuid(entityId, 'ID entitas');

    faultInjector?.call(MutationFaultStage.afterDomainMutation);

    final existingState =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.entityType.equals(entityType) &
                  t.entityId.equals(entityId),
            ))
            .getSingleOrNull();

    final int nextLocalRevision;
    final int serverVersion;

    if (action == OutboxActionValues.create) {
      if (existingState != null) {
        throw const ConstraintViolationFailure(
          'Metadata sinkronisasi entitas sudah ada untuk operasi pembuatan.',
        );
      }
      nextLocalRevision = 1;
      serverVersion = 0;
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: ownerId,
              entityType: entityType,
              entityId: entityId,
              localRevision: nextLocalRevision,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: const Value(0),
              dirty: const Value(true),
            ),
          );
    } else {
      if (existingState == null) {
        throw const EntityNotFoundFailure();
      }
      if (expectedLocalRevision == null ||
          existingState.localRevision != expectedLocalRevision) {
        throw StaleRevisionFailure(
          expectedRevision: expectedLocalRevision ?? -1,
          actualRevision: existingState.localRevision,
        );
      }
      nextLocalRevision = existingState.localRevision + 1;
      serverVersion = existingState.serverVersion;
      await (db.update(db.entitySyncState)..where(
            (t) =>
                t.userId.equals(ownerId) &
                t.entityType.equals(entityType) &
                t.entityId.equals(entityId),
          ))
          .write(
            EntitySyncStateCompanion(
              localRevision: Value(nextLocalRevision),
              dirty: const Value(true),
            ),
          );
    }

    faultInjector?.call(MutationFaultStage.afterSyncStateUpdate);

    // Find the most recent outbox operation for this entity to preserve chain
    // ordering without ever mutating an existing or sealed outbox row.
    final latestOp =
        await (db.select(db.syncOutbox)
              ..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.entityType.equals(entityType) &
                    t.entityId.equals(entityId),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.localRevision)])
              ..limit(1))
            .getSingleOrNull();

    final hasUnacknowledgedPredecessor =
        latestOp != null &&
        latestOp.status != OutboxStatusValues.acknowledged &&
        latestOp.status != OutboxStatusValues.superseded;

    final String? predecessorOpId = hasUnacknowledgedPredecessor
        ? latestOp.operationId
        : null;

    // Resolve unacknowledged parent create operations for dependency ordering.
    final dependencyIds = <String>{};
    for (final depOpId in explicitDependencyOperationIds) {
      _validateUuid(depOpId, 'ID operasi dependensi');
      if (depOpId != operationId) {
        dependencyIds.add(depOpId);
      }
    }

    for (final parent in parentEntities) {
      final pendingParentCreates =
          await (db.select(db.syncOutbox)
                ..where(
                  (t) =>
                      t.userId.equals(ownerId) &
                      t.entityType.equals(parent.entityType) &
                      t.entityId.equals(parent.entityId) &
                      t.action.equals(OutboxActionValues.create) &
                      t.status.isNotIn(const [
                        OutboxStatusValues.acknowledged,
                        OutboxStatusValues.superseded,
                      ]),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.localRevision)]))
              .get();

      for (final parentOp in pendingParentCreates) {
        if (parentOp.operationId != operationId) {
          dependencyIds.add(parentOp.operationId);
        }
      }
    }

    final status = (predecessorOpId != null || dependencyIds.isNotEmpty)
        ? OutboxStatusValues.waiting
        : OutboxStatusValues.ready;

    // Base version is resolved from acknowledged server_version when no
    // unacknowledged predecessor exists; otherwise resolved before sealing.
    final int? baseVersion = predecessorOpId == null ? serverVersion : null;

    final encodedPayload = encodeCanonicalJson(canonicalPayload);

    faultInjector?.call(MutationFaultStage.beforeOutboxInsert);

    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            operationId: operationId,
            userId: ownerId,
            entityType: entityType,
            entityId: entityId,
            action: action,
            localRevision: nextLocalRevision,
            predecessorOperationId: Value(predecessorOpId),
            baseVersion: Value(baseVersion),
            payload: encodedPayload,
            status: status,
            createdAt: nowMs,
          ),
        );

    if (dependencyIds.isNotEmpty) {
      faultInjector?.call(MutationFaultStage.beforeDependencyInsert);
      for (final depId in dependencyIds) {
        await db
            .into(db.outboxDependencies)
            .insert(
              OutboxDependenciesCompanion.insert(
                userId: ownerId,
                operationId: operationId,
                dependsOnOperationId: depId,
              ),
            );
      }
    }

    return RecordedMutation(
      operationId: operationId,
      localRevision: nextLocalRevision,
      serverVersion: serverVersion,
      status: status,
    );
  }

  /// Returns the latest unacknowledged `create` operation ID for a domain root,
  /// if one exists. Useful for explicit multi-root dependency chaining.
  Future<String?> findPendingCreateOperationId({
    required String entityType,
    required String entityId,
  }) async {
    assertActiveOwner();
    final row =
        await (db.select(db.syncOutbox)
              ..where(
                (t) =>
                    t.userId.equals(ownerId) &
                    t.entityType.equals(entityType) &
                    t.entityId.equals(entityId) &
                    t.action.equals(OutboxActionValues.create) &
                    t.status.isNotIn(const [
                      OutboxStatusValues.acknowledged,
                      OutboxStatusValues.superseded,
                    ]),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.localRevision)])
              ..limit(1))
            .getSingleOrNull();
    return row?.operationId;
  }

  void _validateUuid(String value, String label) {
    if (!isValidCanonicalUuid(value)) {
      throw InvalidInputFailure('$label harus berupa UUID yang valid.');
    }
  }

  CashFlowFailure _translateSqliteException(SqliteException error) {
    // SQLite extended result code 19 = SQLITE_CONSTRAINT (including 2067 UNIQUE,
    // 787 FOREIGNKEY, 275 CHECK, 1299 NOTNULL).
    if (error.resultCode == 19) {
      return ConstraintViolationFailure(
        'Operasi melanggar aturan integritas data lokal.',
        cause: error,
      );
    }
    return DatabaseWriteFailure('Gagal menulis data ke database lokal.', error);
  }
}
