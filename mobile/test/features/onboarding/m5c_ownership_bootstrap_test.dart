import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/settings/data/profile_repository.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_support.dart';
import '../auth/auth_fake_adapter.dart';

void main() {
  const ownerAId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const ownerBId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  final ownerA = OwnerIdentity.parse(ownerAId);
  final ownerB = OwnerIdentity.parse(ownerBId);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('M5C.1 — LocalOnboardingAuthorizationPolicy (fail-closed)', () {
    test('production and release builds unconditionally deny bypass even with flags', () {
      final policy = LocalOnboardingAuthorizationPolicy(
        allowDisposableLocalFixtures: true,
        authorizedOwnerIds: {ownerAId},
      );

      final prodDebug = policy.evaluate(
        buildMode: AppBuildMode.debug,
        environment: CashFlowEnvironment.production,
        owner: ownerA,
      );
      expect(prodDebug.isAuthorized, isFalse);
      expect(prodDebug.blockReason, BootstrapBlockReason.productionNoBypass);

      final stagingRelease = policy.evaluate(
        buildMode: AppBuildMode.release,
        environment: CashFlowEnvironment.staging,
        owner: ownerA,
      );
      expect(stagingRelease.isAuthorized, isFalse);
      expect(
        stagingRelease.blockReason,
        BootstrapBlockReason.productionNoBypass,
      );

      final localRelease = policy.evaluate(
        buildMode: AppBuildMode.release,
        environment: CashFlowEnvironment.local,
        owner: ownerA,
      );
      expect(localRelease.isAuthorized, isFalse);
      expect(localRelease.blockReason, BootstrapBlockReason.productionNoBypass);
    });

    test('staging denies non-allowlisted accounts and permits only exact canonical UUIDs', () {
      final policy = LocalOnboardingAuthorizationPolicy(
        allowDisposableLocalFixtures: true,
        authorizedOwnerIds:
            LocalOnboardingAuthorizationPolicy.parseAuthorizedOwnerIds(
              '$ownerAId, not-a-uuid,  ',
            ),
      );

      final allowed = policy.evaluate(
        buildMode: AppBuildMode.debug,
        environment: CashFlowEnvironment.staging,
        owner: ownerA,
      );
      expect(allowed.isAuthorized, isTrue);

      final denied = policy.evaluate(
        buildMode: AppBuildMode.debug,
        environment: CashFlowEnvironment.staging,
        owner: ownerB,
      );
      expect(denied.isAuthorized, isFalse);
      expect(
        denied.blockReason,
        BootstrapBlockReason.stagingOwnerNotAuthorized,
      );
    });

    test(
      'local environment fails closed by default without explicit opt-in',
      () {
        const defaultPolicy = LocalOnboardingAuthorizationPolicy();
        final denied = defaultPolicy.evaluate(
          buildMode: AppBuildMode.debug,
          environment: CashFlowEnvironment.local,
          owner: ownerA,
        );
        expect(denied.isAuthorized, isFalse);
        expect(
          denied.blockReason,
          BootstrapBlockReason.localFixtureNotAuthorized,
        );

        const optedInPolicy = LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        );
        final allowed = optedInPolicy.evaluate(
          buildMode: AppBuildMode.debug,
          environment: CashFlowEnvironment.local,
          owner: ownerA,
        );
        expect(allowed.isAuthorized, isTrue);
      },
    );
  });

  group('M5C.1 — Ownership & Bootstrap Guard + Remote Footprint Probe', () {
    Future<ProviderContainer> createContainer({
      required FakeAuthAdapter adapter,
      LocalOnboardingAuthorizationPolicy policy =
          const LocalOnboardingAuthorizationPolicy(),
      SupabaseConfigResolution? configResolution,
      AppBuildMode buildMode = AppBuildMode.debug,
      InMemorySecureKeyValueStore? secureStore,
      OwnerDatabaseFactory? dbFactory,
    }) async {
      final store = secureStore ?? InMemorySecureKeyValueStore();
      final container = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(buildMode),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          secureKeyValueStoreProvider.overrideWithValue(store),
          authAdapterOverrideProvider.overrideWithValue(adapter),
          ownerDatabaseFactoryProvider.overrideWithValue(
            dbFactory ?? const InMemoryOwnerDatabaseFactory(),
          ),
          localOnboardingAuthorizationPolicyProvider.overrideWithValue(policy),
          if (configResolution != null)
            supabaseConfigProvider.overrideWithValue(configResolution),
          cashFlowClockProvider.overrideWithValue(
            FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 0)),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(coldStartBootstrapProvider.future);
      return container;
    }

    Future<void> pumpMicrotasks([int count = 8]) async {
      for (var i = 0; i < count; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('fresh account with authorized local fixture and empty remote probe enters authorizedOnboarding with cloudBootstrapComplete=false', () async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        );
      final c = await createContainer(
        adapter: adapter,
        policy: const LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        ),
      );

      expect(
        await c
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!'),
        isNull,
      );
      c.read(ownerBootstrapControllerProvider);
      await pumpMicrotasks();

      final boot = c.read(ownerBootstrapControllerProvider);
      expect(boot.status, OwnerBootstrapStatus.authorizedOnboarding);
      expect(boot.localOnboardingComplete, isFalse);
      expect(boot.cloudBootstrapComplete, isFalse);
      expect(adapter.footprintProbeCalls, 1);

      final gate = c.read(appGateStateProvider);
      expect(gate.asData?.value, BootstrapState.authorizedOnboarding);

      // sync_checkpoints.initialized MUST remain uninitialized (no row / false).
      final db = c.read(requiredOwnerDatabaseProvider);
      final checkpoints = await db.select(db.syncCheckpoints).get();
      expect(checkpoints.where((row) => row.initialized), isEmpty);
    });

    test('existing cloud account on new device (remote profiles/wallets/tombstone) is blocked and never enters empty onboarding', () async {
      for (final detected in [
        ['profiles'],
        ['wallets'],
        ['transactions', 'sync_changes'],
        ['sync_counters'],
      ]) {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'owner.a@contoh.id',
            password: 'PasswordA123!',
          )
          ..nextFootprintProbeResult = CloudFootprintHasRemoteHistory(detected);
        final c = await createContainer(
          adapter: adapter,
          policy: const LocalOnboardingAuthorizationPolicy(
            allowDisposableLocalFixtures: true,
          ),
        );

        await c
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
        c.read(ownerBootstrapControllerProvider);
        await pumpMicrotasks();

        final boot = c.read(ownerBootstrapControllerProvider);
        expect(boot.status, OwnerBootstrapStatus.bootstrapBlocked);
        expect(
          boot.blockReason,
          BootstrapBlockReason.remoteHistoryRequiresReplay,
        );
        expect(boot.detectedRemoteTables, detected);
        expect(
          c.read(appGateStateProvider).asData?.value,
          BootstrapState.onboardingRequired,
        );
      }
    });

    test('empty local DB without bootstrap authorization stays fail-closed without running remote probe', () async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        );
      final c = await createContainer(adapter: adapter);

      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
      c.read(ownerBootstrapControllerProvider);
      await pumpMicrotasks();

      final boot = c.read(ownerBootstrapControllerProvider);
      expect(boot.status, OwnerBootstrapStatus.bootstrapBlocked);
      expect(boot.blockReason, BootstrapBlockReason.localFixtureNotAuthorized);
      expect(adapter.footprintProbeCalls, 0);
    });

    test('failed remote footprint check blocks onboarding and retry succeeds once connectivity returns', () async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        )
        ..nextFootprintProbeResult = const CloudFootprintCheckFailed(
          NetworkAuthFailure(),
        );
      final c = await createContainer(
        adapter: adapter,
        policy: const LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        ),
      );

      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
      c.read(ownerBootstrapControllerProvider);
      await pumpMicrotasks();

      expect(
        c.read(ownerBootstrapControllerProvider).blockReason,
        BootstrapBlockReason.remoteCheckFailed,
      );

      adapter.nextFootprintProbeResult = const CloudFootprintEmpty();
      await c.read(ownerBootstrapControllerProvider.notifier).retryEvaluation();

      expect(
        c.read(ownerBootstrapControllerProvider).status,
        OwnerBootstrapStatus.authorizedOnboarding,
      );
    });

    test('production config cannot use staging onboarding bypass even if owner UUID is allowlisted', () async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        );
      final c = await createContainer(
        adapter: adapter,
        policy: LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
          authorizedOwnerIds: {ownerAId},
        ),
        configResolution: SupabaseConfigReady(
          SupabaseClientConfig(
            environment: CashFlowEnvironment.production,
            url: Uri.parse('https://prod.cashflow.example'),
            publishableKey: 'sb_publishable_A7jK5zQ8VvWy2Ro3mN6aX4b7Te9',
            authCallbackUri: cashFlowAuthCallbackUri,
          ),
        ),
      );

      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
      c.read(ownerBootstrapControllerProvider);
      await pumpMicrotasks();

      final boot = c.read(ownerBootstrapControllerProvider);
      expect(boot.status, OwnerBootstrapStatus.bootstrapBlocked);
      expect(boot.blockReason, BootstrapBlockReason.productionNoBypass);
      expect(adapter.footprintProbeCalls, 0);
    });

    test('recovery session (pending & verified) never opens onboarding or financial shell', () async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        );
      final c = await createContainer(
        adapter: adapter,
        policy: const LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        ),
      );

      await c
          .read(authControllerProvider.notifier)
          .requestPasswordRecovery(email: 'owner.a@contoh.id');
      expect(
        c.read(appGateStateProvider).asData?.value,
        BootstrapState.passwordRecoveryPending,
      );
      expect(
        c.read(ownerBootstrapControllerProvider).status,
        OwnerBootstrapStatus.idle,
      );
      expect(c.read(activeOwnerIdentityProvider), isNull);
    });
  });

  group('M5C.3 — Atomic Onboarding Persistence & Outbox Dependencies', () {
    AppDatabase openInMemory(OwnerIdentity owner) =>
        AppDatabase.inMemory(owner: owner);

    test('commits profile + first wallet atomically with Rp0 allowed, zero income rows, outbox dependency profile->wallet, and sync_checkpoints untouched', () async {
      final db = openInMemory(ownerA);
      addTearDown(db.close);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 0));
      final repo = DriftProfileRepository(
        db: db,
        mutationWriter: AtomicMutationWriter(db),
        clock: clock,
        idGenerator: const UuidV4Generator(),
      );

      const walletOpId = '11111111-1111-4111-8111-111111111111';
      const profileOpId = '22222222-2222-4222-8222-222222222222';
      final result = await repo.completeInitialOnboarding(
        const CompleteInitialOnboardingCommand(
          profileOperationId: profileOpId,
          walletOperationId: walletOpId,
          displayName: '  Restu Firmansyah  ',
          walletName: '  Dompet harian  ',
          walletType: WalletTypeValues.cash,
          initialBalance: 0,
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );

      expect(result.alreadyCompleted, isFalse);
      expect(result.profile.displayName, 'Restu Firmansyah');
      expect(result.profile.currency, kCurrencyCodeIdr);
      expect(result.profile.onboardingCompletedAt, isNotNull);
      expect(result.wallet.name, 'Dompet harian');
      expect(result.wallet.initialBalance, 0);

      // Zero synthetic income transactions for opening balance.
      expect(await db.select(db.transactions).get(), isEmpty);

      // Outbox & dependency ordering: walletOp is ready, profileOp is waiting on walletOp.
      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(2));
      final walletOutbox = outboxRows.firstWhere(
        (r) => r.operationId == walletOpId,
      );
      final profileOutbox = outboxRows.firstWhere(
        (r) => r.operationId == profileOpId,
      );
      expect(walletOutbox.entityType, SyncEntityTypeValues.wallets);
      expect(walletOutbox.status, OutboxStatusValues.ready);
      expect(profileOutbox.entityType, SyncEntityTypeValues.profiles);
      expect(profileOutbox.status, OutboxStatusValues.waiting);

      final deps = await db.select(db.outboxDependencies).get();
      expect(deps, hasLength(1));
      expect(deps.single.operationId, profileOpId);
      expect(deps.single.dependsOnOperationId, walletOpId);

      // sync_checkpoints.initialized MUST NOT be set to true.
      expect(await db.select(db.syncCheckpoints).get(), isEmpty);

      // Idempotent retry with identical operation IDs creates zero duplicates.
      final retryResult = await repo.completeInitialOnboarding(
        const CompleteInitialOnboardingCommand(
          profileOperationId: profileOpId,
          walletOperationId: walletOpId,
          displayName: 'Restu Firmansyah',
          walletName: 'Dompet harian',
          walletType: WalletTypeValues.cash,
          initialBalance: 0,
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );
      expect(retryResult.alreadyCompleted, isTrue);
      expect(retryResult.profile.id, result.profile.id);
      expect(retryResult.wallet.id, result.wallet.id);
      expect(await db.select(db.profiles).get(), hasLength(1));
      expect(await db.select(db.wallets).get(), hasLength(1));
      expect(await db.select(db.syncOutbox).get(), hasLength(2));
    });

    test('enforces integer IDR boundaries and rolls back atomically on outbox/dependency fault', () async {
      final db = openInMemory(ownerA);
      addTearDown(db.close);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 0));

      // 1. Over-max & negative initial balance rejected with zero writes.
      final cleanRepo = DriftProfileRepository(
        db: db,
        mutationWriter: AtomicMutationWriter(db),
        clock: clock,
        idGenerator: const UuidV4Generator(),
      );
      await expectLater(
        cleanRepo.completeInitialOnboarding(
          const CompleteInitialOnboardingCommand(
            profileOperationId: '11111111-1111-4111-8111-111111111111',
            walletOperationId: '22222222-2222-4222-8222-222222222222',
            displayName: 'Restu',
            walletName: 'Tunai',
            walletType: WalletTypeValues.cash,
            initialBalance: kMaxIndividualAmount + 1,
            iconKey: WalletIconKeyValues.cash,
            colorKey: ColorKeyValues.green,
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );
      expect(await db.select(db.profiles).get(), isEmpty);
      expect(await db.select(db.wallets).get(), isEmpty);

      // 2. Fault injected at beforeDependencyInsert rolls back BOTH wallet & profile.
      final faultyRepo = DriftProfileRepository(
        db: db,
        mutationWriter: AtomicMutationWriter(
          db,
          faultInjector: (stage) {
            if (stage == MutationFaultStage.beforeDependencyInsert) {
              throw StateError('Simulated SQLite interruption');
            }
          },
        ),
        clock: clock,
        idGenerator: const UuidV4Generator(),
      );
      await expectLater(
        faultyRepo.completeInitialOnboarding(
          const CompleteInitialOnboardingCommand(
            profileOperationId: '33333333-3333-4333-8333-333333333333',
            walletOperationId: '44444444-4444-4444-8444-444444444444',
            displayName: 'Restu',
            walletName: 'BCA',
            walletType: WalletTypeValues.bank,
            initialBalance: kMaxIndividualAmount,
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.indigo,
          ),
        ),
        throwsA(isA<DatabaseWriteFailure>()),
      );
      expect(await db.select(db.profiles).get(), isEmpty);
      expect(await db.select(db.wallets).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      expect(await db.select(db.outboxDependencies).get(), isEmpty);

      // 3. Retry with exact max IDR succeeds cleanly.
      final ok = await cleanRepo.completeInitialOnboarding(
        const CompleteInitialOnboardingCommand(
          profileOperationId: '33333333-3333-4333-8333-333333333333',
          walletOperationId: '44444444-4444-4444-8444-444444444444',
          displayName: 'Restu',
          walletName: 'BCA',
          walletType: WalletTypeValues.bank,
          initialBalance: kMaxIndividualAmount,
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      expect(ok.wallet.initialBalance, kMaxIndividualAmount);
      expect(await db.select(db.profiles).get(), hasLength(1));
      expect(await db.select(db.wallets).get(), hasLength(1));
    });

    test(
      'account switch mid-onboarding discards stale draft and isolates owners',
      () async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'owner.a@contoh.id',
            password: 'PasswordA123!',
          )
          ..seedAccount(
            userId: ownerBId,
            email: 'owner.b@contoh.id',
            password: 'PasswordB123!',
          );
        final c = ProviderContainer(
          overrides: [
            appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
            authTerminationBarrierProvider.overrideWithValue(
              MemoryAuthTerminationBarrier(),
            ),
            secureKeyValueStoreProvider.overrideWithValue(
              InMemorySecureKeyValueStore(),
            ),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            ownerDatabaseFactoryProvider.overrideWithValue(
              const InMemoryOwnerDatabaseFactory(),
            ),
            localOnboardingAuthorizationPolicyProvider.overrideWithValue(
              const LocalOnboardingAuthorizationPolicy(
                allowDisposableLocalFixtures: true,
              ),
            ),
          ],
        );
        addTearDown(c.dispose);
        await c.read(coldStartBootstrapProvider.future);

        await c
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
        c.read(onboardingDraftProvider.notifier).setDisplayName('Owner A Name');
        c.read(onboardingDraftProvider.notifier).setWalletName('Dompet A');
        expect(c.read(onboardingDraftProvider).displayName, 'Owner A Name');

        // Sign out A and sign in B -> transient onboarding draft MUST reset.
        await c.read(authControllerProvider.notifier).signOut();
        await c
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.b@contoh.id', password: 'PasswordB123!');
        expect(c.read(onboardingDraftProvider).displayName, isEmpty);
        expect(c.read(onboardingDraftProvider).walletName, isEmpty);
      },
    );
  });

  group('M5C — Widget bootstrap blocked screen retry', () {
    testWidgets(
      'remote check failure displays honest error and Periksa ulang unlocks onboarding on recovery',
      (tester) async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'owner.a@contoh.id',
            password: 'PasswordA123!',
          )
          ..nextFootprintProbeResult = const CloudFootprintCheckFailed(
            NetworkAuthFailure(),
          );
        final container = ProviderContainer(
          overrides: [
            appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
            authTerminationBarrierProvider.overrideWithValue(
              MemoryAuthTerminationBarrier(),
            ),
            secureKeyValueStoreProvider.overrideWithValue(
              InMemorySecureKeyValueStore(),
            ),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            ownerDatabaseFactoryProvider.overrideWithValue(
              const InMemoryOwnerDatabaseFactory(),
            ),
            localOnboardingAuthorizationPolicyProvider.overrideWithValue(
              const LocalOnboardingAuthorizationPolicy(
                allowDisposableLocalFixtures: true,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const CashFlowApp(),
          ),
        );
        await tester.pumpAndSettle();

        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
        await tester.pumpAndSettle();

        expect(container.read(appRouterProvider).state.uri.path, '/onboarding');
        expect(find.text('Sesi akun aktif'), findsOneWidget);
        expect(find.text('Periksa ulang'), findsOneWidget);

        adapter.nextFootprintProbeResult = const CloudFootprintEmpty();
        await tester.ensureVisible(find.text('Periksa ulang'));
        await tester.tap(find.text('Periksa ulang'));
        await tester.pumpAndSettle();

        expect(find.text('Selamat datang di CashFlow'), findsOneWidget);
        expect(find.text('Atur profil'), findsOneWidget);
      },
    );
  });

  group('M5C — Pre-commit Security Audit Regressions', () {
    test('returning owner with committed local onboarding is still blocked in production/release when cloudBootstrapComplete=false', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m5c_prod_returning_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbFactory = FileOwnerDatabaseFactory(tempDir);
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        );

      // First commit local onboarding in an authorized local debug session.
      final setupContainer = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          secureKeyValueStoreProvider.overrideWithValue(
            InMemorySecureKeyValueStore(),
          ),
          authAdapterOverrideProvider.overrideWithValue(adapter),
          ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
          localOnboardingAuthorizationPolicyProvider.overrideWithValue(
            const LocalOnboardingAuthorizationPolicy(
              allowDisposableLocalFixtures: true,
            ),
          ),
        ],
      );
      await setupContainer
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
      await setupContainer
          .read(profileRepositoryProvider)
          .completeInitialOnboarding(
            const CompleteInitialOnboardingCommand(
              profileOperationId: '11111111-1111-4111-8111-111111111111',
              walletOperationId: '22222222-2222-4222-8222-222222222222',
              displayName: 'Restu Firmansyah',
              walletName: 'Tunai',
              walletType: WalletTypeValues.cash,
              initialBalance: 0,
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );
      await setupContainer.read(activeDatabaseTrackerProvider).closeActive();
      setupContainer.dispose();

      // Now verify BOTH CashFlowEnvironment.production and AppBuildMode.release
      // refuse to enter the shell because sync_checkpoints.initialized == false.
      for (final combo in [
        (
          mode: AppBuildMode.debug,
          env: CashFlowEnvironment.production,
          url: 'https://prod.cashflow.example.test',
        ),
        (
          mode: AppBuildMode.release,
          env: CashFlowEnvironment.staging,
          url: 'https://ccbskebmstxblwzcgaua.supabase.co',
        ),
      ]) {
        final c = ProviderContainer(
          overrides: [
            appBuildModeProvider.overrideWithValue(combo.mode),
            appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
            authTerminationBarrierProvider.overrideWithValue(
              MemoryAuthTerminationBarrier(),
            ),
            secureKeyValueStoreProvider.overrideWithValue(
              InMemorySecureKeyValueStore(),
            ),
            supabaseConfigProvider.overrideWithValue(
              SupabaseConfigReady(
                SupabaseClientConfig(
                  environment: combo.env,
                  url: Uri.parse(combo.url),
                  publishableKey: 'sb_publishable_audit_fixture_key_123456',
                  authCallbackUri: cashFlowAuthCallbackUri,
                ),
              ),
            ),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
            localOnboardingAuthorizationPolicyProvider.overrideWithValue(
              LocalOnboardingAuthorizationPolicy(
                allowDisposableLocalFixtures: true,
                authorizedOwnerIds: <String>{ownerAId},
              ),
            ),
          ],
        );
        addTearDown(() async {
          await c.read(activeDatabaseTrackerProvider).closeActive();
          c.dispose();
        });

        await c
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
        c.read(ownerBootstrapControllerProvider);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        final boot = c.read(ownerBootstrapControllerProvider);
        expect(boot.status, OwnerBootstrapStatus.bootstrapBlocked);
        expect(boot.blockReason, BootstrapBlockReason.productionNoBypass);
        expect(boot.cloudBootstrapComplete, isFalse);
      }
    });

    test('ActiveDatabaseTracker onClosed invalidation handles same-owner re-login, concurrent close, Owner A/B switch, and container dispose safely with zero recreation loop', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m5c_db_lifecycle_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      var openCount = 0;
      final baseFactory = FileOwnerDatabaseFactory(tempDir);
      final countingFactory = _CountingOwnerDatabaseFactory(
        baseFactory,
        onOpen: () => openCount++,
      );
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        )
        ..seedAccount(
          userId: ownerBId,
          email: 'owner.b@contoh.id',
          password: 'PasswordB123!',
        );

      final c = ProviderContainer(
        overrides: [
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          secureKeyValueStoreProvider.overrideWithValue(
            InMemorySecureKeyValueStore(),
          ),
          authAdapterOverrideProvider.overrideWithValue(adapter),
          ownerDatabaseFactoryProvider.overrideWithValue(countingFactory),
        ],
      );

      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
      final db1 = c.read(requiredOwnerDatabaseProvider);
      expect(openCount, 1);

      // Persist onboarding + outbox for Owner A
      await c
          .read(profileRepositoryProvider)
          .completeInitialOnboarding(
            const CompleteInitialOnboardingCommand(
              profileOperationId: '11111111-1111-4111-8111-111111111111',
              walletOperationId: '22222222-2222-4222-8222-222222222222',
              displayName: 'Owner A',
              walletName: 'Tunai',
              walletType: WalletTypeValues.cash,
              initialBalance: 100000,
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );

      // Concurrent closeActive calls + logout
      final tracker = c.read(activeDatabaseTrackerProvider);
      await Future.wait([
        tracker.closeActive(),
        tracker.closeActive(),
        c.read(authControllerProvider.notifier).signOut(),
      ]);
      expect(db1.isClosed, isTrue);

      // Same-owner immediate re-login MUST open a fresh DB handle (openCount == 2)
      // and preserve pending outbox with zero recreation loop.
      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
      final db2 = c.read(requiredOwnerDatabaseProvider);
      expect(identical(db1, db2), isFalse);
      expect(db2.isClosed, isFalse);
      expect(openCount, 2);
      expect(
        (await c.read(profileRepositoryProvider).getProfile())?.displayName,
        'Owner A',
      );
      expect(
        await c.read(financialQueryServiceProvider).getPendingSyncCount(),
        2,
      );

      // Owner A -> Owner B switch closes db2 and isolates Owner B cleanly.
      await c.read(authControllerProvider.notifier).signOut();
      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.b@contoh.id', password: 'PasswordB123!');
      final dbB = c.read(requiredOwnerDatabaseProvider);
      expect(db2.isClosed, isTrue);
      expect(dbB.owner, ownerB);
      expect(await c.read(profileRepositoryProvider).getProfile(), isNull);
      expect(openCount, 3);

      // Disposing container concurrently with closeActive must NOT throw or
      // call invalidateSelf on a disposed Ref.
      final closeFuture = tracker.closeActive();
      c.dispose();
      await closeFuture;
      expect(dbB.isClosed, isTrue);
      expect(openCount, 3);
    });

    test('stale changePassword error and stale remote footprint probe after owner switch never mutate or authorize Owner B', () async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        )
        ..seedAccount(
          userId: ownerBId,
          email: 'owner.b@contoh.id',
          password: 'PasswordB123!',
        );
      // Owner A is empty remotely; Owner B has remote history (MUST stay blocked!).
      adapter.footprintByOwnerId[ownerAId] = const CloudFootprintEmpty();
      adapter.footprintByOwnerId[ownerBId] =
          const CloudFootprintHasRemoteHistory(['wallets']);

      final c = ProviderContainer(
        overrides: [
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          secureKeyValueStoreProvider.overrideWithValue(
            InMemorySecureKeyValueStore(),
          ),
          authAdapterOverrideProvider.overrideWithValue(adapter),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          localOnboardingAuthorizationPolicyProvider.overrideWithValue(
            const LocalOnboardingAuthorizationPolicy(
              allowDisposableLocalFixtures: true,
            ),
          ),
        ],
      );
      addTearDown(c.dispose);

      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');

      // 1. Keep OwnerBootstrapController actively subscribed (as GoRouter does)
      // while Owner A's remote probe is suspended behind pendingGate, then
      // enqueue Owner A's failing changePassword followed by Owner B login.
      final probeGate = Completer<void>();
      adapter.pendingGate = probeGate;
      final bootSub = c.listen(ownerBootstrapControllerProvider, (_, _) {});
      addTearDown(bootSub.close);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // 2. Also enqueue an in-flight changePassword revocation error for Owner A
      // followed by Owner B login.
      adapter.nextChangePasswordFailure = const SessionRevokedFailure();
      final pendingChange = c
          .read(authControllerProvider.notifier)
          .changePassword(
            currentPassword: 'PasswordA123!',
            newPassword: 'PasswordA456!',
          );
      final pendingOwnerB = c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner.b@contoh.id', password: 'PasswordB123!');

      adapter.pendingGate = null;
      probeGate.complete();

      expect(await pendingChange, isA<SessionRevokedFailure>());
      expect(await pendingOwnerB, isNull);
      for (var i = 0; i < 40; i++) {
        final s = c.read(ownerBootstrapControllerProvider);
        if (s.owner == ownerB && s.status != OwnerBootstrapStatus.loading) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      final authAfter = c.read(authControllerProvider);
      expect(authAfter.activeOwner, ownerB);
      expect(authAfter.lastFailure, isNull);

      final bootB = c.read(ownerBootstrapControllerProvider);
      expect(bootB.owner, ownerB);
      expect(bootB.status, OwnerBootstrapStatus.bootstrapBlocked);
      expect(
        bootB.blockReason,
        BootstrapBlockReason.remoteHistoryRequiresReplay,
      );
    });

    test('real SupabaseAuthAdapter wire protocol sends current_password & nonce on PUT /auth/v1/user, never calls signInWithPassword, and maps server mismatch/reauth/invalid/reused nonce errors', () async {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previousOverrides);

      var passwordGrantCalls = 0;
      var reauthGetCalls = 0;
      String? activeNonce;
      final consumedNonces = <String>{};
      final recordedBodies = <Map<String, dynamic>>[];
      const expectedCurrentPass = 'RealCurrentPass1!';

      String makeJwt(String userId) {
        final header = base64Url
            .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
            .replaceAll('=', '');
        final payload = base64Url
            .encode(
              utf8.encode(
                jsonEncode({
                  'sub': userId,
                  'aud': 'authenticated',
                  'role': 'authenticated',
                  'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
                }),
              ),
            )
            .replaceAll('=', '');
        return '$header.$payload.wire_test_sig';
      }

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((request) async {
        final path = request.uri.path;
        final method = request.method;
        if (method == 'POST' && path == '/auth/v1/token') {
          if (request.uri.queryParameters['grant_type'] == 'password') {
            passwordGrantCalls++;
          }
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'access_token': makeJwt(ownerAId),
                'token_type': 'bearer',
                'expires_in': 3600,
                'refresh_token': 'wire-refresh-token-1',
                'user': {
                  'id': ownerAId,
                  'aud': 'authenticated',
                  'role': 'authenticated',
                  'email': 'owner.a@contoh.id',
                  'email_confirmed_at': '2026-12-01T00:00:00Z',
                  'created_at': '2026-12-01T00:00:00Z',
                  'app_metadata': <String, dynamic>{},
                  'user_metadata': <String, dynamic>{},
                },
              }),
            );
          await request.response.close();
          return;
        }
        if (method == 'GET' && path == '/auth/v1/reauthenticate') {
          reauthGetCalls++;
          activeNonce = '654321';
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write('{}');
          await request.response.close();
          return;
        }
        if (method == 'PUT' && path == '/auth/v1/user') {
          final bodyStr = await utf8.decoder.bind(request).join();
          final body = jsonDecode(bodyStr) as Map<String, dynamic>;
          recordedBodies.add(body);
          final currentPass = body['current_password'] as String?;
          final nonce = body['nonce'] as String?;

          if (currentPass != expectedCurrentPass) {
            request.response
              ..statusCode = 422
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 422,
                  'error_code': 'current_password_mismatch',
                  'msg': 'Current password is incorrect',
                }),
              );
            await request.response.close();
            return;
          }
          if (nonce == null || nonce.isEmpty) {
            request.response
              ..statusCode = 422
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 422,
                  'error_code': 'reauthentication_needed',
                  'msg': 'Password update requires reauthentication',
                }),
              );
            await request.response.close();
            return;
          }
          if (nonce != activeNonce || consumedNonces.contains(nonce)) {
            request.response
              ..statusCode = 400
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 400,
                  'error_code': 'reauthentication_not_valid',
                  'msg': 'Reauthentication nonce is invalid or expired',
                }),
              );
            await request.response.close();
            return;
          }

          consumedNonces.add(nonce);
          activeNonce = null;
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'id': ownerAId,
                'aud': 'authenticated',
                'role': 'authenticated',
                'email': 'owner.a@contoh.id',
                'email_confirmed_at': '2026-12-01T00:00:00Z',
                'created_at': '2026-12-01T00:00:00Z',
                'app_metadata': <String, dynamic>{},
                'user_metadata': <String, dynamic>{},
              }),
            );
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });

      final secureStore = InMemorySecureKeyValueStore();
      final config = SupabaseClientConfig(
        environment: CashFlowEnvironment.local,
        url: Uri.parse('http://127.0.0.1:${server.port}'),
        publishableKey: 'sb_publishable_wire_protocol_test_key_01',
        authCallbackUri: cashFlowAuthCallbackUri,
      );
      final adapter = SupabaseAuthAdapter.isolated(
        config: config,
        secureStore: secureStore,
        callbackValidator: AuthCallbackValidator(
          expectedCallbackUri: cashFlowAuthCallbackUri,
          hasPendingAuthContext: () => false,
        ),
      );
      addTearDown(adapter.dispose);

      // Initial login (1 password grant call)
      await adapter.signInWithPassword(
        email: 'owner.a@contoh.id',
        password: expectedCurrentPass,
      );
      expect(passwordGrantCalls, 1);

      // 1. Wrong current password -> server rejects with CurrentPasswordIncorrectFailure
      await expectLater(
        () => adapter.changePassword(
          currentPassword: 'WrongCurrentPass1!',
          newPassword: 'BrandNewPassword2!',
        ),
        throwsA(isA<CurrentPasswordIncorrectFailure>()),
      );

      // 2. Correct current password without nonce -> server demands reauthentication
      await expectLater(
        () => adapter.changePassword(
          currentPassword: expectedCurrentPass,
          newPassword: 'BrandNewPassword2!',
        ),
        throwsA(isA<ReauthenticationRequiredFailure>()),
      );

      // 3. requestReauthentication() calls GET /auth/v1/reauthenticate without
      // minting any new password grant session.
      await adapter.requestReauthentication();
      expect(reauthGetCalls, 1);
      expect(passwordGrantCalls, 1);

      // 4. Wrong 6-digit nonce -> server rejects with InvalidOrExpiredOtpFailure
      await expectLater(
        () => adapter.changePassword(
          currentPassword: expectedCurrentPass,
          newPassword: 'BrandNewPassword2!',
          nonce: '000000',
        ),
        throwsA(isA<InvalidOrExpiredOtpFailure>()),
      );

      // 5. Valid current_password + valid 6-digit nonce -> succeeds!
      await adapter.changePassword(
        currentPassword: expectedCurrentPass,
        newPassword: 'BrandNewPassword2!',
        nonce: '654321',
      );

      // 6. Reusing the already-consumed nonce -> rejected with InvalidOrExpiredOtpFailure
      await expectLater(
        () => adapter.changePassword(
          currentPassword: expectedCurrentPass,
          newPassword: 'BrandNewPassword3!',
          nonce: '654321',
        ),
        throwsA(isA<InvalidOrExpiredOtpFailure>()),
      );

      // Confirm signInWithPassword was NEVER called during password changes
      // and wire payloads carried `current_password` + `nonce` faithfully.
      expect(passwordGrantCalls, 1);
      expect(recordedBodies.last['current_password'], expectedCurrentPass);
      expect(recordedBodies.last['nonce'], '654321');
    });
  });
}

final class _CountingOwnerDatabaseFactory implements OwnerDatabaseFactory {
  _CountingOwnerDatabaseFactory(this._inner, {required this.onOpen});

  final OwnerDatabaseFactory _inner;
  final void Function() onOpen;

  @override
  AppDatabase open(OwnerIdentity owner) {
    onOpen();
    return _inner.open(owner);
  }
}
