import 'dart:convert';
import 'dart:io';

import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/financial_queries.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_crypto.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/budgets/data/budget_repository.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/data/category_repository.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/data/profile_repository.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/conflict_resolution_store.dart';
import 'package:cashflow/features/synchronization/data/outbox_store.dart';
import 'package:cashflow/features/synchronization/data/pull_store.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/features/transactions/data/transaction_repository.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final String? _localSupabaseUrl =
    Platform.environment['CASHFLOW_LOCAL_SUPABASE_URL'];
final String? _localPublishableKey =
    Platform.environment['CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY'];
final String? _localMailpitUrl =
    Platform.environment['CASHFLOW_LOCAL_MAILPIT_URL'];

bool get _hasLocalEnv =>
    _localSupabaseUrl != null &&
    _localSupabaseUrl!.isNotEmpty &&
    _localPublishableKey != null &&
    _localPublishableKey!.isNotEmpty &&
    _localMailpitUrl != null &&
    _localMailpitUrl!.isNotEmpty;

Future<String> _waitForMailpitOtp({
  required Uri mailpitBase,
  required String recipientEmail,
}) async {
  final client = HttpClient();
  try {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (DateTime.now().isBefore(deadline)) {
      final listReq = await client.getUrl(
        mailpitBase.resolve('/api/v1/messages'),
      );
      final listRes = await listReq.close();
      final body = await utf8.decodeStream(listRes);
      final json = jsonDecode(body) as Map<String, dynamic>;
      final messages = (json['messages'] as List<dynamic>? ?? const <dynamic>[])
          .cast<Map<String, dynamic>>();
      for (final msg in messages) {
        final toList = (msg['To'] as List<dynamic>? ?? const <dynamic>[])
            .cast<Map<String, dynamic>>();
        final matches = toList.any(
          (entry) =>
              (entry['Address'] as String? ?? '').toLowerCase() ==
              recipientEmail.toLowerCase(),
        );
        if (!matches) continue;
        final id = msg['ID'] as String? ?? '';
        final detailReq = await client.getUrl(
          mailpitBase.resolve('/api/v1/message/$id'),
        );
        final detailRes = await detailReq.close();
        final detailBody = await utf8.decodeStream(detailRes);
        final detailJson = jsonDecode(detailBody) as Map<String, dynamic>;
        final text = '${detailJson['Text'] ?? ''}\n${detailJson['HTML'] ?? ''}';
        final match = RegExp(r'\b(\d{6})\b').firstMatch(text);
        if (match != null) return match.group(1)!;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError('Timed out waiting for Mailpit OTP for $recipientEmail.');
  } finally {
    client.close(force: true);
  }
}

String _adminSql(String sql) {
  final result = Process.runSync('docker', <String>[
    'exec',
    '-i',
    'supabase_db_cashflow',
    'psql',
    '-U',
    'postgres',
    '-v',
    'ON_ERROR_STOP=1',
    '-At',
    '-c',
    sql,
  ]);
  if (result.exitCode != 0) {
    throw StateError('Local admin SQL fixture failed: ${result.stderr}');
  }
  return (result.stdout as String).trim();
}

final class _LiveClientHarness {
  _LiveClientHarness({
    required this.owner,
    required this.db,
    required this.evidenceDir,
    required this.adapter,
    required this.transport,
    required this.worker,
    required this.clock,
    required this.idGen,
  });

  final OwnerIdentity owner;
  final AppDatabase db;
  final Directory evidenceDir;
  final SupabaseAuthAdapter adapter;
  final SupabaseSyncPushTransport transport;
  final SyncPushWorker worker;
  final FixedCashFlowClock clock;
  final UuidV4Generator idGen;

  OutboxStore get outbox => OutboxStore(db);
  ConflictResolutionStore get conflicts => ConflictResolutionStore(db);
  PullConflictEvidenceStore get pullEvidence =>
      PullConflictEvidenceStore(db, evidenceDirectory: () async => evidenceDir);
  FinancialQueryService get queries => FinancialQueryService(db);
  DriftProfileRepository get profiles => DriftProfileRepository(
    db: db,
    mutationWriter: AtomicMutationWriter(db),
    clock: clock,
    idGenerator: idGen,
  );
  DriftCategoryRepository get categories => DriftCategoryRepository(
    db: db,
    mutationWriter: AtomicMutationWriter(db),
    clock: clock,
    idGenerator: idGen,
  );
  DriftTransactionRepository get transactions => DriftTransactionRepository(
    db: db,
    mutationWriter: AtomicMutationWriter(db),
    queryService: queries,
    clock: clock,
    idGenerator: idGen,
  );
  DriftBudgetRepository get budgets => DriftBudgetRepository(
    db: db,
    mutationWriter: AtomicMutationWriter(db),
    queryService: queries,
    clock: clock,
    idGenerator: idGen,
  );

  Future<void> dispose() async {
    await worker.cancelAndWait();
    await db.close();
    adapter.dispose();
  }
}

SupabaseAuthAdapter _isolatedAdapter(SupabaseClientConfig config) =>
    SupabaseAuthAdapter.isolated(
      config: config,
      secureStore: InMemorySecureKeyValueStore(),
      callbackValidator: AuthCallbackValidator(
        expectedCallbackUri: cashFlowAuthCallbackUri,
        hasPendingAuthContext: () => false,
      ),
      autoRefreshToken: false,
    );

_LiveClientHarness _openClient({
  required OwnerIdentity owner,
  required Directory rootDir,
  required SupabaseClientConfig config,
  required SupabaseAuthAdapter adapter,
  required FixedCashFlowClock clock,
  required UuidV4Generator idGen,
}) {
  final db = FileOwnerDatabaseFactory(rootDir).open(owner);
  final transport = SupabaseSyncPushTransport(
    config: config,
    readAccessToken: adapter.readActiveAccessTokenForOwner,
  );
  final worker = SyncPushWorker(
    owner: owner,
    sessionGeneration: 1,
    store: OutboxStore(db),
    transport: transport,
    pullTransport: transport,
    pullStore: PullStore(
      db,
      nextConflictId: idGen.newUuid,
      evidenceDirectory: () async => rootDir,
    ),
    clock: clock,
    idGenerator: idGen,
    isSessionCurrent: (o, g) => o == owner && g == 1,
  );
  return _LiveClientHarness(
    owner: owner,
    db: db,
    evidenceDir: rootDir,
    adapter: adapter,
    transport: transport,
    worker: worker,
    clock: clock,
    idGen: idGen,
  );
}

void main() {
  test(
    'Real M6C two-client conflict E2E: keep_local, accept_remote (zero counter/journal bump), tombstone restore (tx & budget), distinct-ID unique budget collision, and cross-owner isolation',
    () async {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previousOverrides);

      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final supabaseBase = Uri.parse(_localSupabaseUrl!);
      final mailpitBase = Uri.parse(_localMailpitUrl!);
      final publishableKey = _localPublishableKey!;
      expect(
        supabaseBase.host == '127.0.0.1' || supabaseBase.host == 'localhost',
        isTrue,
        reason: 'Live M6C E2E must target disposable localhost Supabase only.',
      );

      final rootTmp = await Directory.systemTemp.createTemp(
        'cashflow_m6c_two_client_e2e_',
      );
      addTearDown(() async {
        if (rootTmp.existsSync()) {
          await rootTmp.delete(recursive: true);
        }
      });
      final dirA = await Directory('${rootTmp.path}/client_a').create();
      final dirB = await Directory('${rootTmp.path}/client_b').create();
      final dirOwnerB = await Directory('${rootTmp.path}/owner_b').create();

      final config = SupabaseClientConfig(
        environment: CashFlowEnvironment.local,
        url: supabaseBase,
        publishableKey: publishableKey,
        authCallbackUri: cashFlowAuthCallbackUri,
      );
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final idGen = const UuidV4Generator();
      final tag = DateTime.now().microsecondsSinceEpoch;

      // Register & verify Owner A via real GoTrue + Mailpit
      final emailA = 'm6c-e2e-a-$tag@example.test';
      const passwordA = 'CashFlowM6C!2026';
      final adapterA = _isolatedAdapter(config);
      final regA = await adapterA.signUp(email: emailA, password: passwordA);
      expect(regA.requiresEmailVerification, isTrue);
      final otpA = await _waitForMailpitOtp(
        mailpitBase: mailpitBase,
        recipientEmail: emailA,
      );
      final sessionA = await adapterA.verifySignUpOtp(
        email: emailA,
        token: otpA,
      );
      final ownerA = sessionA.user.owner;

      // Authorize Owner A via admin allowlist helper
      _adminSql(
        "SELECT cashflow_sync.authorize_sync_owner('${ownerA.userId}'::uuid, 'M6C live E2E Owner A');",
      );

      // Sign in second independent client (Client B) for Owner A
      final adapterB = _isolatedAdapter(config);
      final sessionB = await adapterB.signInWithPassword(
        email: emailA,
        password: passwordA,
      );
      expect(sessionB.user.owner, ownerA);

      final clientA = _openClient(
        owner: ownerA,
        rootDir: dirA,
        config: config,
        adapter: adapterA,
        clock: clock,
        idGen: idGen,
      );
      addTearDown(clientA.dispose);
      final clientB = _openClient(
        owner: ownerA,
        rootDir: dirB,
        config: config,
        adapter: adapterB,
        clock: clock,
        idGen: idGen,
      );
      addTearDown(clientB.dispose);

      // Seed baseline ledger on Client A and sync to cloud + replay onto Client B
      final onboarding = await clientA.profiles.completeInitialOnboarding(
        CompleteInitialOnboardingCommand(
          profileOperationId: idGen.newUuid(),
          walletOperationId: idGen.newUuid(),
          displayName: 'Budi M6C',
          walletName: 'Tunai',
          walletType: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate.parse('2026-10-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final walletId = onboarding.wallet.id;
      final foodCat = await clientA.categories.createCategory(
        CreateCategoryCommand(
          operationId: idGen.newUuid(),
          name: 'Makan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final baseTx = await clientA.transactions.createTransaction(
        CreateTransactionCommand(
          operationId: idGen.newUuid(),
          walletId: walletId,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 35000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Makan siang',
        ),
      );
      final baseBudget = await clientA.budgets.createBudget(
        CreateBudgetCommand(
          operationId: idGen.newUuid(),
          categoryId: foodCat.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 300000,
        ),
      );

      // Bootstrap Client A's checkpoint (empty cloud -> initialized) then push 5 ops + pull
      final bootA = await clientA.worker.runManualPushPass(bootstrap: true);
      expect(
        bootA.status,
        SyncPushPassStatus.completed,
        reason: bootA.lastErrorMessage,
      );
      final initPushA = await clientA.worker.runManualPushPass();
      expect(
        initPushA.status,
        SyncPushPassStatus.completed,
        reason: initPushA.lastErrorMessage,
      );
      expect(initPushA.acceptedCount, 5);

      // Replay empty Client B from cloud
      final bootB = await clientB.worker.runManualPushPass(bootstrap: true);
      expect(
        bootB.status,
        SyncPushPassStatus.completed,
        reason: bootB.lastErrorMessage,
      );
      expect(await clientA.queries.getTotalBalance(), 465000);
      expect(await clientB.queries.getTotalBalance(), 465000);

      // =====================================================================
      // SCENARIO 1: Concurrent edit version conflict -> keep_local
      // =====================================================================
      final txA1 = (await clientA.transactions.getTransaction(baseTx.id))!;
      await clientA.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: idGen.newUuid(),
          transactionId: baseTx.id,
          expectedLocalRevision: txA1.localRevision,
          walletId: walletId,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 40000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Makan siang A',
        ),
      );
      final pushA1 = await clientA.worker.runManualPushPass();
      expect(pushA1.status, SyncPushPassStatus.completed);
      expect(pushA1.acceptedCount, 1);

      // Client B edits offline at base_version=1 and pushes -> conflict('version')
      final txB1 = (await clientB.transactions.getTransaction(baseTx.id))!;
      await clientB.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: idGen.newUuid(),
          transactionId: baseTx.id,
          expectedLocalRevision: txB1.localRevision,
          walletId: walletId,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 45000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Makan siang B',
        ),
      );
      final pushB1 = await clientB.worker.runManualPushPass();
      expect(pushB1.status, SyncPushPassStatus.completedWithBlockedWork);
      expect(pushB1.conflictCount, 1);

      final s1Conflicts = await clientB.conflicts.listActiveConflicts();
      expect(s1Conflicts, hasLength(1));
      final s1Conflict = s1Conflicts.single;
      expect(s1Conflict.reason, ConflictReasonValues.version);
      expect(s1Conflict.status, ConflictStatusValues.open);
      expect(s1Conflict.serverVersion, 2);

      // Resolve via keep_local -> resolution_pending -> push v2 -> v3
      final s1Outcome = await clientB.conflicts.resolveKeepLocal(
        conflictId: s1Conflict.id,
        reviewedLocalRevision: s1Conflict.localRevision,
        reviewedServerVersion: s1Conflict.serverVersion,
        nowMs: clock.nowEpochMs() + 1000,
        nextOperationId: idGen.newUuid,
      );
      expect(s1Outcome.choice, ConflictResolutionChoice.keepLocal);
      expect(
        (await clientB.conflicts.getConflictById(s1Conflict.id))!.status,
        ConflictStatusValues.resolutionPending,
      );

      final pushB1Resolve = await clientB.worker.runManualPushPass();
      expect(
        pushB1Resolve.status,
        SyncPushPassStatus.completed,
        reason: pushB1Resolve.lastErrorMessage,
      );
      expect(pushB1Resolve.acceptedCount, 1);
      expect(
        (await clientB.conflicts.getConflictById(s1Conflict.id))!.status,
        ConflictStatusValues.resolved,
      );
      final summaryB1 = await clientB.outbox.readSummary();
      expect(summaryB1.totalPendingCount, 0);
      expect(summaryB1.activeConflictCount, 0);

      // Client A pulls incrementally and converges identically on v3 / Rp45.000
      final pullA1 = await clientA.worker.runManualPushPass();
      expect(pullA1.status, SyncPushPassStatus.completed);
      final txAAfterS1 = (await clientA.transactions.getTransaction(
        baseTx.id,
      ))!;
      final txBAfterS1 = (await clientB.transactions.getTransaction(
        baseTx.id,
      ))!;
      expect(txAAfterS1.amount, 45000);
      expect(txAAfterS1.note, 'Makan siang B');
      expect(txAAfterS1.version, 3);
      expect(txBAfterS1.amount, 45000);
      expect(txBAfterS1.version, 3);
      expect(await clientA.queries.getTotalBalance(), 455000);
      expect(await clientB.queries.getTotalBalance(), 455000);

      // =====================================================================
      // SCENARIO 2: Concurrent edit version conflict -> accept_remote
      // (verifying ZERO extra server counter/journal bump!)
      // =====================================================================
      await clientA.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: idGen.newUuid(),
          transactionId: baseTx.id,
          expectedLocalRevision: txAAfterS1.localRevision,
          walletId: walletId,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 50000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Makan siang A v4',
        ),
      );
      final pushA2 = await clientA.worker.runManualPushPass();
      expect(pushA2.status, SyncPushPassStatus.completed);
      expect(pushA2.acceptedCount, 1);

      final seqBeforeAccept = int.parse(
        _adminSql(
          "SELECT last_seq FROM public.sync_counters WHERE user_id = '${ownerA.userId}'::uuid;",
        ),
      );
      final journalCountBeforeAccept = int.parse(
        _adminSql(
          "SELECT COUNT(*) FROM public.sync_changes WHERE user_id = '${ownerA.userId}'::uuid;",
        ),
      );

      // Client B makes competing edit offline and hits conflict('version')
      await clientB.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: idGen.newUuid(),
          transactionId: baseTx.id,
          expectedLocalRevision: txBAfterS1.localRevision,
          walletId: walletId,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 60000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Makan siang B ditolak',
        ),
      );
      final pushB2 = await clientB.worker.runManualPushPass();
      expect(pushB2.status, SyncPushPassStatus.completedWithBlockedWork);
      expect(pushB2.conflictCount, 1);

      final s2Conflict = (await clientB.conflicts.listActiveConflicts()).single;
      expect(s2Conflict.serverVersion, 4);

      await clientB.conflicts.resolveAcceptRemote(
        conflictId: s2Conflict.id,
        reviewedLocalRevision: s2Conflict.localRevision,
        reviewedServerVersion: s2Conflict.serverVersion,
        nowMs: clock.nowEpochMs() + 2000,
        nextOperationId: idGen.newUuid,
      );
      // Local row remains untouched at Rp60.000 until server ack!
      expect(
        (await clientB.transactions.getTransaction(baseTx.id))!.amount,
        60000,
      );

      final pushB2Resolve = await clientB.worker.runManualPushPass();
      expect(
        pushB2Resolve.status,
        SyncPushPassStatus.completed,
        reason: pushB2Resolve.lastErrorMessage,
      );
      expect(pushB2Resolve.acceptedCount, 1);

      // Verify ZERO counter increment and ZERO journal insertion on accept_remote!
      final seqAfterAccept = int.parse(
        _adminSql(
          "SELECT last_seq FROM public.sync_counters WHERE user_id = '${ownerA.userId}'::uuid;",
        ),
      );
      final journalCountAfterAccept = int.parse(
        _adminSql(
          "SELECT COUNT(*) FROM public.sync_changes WHERE user_id = '${ownerA.userId}'::uuid;",
        ),
      );
      expect(seqAfterAccept, seqBeforeAccept);
      expect(journalCountAfterAccept, journalCountBeforeAccept);

      final txBAfterS2 = (await clientB.transactions.getTransaction(
        baseTx.id,
      ))!;
      expect(txBAfterS2.amount, 50000);
      expect(txBAfterS2.note, 'Makan siang A v4');
      expect(txBAfterS2.version, 4);
      expect(await clientA.queries.getTotalBalance(), 450000);
      expect(await clientB.queries.getTotalBalance(), 450000);

      final syncStateB2 =
          await (clientB.db.select(clientB.db.entitySyncState)..where(
                (t) =>
                    t.userId.equals(ownerA.userId) &
                    t.entityType.equals(SyncEntityTypeValues.transactions) &
                    t.entityId.equals(baseTx.id),
              ))
              .getSingle();
      expect(syncStateB2.dirty, isFalse);
      final summaryB2 = await clientB.outbox.readSummary();
      expect(summaryB2.cloudBootstrapInitialized, isTrue);
      expect(summaryB2.totalPendingCount, 0);
      expect(summaryB2.activeConflictCount, 0);
      expect(summaryB2.rejectedCount, 0);
      expect(await clientB.pullEvidence.listEvidence(), isEmpty);

      // =====================================================================
      // SCENARIO 3: Edit-vs-delete tombstone conflict -> explicit restoration
      // for BOTH transactions and budgets
      // =====================================================================
      final txAForDel = (await clientA.transactions.getTransaction(baseTx.id))!;
      final budgetAForDel = (await clientA.budgets.getBudget(baseBudget.id))!;
      await clientA.transactions.deleteTransaction(
        DeleteTransactionCommand(
          operationId: idGen.newUuid(),
          transactionId: baseTx.id,
          expectedLocalRevision: txAForDel.localRevision,
        ),
      );
      await clientA.budgets.deleteBudget(
        DeleteBudgetCommand(
          operationId: idGen.newUuid(),
          budgetId: baseBudget.id,
          expectedLocalRevision: budgetAForDel.localRevision,
        ),
      );
      final pushA3 = await clientA.worker.runManualPushPass();
      expect(pushA3.status, SyncPushPassStatus.completed);
      expect(pushA3.acceptedCount, 2);

      // Client B edits both offline before seeing deletes -> conflict('deleted')
      final txBForEdit = (await clientB.transactions.getTransaction(
        baseTx.id,
      ))!;
      final budgetBForEdit = (await clientB.budgets.getBudget(baseBudget.id))!;
      await clientB.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: idGen.newUuid(),
          transactionId: baseTx.id,
          expectedLocalRevision: txBForEdit.localRevision,
          walletId: walletId,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 55000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate.parse('2026-11-24'),
          note: 'Makan siang dipulihkan',
        ),
      );
      await clientB.budgets.updateBudget(
        UpdateBudgetCommand(
          operationId: idGen.newUuid(),
          budgetId: baseBudget.id,
          expectedLocalRevision: budgetBForEdit.localRevision,
          limitAmount: 350000,
        ),
      );
      final pushB3 = await clientB.worker.runManualPushPass();
      expect(pushB3.status, SyncPushPassStatus.completedWithBlockedWork);
      expect(pushB3.conflictCount, 2);

      final s3Conflicts = await clientB.conflicts.listActiveConflicts();
      expect(s3Conflicts, hasLength(2));
      for (final c in s3Conflicts) {
        expect(c.reason, ConflictReasonValues.deleted);
        await clientB.conflicts.resolveKeepLocal(
          conflictId: c.id,
          reviewedLocalRevision: c.localRevision,
          reviewedServerVersion: c.serverVersion,
          nowMs: clock.nowEpochMs() + 3000,
          nextOperationId: idGen.newUuid,
          confirmedTombstoneRestore: true,
        );
      }

      final pushB3Restore = await clientB.worker.runManualPushPass();
      expect(
        pushB3Restore.status,
        SyncPushPassStatus.completed,
        reason: pushB3Restore.lastErrorMessage,
      );
      expect(pushB3Restore.acceptedCount, 2);

      // Client A pulls restored transaction & budget cleanly (zero ghost deletes)
      final pullA3 = await clientA.worker.runManualPushPass();
      expect(pullA3.status, SyncPushPassStatus.completed);
      final txARestored = (await clientA.transactions.getTransaction(
        baseTx.id,
      ))!;
      final budgetARestored = (await clientA.budgets.getBudget(baseBudget.id))!;
      expect(txARestored.deletedAt, isNull);
      expect(txARestored.amount, 55000);
      expect(txARestored.note, 'Makan siang dipulihkan');
      expect(txARestored.version, 6);
      expect(budgetARestored.deletedAt, isNull);
      expect(budgetARestored.limitAmount, 350000);
      expect(budgetARestored.version, 3);
      expect(await clientA.queries.getTotalBalance(), 445000);
      expect(await clientB.queries.getTotalBalance(), 445000);

      // =====================================================================
      // SCENARIO 4: Distinct-ID unique budget collision
      // =====================================================================
      final transportCat = await clientA.categories.createCategory(
        CreateCategoryCommand(
          operationId: idGen.newUuid(),
          name: 'Transportasi',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.transport,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      expect(
        (await clientA.worker.runManualPushPass()).status,
        SyncPushPassStatus.completed,
      );
      expect(
        (await clientB.worker.runManualPushPass()).status,
        SyncPushPassStatus.completed,
      );

      // Both create a 2026-11 Transportasi budget offline with distinct UUIDs
      final budgetA = await clientA.budgets.createBudget(
        CreateBudgetCommand(
          operationId: idGen.newUuid(),
          categoryId: transportCat.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 200000,
        ),
      );
      expect(
        (await clientA.worker.runManualPushPass()).status,
        SyncPushPassStatus.completed,
      );

      final budgetB = await clientB.budgets.createBudget(
        CreateBudgetCommand(
          operationId: idGen.newUuid(),
          categoryId: transportCat.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 250000,
        ),
      );
      expect(budgetB.id, isNot(budgetA.id));

      final pushB4 = await clientB.worker.runManualPushPass();
      // Push records conflict('unique'), then the immediate pull phase encounters
      // Client A's colliding budgetA in the journal, writes owner-scoped
      // .pull-conflicts evidence, and safely holds the pull cursor back until
      // the local unique conflict is resolved.
      expect(pushB4.status, SyncPushPassStatus.pausedProtocolError);
      expect(pushB4.conflictCount, 1);

      final evidenceStoreB = PullConflictEvidenceStore(
        clientB.db,
        evidenceDirectory: () async => dirB,
      );
      expect(await evidenceStoreB.listEvidence(), hasLength(1));

      final uniqueConflict =
          (await clientB.conflicts.listActiveConflicts()).single;
      expect(uniqueConflict.reason, ConflictReasonValues.unique);
      expect(
        extractExistingEntityIdFromConflictPayload(
          uniqueConflict.serverPayload,
        ),
        budgetA.id,
      );

      await clientB.conflicts.resolveAcceptRemote(
        conflictId: uniqueConflict.id,
        reviewedLocalRevision: uniqueConflict.localRevision,
        reviewedServerVersion: uniqueConflict.serverVersion,
        nowMs: clock.nowEpochMs() + 4000,
        nextOperationId: idGen.newUuid,
        allowReferenceRemap: true,
      );
      final pushB4Resolve = await clientB.worker.runManualPushPass();
      expect(
        pushB4Resolve.status,
        SyncPushPassStatus.completed,
        reason: pushB4Resolve.lastErrorMessage,
      );
      expect(pushB4Resolve.acceptedCount, 1);
      // Resolving the unique conflict unblocks the pull cursor and clears the
      // previously blocked .pull-conflicts evidence automatically.
      expect(await evidenceStoreB.listEvidence(), isEmpty);

      // Duplicate draft soft-retired (NOT hard-deleted); authoritative budgetA adopted
      final allTransportBudgetsB =
          await (clientB.db.select(clientB.db.budgets)..where(
                (t) =>
                    t.userId.equals(ownerA.userId) &
                    t.categoryId.equals(transportCat.id),
              ))
              .get();
      expect(allTransportBudgetsB, hasLength(2));
      final activeB = allTransportBudgetsB
          .where((b) => b.deletedAt == null)
          .toList();
      final retiredB = allTransportBudgetsB
          .where((b) => b.deletedAt != null)
          .toList();
      expect(activeB, hasLength(1));
      expect(activeB.single.id, budgetA.id);
      expect(activeB.single.limitAmount, 200000);
      expect(activeB.single.version, 1);
      expect(retiredB, hasLength(1));
      expect(retiredB.single.id, budgetB.id);
      expect(await clientB.queries.getTotalBalance(), 445000);
      expect((await clientB.outbox.readSummary()).activeConflictCount, 0);
      expect((await clientB.outbox.readSummary()).totalPendingCount, 0);

      // =====================================================================
      // SCENARIO 5: Cross-owner isolation
      // =====================================================================
      final emailOwnerB = 'm6c-e2e-b-$tag@example.test';
      const passwordOwnerB = 'CashFlowM6COwnerB!2026';
      final adapterOwnerB = _isolatedAdapter(config);
      final regOwnerB = await adapterOwnerB.signUp(
        email: emailOwnerB,
        password: passwordOwnerB,
      );
      expect(regOwnerB.requiresEmailVerification, isTrue);
      final otpOwnerB = await _waitForMailpitOtp(
        mailpitBase: mailpitBase,
        recipientEmail: emailOwnerB,
      );
      final sessionOwnerB = await adapterOwnerB.verifySignUpOtp(
        email: emailOwnerB,
        token: otpOwnerB,
      );
      final ownerB = sessionOwnerB.user.owner;
      _adminSql(
        "SELECT cashflow_sync.authorize_sync_owner('${ownerB.userId}'::uuid, 'M6C live E2E Owner B');",
      );

      final clientOwnerB = _openClient(
        owner: ownerB,
        rootDir: dirOwnerB,
        config: config,
        adapter: adapterOwnerB,
        clock: clock,
        idGen: idGen,
      );
      addTearDown(clientOwnerB.dispose);

      // Local isolation: Owner B cannot see Owner A's conflict UUID
      expect(
        await clientOwnerB.conflicts.getConflictById(s1Conflict.id),
        isNull,
      );
      expect(await clientOwnerB.conflicts.listActiveConflicts(), isEmpty);

      // Remote isolation: Owner B cannot accept_remote Owner A's transaction ID
      final forgedPayload = <String, Object?>{
        'id': baseTx.id,
        'wallet_id': walletId,
        'category_id': foodCat.id,
        'kind': TransactionKindValues.expense,
        'amount': 55000,
        'occurred_at': clock.nowEpochMs(),
        'occurred_on': '2026-11-24',
        'note': 'Makan siang dipulihkan',
        'negative_balance_confirmed': false,
        'deleted_at': null,
      };
      final forgedEnv = SyncOperationEnvelope(
        protocolVersion: kSyncProtocolVersion,
        operationId: idGen.newUuid(),
        ownerId: ownerB.userId,
        entityType: SyncEntityTypeValues.transactions,
        entityId: baseTx.id,
        action: OutboxActionValues.acceptRemote,
        baseVersion: 6,
        localRevision: 1,
        payload: forgedPayload,
        payloadHash: sha256Utf8Hex(encodeSyncCanonicalJson(forgedPayload)),
      );
      final forgedReceipt = await clientOwnerB.transport.pushOperation(
        envelope: forgedEnv,
        cancelToken: SyncCancelToken(),
      );
      expect(forgedReceipt.outcome, SyncPushOutcome.rejected);
      expect(forgedReceipt.serverSnapshot, isNull);
    },
    skip: _hasLocalEnv ? false : 'Requires disposable local Supabase env (CASHFLOW_LOCAL_SUPABASE_URL, CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY, CASHFLOW_LOCAL_MAILPIT_URL).',
  );
}
