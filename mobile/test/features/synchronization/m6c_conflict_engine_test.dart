import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_crypto.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/sync/sync_pull_protocol.dart';
import 'package:cashflow/features/synchronization/data/conflict_resolution_store.dart';
import 'package:cashflow/features/synchronization/data/outbox_store.dart';
import 'package:cashflow/features/synchronization/data/pull_store.dart';

final _ownerA = OwnerIdentity.parse('c1111111-1111-4111-8111-111111111111');
final _ownerB = OwnerIdentity.parse('c2222222-2222-4222-8222-222222222222');

const _walletId = 'd1000001-0000-4000-8000-000000000001';
const _wallet2Id = 'd1000001-0000-4000-8000-000000000002';
const _catFoodId = 'd3000001-0000-4000-8000-000000000001';
const _catFeeLocalId = 'd3000001-0000-4000-8000-000000000011';
const _catFeeRemoteId = 'd3000001-0000-4000-8000-000000000012';
const _txId = 'd4000001-0000-4000-8000-000000000001';
const _transferId = 'd5000001-0000-4000-8000-000000000001';
const _budgetLocalId = 'd6000001-0000-4000-8000-000000000001';
const _budgetRemoteId = 'd6000001-0000-4000-8000-000000000002';

const _t0 = 1795498200000; // 2026-11-24 12:30 WIB
const _lease = Duration(seconds: 45);

String _uuid(int n) =>
    'f0000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

Map<String, Object?> _txPayload({
  required int amount,
  String note = 'Makan siang',
  int? deletedAt,
  String walletId = _walletId,
  String categoryId = _catFoodId,
}) => <String, Object?>{
  'id': _txId,
  'wallet_id': walletId,
  'category_id': categoryId,
  'kind': TransactionKindValues.expense,
  'amount': amount,
  'occurred_at': _t0,
  'occurred_on': '2026-11-24',
  'note': note,
  'negative_balance_confirmed': false,
  'deleted_at': deletedAt,
};

Map<String, Object?> _txServerSnapshot({
  required int version,
  required int amount,
  String note = 'Makan cloud',
  int? deletedAt,
}) => <String, Object?>{
  ..._txPayload(amount: amount, note: note, deletedAt: deletedAt),
  'created_at': _t0,
  'updated_at': _t0 + version * 1000,
  'version': version,
};

Map<String, Object?> _budgetPayload({
  required String id,
  required int limitAmount,
  int? deletedAt,
}) => <String, Object?>{
  'id': id,
  'category_id': _catFoodId,
  'period_start': '2026-11-01',
  'limit_amount': limitAmount,
  'deleted_at': deletedAt,
};

Map<String, Object?> _budgetServerSnapshot({
  required String id,
  required int version,
  required int limitAmount,
  int? deletedAt,
}) => <String, Object?>{
  ..._budgetPayload(id: id, limitAmount: limitAmount, deletedAt: deletedAt),
  'created_at': _t0,
  'updated_at': _t0 + version * 1000,
  'version': version,
};

Future<void> _seedBaseLedger(AppDatabase db) async {
  await db
      .into(db.wallets)
      .insert(
        WalletsCompanion.insert(
          id: _walletId,
          userId: _ownerA.userId,
          name: 'Tunai',
          type: WalletTypeValues.cash,
          initialBalance: const Value(500000),
          openedOn: '2026-10-01',
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
          createdAt: _t0,
          updatedAt: _t0,
          version: const Value(1),
        ),
      );
  await db
      .into(db.entitySyncState)
      .insert(
        EntitySyncStateCompanion.insert(
          userId: _ownerA.userId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: _walletId,
          localRevision: 1,
          acknowledgedLocalRevision: const Value(1),
          serverVersion: const Value(1),
          dirty: const Value(false),
        ),
      );
  await db
      .into(db.wallets)
      .insert(
        WalletsCompanion.insert(
          id: _wallet2Id,
          userId: _ownerA.userId,
          name: 'Bank',
          type: WalletTypeValues.bank,
          initialBalance: const Value(1000000),
          openedOn: '2026-10-01',
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.green,
          createdAt: _t0,
          updatedAt: _t0,
          version: const Value(1),
        ),
      );
  await db
      .into(db.entitySyncState)
      .insert(
        EntitySyncStateCompanion.insert(
          userId: _ownerA.userId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: _wallet2Id,
          localRevision: 1,
          acknowledgedLocalRevision: const Value(1),
          serverVersion: const Value(1),
          dirty: const Value(false),
        ),
      );
  await db
      .into(db.categories)
      .insert(
        CategoriesCompanion.insert(
          id: _catFoodId,
          userId: _ownerA.userId,
          name: 'Makan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
          createdAt: _t0,
          updatedAt: _t0,
          version: const Value(1),
        ),
      );
  await db
      .into(db.entitySyncState)
      .insert(
        EntitySyncStateCompanion.insert(
          userId: _ownerA.userId,
          entityType: SyncEntityTypeValues.categories,
          entityId: _catFoodId,
          localRevision: 1,
          acknowledgedLocalRevision: const Value(1),
          serverVersion: const Value(1),
          dirty: const Value(false),
        ),
      );
  await db
      .into(db.syncCheckpoints)
      .insert(
        SyncCheckpointsCompanion.insert(
          userId: _ownerA.userId,
          cursor: const Value(3),
          bootstrapHighWater: const Value(3),
          initialized: const Value(true),
          createdAt: _t0,
          updatedAt: _t0,
        ),
      );
}

Future<({String conflictId, String originalOpId})> _seedTxVersionConflict(
  AppDatabase db, {
  String reason = ConflictReasonValues.version,
  int? serverDeletedAt,
}) async {
  await db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          id: _txId,
          userId: _ownerA.userId,
          walletId: _walletId,
          categoryId: _catFoodId,
          kind: TransactionKindValues.expense,
          amount: 35000,
          occurredAt: _t0,
          occurredOn: '2026-11-24',
          note: const Value('Makan lokal'),
          createdAt: _t0,
          updatedAt: _t0 + 500,
          version: const Value(1),
        ),
      );
  await db
      .into(db.entitySyncState)
      .insert(
        EntitySyncStateCompanion.insert(
          userId: _ownerA.userId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          localRevision: 2,
          acknowledgedLocalRevision: const Value(1),
          serverVersion: const Value(1),
          dirty: const Value(true),
        ),
      );

  final opId = _uuid(10);
  final localPayload = encodeSyncCanonicalJson(
    _txPayload(amount: 35000, note: 'Makan lokal'),
  );
  await db
      .into(db.syncOutbox)
      .insert(
        SyncOutboxCompanion.insert(
          operationId: opId,
          userId: _ownerA.userId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          action: OutboxActionValues.update,
          localRevision: 2,
          baseVersion: const Value(1),
          payload: localPayload,
          status: OutboxStatusValues.ready,
          createdAt: _t0 + 500,
        ),
      );

  final store = OutboxStore(db);
  final claimed = (await store.claimNextEligibleOperation(
    nowMs: _t0 + 600,
    leaseDuration: _lease,
  ) as OutboxClaimed).operation;
  final conflictId = _uuid(20);
  await store.recordConflictReceipt(
    claimed: claimed,
    receipt: SyncPushReceipt(
      protocolVersion: kSyncProtocolVersion,
      outcome: SyncPushOutcome.conflict,
      reason: reason,
      operationId: claimed.operationId,
      entityType: SyncEntityTypeValues.transactions,
      entityId: _txId,
      payloadHash: claimed.payloadHash,
      serverVersion: 2,
      seq: null,
      serverSnapshot: _txServerSnapshot(
        version: 2,
        amount: 38000,
        note: 'Makan cloud',
        deletedAt: serverDeletedAt,
      ),
      existingEntityId: null,
      committedAtMs: _t0 + 700,
    ),
    nowMs: _t0 + 800,
    conflictId: conflictId,
  );
  return (conflictId: conflictId, originalOpId: opId);
}

void main() {
  group('M6C policy & wire protocol', () {
    test('syncConflictResolutionPolicy denies production, release, and unflagged builds', () {
      final policy = SyncPushPolicy(
        enableLocalPush: true,
        enableStagingPush: true,
        authorizedStagingOwnerIds: <String>{_ownerA.userId},
      );
      expect(
        policy
            .evaluate(
              buildMode: AppBuildMode.release,
              environment: CashFlowEnvironment.local,
              owner: _ownerA,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.releaseBuildDisabled,
      );
      expect(
        policy
            .evaluate(
              buildMode: AppBuildMode.debug,
              environment: CashFlowEnvironment.production,
              owner: _ownerA,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.productionDisabled,
      );
      expect(
        policy
            .evaluate(
              buildMode: AppBuildMode.debug,
              environment: CashFlowEnvironment.staging,
              owner: _ownerB,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.featureFlagDisabled,
      );
      expect(
        policy
            .evaluate(
              buildMode: AppBuildMode.debug,
              environment: CashFlowEnvironment.staging,
              owner: _ownerA,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .isAuthorized,
        isTrue,
      );
    });

    test('SyncOperationEnvelope and SyncPushReceipt enforce accept_remote contract', () {
      final payload = <String, Object?>{'id': _txId};
      final hash = computeSyncOperationHash(
        entityType: SyncEntityTypeValues.transactions,
        entityId: _txId,
        action: OutboxActionValues.acceptRemote,
        baseVersion: 2,
        localRevision: 3,
        payload: payload,
      );
      expect(
        () => SyncOperationEnvelope(
          protocolVersion: 1,
          operationId: _uuid(1),
          ownerId: _ownerA.userId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          action: OutboxActionValues.acceptRemote,
          baseVersion: 0,
          localRevision: 3,
          payload: payload,
          payloadHash: hash,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      final env = SyncOperationEnvelope(
        protocolVersion: 1,
        operationId: _uuid(1),
        ownerId: _ownerA.userId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: _txId,
        action: OutboxActionValues.acceptRemote,
        baseVersion: 2,
        localRevision: 3,
        payload: payload,
        payloadHash: hash,
      );

      final accepted = SyncPushReceipt.parseAndVerify(
        rawJson: <String, Object?>{
          'protocol_version': 1,
          'outcome': 'accepted',
          'reason': null,
          'operation_id': env.operationId,
          'entity_type': env.entityType,
          'entity_id': env.entityId,
          'payload_hash': env.payloadHash,
          'server_version': 2,
          'seq': null,
          'server_snapshot': _txServerSnapshot(version: 2, amount: 38000),
          'existing_entity_id': null,
          'committed_at': _t0,
        },
        expected: env,
      );
      expect(accepted.seq, isNull);
      expect(accepted.serverVersion, 2);

      // Non-null seq on accept_remote must fail closed.
      expect(
        () => SyncPushReceipt.parseAndVerify(
          rawJson: <String, Object?>{
            'protocol_version': 1,
            'outcome': 'accepted',
            'reason': null,
            'operation_id': env.operationId,
            'entity_type': env.entityType,
            'entity_id': env.entityId,
            'payload_hash': env.payloadHash,
            'server_version': 2,
            'seq': 9,
            'server_snapshot': _txServerSnapshot(version: 2, amount: 38000),
            'existing_entity_id': null,
            'committed_at': _t0,
          },
          expected: env,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );
    });
  });

  group('M6C ConflictResolutionStore & OutboxStore engine', () {
    late AppDatabase db;
    late OutboxStore outbox;
    late ConflictResolutionStore resolver;
    var nextId = 100;

    setUp(() async {
      db = AppDatabase.inMemory(owner: _ownerA);
      outbox = OutboxStore(db);
      resolver = ConflictResolutionStore(db);
      nextId = 100;
      await _seedBaseLedger(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('keep_local rejects stale review, queues new op preserving sealed original, and resolves cleanly on ack', () async {
      final seeded = await _seedTxVersionConflict(db);

      // Stale serverVersion rejected
      await expectLater(
        resolver.resolveKeepLocal(
          conflictId: seeded.conflictId,
          reviewedLocalRevision: 2,
          reviewedServerVersion: 1,
          nowMs: _t0 + 900,
          nextOperationId: () => _uuid(++nextId),
        ),
        throwsA(isA<ConflictStaleReviewFailure>()),
      );

      // Valid keep_local -> resolution_pending (NOT resolved yet!)
      final outcome = await resolver.resolveKeepLocal(
        conflictId: seeded.conflictId,
        reviewedLocalRevision: 2,
        reviewedServerVersion: 2,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
      );
      expect(outcome.choice, ConflictResolutionChoice.keepLocal);
      expect(outcome.resolutionOperationId, isNot(seeded.originalOpId));

      final pendingConflict = await resolver.getConflictById(seeded.conflictId);
      expect(pendingConflict!.status, ConflictStatusValues.resolutionPending);
      expect(pendingConflict.resolution, ConflictResolutionValues.local);
      expect(
        pendingConflict.resolutionOperationId,
        outcome.resolutionOperationId,
      );
      expect((await outbox.readSummary()).resolutionPendingConflictCount, 1);

      // Sealed original op remains completely immutable
      final originalOp = await (db.select(
        db.syncOutbox,
      )..where((t) => t.operationId.equals(seeded.originalOpId))).getSingle();
      expect(originalOp.status, OutboxStatusValues.conflict);
      expect(originalOp.baseVersion, 1);
      expect(originalOp.sealedAt, isNotNull);

      // Claim & acknowledge the new resolution op -> v3
      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 1100,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;
      expect(claimed.operationId, outcome.resolutionOperationId);
      expect(claimed.baseVersion, 2);
      expect(claimed.action, OutboxActionValues.update);

      await outbox.recordAcceptedReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: claimed.operationId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          payloadHash: claimed.payloadHash,
          serverVersion: 3,
          seq: 4,
          serverSnapshot: _txServerSnapshot(
            version: 3,
            amount: 35000,
            note: 'Makan lokal',
          ),
          existingEntityId: null,
          committedAtMs: _t0 + 1200,
        ),
        nowMs: _t0 + 1200,
      );

      final resolved = await resolver.getConflictById(seeded.conflictId);
      expect(resolved!.status, ConflictStatusValues.resolved);
      expect(resolved.resolvedAt, _t0 + 1200);

      final supersededOriginal = await (db.select(
        db.syncOutbox,
      )..where((t) => t.operationId.equals(seeded.originalOpId))).getSingle();
      expect(supersededOriginal.status, OutboxStatusValues.superseded);

      final tx = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(_txId))).getSingle();
      expect(tx.amount, 35000);
      expect(tx.version, 3);
      expect((await outbox.readSummary()).hasAttentionRequired, isFalse);
    });

    test('accept_remote leaves local row untouched until ack, then applies server snapshot and notifies Drift stream', () async {
      final seeded = await _seedTxVersionConflict(db);
      final observedAmounts = <int>[];
      final sub = (db.select(db.transactions)..where((t) => t.id.equals(_txId)))
          .watchSingle()
          .listen((row) => observedAmounts.add(row.amount));
      addTearDown(sub.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final outcome = await resolver.resolveAcceptRemote(
        conflictId: seeded.conflictId,
        reviewedLocalRevision: 2,
        reviewedServerVersion: 2,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
      );

      // Local row MUST NOT change on tap before server ack!
      final beforeAck = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(_txId))).getSingle();
      expect(beforeAck.amount, 35000);

      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 1100,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;
      expect(claimed.action, OutboxActionValues.acceptRemote);
      expect(claimed.baseVersion, 2);

      await outbox.recordAcceptedReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: outcome.resolutionOperationId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          payloadHash: claimed.payloadHash,
          serverVersion: 2,
          seq: null,
          serverSnapshot: _txServerSnapshot(
            version: 2,
            amount: 38000,
            note: 'Makan cloud',
          ),
          existingEntityId: null,
          committedAtMs: _t0 + 1200,
        ),
        nowMs: _t0 + 1200,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final afterAck = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(_txId))).getSingle();
      expect(afterAck.amount, 38000);
      expect(afterAck.note, 'Makan cloud');
      expect(afterAck.version, 2);
      expect(observedAmounts.last, 38000);

      final resolved = await resolver.getConflictById(seeded.conflictId);
      expect(resolved!.status, ConflictStatusValues.resolved);
      final syncState =
          await (db.select(db.entitySyncState)..where(
                (t) =>
                    t.entityType.equals(SyncEntityTypeValues.transactions) &
                    t.entityId.equals(_txId),
              ))
              .getSingle();
      expect(syncState.dirty, isFalse);
    });

    test('edit made while accept_remote is in flight is NEVER overwritten and re-opens conflict', () async {
      final seeded = await _seedTxVersionConflict(db);
      final outcome = await resolver.resolveAcceptRemote(
        conflictId: seeded.conflictId,
        reviewedLocalRevision: 2,
        reviewedServerVersion: 2,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
      );

      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 1100,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;

      // Simulate a newer local edit committed while accept_remote is in flight (rev 4)
      await (db.update(
        db.transactions,
      )..where((t) => t.id.equals(_txId))).write(
        const TransactionsCompanion(
          amount: Value(49000),
          note: Value('Edit baru saat mengirim'),
        ),
      );
      await (db.update(db.entitySyncState)..where(
            (t) =>
                t.entityType.equals(SyncEntityTypeValues.transactions) &
                t.entityId.equals(_txId),
          ))
          .write(const EntitySyncStateCompanion(localRevision: Value(4)));
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: _uuid(++nextId),
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.transactions,
              entityId: _txId,
              action: OutboxActionValues.update,
              localRevision: 4,
              predecessorOperationId: Value(outcome.resolutionOperationId),
              payload: encodeSyncCanonicalJson(
                _txPayload(amount: 49000, note: 'Edit baru saat mengirim'),
              ),
              status: OutboxStatusValues.waiting,
              createdAt: _t0 + 1150,
            ),
          );

      // Now accept_remote ack arrives from server
      await outbox.recordAcceptedReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: claimed.operationId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          payloadHash: claimed.payloadHash,
          serverVersion: 2,
          seq: null,
          serverSnapshot: _txServerSnapshot(version: 2, amount: 38000),
          existingEntityId: null,
          committedAtMs: _t0 + 1200,
        ),
        nowMs: _t0 + 1200,
      );

      // Newer edit 49000 MUST remain intact and conflict MUST re-open!
      final tx = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(_txId))).getSingle();
      expect(tx.amount, 49000);
      final reopened = await resolver.getConflictById(seeded.conflictId);
      expect(reopened!.status, ConflictStatusValues.open);
      expect(reopened.resolution, isNull);
      expect(reopened.localRevision, 4);
      expect(jsonDecode(reopened.localPayload)['amount'], 49000);
    });

    test('second server conflict on accept_remote re-opens same conflict preserving true localPayload', () async {
      final seeded = await _seedTxVersionConflict(db);
      await resolver.resolveAcceptRemote(
        conflictId: seeded.conflictId,
        reviewedLocalRevision: 2,
        reviewedServerVersion: 2,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
      );
      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 1100,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;

      await outbox.recordConflictReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.conflict,
          reason: ConflictReasonValues.version,
          operationId: claimed.operationId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: _txId,
          payloadHash: claimed.payloadHash,
          serverVersion: 3,
          seq: null,
          serverSnapshot: _txServerSnapshot(
            version: 3,
            amount: 41000,
            note: 'Cloud v3',
          ),
          existingEntityId: null,
          committedAtMs: _t0 + 1200,
        ),
        nowMs: _t0 + 1200,
        conflictId: _uuid(++nextId),
      );

      final reopened = await resolver.getConflictById(seeded.conflictId);
      expect(reopened!.status, ConflictStatusValues.open);
      expect(reopened.serverVersion, 3);
      expect(jsonDecode(reopened.serverPayload!)['amount'], 41000);
      // Must still show the user's 35000 local payload, NOT the stale 38000 accept_remote payload!
      expect(jsonDecode(reopened.localPayload)['amount'], 35000);
      expect(reopened.resolutionOperationId, isNull);
    });

    test('tombstone conflict requires explicit confirmation, blocks non-restorable wallet, and PullStore accepts restored transaction', () async {
      final seeded = await _seedTxVersionConflict(
        db,
        reason: ConflictReasonValues.deleted,
        serverDeletedAt: _t0 + 650,
      );

      // Without explicit confirmation -> blocked!
      await expectLater(
        resolver.resolveKeepLocal(
          conflictId: seeded.conflictId,
          reviewedLocalRevision: 2,
          reviewedServerVersion: 2,
          nowMs: _t0 + 1000,
          nextOperationId: () => _uuid(++nextId),
          confirmedTombstoneRestore: false,
        ),
        throwsA(isA<ConflictRestoreValidationFailure>()),
      );

      // With explicit confirmation -> queues version-matched update with deleted_at = null
      final outcome = await resolver.resolveKeepLocal(
        conflictId: seeded.conflictId,
        reviewedLocalRevision: 2,
        reviewedServerVersion: 2,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
        confirmedTombstoneRestore: true,
      );
      final queued =
          await (db.select(db.syncOutbox)..where(
                (t) => t.operationId.equals(outcome.resolutionOperationId),
              ))
              .getSingle();
      expect(queued.action, OutboxActionValues.update);
      expect(queued.baseVersion, 2);
      expect(jsonDecode(queued.payload)['deleted_at'], isNull);

      // Verify PullStore accepts a restored transaction on another client (deleted v2 -> active v3)
      final clientB = AppDatabase.inMemory(owner: _ownerA);
      addTearDown(clientB.close);
      await _seedBaseLedger(clientB);
      final pull = PullStore(clientB, nextConflictId: () => _uuid(++nextId));
      final req = SyncPullRequest(
        owner: _ownerA,
        cursor: 3,
        highWater: 6,
        pageSize: 20,
      );
      final page = SyncPullPage.parse(<String, Object?>{
        'protocol_version': 1,
        'owner_id': _ownerA.userId,
        'high_water': 6,
        'next_cursor': 6,
        'complete': true,
        'entries': [
          {
            'seq': 4,
            'entity_type': SyncEntityTypeValues.transactions,
            'entity_id': _txId,
            'version': 1,
            'snapshot': _txServerSnapshot(version: 1, amount: 35000),
          },
          {
            'seq': 5,
            'entity_type': SyncEntityTypeValues.transactions,
            'entity_id': _txId,
            'version': 2,
            'snapshot': _txServerSnapshot(
              version: 2,
              amount: 35000,
              deletedAt: _t0 + 2000,
            ),
          },
          {
            'seq': 6,
            'entity_type': SyncEntityTypeValues.transactions,
            'entity_id': _txId,
            'version': 3,
            'snapshot': _txServerSnapshot(
              version: 3,
              amount: 35000,
              note: 'Dipulihkan',
              deletedAt: null,
            ),
          },
        ],
      }, req);
      await pull.applyPage(
        page: page,
        bootstrap: false,
        now: _t0 + 3000,
        isCurrent: () => true,
      );
      final restoredOnB = await (clientB.select(
        clientB.transactions,
      )..where((t) => t.id.equals(_txId))).getSingle();
      expect(restoredOnB.deletedAt, isNull);
      expect(restoredOnB.version, 3);
    });

    test('PullStore re-opens resolution_pending conflict cleanly when a newer server version arrives', () async {
      final seeded = await _seedTxVersionConflict(db);
      final outcome = await resolver.resolveAcceptRemote(
        conflictId: seeded.conflictId,
        reviewedLocalRevision: 2,
        reviewedServerVersion: 2,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
      );

      final pull = PullStore(db, nextConflictId: () => _uuid(++nextId));
      final req = SyncPullRequest(
        owner: _ownerA,
        cursor: 3,
        highWater: 4,
        pageSize: 20,
      );
      final page = SyncPullPage.parse(<String, Object?>{
        'protocol_version': 1,
        'owner_id': _ownerA.userId,
        'high_water': 4,
        'next_cursor': 4,
        'complete': true,
        'entries': [
          {
            'seq': 4,
            'entity_type': SyncEntityTypeValues.transactions,
            'entity_id': _txId,
            'version': 3,
            'snapshot': _txServerSnapshot(
              version: 3,
              amount: 44000,
              note: 'Cloud v3 via pull',
            ),
          },
        ],
      }, req);
      await pull.applyPage(
        page: page,
        bootstrap: false,
        now: _t0 + 1500,
        isCurrent: () => true,
      );

      final reopened = await resolver.getConflictById(seeded.conflictId);
      expect(reopened!.status, ConflictStatusValues.open);
      expect(reopened.serverVersion, 3);
      expect(jsonDecode(reopened.localPayload)['amount'], 35000);
      final staleResOp =
          await (db.select(db.syncOutbox)..where(
                (t) => t.operationId.equals(outcome.resolutionOperationId),
              ))
              .getSingle();
      expect(staleResOp.status, OutboxStatusValues.superseded);
    });

    test('distinct-ID budget pull unique collision records open conflict, resolves via accept_remote, and clears .pull-conflicts evidence only after page commits', () async {
      final tmpDir = await Directory.systemTemp.createTemp('cashflow_m6c_');
      addTearDown(() async {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });

      // Local unpushed draft budget B_id for (Makan, 2026-11-01)
      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: _budgetLocalId,
              userId: _ownerA.userId,
              categoryId: _catFoodId,
              periodStart: '2026-11-01',
              limitAmount: 250000,
              createdAt: _t0,
              updatedAt: _t0,
              version: const Value(0),
            ),
          );
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.budgets,
              entityId: _budgetLocalId,
              localRevision: 1,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: const Value(0),
              dirty: const Value(true),
            ),
          );
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: _uuid(50),
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.budgets,
              entityId: _budgetLocalId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: encodeSyncCanonicalJson(
                _budgetPayload(id: _budgetLocalId, limitAmount: 250000),
              ),
              status: OutboxStatusValues.ready,
              createdAt: _t0 + 100,
            ),
          );

      final pull = PullStore(
        db,
        nextConflictId: () => _uuid(++nextId),
        evidenceDirectory: () async => tmpDir,
      );
      final evidenceStore = PullConflictEvidenceStore(
        db,
        evidenceDirectory: () async => tmpDir,
      );

      final req = SyncPullRequest(
        owner: _ownerA,
        cursor: 3,
        highWater: 4,
        pageSize: 20,
      );
      final remotePage = SyncPullPage.parse(<String, Object?>{
        'protocol_version': 1,
        'owner_id': _ownerA.userId,
        'high_water': 4,
        'next_cursor': 4,
        'complete': true,
        'entries': [
          {
            'seq': 4,
            'entity_type': SyncEntityTypeValues.budgets,
            'entity_id': _budgetRemoteId,
            'version': 1,
            'snapshot': _budgetServerSnapshot(
              id: _budgetRemoteId,
              version: 1,
              limitAmount: 400000,
            ),
          },
        ],
      }, req);

      // Pull hits distinct-ID unique collision -> records open unique conflict + evidence, cursor stays at 3!
      await expectLater(
        pull.applyPage(
          page: remotePage,
          bootstrap: false,
          now: _t0 + 500,
          isCurrent: () => true,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );
      expect((await pull.readCheckpoint())!.cursor, 3);
      expect((await evidenceStore.listEvidence()).length, 1);

      final conflicts = await outbox.listOpenConflicts();
      expect(conflicts.length, 1);
      expect(conflicts.single.reason, ConflictReasonValues.unique);
      expect(
        extractExistingEntityIdFromConflictPayload(
          conflicts.single.serverPayload,
        ),
        _budgetRemoteId,
      );

      // User chooses accept_remote targeting existing_entity_id (_budgetRemoteId)
      final outcome = await resolver.resolveAcceptRemote(
        conflictId: conflicts.single.id,
        reviewedLocalRevision: 1,
        reviewedServerVersion: 1,
        nowMs: _t0 + 1000,
        nextOperationId: () => _uuid(++nextId),
      );
      expect(outcome.targetEntityId, _budgetRemoteId);

      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 1100,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;
      expect(claimed.entityId, _budgetRemoteId);
      expect(claimed.action, OutboxActionValues.acceptRemote);

      // Server acknowledges accept_remote -> retires duplicate local budget, applies remote budget!
      await outbox.recordAcceptedReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: claimed.operationId,
          entityType: SyncEntityTypeValues.budgets,
          entityId: _budgetRemoteId,
          payloadHash: claimed.payloadHash,
          serverVersion: 1,
          seq: null,
          serverSnapshot: _budgetServerSnapshot(
            id: _budgetRemoteId,
            version: 1,
            limitAmount: 400000,
          ),
          existingEntityId: null,
          committedAtMs: _t0 + 1200,
        ),
        nowMs: _t0 + 1200,
      );

      final retiredLocal = await (db.select(
        db.budgets,
      )..where((t) => t.id.equals(_budgetLocalId))).getSingle();
      expect(retiredLocal.deletedAt, isNotNull);
      final appliedRemote = await (db.select(
        db.budgets,
      )..where((t) => t.id.equals(_budgetRemoteId))).getSingle();
      expect(appliedRemote.deletedAt, isNull);
      expect(appliedRemote.limitAmount, 400000);

      // Evidence still exists UNTIL blocked pull page commits cleanly!
      expect((await evidenceStore.listEvidence()).length, 1);

      await pull.applyPage(
        page: remotePage,
        bootstrap: false,
        now: _t0 + 1300,
        isCurrent: () => true,
      );
      expect((await pull.readCheckpoint())!.cursor, 4);
      expect((await evidenceStore.listEvidence()), isEmpty);
    });

    test('distinct-ID transfer_fee unique conflict blocks unremapped retirement and remaps dependent transfer with new op ID', () async {
      // Local duplicate transfer_fee category + unpushed transfer referencing it
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: _catFeeLocalId,
              userId: _ownerA.userId,
              name: 'Biaya transfer',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.transfer,
              colorKey: ColorKeyValues.indigo,
              systemKey: const Value(CategorySystemKeyValues.transferFee),
              createdAt: _t0,
              updatedAt: _t0,
              version: const Value(0),
            ),
          );
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.categories,
              entityId: _catFeeLocalId,
              localRevision: 1,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: const Value(0),
              dirty: const Value(true),
            ),
          );
      final feeOpId = _uuid(60);
      final feeLocalPayload = encodeSyncCanonicalJson(<String, Object?>{
        'id': _catFeeLocalId,
        'name': 'Biaya transfer',
        'kind': CategoryKindValues.expense,
        'icon_key': CategoryIconKeyValues.transfer,
        'color_key': ColorKeyValues.indigo,
        'system_key': CategorySystemKeyValues.transferFee,
        'archived_at': null,
        'deleted_at': null,
      });
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: feeOpId,
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.categories,
              entityId: _catFeeLocalId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: feeLocalPayload,
              status: OutboxStatusValues.conflict,
              createdAt: _t0,
            ),
          );

      // Dependent transfer referencing _catFeeLocalId
      await db
          .into(db.transfers)
          .insert(
            TransfersCompanion.insert(
              id: _transferId,
              userId: _ownerA.userId,
              sourceWalletId: _wallet2Id,
              destinationWalletId: _walletId,
              amount: 100000,
              feeAmount: const Value(2500),
              feeCategoryId: const Value(_catFeeLocalId),
              occurredAt: _t0,
              occurredOn: '2026-11-24',
              createdAt: _t0,
              updatedAt: _t0,
              version: const Value(0),
            ),
          );
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.transfers,
              entityId: _transferId,
              localRevision: 1,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: const Value(0),
              dirty: const Value(true),
            ),
          );
      final oldTransferOpId = _uuid(61);
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: oldTransferOpId,
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.transfers,
              entityId: _transferId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: encodeSyncCanonicalJson(<String, Object?>{
                'id': _transferId,
                'source_wallet_id': _wallet2Id,
                'destination_wallet_id': _walletId,
                'amount': 100000,
                'fee_amount': 2500,
                'fee_category_id': _catFeeLocalId,
                'occurred_at': _t0,
                'occurred_on': '2026-11-24',
                'note': '',
                'negative_balance_confirmed': false,
                'deleted_at': null,
              }),
              status: OutboxStatusValues.waiting,
              createdAt: _t0 + 10,
            ),
          );
      await db
          .into(db.outboxDependencies)
          .insert(
            OutboxDependenciesCompanion.insert(
              userId: _ownerA.userId,
              operationId: oldTransferOpId,
              dependsOnOperationId: feeOpId,
            ),
          );

      final conflictId = _uuid(62);
      final remoteFeeSnapshot = <String, Object?>{
        'id': _catFeeRemoteId,
        'name': 'Biaya transfer',
        'kind': CategoryKindValues.expense,
        'icon_key': CategoryIconKeyValues.transfer,
        'color_key': ColorKeyValues.indigo,
        'system_key': CategorySystemKeyValues.transferFee,
        'archived_at': null,
        'created_at': _t0,
        'updated_at': _t0,
        'deleted_at': null,
        'version': 1,
        '_existing_entity_id': _catFeeRemoteId,
      };
      await db
          .into(db.syncConflicts)
          .insert(
            SyncConflictsCompanion.insert(
              id: conflictId,
              userId: _ownerA.userId,
              operationId: feeOpId,
              entityType: SyncEntityTypeValues.categories,
              entityId: _catFeeLocalId,
              reason: ConflictReasonValues.unique,
              baseVersion: 0,
              serverVersion: 1,
              localRevision: 1,
              localPayload: feeLocalPayload,
              serverPayload: Value(encodeSyncCanonicalJson(remoteFeeSnapshot)),
              status: ConflictStatusValues.open,
              createdAt: _t0 + 20,
              updatedAt: _t0 + 20,
            ),
          );

      // Without explicit remap confirmation -> blocked!
      await expectLater(
        resolver.resolveAcceptRemote(
          conflictId: conflictId,
          reviewedLocalRevision: 1,
          reviewedServerVersion: 1,
          nowMs: _t0 + 100,
          nextOperationId: () => _uuid(++nextId),
          allowReferenceRemap: false,
        ),
        throwsA(
          isA<ConflictReferenceBlockedFailure>().having(
            (e) => e.dependentCount,
            'dependentCount',
            1,
          ),
        ),
      );

      // With explicit remap -> queues accept_remote without premature local FK mutation
      await resolver.resolveAcceptRemote(
        conflictId: conflictId,
        reviewedLocalRevision: 1,
        reviewedServerVersion: 1,
        nowMs: _t0 + 100,
        nextOperationId: () => _uuid(++nextId),
        allowReferenceRemap: true,
      );
      final beforeAckTransfer = await (db.select(
        db.transfers,
      )..where((t) => t.id.equals(_transferId))).getSingle();
      expect(beforeAckTransfer.feeCategoryId, _catFeeLocalId);

      // Claim & acknowledge accept_remote -> atomically inserts _catFeeRemoteId, remaps transfer, retires _catFeeLocalId!
      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 150,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;
      final cleanRemoteFee = <String, Object?>{...remoteFeeSnapshot}
        ..remove('_existing_entity_id');
      await outbox.recordAcceptedReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: claimed.operationId,
          entityType: SyncEntityTypeValues.categories,
          entityId: _catFeeRemoteId,
          payloadHash: claimed.payloadHash,
          serverVersion: 1,
          seq: null,
          serverSnapshot: cleanRemoteFee,
          existingEntityId: null,
          committedAtMs: _t0 + 200,
        ),
        nowMs: _t0 + 200,
        nextOperationId: () => _uuid(++nextId),
      );

      final remappedTransfer = await (db.select(
        db.transfers,
      )..where((t) => t.id.equals(_transferId))).getSingle();
      expect(remappedTransfer.feeCategoryId, _catFeeRemoteId);

      final retiredCat = await (db.select(
        db.categories,
      )..where((t) => t.id.equals(_catFeeLocalId))).getSingle();
      expect(retiredCat.systemKey, isNull);
      expect(retiredCat.deletedAt, isNotNull);

      final supersededTransferOp = await (db.select(
        db.syncOutbox,
      )..where((t) => t.operationId.equals(oldTransferOpId))).getSingle();
      expect(supersededTransferOp.status, OutboxStatusValues.superseded);

      final nextClaim = await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 250,
        leaseDuration: _lease,
      );
      expect(nextClaim, isA<OutboxClaimed>());
      final replacementTransferOp = (nextClaim as OutboxClaimed).operation;
      expect(replacementTransferOp.entityType, SyncEntityTypeValues.transfers);
      expect(replacementTransferOp.operationId, isNot(oldTransferOpId));
      expect(
        replacementTransferOp.envelope.payload['fee_category_id'],
        _catFeeRemoteId,
      );
    });

    test('distinct-ID budget unique conflict keep_local updates existingEntityId and retires duplicate draft on ack', () async {
      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: _budgetLocalId,
              userId: _ownerA.userId,
              categoryId: _catFoodId,
              periodStart: '2026-11-01',
              limitAmount: 275000,
              createdAt: _t0,
              updatedAt: _t0,
              version: const Value(0),
            ),
          );
      await db
          .into(db.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.budgets,
              entityId: _budgetLocalId,
              localRevision: 1,
              acknowledgedLocalRevision: const Value(0),
              serverVersion: const Value(0),
              dirty: const Value(true),
            ),
          );
      final createOpId = _uuid(80);
      final localBudgetPayload = encodeSyncCanonicalJson(
        _budgetPayload(id: _budgetLocalId, limitAmount: 275000),
      );
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: createOpId,
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.budgets,
              entityId: _budgetLocalId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: localBudgetPayload,
              status: OutboxStatusValues.conflict,
              createdAt: _t0,
            ),
          );
      final conflictId = _uuid(81);
      await db
          .into(db.syncConflicts)
          .insert(
            SyncConflictsCompanion.insert(
              id: conflictId,
              userId: _ownerA.userId,
              operationId: createOpId,
              entityType: SyncEntityTypeValues.budgets,
              entityId: _budgetLocalId,
              reason: ConflictReasonValues.unique,
              baseVersion: 0,
              serverVersion: 1,
              localRevision: 1,
              localPayload: localBudgetPayload,
              serverPayload: Value(
                encodeSyncCanonicalJson(<String, Object?>{
                  ..._budgetServerSnapshot(
                    id: _budgetRemoteId,
                    version: 1,
                    limitAmount: 400000,
                  ),
                  '_existing_entity_id': _budgetRemoteId,
                }),
              ),
              status: ConflictStatusValues.open,
              createdAt: _t0 + 10,
              updatedAt: _t0 + 10,
            ),
          );

      final outcome = await resolver.resolveKeepLocal(
        conflictId: conflictId,
        reviewedLocalRevision: 1,
        reviewedServerVersion: 1,
        nowMs: _t0 + 100,
        nextOperationId: () => _uuid(++nextId),
      );
      expect(outcome.targetEntityId, _budgetRemoteId);

      final claimed = (await outbox.claimNextEligibleOperation(
        nowMs: _t0 + 150,
        leaseDuration: _lease,
      ) as OutboxClaimed).operation;
      expect(claimed.entityId, _budgetRemoteId);
      expect(claimed.action, OutboxActionValues.update);
      expect(claimed.baseVersion, 1);
      expect(claimed.envelope.payload['limit_amount'], 275000);

      await outbox.recordAcceptedReceipt(
        claimed: claimed,
        receipt: SyncPushReceipt(
          protocolVersion: 1,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: claimed.operationId,
          entityType: SyncEntityTypeValues.budgets,
          entityId: _budgetRemoteId,
          payloadHash: claimed.payloadHash,
          serverVersion: 2,
          seq: 5,
          serverSnapshot: _budgetServerSnapshot(
            id: _budgetRemoteId,
            version: 2,
            limitAmount: 275000,
          ),
          existingEntityId: null,
          committedAtMs: _t0 + 200,
        ),
        nowMs: _t0 + 200,
      );

      final retiredDup = await (db.select(
        db.budgets,
      )..where((t) => t.id.equals(_budgetLocalId))).getSingle();
      expect(retiredDup.deletedAt, isNotNull);
      final updatedAuthoritative = await (db.select(
        db.budgets,
      )..where((t) => t.id.equals(_budgetRemoteId))).getSingle();
      expect(updatedAuthoritative.limitAmount, 275000);
      expect(updatedAuthoritative.version, 2);
      expect(
        (await resolver.getConflictById(conflictId))!.status,
        ConflictStatusValues.resolved,
      );
    });

    test('non-restorable wallet tombstone conflict denies keep_local and PullConflictEvidenceStore isolates owners', () async {
      // Non-restorable wallet deleted conflict
      final wOpId = _uuid(90);
      final wPayload = encodeSyncCanonicalJson(<String, Object?>{
        'id': _walletId,
        'name': 'Tunai edited',
        'type': WalletTypeValues.cash,
        'initial_balance': 500000,
        'opened_on': '2026-10-01',
        'icon_key': WalletIconKeyValues.cash,
        'color_key': ColorKeyValues.indigo,
        'archived_at': null,
        'deleted_at': null,
      });
      await (db.update(db.entitySyncState)..where(
            (t) =>
                t.entityType.equals(SyncEntityTypeValues.wallets) &
                t.entityId.equals(_walletId),
          ))
          .write(
            const EntitySyncStateCompanion(
              localRevision: Value(2),
              dirty: Value(true),
            ),
          );
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: wOpId,
              userId: _ownerA.userId,
              entityType: SyncEntityTypeValues.wallets,
              entityId: _walletId,
              action: OutboxActionValues.update,
              localRevision: 2,
              baseVersion: const Value(1),
              payload: wPayload,
              status: OutboxStatusValues.conflict,
              createdAt: _t0,
            ),
          );
      final wConflictId = _uuid(91);
      await db
          .into(db.syncConflicts)
          .insert(
            SyncConflictsCompanion.insert(
              id: wConflictId,
              userId: _ownerA.userId,
              operationId: wOpId,
              entityType: SyncEntityTypeValues.wallets,
              entityId: _walletId,
              reason: ConflictReasonValues.deleted,
              baseVersion: 1,
              serverVersion: 2,
              localRevision: 2,
              localPayload: wPayload,
              serverPayload: Value(
                encodeSyncCanonicalJson(<String, Object?>{
                  'id': _walletId,
                  'name': 'Tunai',
                  'type': WalletTypeValues.cash,
                  'initial_balance': 500000,
                  'opened_on': '2026-10-01',
                  'icon_key': WalletIconKeyValues.cash,
                  'color_key': ColorKeyValues.indigo,
                  'archived_at': null,
                  'created_at': _t0,
                  'updated_at': _t0 + 1000,
                  'deleted_at': _t0 + 1000,
                  'version': 2,
                }),
              ),
              status: ConflictStatusValues.open,
              createdAt: _t0 + 10,
              updatedAt: _t0 + 10,
            ),
          );

      await expectLater(
        resolver.resolveKeepLocal(
          conflictId: wConflictId,
          reviewedLocalRevision: 2,
          reviewedServerVersion: 2,
          nowMs: _t0 + 100,
          nextOperationId: () => _uuid(++nextId),
          confirmedTombstoneRestore: true,
        ),
        throwsA(isA<ConflictRestoreValidationFailure>()),
      );

      // Foreign / malformed conflict UUID returns null & throws ConflictNotFoundFailure
      expect(await resolver.getConflictById('not-a-uuid'), isNull);
      expect(await resolver.getConflictById(_uuid(999)), isNull);

      // PullConflictEvidenceStore ignores foreign owner_id files and .tmp files
      final tmpDir = await Directory.systemTemp.createTemp('cashflow_iso_');
      addTearDown(() async {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });
      final folder = Directory(
        '${_ownerA.resolveDatabaseFilePath(tmpDir)}.pull-conflicts',
      );
      await folder.create(recursive: true);
      await File('${folder.path}/1-2.json').writeAsString(
        encodeSyncCanonicalJson(<String, Object?>{
          'owner_id': _ownerB.userId,
          'cursor': 1,
          'high_water': 2,
          'entries': <Object?>[],
        }),
      );
      await File('${folder.path}/2-3.json.tmp').writeAsString('{}');
      final evStore = PullConflictEvidenceStore(
        db,
        evidenceDirectory: () async => tmpDir,
      );
      expect(await evStore.listEvidence(), isEmpty);
    });
  });
}
