import 'dart:async';
import 'dart:io';

import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/financial_queries.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/budgets/data/budget_repository.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/data/category_repository.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/outbox_store.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/features/synchronization/presentation/sync_center_screen.dart';
import 'package:cashflow/features/transactions/data/transaction_repository.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/wallets/data/wallet_repository.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_support.dart';
import '../auth/auth_fake_adapter.dart';

final class _FakePushTransport implements SyncPushTransport {
  _FakePushTransport(this._handler);

  final Future<SyncPushReceipt> Function(
    SyncOperationEnvelope envelope,
    SyncCancelToken cancelToken,
  )
  _handler;

  final List<SyncOperationEnvelope> sent = <SyncOperationEnvelope>[];

  @override
  Future<SyncPushReceipt> pushOperation({
    required SyncOperationEnvelope envelope,
    required SyncCancelToken cancelToken,
  }) {
    sent.add(envelope);
    return _handler(envelope, cancelToken);
  }
}

SyncPushReceipt _acceptedReceipt(
  SyncOperationEnvelope env, {
  required int serverVersion,
  required int seq,
  required int committedAtMs,
}) {
  return SyncPushReceipt(
    protocolVersion: kSyncProtocolVersion,
    outcome: SyncPushOutcome.accepted,
    reason: null,
    operationId: env.operationId,
    entityType: env.entityType,
    entityId: env.entityId,
    payloadHash: env.payloadHash,
    serverVersion: serverVersion,
    seq: seq,
    serverSnapshot: <String, Object?>{
      ...env.payload,
      'created_at': committedAtMs,
      'updated_at': committedAtMs,
      'version': serverVersion,
    },
    existingEntityId: null,
    committedAtMs: committedAtMs,
  );
}

void main() {
  final ownerA = OwnerIdentity.parse('11111111-1111-4111-8111-111111111111');
  final ownerB = OwnerIdentity.parse('22222222-2222-4222-8222-222222222222');

  group('M6A.4–M6A.6 Outbox Sealing, Dependency Ordering & Push Worker', () {
    test('enforces parent dependency ordering, immutable sealing, edit-during-send preservation, and sync_checkpoints.initialized=false', () async {
      final db = const InMemoryOwnerDatabaseFactory().open(ownerA);
      addTearDown(db.close);

      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final idGen = const UuidV4Generator();
      final writer = AtomicMutationWriter(db);
      final queries = FinancialQueryService(db);
      final wallets = DriftWalletRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: idGen,
      );
      final categories = DriftCategoryRepository(
        db: db,
        mutationWriter: writer,
        clock: clock,
        idGenerator: idGen,
      );
      final transactions = DriftTransactionRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: idGen,
      );

      final w = await wallets.createWallet(
        CreateWalletCommand(
          operationId: idGen.newUuid(),
          name: 'Tunai',
          type: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final c = await categories.createCategory(
        CreateCategoryCommand(
          operationId: idGen.newUuid(),
          name: 'Makan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final tx = await transactions.createTransaction(
        CreateTransactionCommand(
          operationId: idGen.newUuid(),
          walletId: w.id,
          categoryId: c.id,
          kind: TransactionKindValues.expense,
          amount: 35000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Soto awal',
        ),
      );

      // Transport intercepts wallet create and simulates a local edit to the
      // wallet WHILE its rev-1 create is in flight!
      var seq = 0;
      var editedDuringSend = false;
      final transport = _FakePushTransport((env, _) async {
        seq += 1;
        if (env.entityType == SyncEntityTypeValues.wallets &&
            env.action == OutboxActionValues.create &&
            !editedDuringSend) {
          editedDuringSend = true;
          await wallets.updateWallet(
            UpdateWalletCommand(
              operationId: idGen.newUuid(),
              walletId: w.id,
              expectedLocalRevision: 1,
              name: 'Tunai Edited In Flight',
              type: WalletTypeValues.cash,
              initialBalance: 500000,
              openedOn: JakartaDate.parse('2026-10-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
        }
        return _acceptedReceipt(
          env,
          serverVersion: env.baseVersion + 1,
          seq: seq,
          committedAtMs: clock.nowEpochMs(),
        );
      });

      final worker = SyncPushWorker(
        owner: ownerA,
        sessionGeneration: 1,
        store: OutboxStore(db),
        transport: transport,
        clock: clock,
        idGenerator: idGen,
        isSessionCurrent: (o, g) => o == ownerA && g == 1,
      );

      final report = await worker.runManualPushPass();
      expect(report.status, SyncPushPassStatus.completed);
      expect(report.acceptedCount, 4);

      final walletCreateIdx = transport.sent.indexWhere(
        (e) =>
            e.entityType == SyncEntityTypeValues.wallets &&
            e.action == OutboxActionValues.create,
      );
      final catCreateIdx = transport.sent.indexWhere(
        (e) => e.entityType == SyncEntityTypeValues.categories,
      );
      final txCreateIdx = transport.sent.indexWhere(
        (e) => e.entityType == SyncEntityTypeValues.transactions,
      );
      final walletUpdateIdx = transport.sent.indexWhere(
        (e) =>
            e.entityType == SyncEntityTypeValues.wallets &&
            e.action == OutboxActionValues.update,
      );
      expect(walletCreateIdx, lessThan(txCreateIdx));
      expect(catCreateIdx, lessThan(txCreateIdx));
      expect(walletCreateIdx, lessThan(walletUpdateIdx));

      // Successor wallet update resolved base_version=1 from acknowledged create.
      expect(transport.sent[walletUpdateIdx].baseVersion, 1);
      expect(transport.sent[walletUpdateIdx].localRevision, 2);

      // Newer local edit was NEVER overwritten by rev-1 acknowledgement.
      final savedWallet = await wallets.getWallet(w.id);
      expect(savedWallet!.name, 'Tunai Edited In Flight');
      expect(savedWallet.version, 2);
      expect(savedWallet.localRevision, 2);

      final savedTx = await transactions.getTransaction(tx.id);
      expect(savedTx!.version, 1);

      // Critical M6A invariant: sync_checkpoints.initialized MUST remain false.
      final summary = await OutboxStore(db).readSummary();
      expect(summary.totalPendingCount, 0);
      expect(summary.acknowledgedCount, 4);
      expect(summary.cloudBootstrapInitialized, isFalse);
      expect(summary.lastPushAtMs, isNotNull);
    });

    test('sync_owner_not_authorized pauses without retry, keeps sealed outbox intact, and resends the identical envelope after admin authorization', () async {
      final db = const InMemoryOwnerDatabaseFactory().open(ownerA);
      addTearDown(db.close);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final idGen = const UuidV4Generator();
      final writer = AtomicMutationWriter(db);
      final wallets = DriftWalletRepository(
        db: db,
        mutationWriter: writer,
        queryService: FinancialQueryService(db),
        clock: clock,
        idGenerator: idGen,
      );
      await wallets.createWallet(
        CreateWalletCommand(
          operationId: idGen.newUuid(),
          name: 'Tunai',
          type: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );

      var authorized = false;
      final transport = _FakePushTransport((env, _) async {
        if (!authorized) {
          return SyncPushReceipt(
            protocolVersion: kSyncProtocolVersion,
            outcome: SyncPushOutcome.rejected,
            reason: kSyncOwnerNotAuthorizedReason,
            operationId: env.operationId,
            entityType: env.entityType,
            entityId: env.entityId,
            payloadHash: env.payloadHash,
            serverVersion: 0,
            seq: null,
            serverSnapshot: null,
            existingEntityId: null,
            committedAtMs: null,
          );
        }
        return _acceptedReceipt(
          env,
          serverVersion: 1,
          seq: 1,
          committedAtMs: clock.nowEpochMs(),
        );
      });

      final store = OutboxStore(db);
      final worker = SyncPushWorker(
        owner: ownerA,
        sessionGeneration: 1,
        store: store,
        transport: transport,
        clock: clock,
        idGenerator: idGen,
        isSessionCurrent: (o, g) => o == ownerA && g == 1,
      );

      final denied = await worker.runManualPushPass();
      expect(denied.status, SyncPushPassStatus.pausedServerUnauthorized);
      expect(transport.sent, hasLength(1));

      final rowsDenied = await db.select(db.syncOutbox).get();
      expect(rowsDenied, hasLength(1));
      expect(rowsDenied.single.status, OutboxStatusValues.ready);
      expect(rowsDenied.single.lastErrorCode, kSyncOwnerNotAuthorizedReason);
      expect(await store.listRejectedOperations(), isEmpty);
      final deniedSummary = await store.readSummary();
      expect(deniedSummary.hasServerAuthorizationDenial, isTrue);
      expect(deniedSummary.totalPendingCount, 1);
      expect(deniedSummary.cloudBootstrapInitialized, isFalse);

      // Local financial data is untouched.
      expect(await db.select(db.wallets).get(), hasLength(1));

      // Admin authorizes the owner; manual retry resends the sealed envelope.
      authorized = true;
      final retry = await worker.runManualPushPass();
      expect(retry.status, SyncPushPassStatus.completed);
      expect(retry.acceptedCount, 1);
      expect(transport.sent, hasLength(2));
      expect(transport.sent[1].operationId, transport.sent[0].operationId);
      expect(transport.sent[1].payloadHash, transport.sent[0].payloadHash);
      expect((await store.readSummary()).totalPendingCount, 0);
    });

    test('file-backed SQLite recovers abandoned sending lease after process restart keeping exact sealed operation_id, base_version, and payload_hash', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m6a_restart_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final factory = FileOwnerDatabaseFactory(tempDir);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final idGen = const UuidV4Generator();

      // Session 1: Create wallet, claim + seal it, then simulate process death while `sending`.
      final db1 = factory.open(ownerA);
      final writer1 = AtomicMutationWriter(db1);
      final queries1 = FinancialQueryService(db1);
      final wallets1 = DriftWalletRepository(
        db: db1,
        mutationWriter: writer1,
        queryService: queries1,
        clock: clock,
        idGenerator: idGen,
      );
      await wallets1.createWallet(
        CreateWalletCommand(
          operationId: idGen.newUuid(),
          name: 'Dompet Restart',
          type: WalletTypeValues.cash,
          initialBalance: 123000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );

      final store1 = OutboxStore(db1);
      final claimed1 = await store1.claimNextEligibleOperation(
        nowMs: clock.nowEpochMs(),
        leaseDuration: const Duration(seconds: 45),
      ) as OutboxClaimed;
      final originalOp = claimed1.operation;
      await db1.close();

      // Session 2 (cold restart): reopen file-backed DB and run worker.
      final db2 = factory.open(ownerA);
      addTearDown(db2.close);
      final transport = _FakePushTransport((env, _) async {
        return _acceptedReceipt(
          env,
          serverVersion: 1,
          seq: 1,
          committedAtMs: clock.nowEpochMs() + 5000,
        );
      });
      final worker2 = SyncPushWorker(
        owner: ownerA,
        sessionGeneration: 2,
        store: OutboxStore(db2),
        transport: transport,
        clock: FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30, 5)),
        idGenerator: idGen,
        isSessionCurrent: (o, g) => o == ownerA && g == 2,
      );

      final report = await worker2.runManualPushPass();
      expect(report.status, SyncPushPassStatus.completed);
      expect(report.recoveredLeaseCount, 1);
      expect(report.acceptedCount, 1);
      expect(transport.sent, hasLength(1));
      expect(transport.sent.single.operationId, originalOp.operationId);
      expect(transport.sent.single.baseVersion, originalOp.baseVersion);
      expect(transport.sent.single.payloadHash, originalOp.payloadHash);
    });

    test('durable conflict and rejection block dependents while independent entities still push cleanly', () async {
      final db = const InMemoryOwnerDatabaseFactory().open(ownerA);
      addTearDown(db.close);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final idGen = const UuidV4Generator();
      final writer = AtomicMutationWriter(db);
      final queries = FinancialQueryService(db);
      final wallets = DriftWalletRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: idGen,
      );
      final categories = DriftCategoryRepository(
        db: db,
        mutationWriter: writer,
        clock: clock,
        idGenerator: idGen,
      );
      final budgets = DriftBudgetRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: idGen,
      );

      final wConflict = await wallets.createWallet(
        CreateWalletCommand(
          operationId: idGen.newUuid(),
          name: 'Dompet Konflik',
          type: WalletTypeValues.cash,
          initialBalance: 100000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      await wallets.updateWallet(
        UpdateWalletCommand(
          operationId: idGen.newUuid(),
          walletId: wConflict.id,
          expectedLocalRevision: 1,
          name: 'Dependent Update',
          type: WalletTypeValues.cash,
          initialBalance: 100000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final catOk = await categories.createCategory(
        CreateCategoryCommand(
          operationId: idGen.newUuid(),
          name: 'Makan Independen',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final budgetRejected = await budgets.createBudget(
        CreateBudgetCommand(
          operationId: idGen.newUuid(),
          categoryId: catOk.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 300000,
        ),
      );

      final transport = _FakePushTransport((env, _) async {
        if (env.entityId == wConflict.id) {
          return SyncPushReceipt(
            protocolVersion: 1,
            outcome: SyncPushOutcome.conflict,
            reason: ConflictReasonValues.version,
            operationId: env.operationId,
            entityType: env.entityType,
            entityId: env.entityId,
            payloadHash: env.payloadHash,
            serverVersion: 3,
            seq: null,
            serverSnapshot: <String, Object?>{
              ...env.payload,
              'name': 'Server Version',
              'version': 3,
            },
            existingEntityId: null,
            committedAtMs: clock.nowEpochMs(),
          );
        }
        if (env.entityId == budgetRejected.id) {
          return SyncPushReceipt(
            protocolVersion: 1,
            outcome: SyncPushOutcome.rejected,
            reason: 'budget_requires_expense_category',
            operationId: env.operationId,
            entityType: env.entityType,
            entityId: env.entityId,
            payloadHash: env.payloadHash,
            serverVersion: 0,
            seq: null,
            serverSnapshot: null,
            existingEntityId: null,
            committedAtMs: clock.nowEpochMs(),
          );
        }
        return _acceptedReceipt(
          env,
          serverVersion: 1,
          seq: 1,
          committedAtMs: clock.nowEpochMs(),
        );
      });

      final worker = SyncPushWorker(
        owner: ownerA,
        sessionGeneration: 1,
        store: OutboxStore(db),
        transport: transport,
        clock: clock,
        idGenerator: idGen,
        isSessionCurrent: (o, g) => o == ownerA && g == 1,
      );

      final report = await worker.runManualPushPass();
      expect(report.status, SyncPushPassStatus.completedWithBlockedWork);
      expect(report.acceptedCount, 1);
      expect(report.conflictCount, 1);
      expect(report.rejectedCount, 1);

      final store = OutboxStore(db);
      final summary = await store.readSummary();
      expect(summary.acknowledgedCount, 1);
      expect(summary.conflictCount, 1);
      expect(summary.rejectedCount, 1);
      expect(summary.waitingCount, 1);
      expect(summary.openConflictCount, 1);

      expect(
        transport.sent.where(
          (e) =>
              e.entityId == wConflict.id &&
              e.action == OutboxActionValues.update,
        ),
        isEmpty,
      );
    });

    test(
      'detects dependency cycle in outbox and fails closed without sending',
      () async {
        final db = const InMemoryOwnerDatabaseFactory().open(ownerA);
        addTearDown(db.close);
        final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
        final idGen = const UuidV4Generator();
        final writer = AtomicMutationWriter(db);
        final queries = FinancialQueryService(db);
        final wallets = DriftWalletRepository(
          db: db,
          mutationWriter: writer,
          queryService: queries,
          clock: clock,
          idGenerator: idGen,
        );

        final op1 = idGen.newUuid();
        final op2 = idGen.newUuid();
        await wallets.createWallet(
          CreateWalletCommand(
            operationId: op1,
            name: 'W1',
            type: WalletTypeValues.cash,
            initialBalance: 0,
            openedOn: JakartaDate.parse('2026-10-01'),
            iconKey: WalletIconKeyValues.cash,
            colorKey: ColorKeyValues.indigo,
          ),
        );
        await wallets.createWallet(
          CreateWalletCommand(
            operationId: op2,
            name: 'W2',
            type: WalletTypeValues.bank,
            initialBalance: 0,
            openedOn: JakartaDate.parse('2026-10-01'),
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.green,
          ),
        );

        await db
            .into(db.outboxDependencies)
            .insert(
              OutboxDependenciesCompanion.insert(
                userId: ownerA.userId,
                operationId: op1,
                dependsOnOperationId: op2,
              ),
            );
        await db
            .into(db.outboxDependencies)
            .insert(
              OutboxDependenciesCompanion.insert(
                userId: ownerA.userId,
                operationId: op2,
                dependsOnOperationId: op1,
              ),
            );

        final transport = _FakePushTransport((env, _) async {
          fail('Cyclic outbox must never invoke transport');
        });
        final worker = SyncPushWorker(
          owner: ownerA,
          sessionGeneration: 1,
          store: OutboxStore(db),
          transport: transport,
          clock: clock,
          idGenerator: idGen,
          isSessionCurrent: (o, g) => o == ownerA && g == 1,
        );

        final report = await worker.runManualPushPass();
        expect(report.status, SyncPushPassStatus.pausedProtocolError);
        expect(transport.sent, isEmpty);
      },
    );

    test('bounded transport timeout aborts blackholed HTTP socket, persists backoff retry, and respects 429 Retry-After', () async {
      final previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previousHttpOverrides);

      final blackhole = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => blackhole.close(force: true));
      var mode = 'blackhole';
      final heldRequests = <HttpRequest>[];
      blackhole.listen((req) async {
        if (mode == 'blackhole') {
          heldRequests.add(req);
        } else if (mode == 'rate_limit') {
          req.response.statusCode = HttpStatus.tooManyRequests;
          req.response.headers.set(HttpHeaders.retryAfterHeader, '15');
          req.response.write('{"message":"rate limited"}');
          await req.response.close();
        }
      });

      final db = const InMemoryOwnerDatabaseFactory().open(ownerA);
      addTearDown(db.close);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final idGen = const UuidV4Generator();
      final wallets = DriftWalletRepository(
        db: db,
        mutationWriter: AtomicMutationWriter(db),
        queryService: FinancialQueryService(db),
        clock: clock,
        idGenerator: idGen,
      );
      await wallets.createWallet(
        CreateWalletCommand(
          operationId: idGen.newUuid(),
          name: 'Timeout Wallet',
          type: WalletTypeValues.cash,
          initialBalance: 10000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );

      final transport = SupabaseSyncPushTransport(
        config: SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: Uri.parse('http://127.0.0.1:${blackhole.port}'),
          publishableKey: 'sb_publishable_local_test_key_123456789012345',
          authCallbackUri: cashFlowAuthCallbackUri,
        ),
        readAccessToken: (o) => OwnerAccessTokenSnapshot(
          owner: o,
          accessToken: 'synthetic-local-jwt',
          sessionGeneration: 1,
        ),
        requestTimeout: const Duration(milliseconds: 250),
      );

      final worker = SyncPushWorker(
        owner: ownerA,
        sessionGeneration: 1,
        store: OutboxStore(db),
        transport: transport,
        clock: clock,
        idGenerator: idGen,
        backoffCalculator: SyncBackoffCalculator(nextRandomDouble: () => 1.0),
        isSessionCurrent: (o, g) => o == ownerA && g == 1,
      );

      final sw = Stopwatch()..start();
      final report1 = await worker.runManualPushPass();
      sw.stop();
      expect(report1.status, SyncPushPassStatus.pausedRetriableError);
      expect(sw.elapsedMilliseconds, lessThan(2000));
      expect(report1.nextRetryAtMs, clock.nowEpochMs() + 2000);

      mode = 'rate_limit';
      final report2 = await worker.runManualPushPass(
        scheduleImmediateRetry: true,
      );
      expect(report2.status, SyncPushPassStatus.pausedRetriableError);
      expect(report2.nextRetryAtMs, clock.nowEpochMs() + 15000);

      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(1));
      expect(outboxRows.single.attemptCount, 2);
      expect(outboxRows.single.status, OutboxStatusValues.retry);
      expect(outboxRows.single.sealedAt, isNotNull);
      expect(outboxRows.single.payloadHash, isNotNull);
    });

    test('logout & account switch cancels active push worker before DB closure and rejects stale response', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final fakeAuth = FakeAuthAdapter();
      fakeAuth.seedAccount(
        userId: ownerA.userId,
        email: 'owner-a@example.test',
        password: 'Password123!',
      );
      fakeAuth.seedAccount(
        userId: ownerB.userId,
        email: 'owner-b@example.test',
        password: 'Password123!',
      );
      final secureStore = InMemorySecureKeyValueStore();
      final barrier = MemoryAuthTerminationBarrier();
      final dbFactory = const InMemoryOwnerDatabaseFactory();

      final inFlightStarted = Completer<void>();
      final releaseLateResponse = Completer<void>();
      var cancelObserved = false;

      final hangingTransport = _FakePushTransport((env, cancelToken) async {
        cancelToken.addListener(() {
          cancelObserved = true;
        });
        if (!inFlightStarted.isCompleted) {
          inFlightStarted.complete();
        }
        await releaseLateResponse.future;
        return _acceptedReceipt(
          env,
          serverVersion: 1,
          seq: 1,
          committedAtMs: DateTime.utc(
            2026,
            11,
            24,
            5,
            30,
          ).millisecondsSinceEpoch,
        );
      });

      final container = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          supabaseConfigProvider.overrideWithValue(
            SupabaseConfigReady(
              SupabaseClientConfig(
                environment: CashFlowEnvironment.local,
                url: Uri.parse('http://127.0.0.1:54321'),
                publishableKey: 'sb_publishable_local_test_key_123456789012345',
                authCallbackUri: cashFlowAuthCallbackUri,
              ),
            ),
          ),
          syncPushPolicyProvider.overrideWithValue(
            const SyncPushPolicy(enableLocalPush: true),
          ),
          authTerminationBarrierProvider.overrideWithValue(barrier),
          secureKeyValueStoreProvider.overrideWithValue(secureStore),
          authAdapterOverrideProvider.overrideWithValue(fakeAuth),
          ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
          syncPushTransportOverrideProvider.overrideWithValue(hangingTransport),
        ],
      );
      addTearDown(container.dispose);

      final authCtrl = container.read(authControllerProvider.notifier);
      await authCtrl.bootstrap();
      await authCtrl.signIn(
        email: 'owner-a@example.test',
        password: 'Password123!',
      );

      final walletRepo = container.read(walletRepositoryProvider);
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: const UuidV4Generator().newUuid(),
          name: 'Owner A Wallet',
          type: WalletTypeValues.cash,
          initialBalance: 50000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );

      final pushFuture = container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      await inFlightStarted.future;

      final signOutFuture = authCtrl.signOut();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cancelObserved, isTrue);

      releaseLateResponse.complete();
      final report = await pushFuture;
      final signOutResult = await signOutFuture;

      expect(report.status, SyncPushPassStatus.cancelled);
      expect(signOutResult.localCleared, isTrue);
      expect(container.read(activeOwnerIdentityProvider), isNull);

      await authCtrl.signIn(
        email: 'owner-b@example.test',
        password: 'Password123!',
      );
      final ownerBWallets = await container
          .read(walletRepositoryProvider)
          .watchWallets()
          .first;
      expect(ownerBWallets, isEmpty);
    });

    test('same-owner logout -> re-login creates fresh worker on new DB handle, recovery blocks push, and duplicate pushNow serializes', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final fakeAuth = FakeAuthAdapter();
      fakeAuth.seedAccount(
        userId: ownerA.userId,
        email: 'owner-a@example.test',
        password: 'Password123!',
      );
      final secureStore = InMemorySecureKeyValueStore();
      final barrier = MemoryAuthTerminationBarrier();
      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m6a_relogin_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbFactory = FileOwnerDatabaseFactory(tempDir);

      var rpcCalls = 0;
      final gate = Completer<void>();
      var gateEnabled = false;
      final transport = _FakePushTransport((env, _) async {
        rpcCalls++;
        if (gateEnabled) {
          await gate.future;
        }
        return _acceptedReceipt(
          env,
          serverVersion: env.baseVersion + 1,
          seq: rpcCalls,
          committedAtMs: DateTime.utc(
            2026,
            11,
            24,
            5,
            30,
          ).millisecondsSinceEpoch,
        );
      });

      final container = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          supabaseConfigProvider.overrideWithValue(
            SupabaseConfigReady(
              SupabaseClientConfig(
                environment: CashFlowEnvironment.local,
                url: Uri.parse('http://127.0.0.1:54321'),
                publishableKey: 'sb_publishable_local_test_key_123456789012345',
                authCallbackUri: cashFlowAuthCallbackUri,
              ),
            ),
          ),
          syncPushPolicyProvider.overrideWithValue(
            const SyncPushPolicy(enableLocalPush: true),
          ),
          authTerminationBarrierProvider.overrideWithValue(barrier),
          secureKeyValueStoreProvider.overrideWithValue(secureStore),
          authAdapterOverrideProvider.overrideWithValue(fakeAuth),
          ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
          syncPushTransportOverrideProvider.overrideWithValue(transport),
        ],
      );
      addTearDown(container.dispose);

      final authCtrl = container.read(authControllerProvider.notifier);
      await authCtrl.bootstrap();
      await authCtrl.signIn(
        email: 'owner-a@example.test',
        password: 'Password123!',
      );
      final sub = container.listen(
        syncCenterControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      // 1. First session push + concurrent duplicate pushNow() serialization
      final idGen = const UuidV4Generator();
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: idGen.newUuid(),
              name: 'Dompet Sesi 1',
              type: WalletTypeValues.cash,
              initialBalance: 100000,
              openedOn: JakartaDate.parse('2026-10-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );

      gateEnabled = true;
      final f1 = container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      final f2 = container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      gate.complete();
      final reports = await Future.wait([f1, f2]);
      expect(reports[0].status, SyncPushPassStatus.completed);
      expect(reports[1].status, SyncPushPassStatus.completed);
      expect(rpcCalls, 1);

      // 2. Logout & same-owner re-login opens fresh SQLite handle + fresh worker
      gateEnabled = false;
      final signOutRes = await authCtrl.signOut();
      expect(signOutRes.localCleared, isTrue);
      await authCtrl.signIn(
        email: 'owner-a@example.test',
        password: 'Password123!',
      );

      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: idGen.newUuid(),
              name: 'Dompet Sesi 2',
              type: WalletTypeValues.bank,
              initialBalance: 250000,
              openedOn: JakartaDate.parse('2026-10-01'),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.green,
            ),
          );

      final reloginReport = await container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      expect(reloginReport.status, SyncPushPassStatus.completed);
      expect(reloginReport.acceptedCount, 1);
      expect(rpcCalls, 2);

      // 3. Recovery session denies manual push
      await authCtrl.signOut();
      await authCtrl.requestPasswordRecovery(email: 'owner-a@example.test');
      final recoveryDecision = container.read(syncPushAuthorizationProvider);
      expect(recoveryDecision.isAuthorized, isFalse);
      final recoveryReport = await container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      expect(recoveryReport.status, SyncPushPassStatus.deniedByPolicy);
      expect(rpcCalls, 2);
    });
  });

  group('M6A Honest SyncCenterScreen UI & Accessibility', () {
    testWidgets(
      'SyncCenterScreen renders honestly in light/dark mode at 360dp and 200% text scale, never shows Tersinkron, and hides push button when disabled',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        for (final dark in [false, true]) {
          for (final textScale in [1.0, 2.0]) {
            await tester.binding.setSurfaceSize(const Size(360, 780));
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  appBuildModeProvider.overrideWithValue(AppBuildMode.release),
                  syncPushPolicyProvider.overrideWithValue(
                    const SyncPushPolicy(enableLocalPush: true),
                  ),
                  authTerminationBarrierProvider.overrideWithValue(
                    MemoryAuthTerminationBarrier(),
                  ),
                  secureKeyValueStoreProvider.overrideWithValue(
                    InMemorySecureKeyValueStore(),
                  ),
                  authAdapterOverrideProvider.overrideWithValue(
                    FakeAuthAdapter(),
                  ),
                  ownerDatabaseProvider.overrideWithValue(null),
                ],
                child: MaterialApp(
                  theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(textScale)),
                    child: CashFlowFeedbackHost(owner: null, child: child!),
                  ),
                  home: const SyncCenterScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Pusat sinkronisasi'), findsOneWidget);
            expect(find.text('Lokal — tersimpan di perangkat'), findsOneWidget);
            expect(find.text('Tersinkron'), findsNothing);
            expect(find.text('Unggah perubahan ke server'), findsNothing);
            expect(tester.takeException(), isNull);
          }
        }
        await tester.binding.setSurfaceSize(null);
      },
    );
  });
}
