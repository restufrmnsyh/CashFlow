import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/financial_queries.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/sync/sync_pull_protocol.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/outbox_store.dart';
import 'package:cashflow/features/synchronization/data/pull_store.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_support.dart';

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

Future<List<Map<String, dynamic>>> _restSelect({
  required Uri supabaseBase,
  required String publishableKey,
  required String accessToken,
  required String pathAndQuery,
}) async {
  final client = HttpClient();
  try {
    final req = await client.getUrl(supabaseBase.resolve(pathAndQuery));
    req.headers.set('apikey', publishableKey);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final res = await req.close();
    final text = await utf8.decodeStream(res);
    expect(res.statusCode, 200, reason: 'REST SELECT failed: $text');
    return (jsonDecode(text) as List<dynamic>).cast<Map<String, dynamic>>();
  } finally {
    client.close(force: true);
  }
}

/// Privileged DB-administrator fixture against the disposable local stack only.
/// Mirrors the documented admin authorize/revoke procedure.
void _adminSql(String sql) {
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
}

final class _InterruptPull implements SyncPullTransport {
  const _InterruptPull(this.transport, {required this.afterCursor});

  final SyncPullTransport transport;
  final int afterCursor;

  @override
  Future<SyncPullPage> pullPage({
    required SyncPullRequest request,
    required SyncCancelToken cancelToken,
  }) {
    if (request.cursor >= afterCursor) {
      throw const SyncNetworkException(
        'Injected interruption after live page.',
      );
    }
    return transport.pullPage(request: request, cancelToken: cancelToken);
  }
}

void main() {
  for (final verifyPull in [false, true]) {
    test(
      verifyPull
          ? 'Real M6B: two file-backed clients, resumed replay, incremental pull and owner isolation'
          : 'Real end-to-end M6A push sync: 13-op M5C financial fixture -> PostgreSQL 17 verification -> lost-ack replay -> Owner B isolation',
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
          reason:
              'Live M6A E2E must target disposable localhost Supabase only.',
        );

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m6a_live_e2e_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        final config = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: supabaseBase,
          publishableKey: publishableKey,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final adapter = SupabaseAuthAdapter.isolated(
          config: config,
          secureStore: secureStore,
          callbackValidator: AuthCallbackValidator(
            expectedCallbackUri: cashFlowAuthCallbackUri,
            hasPendingAuthContext: () => false,
          ),
          autoRefreshToken: false,
        );
        addTearDown(adapter.dispose);

        // Fixed accounting date inside 2026-11 so all transactions are valid past/current dates.
        final fixedNow = DateTime.utc(2026, 11, 24, 5, 30);
        final clock = FixedCashFlowClock(fixedNow);
        final idGen = const UuidV4Generator();
        final dbFactory = FileOwnerDatabaseFactory(tempDir);

        final container = ProviderContainer(
          overrides: [
            appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
            appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
            authTerminationBarrierProvider.overrideWithValue(barrier),
            supabaseConfigProvider.overrideWithValue(
              SupabaseConfigReady(config),
            ),
            localOnboardingAuthorizationPolicyProvider.overrideWithValue(
              const LocalOnboardingAuthorizationPolicy(
                allowDisposableLocalFixtures: true,
              ),
            ),
            syncPushPolicyProvider.overrideWithValue(
              const SyncPushPolicy(enableLocalPush: true),
            ),
            secureKeyValueStoreProvider.overrideWithValue(secureStore),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
            cashFlowClockProvider.overrideWithValue(clock),
            idGeneratorProvider.overrideWithValue(idGen),
          ],
        );
        addTearDown(container.dispose);

        // 1. Register & confirm Owner A via real GoTrue + Mailpit
        final uniqueTag = DateTime.now().microsecondsSinceEpoch;
        final emailA = 'm6a-e2e-a-$uniqueTag@example.test';
        const passwordA = 'CashFlowM6A!2026';
        await container.read(coldStartBootstrapProvider.future);
        final authCtrl = container.read(authControllerProvider.notifier);
        expect(
          await authCtrl.register(email: emailA, password: passwordA),
          isNull,
        );
        final otpA = await _waitForMailpitOtp(
          mailpitBase: mailpitBase,
          recipientEmail: emailA,
        );
        expect(await authCtrl.verifyEmailOtp(code: otpA), isNull);
        authCtrl.acknowledgeRegistrationSuccess();
        final ownerA = container.read(activeOwnerIdentityProvider)!;

        // Wait for OwnerBootstrapController to authorize local onboarding
        container.read(ownerBootstrapControllerProvider);
        for (var i = 0; i < 60; i++) {
          final boot = container.read(ownerBootstrapControllerProvider);
          if (boot.status == OwnerBootstrapStatus.authorizedOnboarding) break;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(
          container.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.authorizedOnboarding,
        );

        // 2. Build exact M5C financial fixture locally:
        //    Ops 1–2: Atomic onboarding (Wallet Tunai Rp500.000 + Profile rev 1)
        final draft = OnboardingDraft(
          displayName: 'Pengguna M6A',
          walletName: 'Tunai',
          walletType: WalletTypeValues.cash,
          initialBalanceInput: '500.000',
          profileOperationId: idGen.newUuid(),
          walletOperationId: idGen.newUuid(),
          profileId: idGen.newUuid(),
          walletId: idGen.newUuid(),
        );
        final onboarded = await container
            .read(ownerBootstrapControllerProvider.notifier)
            .completeOnboarding(draft: draft, initialBalance: 500000);
        expect(onboarded.failure, isNull);
        container
            .read(ownerBootstrapControllerProvider.notifier)
            .acknowledgeOnboardingComplete();

        final walletRepo = container.read(walletRepositoryProvider);
        final categoryRepo = container.read(categoryRepositoryProvider);
        final txRepo = container.read(transactionRepositoryProvider);
        final transferRepo = container.read(transferRepositoryProvider);
        final budgetRepo = container.read(budgetRepositoryProvider);
        final stsRepo = container.read(safeToSpendRepositoryProvider);

        final tunaiWallet = (await walletRepo.watchWallets().first).single;

        // Op 3: Second wallet Bank Rp1.000.000
        final bankWallet = await walletRepo.createWallet(
          CreateWalletCommand(
            operationId: idGen.newUuid(),
            name: 'Bank',
            type: WalletTypeValues.bank,
            initialBalance: 1000000,
            openedOn: JakartaDate.parse('2026-10-01'),
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.green,
          ),
        );

        // Ops 4–5: Categories (Gaji income, Makan expense)
        final catGaji = await categoryRepo.createCategory(
          CreateCategoryCommand(
            operationId: idGen.newUuid(),
            name: 'Gaji',
            kind: CategoryKindValues.income,
            iconKey: CategoryIconKeyValues.briefcase,
            colorKey: ColorKeyValues.green,
          ),
        );
        final catMakan = await categoryRepo.createCategory(
          CreateCategoryCommand(
            operationId: idGen.newUuid(),
            name: 'Makan',
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.food,
            colorKey: ColorKeyValues.amber,
          ),
        );

        // Op 6: Income Gaji Rp2.000.000 -> Bank
        await txRepo.createTransaction(
          CreateTransactionCommand(
            operationId: idGen.newUuid(),
            walletId: bankWallet.id,
            categoryId: catGaji.id,
            kind: TransactionKindValues.income,
            amount: 2000000,
            occurredAt: clock.nowEpochMs(),
            occurredOn: JakartaDate.parse('2026-11-24'),
            note: 'Gaji bulanan',
          ),
        );

        // Op 7: Expense Makan Rp150.000 -> Tunai
        await txRepo.createTransaction(
          CreateTransactionCommand(
            operationId: idGen.newUuid(),
            walletId: tunaiWallet.id,
            categoryId: catMakan.id,
            kind: TransactionKindValues.expense,
            amount: 150000,
            occurredAt: clock.nowEpochMs(),
            occurredOn: JakartaDate.parse('2026-11-24'),
            note: 'Belanja makan',
          ),
        );

        // Op 8: Expense Makan Rp25.000 -> Tunai (Total Makan = Rp175.000)
        await txRepo.createTransaction(
          CreateTransactionCommand(
            operationId: idGen.newUuid(),
            walletId: tunaiWallet.id,
            categoryId: catMakan.id,
            kind: TransactionKindValues.expense,
            amount: 25000,
            occurredAt: clock.nowEpochMs(),
            occurredOn: JakartaDate.parse('2026-11-24'),
            note: 'Kopi dan roti',
          ),
        );

        // Ops 9–10: Canonical Transfer Bank -> Tunai Rp200.000 + fee Rp2.500
        // (auto-provisions system transfer_fee category + single canonical transfer row!)
        await transferRepo.createTransfer(
          CreateTransferCommand(
            operationId: idGen.newUuid(),
            sourceWalletId: bankWallet.id,
            destinationWalletId: tunaiWallet.id,
            amount: 200000,
            feeAmount: 2500,
            occurredAt: clock.nowEpochMs(),
            occurredOn: JakartaDate.parse('2026-11-24'),
            note: 'Tarik tunai ATM',
          ),
        );

        // Op 11: Budget Makan Rp300.000 for 2026-11
        final nov2026 = MonthPeriod(2026, 11);
        await budgetRepo.createBudget(
          CreateBudgetCommand(
            operationId: idGen.newUuid(),
            categoryId: catMakan.id,
            period: nov2026,
            limitAmount: 300000,
          ),
        );

        // Op 12: Safe-to-Spend (all_active, obligations Rp300.000, reserve Rp47.500, next_income_on 2026-12-25)
        await stsRepo.saveConfiguration(
          SaveSafeToSpendConfigCommand(
            operationId: idGen.newUuid(),
            selectionMode: SafeToSpendSelectionModeValues.allActive,
            selectedWalletIds: const <String>[],
            plannedObligations: 300000,
            emergencyReserve: 47500,
            nextIncomeOn: JakartaDate.parse('2026-12-25'),
          ),
        );

        // Op 13 (Profile rev 2): Edit profile display name & dark appearance
        final currentProf = (await container
            .read(profileRepositoryProvider)
            .getProfile())!;
        await container
            .read(profileRepositoryProvider)
            .updateProfile(
              UpdateProfileCommand(
                operationId: idGen.newUuid(),
                expectedLocalRevision: currentProf.localRevision,
                displayName: 'Nadira M6A',
                appearance: ProfileAppearanceValues.dark,
              ),
            );

        // Verify exact local M5C financial totals before push (13 pending operations!):
        final queries = container.read(financialQueryServiceProvider);
        expect(await queries.getWalletBalance(tunaiWallet.id), 525000);
        expect(await queries.getWalletBalance(bankWallet.id), 2797500);
        expect(await queries.getTotalBalance(), 3322500);
        expect(await queries.getMonthlyIncome(nov2026), 2000000);
        expect(await queries.getMonthlyExpense(nov2026), 177500);
        final monthlyBudgets = await budgetRepo.getMonthlyBudgets(nov2026);
        expect(monthlyBudgets.single.spentAmount, 175000);
        expect(monthlyBudgets.single.budget.limitAmount, 300000);

        final db = container.read(requiredOwnerDatabaseProvider);
        final initialSummary = await OutboxStore(db).readSummary();
        expect(initialSummary.totalPendingCount, 13);

        // 2b. Deny-by-default server allowlist: unauthorized owner keeps all 13
        // local operations, with an honest pause and no retry/rejection.
        final deniedReport = await container
            .read(syncCenterControllerProvider.notifier)
            .pushNow();
        expect(
          deniedReport.status,
          SyncPushPassStatus.pausedServerUnauthorized,
        );
        final deniedSummary = await OutboxStore(db).readSummary();
        expect(deniedSummary.totalPendingCount, 13);
        expect(deniedSummary.hasServerAuthorizationDenial, isTrue);
        expect(deniedSummary.acknowledgedCount, 0);
        expect(
          container.read(syncCenterControllerProvider).uiStatus,
          SyncUiStatus.serverUnauthorized,
        );

        // Privileged local fixture authorizes the disposable owner.
        _adminSql(
          "SELECT cashflow_sync.authorize_sync_owner('${ownerA.userId}', 'flutter-live-e2e');",
        );

        // 3. Execute explicit foreground manual push via SyncCenterController!
        final pushReport = await container
            .read(syncCenterControllerProvider.notifier)
            .pushNow();
        expect(pushReport.status, SyncPushPassStatus.completed);
        expect(pushReport.acceptedCount, 13);
        expect(pushReport.conflictCount, 0);
        expect(pushReport.rejectedCount, 0);

        final postPushSummary = await OutboxStore(db).readSummary();
        expect(postPushSummary.totalPendingCount, 0);
        expect(postPushSummary.acknowledgedCount, 13);
        expect(postPushSummary.cloudBootstrapInitialized, isFalse);
        expect(postPushSummary.lastPushAtMs, isNotNull);

        // 4. Verify authoritative PostgreSQL 17 state via Owner A RLS SELECT!
        final tokenA = adapter
            .readActiveAccessTokenForOwner(ownerA)!
            .accessToken;
        final remoteProfiles = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/profiles',
        );
        expect(remoteProfiles, hasLength(1));
        expect(remoteProfiles.single['display_name'], 'Nadira M6A');
        expect(remoteProfiles.single['version'], 2);

        final remoteWallets = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/wallets',
        );
        expect(remoteWallets, hasLength(2));

        final remoteTxs = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/transactions',
        );
        // Exactly 3 transactions — ZERO duplicate rows for transfer or fee!
        expect(remoteTxs, hasLength(3));

        final remoteTransfers = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/transfers',
        );
        expect(remoteTransfers, hasLength(1));
        expect(remoteTransfers.single['amount'], 200000);
        expect(remoteTransfers.single['fee_amount'], 2500);

        final remoteCounters = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/sync_counters',
        );
        expect(remoteCounters.single['last_seq'], 13);

        final remoteChanges = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/sync_changes?order=seq.asc',
        );
        expect(remoteChanges, hasLength(13));
        expect(
          remoteChanges.map((r) => r['seq']).toList(),
          List<int>.generate(13, (i) => i + 1),
        );

        final remoteReceipts = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/sync_operation_receipts',
        );
        expect(remoteReceipts, hasLength(13));

        // 5. Simulated lost acknowledgement + lease recovery (idempotent replay!)
        final ackedWalletOp =
            await (db.select(db.syncOutbox)..where(
                  (t) =>
                      t.userId.equals(ownerA.userId) &
                      t.entityType.equals(SyncEntityTypeValues.wallets) &
                      t.entityId.equals(bankWallet.id),
                ))
                .getSingle();
        await (db.update(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerA.userId) &
                  t.operationId.equals(ackedWalletOp.operationId),
            ))
            .write(
              const SyncOutboxCompanion(
                status: Value(OutboxStatusValues.sending),
                leaseUntil: Value(1),
                acknowledgedAt: Value(null),
              ),
            );

        final replayReport = await container
            .read(syncCenterControllerProvider.notifier)
            .pushNow();
        expect(replayReport.status, SyncPushPassStatus.completed);
        expect(replayReport.recoveredLeaseCount, 1);
        expect(replayReport.acceptedCount, 1);

        // Server counter & journal MUST NOT have advanced on replay!
        final countersAfterReplay = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenA,
          pathAndQuery: '/rest/v1/sync_counters',
        );
        expect(countersAfterReplay.single['last_seq'], 13);

        if (verifyPull) {
          final secondAdapter = SupabaseAuthAdapter.isolated(
            config: config,
            secureStore: InMemorySecureKeyValueStore(),
            callbackValidator: AuthCallbackValidator(
              expectedCallbackUri: cashFlowAuthCallbackUri,
              hasPendingAuthContext: () => false,
            ),
            autoRefreshToken: false,
          );
          addTearDown(secondAdapter.dispose);
          final session = await secondAdapter.signInWithPassword(
            email: emailA,
            password: passwordA,
          );
          expect(session.user.owner, ownerA);
          final transport = SupabaseSyncPushTransport(
            config: config,
            readAccessToken: secondAdapter.readActiveAccessTokenForOwner,
          );
          final directory = await Directory.systemTemp.createTemp(
            'cashflow_m6b_second_',
          );
          addTearDown(() => directory.delete(recursive: true));
          final clientB = FileOwnerDatabaseFactory(directory);
          PullStore storeFor(AppDatabase database) => PullStore(
            database,
            nextConflictId: idGen.newUuid,
            evidenceDirectory: () async => directory,
          );
          SyncPushWorker pullWorker(
            AppDatabase database,
            SyncPullTransport pull,
          ) => SyncPushWorker(
            owner: ownerA,
            sessionGeneration: 1,
            store: OutboxStore(database),
            transport: null,
            clock: clock,
            idGenerator: idGen,
            pullStore: storeFor(database),
            pullTransport: pull,
            pullPageSize: 4,
            isSessionCurrent: (owner, generation) =>
                owner == ownerA && generation == 1,
          );

          // Device A already acknowledged all versions before M6B. Replaying
          // historical profile v1 must not regress its current v2 snapshot.
          final replayA = await pullWorker(
            db,
            transport,
          ).runManualPushPass(bootstrap: true);
          expect(
            replayA.status,
            SyncPushPassStatus.completed,
            reason: replayA.lastErrorMessage,
          );
          expect(await queries.getTotalBalance(), 3322500);
          expect((await db.select(db.profiles).getSingle()).version, 2);

          final firstDb = clientB.open(ownerA);
          try {
            final partial = await pullWorker(
              firstDb,
              _InterruptPull(transport, afterCursor: 4),
            ).runManualPushPass(bootstrap: true);
            expect(partial.status, SyncPushPassStatus.pausedRetriableError);
            final committed = (await storeFor(firstDb).readCheckpoint())!;
            expect(
              (
                committed.cursor,
                committed.bootstrapHighWater,
                committed.initialized,
              ),
              (4, 13, false),
            );
          } finally {
            await firstDb.close();
          }
          final secondDb = clientB.open(ownerA);
          addTearDown(secondDb.close);
          final second = pullWorker(secondDb, transport);
          final boot = await second.runManualPushPass(bootstrap: true);
          expect(
            boot.status,
            SyncPushPassStatus.completed,
            reason: boot.lastErrorMessage,
          );
          final checkpoint = (await storeFor(secondDb).readCheckpoint())!;
          expect(
            (
              checkpoint.cursor,
              checkpoint.bootstrapHighWater,
              checkpoint.initialized,
            ),
            (13, 13, true),
          );
          final copied = FinancialQueryService(secondDb);
          expect(await copied.getWalletBalance(tunaiWallet.id), 525000);
          expect(await copied.getWalletBalance(bankWallet.id), 2797500);
          expect(await copied.getTotalBalance(), 3322500);
          expect(await copied.getMonthlyIncome(nov2026), 2000000);
          expect(await copied.getMonthlyExpense(nov2026), 177500);
          final budget = await secondDb.select(secondDb.budgets).getSingle();
          expect(budget.limitAmount, 300000);
          expect(
            await copied.getCategoryMonthlySpending(
              categoryId: budget.categoryId,
              period: nov2026,
            ),
            175000,
          );
          expect(
            (await secondDb.select(secondDb.transfers).getSingle()).feeAmount,
            2500,
          );
          expect(
            (await secondDb.select(secondDb.safeToSpendConfigs).getSingle())
                .plannedObligations,
            (await db.select(db.safeToSpendConfigs).getSingle())
                .plannedObligations,
          );
          expect(
            await secondDb.select(secondDb.transactions).get(),
            hasLength(3),
          );
          final replica = await secondDb.select(secondDb.entitySyncState).get();
          expect(replica, hasLength(12));
          expect(
            replica
                .where((e) => e.entityType == SyncEntityTypeValues.profiles)
                .single
                .localRevision,
            2,
          );
          expect(
            replica.every((e) => !e.dirty && e.serverVersion >= 1),
            isTrue,
          );

          final current = (await walletRepo.getWallet(tunaiWallet.id))!;
          await walletRepo.updateWallet(
            UpdateWalletCommand(
              operationId: idGen.newUuid(),
              walletId: current.id,
              expectedLocalRevision: current.localRevision,
              name: 'Tunai tersinkron',
              type: current.type,
              initialBalance: current.initialBalance,
              openedOn: current.openedOn,
              iconKey: current.iconKey,
              colorKey: current.colorKey,
            ),
          );
          expect(
            (await container
                    .read(syncCenterControllerProvider.notifier)
                    .pushNow())
                .acceptedCount,
            1,
          );
          final increment = await second.runManualPushPass();
          expect(
            increment.status,
            SyncPushPassStatus.completed,
            reason: increment.lastErrorMessage,
          );
          expect(increment.pullProgress, (cursor: 14, highWater: 14));
          expect(await copied.getTotalBalance(), 3322500);
          expect(
            (await secondDb.select(secondDb.wallets).get())
                .where((w) => w.id == tunaiWallet.id)
                .single
                .name,
            'Tunai tersinkron',
          );
          expect(
            await secondDb.select(secondDb.entitySyncState).get(),
            hasLength(12),
          );
          expect(await secondDb.select(secondDb.syncOutbox).get(), isEmpty);
        }

        // 6. Logout Owner A & verify Owner B sees zero of Owner A's server rows!
        final signOutRes = await authCtrl.signOut();
        expect(signOutRes.localCleared, isTrue);

        final emailB = 'm6a-e2e-b-$uniqueTag@example.test';
        const passwordB = 'CashFlowM6B!2026';
        expect(
          await authCtrl.register(email: emailB, password: passwordB),
          isNull,
        );
        final otpB = await _waitForMailpitOtp(
          mailpitBase: mailpitBase,
          recipientEmail: emailB,
        );
        expect(await authCtrl.verifyEmailOtp(code: otpB), isNull);
        authCtrl.acknowledgeRegistrationSuccess();
        final ownerB = container.read(activeOwnerIdentityProvider)!;
        final tokenB = adapter
            .readActiveAccessTokenForOwner(ownerB)!
            .accessToken;

        final ownerBRemoteChanges = await _restSelect(
          supabaseBase: supabaseBase,
          publishableKey: publishableKey,
          accessToken: tokenB,
          pathAndQuery: '/rest/v1/sync_changes',
        );
        expect(ownerBRemoteChanges, isEmpty);
        if (verifyPull) {
          final transport = SupabaseSyncPushTransport(
            config: config,
            readAccessToken: adapter.readActiveAccessTokenForOwner,
          );
          final request = SyncPullRequest(owner: ownerB, cursor: 0);
          await expectLater(
            transport.pullPage(
              request: request,
              cancelToken: SyncCancelToken(),
            ),
            throwsA(isA<SyncServerAuthorizationException>()),
          );
          _adminSql(
            "SELECT cashflow_sync.authorize_sync_owner('${ownerB.userId}', 'flutter-live-m6b');",
          );
          final empty = await transport.pullPage(
            request: request,
            cancelToken: SyncCancelToken(),
          );
          expect(
            (empty.highWater, empty.nextCursor, empty.complete),
            (0, 0, true),
          );
        }
      },
      skip: !_hasLocalEnv
          ? 'Requires disposable local Supabase env (CASHFLOW_LOCAL_SUPABASE_URL, CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY, CASHFLOW_LOCAL_MAILPIT_URL).'
          : false,
    );
  }
}
