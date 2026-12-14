import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/settings/application/profile_controllers.dart';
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
  required String subjectContains,
  String? excludeSubjectContains,
  Set<String> excludeMessageIds = const <String>{},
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
        final id = msg['ID'] as String? ?? '';
        if (excludeMessageIds.contains(id)) continue;
        final subject = (msg['Subject'] as String? ?? '').toLowerCase();
        final toList = (msg['To'] as List<dynamic>? ?? const <dynamic>[])
            .cast<Map<String, dynamic>>();
        final matchesRecipient = toList.any(
          (entry) =>
              (entry['Address'] as String? ?? '').toLowerCase() ==
              recipientEmail.toLowerCase(),
        );
        if (!matchesRecipient ||
            (subjectContains.isNotEmpty &&
                !subject.contains(subjectContains.toLowerCase())) ||
            (excludeSubjectContains != null &&
                subject.contains(excludeSubjectContains.toLowerCase()))) {
          continue;
        }
        final detailReq = await client.getUrl(
          mailpitBase.resolve('/api/v1/message/$id'),
        );
        final detailRes = await detailReq.close();
        final detailBody = await utf8.decodeStream(detailRes);
        final detailJson = jsonDecode(detailBody) as Map<String, dynamic>;
        final text = '${detailJson['Text'] ?? ''}\n${detailJson['HTML'] ?? ''}';
        final match = RegExp(r'\b(\d{6})\b').firstMatch(text);
        if (match != null) {
          return match.group(1)!;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError(
      'Timed out waiting for Mailpit OTP ($subjectContains) for $recipientEmail.',
    );
  } finally {
    client.close(force: true);
  }
}

Future<Map<String, dynamic>> _waitForMailpitNotification({
  required Uri mailpitBase,
  required String recipientEmail,
  required String subjectContains,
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
        final subject = (msg['Subject'] as String? ?? '').toLowerCase();
        final toList = (msg['To'] as List<dynamic>? ?? const <dynamic>[])
            .cast<Map<String, dynamic>>();
        final matchesRecipient = toList.any(
          (entry) =>
              (entry['Address'] as String? ?? '').toLowerCase() ==
              recipientEmail.toLowerCase(),
        );
        if (matchesRecipient &&
            subject.contains(subjectContains.toLowerCase())) {
          return msg;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError(
      'Timed out waiting for Mailpit notification ($subjectContains) for $recipientEmail.',
    );
  } finally {
    client.close(force: true);
  }
}

Future<void> _waitUntilOwnerBootstrapSettled(ProviderContainer c) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(deadline)) {
    final boot = c.read(ownerBootstrapControllerProvider);
    if (boot.status != OwnerBootstrapStatus.loading &&
        boot.status != OwnerBootstrapStatus.idle) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  final skipReason = _hasLocalEnv
      ? null
      : 'Requires disposable local Supabase GoTrue + PostgreSQL + Mailpit '
            '(CASHFLOW_LOCAL_SUPABASE_URL, CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY, '
            'CASHFLOW_LOCAL_MAILPIT_URL).';

  group(
    'Real local Supabase + Mailpit + File-Backed SQLite M5C E2E Integration',
    skip: skipReason,
    () {
      late Directory tempDir;

      setUpAll(() async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        tempDir = await Directory.systemTemp.createTemp('cashflow_m5c_e2e_');
      });

      tearDownAll(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      setUp(() {
        SharedPreferences.setMockInitialValues(<String, Object>{});
      });

      ProviderContainer createLiveContainer({
        required SupabaseClientConfig config,
        required SecureKeyValueStore secureStore,
        required MemoryAuthTerminationBarrier barrier,
        required FileOwnerDatabaseFactory dbFactory,
        required LocalOnboardingAuthorizationPolicy policy,
        required FixedCashFlowClock clock,
        SupabaseAuthAdapter? customAdapter,
        bool autoRefreshToken = false,
      }) {
        final adapter =
            customAdapter ??
            SupabaseAuthAdapter.isolated(
              config: config,
              secureStore: secureStore,
              callbackValidator: AuthCallbackValidator(
                expectedCallbackUri: cashFlowAuthCallbackUri,
                hasPendingAuthContext: () => false,
              ),
              autoRefreshToken: autoRefreshToken,
            );
        return ProviderContainer(
          overrides: [
            appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
            appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
            authTerminationBarrierProvider.overrideWithValue(barrier),
            secureKeyValueStoreProvider.overrideWithValue(secureStore),
            supabaseConfigProvider.overrideWithValue(
              SupabaseConfigReady(config),
            ),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
            localOnboardingAuthorizationPolicyProvider.overrideWithValue(
              policy,
            ),
            cashFlowClockProvider.overrideWithValue(clock),
          ],
        );
      }

      test('Full 20-step M5C E2E: Register A -> OTP -> real 11-table PostgREST footprint probe -> atomic onboarding -> full M4 ledger reconciliation -> profile edit -> logout -> Owner B isolation -> re-login A -> offline returning owner -> password change + Mailpit notification -> restart persistence', () async {
        final previousOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = previousOverrides);

        final url = Uri.parse(_localSupabaseUrl!);
        final mailpit = Uri.parse(_localMailpitUrl!);
        final config = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: url,
          publishableKey: _localPublishableKey!,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        final dbFactory = FileOwnerDatabaseFactory(tempDir);
        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 0));
        final idGen = const UuidV4Generator();
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final emailA = 'm5c.owner.a.$stamp@example.test';
        final emailB = 'm5c.owner.b.$stamp@example.test';
        const passA1 = 'OwnerAInitial123!';
        const passA2 = 'OwnerAUpdated456!';
        const passB = 'OwnerBSecret789!';

        // 1–4. Register Owner A, verify Mailpit OTP, verify real 11-table
        // PostgREST cloud footprint probe returns CloudFootprintEmpty on
        // authorized local fixture, and keep sync_checkpoints uninitialized.
        final c1 = createLiveContainer(
          config: config,
          secureStore: secureStore,
          barrier: barrier,
          dbFactory: dbFactory,
          policy: const LocalOnboardingAuthorizationPolicy(
            allowDisposableLocalFixtures: true,
          ),
          clock: clock,
        );
        await c1.read(coldStartBootstrapProvider.future);

        expect(
          await c1
              .read(authControllerProvider.notifier)
              .register(email: emailA, password: passA1),
          isNull,
        );
        final otpA = await _waitForMailpitOtp(
          mailpitBase: mailpit,
          recipientEmail: emailA,
          subjectContains: 'verifikasi',
        );
        expect(
          await c1
              .read(authControllerProvider.notifier)
              .verifyEmailOtp(code: otpA),
          isNull,
        );
        c1
            .read(authControllerProvider.notifier)
            .acknowledgeRegistrationSuccess();

        c1.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(c1);

        final bootA = c1.read(ownerBootstrapControllerProvider);
        expect(bootA.status, OwnerBootstrapStatus.authorizedOnboarding);
        expect(bootA.cloudBootstrapComplete, isFalse);
        expect(
          c1.read(appGateStateProvider).asData?.value,
          BootstrapState.authorizedOnboarding,
        );
        final ownerA = c1.read(activeOwnerIdentityProvider)!;

        // 5–7. Atomic onboarding: profile + first wallet Tunai Rp1.500.000.
        final draftA = OnboardingDraft(
          displayName: 'Restu Firmansyah',
          walletType: WalletTypeValues.cash,
          walletName: 'Tunai',
          initialBalanceInput: '1.500.000',
        );
        final onboardedA = await c1
            .read(ownerBootstrapControllerProvider.notifier)
            .completeOnboarding(draft: draftA, initialBalance: 1500000);
        expect(onboardedA.failure, isNull);
        expect(onboardedA.summary, isNotNull);
        expect(
          c1.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.onboardingJustCompleted,
        );
        c1
            .read(ownerBootstrapControllerProvider.notifier)
            .acknowledgeOnboardingComplete();
        expect(
          c1.read(appGateStateProvider).asData?.value,
          BootstrapState.previewReady,
        );

        // Verify sync_checkpoints.initialized is STILL false (never faked).
        final dbA = c1.read(requiredOwnerDatabaseProvider);
        expect(await dbA.select(dbA.syncCheckpoints).get(), isEmpty);
        final onboardDeps = await dbA.select(dbA.outboxDependencies).get();
        expect(onboardDeps, hasLength(1));

        // 8–11. Full financial journey on Owner A file-backed SQLite DB:
        // create BCA (Rp2.450.000) & DANA (Rp1.295.000), categories, income,
        // expense, transfer with fee (Rp200.000 + Rp2.500), budgets, and
        // Safe-to-Spend, plus edit profile!
        final walletRepo = c1.read(walletRepositoryProvider);
        final categoryRepo = c1.read(categoryRepositoryProvider);
        final txRepo = c1.read(transactionRepositoryProvider);
        final transferRepo = c1.read(transferRepositoryProvider);
        final budgetRepo = c1.read(budgetRepositoryProvider);
        final stsRepo = c1.read(safeToSpendRepositoryProvider);
        final queries = c1.read(financialQueryServiceProvider);

        final walletCashId = onboardedA.summary!.walletId;
        final walletBca = await walletRepo.createWallet(
          CreateWalletCommand(
            operationId: idGen.newUuid(),
            name: 'BCA',
            type: WalletTypeValues.bank,
            initialBalance: 0,
            openedOn: JakartaDate(2026, 11, 1),
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.indigo,
          ),
        );
        final walletDana = await walletRepo.createWallet(
          CreateWalletCommand(
            operationId: idGen.newUuid(),
            name: 'DANA',
            type: WalletTypeValues.ewallet,
            initialBalance: 1295000,
            openedOn: JakartaDate(2026, 11, 1),
            iconKey: WalletIconKeyValues.wallet,
            colorKey: ColorKeyValues.indigo,
          ),
        );

        final catSalary = await categoryRepo.createCategory(
          CreateCategoryCommand(
            operationId: idGen.newUuid(),
            name: 'Gaji',
            kind: CategoryKindValues.income,
            iconKey: CategoryIconKeyValues.briefcase,
            colorKey: ColorKeyValues.green,
          ),
        );
        final catFood = await categoryRepo.createCategory(
          CreateCategoryCommand(
            operationId: idGen.newUuid(),
            name: 'Makanan',
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.food,
            colorKey: ColorKeyValues.amber,
          ),
        );

        await txRepo.createTransaction(
          CreateTransactionCommand(
            operationId: idGen.newUuid(),
            walletId: walletBca.id,
            categoryId: catSalary.id,
            kind: CategoryKindValues.income,
            amount: 2450000,
            occurredAt: DateTime.utc(2026, 11, 24, 2, 0).millisecondsSinceEpoch,
            note: 'Pemasukan BCA',
          ),
        );
        await txRepo.createTransaction(
          CreateTransactionCommand(
            operationId: idGen.newUuid(),
            walletId: walletCashId,
            categoryId: catFood.id,
            kind: CategoryKindValues.expense,
            amount: 520000,
            occurredAt: DateTime.utc(2026, 11, 24, 3, 0).millisecondsSinceEpoch,
            note: 'Makan bulan ini',
          ),
        );
        // Canonical transfer with fee: BCA -> DANA Rp200.000 + fee Rp2.500
        await transferRepo.createTransfer(
          CreateTransferCommand(
            operationId: idGen.newUuid(),
            sourceWalletId: walletBca.id,
            destinationWalletId: walletDana.id,
            amount: 200000,
            feeAmount: 2500,
            occurredAt: DateTime.utc(2026, 11, 24, 4, 0).millisecondsSinceEpoch,
            note: 'Isi DANA',
          ),
        );

        final nov2026 = MonthPeriod(2026, 11);
        await budgetRepo.createBudget(
          CreateBudgetCommand(
            operationId: idGen.newUuid(),
            categoryId: catFood.id,
            period: nov2026,
            limitAmount: 600000,
          ),
        );
        await stsRepo.saveConfiguration(
          SaveSafeToSpendConfigCommand(
            operationId: idGen.newUuid(),
            selectionMode: SafeToSpendSelectionModeValues.allActive,
            plannedObligations: 3000000,
            emergencyReserve: 500000,
            nextIncomeOn: JakartaDate(2026, 12, 4),
          ),
        );

        // Edit profile display name atomically
        final currentProfileA = await c1
            .read(profileRepositoryProvider)
            .getProfile();
        final editedProfile = await c1
            .read(profileEditControllerProvider)
            .updateDisplayName(
              operationId: idGen.newUuid(),
              expectedLocalRevision: currentProfileA!.localRevision,
              displayName: 'Restu A. Firmansyah',
              appearance: currentProfileA.appearance,
            );
        expect(editedProfile.failure, isNull);
        expect(editedProfile.profile!.displayName, 'Restu A. Firmansyah');

        // Exact integer financial reconciliation checks:
        // BCA = 0 + 2,450,000 - (200,000 + 2,500) = 2,247,500
        // DANA = 1,295,000 + 200,000 = 1,495,000
        // Tunai = 1,500,000 - 520,000 = 980,000
        // Total = 4,722,500
        // Monthly income = 2,450,000 (opening balances NOT counted as income!)
        // Monthly expense = 520,000 + 2,500 (transfer fee once!) = 522,500
        expect(await queries.getWalletBalance(walletBca.id), 2247500);
        expect(await queries.getWalletBalance(walletDana.id), 1495000);
        expect(await queries.getWalletBalance(walletCashId), 980000);
        expect(await queries.getTotalBalance(), 4722500);

        expect(await queries.getMonthlyIncome(nov2026), 2450000);
        expect(await queries.getMonthlyExpense(nov2026), 522500);

        final budgetSummaries = await budgetRepo
            .watchMonthlyBudgets(nov2026)
            .first;
        expect(budgetSummaries.single.spentAmount, 520000);
        expect(budgetSummaries.single.remainingAmount, 80000);
        expect(budgetSummaries.single.displayPercent, 87);

        final sts = await stsRepo.calculateSafeToSpend(
          todayOverride: JakartaDate(2026, 11, 24),
        );
        // Available = 4,722,500 - 3,000,000 - 500,000 = 1,222,500; 10 days => 122,250
        expect(sts.availableFunds, 1222500);
        expect(sts.remainingDays, 10);
        expect(sts.dailyAllowance, 122250);

        final pendingCountA = await queries.getPendingSyncCount();
        expect(pendingCountA, greaterThanOrEqualTo(11));

        // 12. Logout Owner A without erasing ledger.
        final signOutA = await c1
            .read(authControllerProvider.notifier)
            .signOut();
        expect(signOutA.localCleared, isTrue);
        expect(signOutA.remoteRevoked, isTrue);
        expect(c1.read(activeOwnerIdentityProvider), isNull);

        // 13–15. Register/verify/onboard Owner B -> verify zero Owner A data.
        expect(
          await c1
              .read(authControllerProvider.notifier)
              .register(email: emailB, password: passB),
          isNull,
        );
        final otpB = await _waitForMailpitOtp(
          mailpitBase: mailpit,
          recipientEmail: emailB,
          subjectContains: 'verifikasi',
        );
        expect(
          await c1
              .read(authControllerProvider.notifier)
              .verifyEmailOtp(code: otpB),
          isNull,
        );
        c1
            .read(authControllerProvider.notifier)
            .acknowledgeRegistrationSuccess();
        c1.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(c1);
        expect(
          c1.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.authorizedOnboarding,
        );
        expect(
          await c1.read(walletRepositoryProvider).watchWallets().first,
          isEmpty,
        );

        final onboardedB = await c1
            .read(ownerBootstrapControllerProvider.notifier)
            .completeOnboarding(
              draft: const OnboardingDraft(
                displayName: 'Budi Santoso',
                walletType: WalletTypeValues.ewallet,
                walletName: 'Dompet B',
                initialBalanceInput: '250.000',
              ),
              initialBalance: 250000,
            );
        expect(onboardedB.failure, isNull);
        c1
            .read(ownerBootstrapControllerProvider.notifier)
            .acknowledgeOnboardingComplete();
        expect(
          await c1.read(financialQueryServiceProvider).getTotalBalance(),
          250000,
        );
        await c1.read(authControllerProvider.notifier).signOut();

        // 16–17. Re-login Owner A -> restores profile, wallet, ledger, and
        // outbox WITHOUT repeating onboarding!
        expect(
          await c1
              .read(authControllerProvider.notifier)
              .signIn(email: emailA, password: passA1),
          isNull,
        );
        c1.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(c1);
        expect(
          c1.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.ready,
        );
        expect(
          c1.read(appGateStateProvider).asData?.value,
          BootstrapState.previewReady,
        );
        expect(
          (await c1.read(profileRepositoryProvider).getProfile())?.displayName,
          'Restu A. Firmansyah',
        );
        expect(
          await c1.read(financialQueryServiceProvider).getTotalBalance(),
          4722500,
        );
        expect(
          await c1.read(financialQueryServiceProvider).getPendingSyncCount(),
          pendingCountA,
        );

        // 19. Real GoTrue authenticated password change + Mailpit notification!
        expect(
          await c1
              .read(authControllerProvider.notifier)
              .changePassword(currentPassword: passA1, newPassword: passA2),
          isNull,
        );
        final pwNotif = await _waitForMailpitNotification(
          mailpitBase: mailpit,
          recipientEmail: emailA,
          subjectContains: 'Kata sandi CashFlow telah diubah',
        );
        expect(
          pwNotif['Subject'],
          contains('Kata sandi CashFlow telah diubah'),
        );

        // Verify active Owner A session & local DB still intact after password change
        expect(c1.read(activeOwnerIdentityProvider), ownerA);
        expect(
          await c1.read(financialQueryServiceProvider).getTotalBalance(),
          4722500,
        );

        // Close container 1 (simulating app restart) and verify restart
        // persistence + offline returning owner journey (steps 18 & 20)!
        await c1.read(activeDatabaseTrackerProvider).closeActive();
        c1.dispose();

        // 18 & 20a. Offline cold-start returning Owner A using an unreachable
        // loopback port (local-only offline financial access preserved!).
        final deadServer = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final deadPort = deadServer.port;
        await deadServer.close();
        final offlineConfig = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: Uri.parse('http://127.0.0.1:$deadPort'),
          publishableKey: _localPublishableKey!,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        // Copy persisted session JSON under offline URL key with an expired JWT
        // `exp` + `expires_at` so GoTrue must attempt refresh against the closed
        // loopback port and fall back to AuthStatus.offlineReturningOwner.
        final oldKey = SecureSupabaseLocalStorage.sessionKeyForUrl(url);
        final offlineKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          offlineConfig.url,
        );
        final rawSession = await secureStore.read(oldKey);
        expect(rawSession, isNotNull);
        final decodedSession = jsonDecode(rawSession!) as Map<String, dynamic>;
        decodedSession['access_token'] = _withExpiredJwtExp(
          decodedSession['access_token'] as String,
        );
        decodedSession['expires_at'] = 1700000000;
        await secureStore.write(offlineKey, jsonEncode(decodedSession));

        final cOffline = createLiveContainer(
          config: offlineConfig,
          secureStore: secureStore,
          barrier: barrier,
          dbFactory: dbFactory,
          policy: const LocalOnboardingAuthorizationPolicy(
            allowDisposableLocalFixtures: true,
          ),
          clock: clock,
          autoRefreshToken: true,
        );
        await cOffline.read(coldStartBootstrapProvider.future);
        cOffline.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(cOffline);

        expect(
          cOffline.read(authControllerProvider).status,
          AuthStatus.offlineReturningOwner,
        );
        expect(
          cOffline.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.ready,
        );
        expect(
          cOffline
              .read(ownerBootstrapControllerProvider)
              .cloudBootstrapComplete,
          isFalse,
        );
        expect(
          await cOffline.read(financialQueryServiceProvider).getTotalBalance(),
          4722500,
        );
        await cOffline.read(activeDatabaseTrackerProvider).closeActive();
        cOffline.dispose();
        await secureStore.write(oldKey, rawSession);

        // 20b. Online restart + logout -> old password rejected, new password
        // accepted, Owner A persisted data intact!
        final c2 = createLiveContainer(
          config: config,
          secureStore: secureStore,
          barrier: barrier,
          dbFactory: dbFactory,
          policy: const LocalOnboardingAuthorizationPolicy(
            allowDisposableLocalFixtures: true,
          ),
          clock: clock,
        );
        await c2.read(coldStartBootstrapProvider.future);
        c2.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(c2);
        expect(
          c2.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.ready,
        );
        await c2.read(authControllerProvider.notifier).signOut();

        expect(
          await c2
              .read(authControllerProvider.notifier)
              .signIn(email: emailA, password: passA1),
          isA<InvalidCredentialsFailure>(),
        );
        expect(
          await c2
              .read(authControllerProvider.notifier)
              .signIn(email: emailA, password: passA2),
          isNull,
        );
        c2.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(c2);
        expect(
          c2.read(ownerBootstrapControllerProvider).status,
          OwnerBootstrapStatus.ready,
        );
        expect(
          (await c2.read(profileRepositoryProvider).getProfile())?.displayName,
          'Restu A. Firmansyah',
        );
        expect(
          await c2.read(financialQueryServiceProvider).getTotalBalance(),
          4722500,
        );
        await c2.read(activeDatabaseTrackerProvider).closeActive();
        c2.dispose();
      });

      test('Live GoTrue reauthentication nonce delivery via Mailpit + unreachable PostgREST footprint probe fails closed', () async {
        final previousOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = previousOverrides);

        final url = Uri.parse(_localSupabaseUrl!);
        final mailpit = Uri.parse(_localMailpitUrl!);
        final runId = DateTime.now().microsecondsSinceEpoch;
        final email = 'm5c-reauth-$runId@example.test';
        const pass1 = 'CashFlowReauth1!';
        const pass2 = 'CashFlowReauth2!';

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5c_reauth_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final config = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: url,
          publishableKey: _localPublishableKey!,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final dbFactory = FileOwnerDatabaseFactory(tempDir);
        final clock = FixedCashFlowClock(DateTime.utc(2026, 12, 13, 12, 0));

        final c = createLiveContainer(
          config: config,
          secureStore: secureStore,
          barrier: barrier,
          dbFactory: dbFactory,
          policy: const LocalOnboardingAuthorizationPolicy(
            allowDisposableLocalFixtures: true,
          ),
          clock: clock,
        );
        addTearDown(() async {
          await c.read(activeDatabaseTrackerProvider).closeActive();
          c.dispose();
        });

        await c.read(coldStartBootstrapProvider.future);
        expect(
          await c
              .read(authControllerProvider.notifier)
              .register(email: email, password: pass1),
          isNull,
        );
        final signupOtp = await _waitForMailpitOtp(
          mailpitBase: mailpit,
          recipientEmail: email,
          subjectContains: 'verifikasi',
        );
        expect(
          await c
              .read(authControllerProvider.notifier)
              .verifyEmailOtp(code: signupOtp),
          isNull,
        );
        c
            .read(authControllerProvider.notifier)
            .acknowledgeRegistrationSuccess();

        // Request live reauthentication nonce from GoTrue -> Mailpit receives
        // a 6-digit nonce email, and changePassword succeeds with that nonce!
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        expect(
          await c
              .read(authControllerProvider.notifier)
              .requestReauthentication(),
          isNull,
        );
        final reauthOtp = await _waitForMailpitOtp(
          mailpitBase: mailpit,
          recipientEmail: email,
          subjectContains: '',
          excludeSubjectContains: 'verifikasi',
        );
        expect(reauthOtp, hasLength(6));

        // Note: GoTrue v2.199.0 with `secure_password_change = true` only
        // rejects invalid/reused nonces once `last_sign_in_at` is outside its
        // recent-login window; wire-level `current_password_mismatch`,
        // `reauthentication_needed`, and `reauthentication_not_valid` contract
        // enforcement is additionally verified against a real HTTP server in
        // `m5c_ownership_bootstrap_test.dart`.
        expect(
          await c
              .read(authControllerProvider.notifier)
              .changePassword(
                currentPassword: pass1,
                newPassword: pass2,
                nonce: reauthOtp,
              ),
          isNull,
        );

        // Probe against a closed loopback port -> MUST return
        // CloudFootprintCheckFailed (fail-closed, never assumed empty).
        final deadServer = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final deadPort = deadServer.port;
        await deadServer.close();
        final deadConfig = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: Uri.parse('http://127.0.0.1:$deadPort'),
          publishableKey: _localPublishableKey!,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        final oldKey = SecureSupabaseLocalStorage.sessionKeyForUrl(url);
        final deadKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          deadConfig.url,
        );
        final raw = await secureStore.read(oldKey);
        expect(raw, isNotNull);
        await secureStore.write(deadKey, raw!);

        final deadContainer = createLiveContainer(
          config: deadConfig,
          secureStore: secureStore,
          barrier: barrier,
          dbFactory: dbFactory,
          policy: const LocalOnboardingAuthorizationPolicy(
            allowDisposableLocalFixtures: true,
          ),
          clock: clock,
        );
        addTearDown(() async {
          await deadContainer.read(activeDatabaseTrackerProvider).closeActive();
          deadContainer.dispose();
        });

        await deadContainer.read(coldStartBootstrapProvider.future);
        deadContainer.read(ownerBootstrapControllerProvider);
        await _waitUntilOwnerBootstrapSettled(deadContainer);

        final deadBoot = deadContainer.read(ownerBootstrapControllerProvider);
        expect(deadBoot.status, OwnerBootstrapStatus.bootstrapBlocked);
        expect(deadBoot.blockReason, BootstrapBlockReason.remoteCheckFailed);
      });
    },
  );
}

String _withExpiredJwtExp(String jwt) {
  final parts = jwt.split('.');
  if (parts.length != 3) return jwt;
  final payload = jsonDecode(
    utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
  ) as Map<String, dynamic>;
  payload['exp'] = 1700000000;
  final encoded = base64Url
      .encode(utf8.encode(jsonEncode(payload)))
      .replaceAll('=', '');
  return '${parts[0]}.$encoded.${parts[2]}';
}
