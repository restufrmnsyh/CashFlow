import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/features/synchronization/application/sync_auto_coordinator.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/conflict_resolution_store.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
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

final class _MutableClock implements CashFlowClock {
  _MutableClock(this._nowUtc);

  DateTime _nowUtc;

  void advance(Duration delta) {
    _nowUtc = _nowUtc.add(delta);
  }

  @override
  DateTime nowUtc() => _nowUtc;

  @override
  int nowEpochMs() => _nowUtc.millisecondsSinceEpoch;

  @override
  JakartaDate todayJakarta() => JakartaDate.fromUtcDateTime(_nowUtc);
}

final class _FakeTimer implements Timer {
  _FakeTimer({required this.delay, required this.callback});

  final Duration delay;
  final void Function() callback;
  bool _active = true;
  bool _fired = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => _fired ? 1 : 0;

  @override
  void cancel() {
    _active = false;
  }

  void fire() {
    if (!_active) return;
    _active = false;
    _fired = true;
    callback();
  }
}

final class _FakeTimerScheduler {
  final List<_FakeTimer> allTimers = <_FakeTimer>[];

  List<_FakeTimer> get activeTimers =>
      allTimers.where((t) => t.isActive).toList();

  Timer create(Duration delay, void Function() callback) {
    final timer = _FakeTimer(delay: delay, callback: callback);
    allTimers.add(timer);
    return timer;
  }
}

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

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 15),
  String reason = 'Timed out waiting for condition',
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  fail(reason);
}

final class _LiveAutoClient {
  _LiveAutoClient({
    required this.container,
    required this.adapter,
    required this.clock,
    required this.scheduler,
    required this.dir,
  });

  final ProviderContainer container;
  final SupabaseAuthAdapter adapter;
  final _MutableClock clock;
  final _FakeTimerScheduler scheduler;
  final Directory dir;

  ProviderSubscription<SyncAutoCoordinatorState>? _autoSub;
  ProviderSubscription<AsyncValue<dynamic>>? _outboxSub;

  void mountAutoSync() {
    _autoSub ??= container.listen(
      syncAutoCoordinatorProvider,
      (_, _) {},
      fireImmediately: true,
    );
    _outboxSub ??= container.listen(
      outboxSummaryProvider,
      (_, _) {},
      fireImmediately: true,
    );
  }

  SyncAutoCoordinator get coordinator =>
      container.read(syncAutoCoordinatorProvider.notifier);

  SyncAutoCoordinatorState get autoState =>
      container.read(syncAutoCoordinatorProvider);

  SyncCenterState get syncState => container.read(syncCenterControllerProvider);

  Future<void> waitForIdleSync() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await _waitUntil(
      () => !container.read(syncCenterControllerProvider).isPushing,
      reason: 'Timed out waiting for SyncCenterController to finish pushing',
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  Future<void> dispose() async {
    _autoSub?.close();
    _outboxSub?.close();
    await container.read(activeSyncWorkerTrackerProvider).cancelAndWaitActive();
    container.dispose();
    adapter.dispose();
  }
}

Future<_LiveAutoClient> _createLiveClient({
  required Directory dir,
  required SupabaseClientConfig config,
  required DateTime initialUtc,
}) async {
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
  final clock = _MutableClock(initialUtc);
  final scheduler = _FakeTimerScheduler();
  final dbFactory = FileOwnerDatabaseFactory(dir);
  const fullLocalPolicy = SyncPushPolicy(enableLocalPush: true);

  final container = ProviderContainer(
    overrides: [
      appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
      appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
      authTerminationBarrierProvider.overrideWithValue(barrier),
      supabaseConfigProvider.overrideWithValue(SupabaseConfigReady(config)),
      localOnboardingAuthorizationPolicyProvider.overrideWithValue(
        const LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        ),
      ),
      syncPushPolicyProvider.overrideWithValue(fullLocalPolicy),
      syncPullPolicyProvider.overrideWithValue(fullLocalPolicy),
      syncConflictResolutionPolicyProvider.overrideWithValue(fullLocalPolicy),
      syncAutoSyncPolicyProvider.overrideWithValue(fullLocalPolicy),
      syncAutoTimerFactoryProvider.overrideWithValue(scheduler.create),
      pullConflictEvidenceDirectoryProvider.overrideWithValue(() async => dir),
      secureKeyValueStoreProvider.overrideWithValue(secureStore),
      authAdapterOverrideProvider.overrideWithValue(adapter),
      ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
      cashFlowClockProvider.overrideWithValue(clock),
      idGeneratorProvider.overrideWithValue(const UuidV4Generator()),
    ],
  );

  await container.read(coldStartBootstrapProvider.future);
  return _LiveAutoClient(
    container: container,
    adapter: adapter,
    clock: clock,
    scheduler: scheduler,
    dir: dir,
  );
}

void main() {
  test(
    'Real M6D two-client foreground auto-sync E2E: debounced auto-push, onResume auto-pull + 30s cooldown, conflict halt without silent overwrite, and pause/Owner-B teardown',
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
        reason: 'Live M6D E2E must target disposable localhost Supabase only.',
      );

      final rootTmp = await Directory.systemTemp.createTemp(
        'cashflow_m6d_auto_e2e_',
      );
      addTearDown(() async {
        if (rootTmp.existsSync()) {
          await rootTmp.delete(recursive: true);
        }
      });
      final dirA = await Directory('${rootTmp.path}/client_a').create();
      final dirB = await Directory('${rootTmp.path}/client_b').create();

      final config = SupabaseClientConfig(
        environment: CashFlowEnvironment.local,
        url: supabaseBase,
        publishableKey: publishableKey,
        authCallbackUri: cashFlowAuthCallbackUri,
      );
      final initialUtc = DateTime.utc(2026, 11, 24, 5, 30);
      final idGen = const UuidV4Generator();
      final tag = DateTime.now().microsecondsSinceEpoch;

      final clientA = await _createLiveClient(
        dir: dirA,
        config: config,
        initialUtc: initialUtc,
      );
      addTearDown(clientA.dispose);
      final clientB = await _createLiveClient(
        dir: dirB,
        config: config,
        initialUtc: initialUtc,
      );
      addTearDown(clientB.dispose);

      // Register & verify Owner A via real GoTrue + Mailpit
      final emailA = 'm6d-e2e-a-$tag@example.test';
      const passwordA = 'CashFlowM6D!2026';
      final authA = clientA.container.read(authControllerProvider.notifier);
      expect(await authA.register(email: emailA, password: passwordA), isNull);
      final otpA = await _waitForMailpitOtp(
        mailpitBase: mailpitBase,
        recipientEmail: emailA,
      );
      expect(await authA.verifyEmailOtp(code: otpA), isNull);
      authA.acknowledgeRegistrationSuccess();
      final ownerA = clientA.container.read(activeOwnerIdentityProvider)!;

      _adminSql(
        "SELECT cashflow_sync.authorize_sync_owner('${ownerA.userId}'::uuid, 'M6D live E2E Owner A');",
      );

      // Sign in Owner A on Client B
      final authB = clientB.container.read(authControllerProvider.notifier);
      expect(await authB.signIn(email: emailA, password: passwordA), isNull);
      expect(clientB.container.read(activeOwnerIdentityProvider), ownerA);

      // Baseline: atomic onboarding on Client A -> bootstrap + push -> replay Client B
      final onboarding = await clientA.container
          .read(profileRepositoryProvider)
          .completeInitialOnboarding(
            CompleteInitialOnboardingCommand(
              profileOperationId: idGen.newUuid(),
              walletOperationId: idGen.newUuid(),
              displayName: 'Budi M6D',
              walletName: 'Tunai',
              walletType: WalletTypeValues.cash,
              initialBalance: 500000,
              openedOn: JakartaDate.parse('2026-10-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final walletId = onboarding.wallet.id;

      final bootA = await clientA.container
          .read(syncCenterControllerProvider.notifier)
          .bootstrapCloud();
      expect(bootA.status, SyncPushPassStatus.completed);
      final initPushA = await clientA.container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      expect(initPushA.status, SyncPushPassStatus.completed);
      expect(initPushA.acceptedCount, 2);

      final bootB = await clientB.container
          .read(syncCenterControllerProvider.notifier)
          .bootstrapCloud();
      expect(bootB.status, SyncPushPassStatus.completed);
      expect(
        await clientA.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        500000,
      );
      expect(
        await clientB.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        500000,
      );

      // Mount M6D auto-sync coordinators on both initialized clients
      clientA.mountAutoSync();
      clientB.mountAutoSync();
      await _waitUntil(
        () =>
            clientA.container.read(outboxSummaryProvider).asData?.value !=
                null &&
            clientB.container.read(outboxSummaryProvider).asData?.value != null,
        reason: 'Waiting for initial outbox summaries',
      );
      expect(clientA.autoState.enabled, isTrue);
      expect(clientB.autoState.enabled, isTrue);

      // =====================================================================
      // SCENARIO 1: Debounced auto-push on Client A (3 rapid writes -> 1 pass)
      // =====================================================================
      final foodCat = await clientA.container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: idGen.newUuid(),
              name: 'Makan',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );
      await _waitUntil(
        () => clientA.scheduler.activeTimers.length == 1,
        reason: 'Expected debounce timer after category write',
      );
      final firstTimerA = clientA.scheduler.activeTimers.single;
      expect(firstTimerA.delay, const Duration(seconds: 2));

      clientA.clock.advance(const Duration(milliseconds: 400));
      final lunchTx = await clientA.container
          .read(transactionRepositoryProvider)
          .createTransaction(
            CreateTransactionCommand(
              operationId: idGen.newUuid(),
              walletId: walletId,
              categoryId: foodCat.id,
              kind: TransactionKindValues.expense,
              amount: 35000,
              occurredAt: clientA.clock.nowEpochMs(),
              occurredOn: JakartaDate.parse('2026-11-24'),
              note: 'Makan siang',
            ),
          );
      await _waitUntil(
        () =>
            !firstTimerA.isActive && clientA.scheduler.activeTimers.length == 1,
        reason: 'Expected first timer cancelled and replaced on 2nd write',
      );
      final secondTimerA = clientA.scheduler.activeTimers.single;

      clientA.clock.advance(const Duration(milliseconds: 400));
      await clientA.container
          .read(transactionRepositoryProvider)
          .createTransaction(
            CreateTransactionCommand(
              operationId: idGen.newUuid(),
              walletId: walletId,
              categoryId: foodCat.id,
              kind: TransactionKindValues.expense,
              amount: 15000,
              occurredAt: clientA.clock.nowEpochMs(),
              occurredOn: JakartaDate.parse('2026-11-24'),
              note: 'Kopi sore',
            ),
          );
      await _waitUntil(
        () =>
            !secondTimerA.isActive &&
            clientA.scheduler.activeTimers.length == 1,
        reason: 'Expected second timer cancelled and replaced on 3rd write',
      );
      expect(clientA.autoState.autoDispatchCount, 0);

      // Fire single coalesced 2s timer -> commits all 3 ops to PG 17
      clientA.scheduler.activeTimers.single.fire();
      await clientA.waitForIdleSync();
      await _waitUntil(
        () =>
            (clientA.container
                    .read(outboxSummaryProvider)
                    .asData
                    ?.value
                    .totalPendingCount ??
                1) ==
            0,
        reason: 'Expected 0 pending ops on Client A after auto-push',
      );
      expect(clientA.autoState.autoDispatchCount, 1);
      expect(
        clientA.autoState.lastTriggerReason,
        AutoSyncTriggerReason.mutationDebounce,
      );
      expect(clientA.syncState.uiStatus, SyncUiStatus.synced);
      expect(
        await clientA.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        450000,
      );

      // =====================================================================
      // SCENARIO 2: Foreground onResume auto-pull on Client B + 30s cooldown
      // =====================================================================
      clientB.clock.advance(const Duration(seconds: 35));
      clientB.coordinator.onAppPaused();
      clientB.coordinator.onAppResumed();
      await clientB.waitForIdleSync();

      await _waitUntil(
        () =>
            (clientB.container
                    .read(outboxSummaryProvider)
                    .asData
                    ?.value
                    .lastPullCursor ??
                0) ==
            5,
        reason:
            'Expected Client B cursor to advance to 5 via onResume auto-pull',
      );
      expect(clientB.autoState.autoDispatchCount, 1);
      expect(
        clientB.autoState.lastTriggerReason,
        AutoSyncTriggerReason.appResumePull,
      );
      expect(clientB.syncState.uiStatus, SyncUiStatus.synced);
      expect(
        await clientB.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        450000,
      );

      // Second onResume within 30s cooldown (+5s) -> zero redundant pull
      clientB.clock.advance(const Duration(seconds: 5));
      clientB.coordinator.onAppPaused();
      clientB.coordinator.onAppResumed();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(clientB.autoState.autoDispatchCount, 1);

      // =====================================================================
      // SCENARIO 3: Conflict safety under auto-sync (halt, never overwrite)
      // =====================================================================
      clientB.coordinator.onAppPaused();
      clientA.clock.advance(const Duration(seconds: 5));
      final txA = (await clientA.container
          .read(transactionRepositoryProvider)
          .getTransaction(lunchTx.id))!;
      await clientA.container
          .read(transactionRepositoryProvider)
          .updateTransaction(
            UpdateTransactionCommand(
              operationId: idGen.newUuid(),
              transactionId: lunchTx.id,
              expectedLocalRevision: txA.localRevision,
              walletId: walletId,
              categoryId: foodCat.id,
              kind: TransactionKindValues.expense,
              amount: 40000,
              occurredAt: clientA.clock.nowEpochMs(),
              occurredOn: JakartaDate.parse('2026-11-24'),
              note: 'Makan siang A',
            ),
          );
      await _waitUntil(
        () => clientA.scheduler.activeTimers.length == 1,
        reason: 'Expected Client A debounce timer for edit',
      );
      clientA.scheduler.activeTimers.single.fire();
      await clientA.waitForIdleSync();
      await _waitUntil(
        () =>
            (clientA.container
                    .read(outboxSummaryProvider)
                    .asData
                    ?.value
                    .totalPendingCount ??
                1) ==
            0,
        reason: 'Expected Client A edit pushed',
      );

      // Competing edit on Client B while paused -> onAppResumed hits conflict('version')
      final txB = (await clientB.container
          .read(transactionRepositoryProvider)
          .getTransaction(lunchTx.id))!;
      await clientB.container
          .read(transactionRepositoryProvider)
          .updateTransaction(
            UpdateTransactionCommand(
              operationId: idGen.newUuid(),
              transactionId: lunchTx.id,
              expectedLocalRevision: txB.localRevision,
              walletId: walletId,
              categoryId: foodCat.id,
              kind: TransactionKindValues.expense,
              amount: 60000,
              occurredAt: clientB.clock.nowEpochMs(),
              occurredOn: JakartaDate.parse('2026-11-24'),
              note: 'Makan siang B',
            ),
          );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(clientB.scheduler.activeTimers, isEmpty);

      clientB.coordinator.onAppResumed();
      await clientB.waitForIdleSync();
      await _waitUntil(
        () =>
            (clientB.container
                    .read(outboxSummaryProvider)
                    .asData
                    ?.value
                    .openConflictCount ??
                0) ==
            1,
        reason: 'Expected open version conflict surfaced on Client B',
      );

      // Local edit Rp60.000 MUST be preserved; auto-sync MUST stay halted
      final preservedTxB = (await clientB.container
          .read(transactionRepositoryProvider)
          .getTransaction(lunchTx.id))!;
      expect(preservedTxB.amount, 60000);
      expect(preservedTxB.note, 'Makan siang B');
      expect(clientB.scheduler.activeTimers, isEmpty);

      final dispatchesBeforeResume = clientB.autoState.autoDispatchCount;
      clientB.clock.advance(const Duration(minutes: 2));
      clientB.coordinator.onAppPaused();
      clientB.coordinator.onAppResumed();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(clientB.autoState.autoDispatchCount, dispatchesBeforeResume);

      // Resolve manually via M6C (keep_local) -> push -> Client A auto-pulls on resume
      final dbB = clientB.container.read(ownerDatabaseProvider)!;
      final conflictStoreB = ConflictResolutionStore(dbB);
      final activeConflict =
          (await conflictStoreB.listActiveConflicts()).single;
      await conflictStoreB.resolveKeepLocal(
        conflictId: activeConflict.id,
        reviewedLocalRevision: activeConflict.localRevision,
        reviewedServerVersion: activeConflict.serverVersion,
        nowMs: clientB.clock.nowEpochMs() + 1000,
        nextOperationId: idGen.newUuid,
      );
      final resolvePushB = await clientB.container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      expect(resolvePushB.status, SyncPushPassStatus.completed);

      clientA.clock.advance(const Duration(seconds: 35));
      clientA.coordinator.onAppPaused();
      clientA.coordinator.onAppResumed();
      await clientA.waitForIdleSync();
      await _waitUntil(
        () =>
            (clientA.container
                    .read(outboxSummaryProvider)
                    .asData
                    ?.value
                    .lastPullCursor ??
                0) >=
            7,
        reason: 'Expected Client A to pull resolved tx on resume',
      );
      expect(
        await clientA.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        425000,
      );
      expect(
        await clientB.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        425000,
      );

      // =====================================================================
      // SCENARIO 4: Pause cancellation & Owner A -> Owner B teardown isolation
      // =====================================================================
      clientA.clock.advance(const Duration(seconds: 5));
      await clientA.container
          .read(transactionRepositoryProvider)
          .createTransaction(
            CreateTransactionCommand(
              operationId: idGen.newUuid(),
              walletId: walletId,
              categoryId: foodCat.id,
              kind: TransactionKindValues.expense,
              amount: 10000,
              occurredAt: clientA.clock.nowEpochMs(),
              occurredOn: JakartaDate.parse('2026-11-24'),
              note: 'Jajan sebelum logout',
            ),
          );
      await _waitUntil(
        () => clientA.scheduler.activeTimers.length == 1,
        reason: 'Expected debounce timer before pause',
      );
      final prePauseTimer = clientA.scheduler.activeTimers.single;

      // onAppPaused cancels armed debounce timer cleanly
      clientA.coordinator.onAppPaused();
      expect(prePauseTimer.isActive, isFalse);
      expect(clientA.scheduler.activeTimers, isEmpty);

      // Sign out Owner A (keeping local unsent Rp10.000 pending under Owner A)
      await authA.signOut();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Register & verify Owner B on same Client A container
      final emailB = 'm6d-e2e-b-$tag@example.test';
      const passwordB = 'CashFlowM6DOwnerB!2026';
      expect(await authA.register(email: emailB, password: passwordB), isNull);
      final otpB = await _waitForMailpitOtp(
        mailpitBase: mailpitBase,
        recipientEmail: emailB,
      );
      expect(await authA.verifyEmailOtp(code: otpB), isNull);
      authA.acknowledgeRegistrationSuccess();
      final ownerB = clientA.container.read(activeOwnerIdentityProvider)!;
      expect(ownerB, isNot(ownerA));

      // Firing stale Owner A timer callback does nothing; Owner B sees 0 Owner A data
      prePauseTimer.callback();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(clientA.scheduler.activeTimers, isEmpty);
      expect(
        await clientA.container
            .read(financialQueryServiceProvider)
            .getTotalBalance(),
        0,
      );
    },
    skip: _hasLocalEnv ? false : 'Requires disposable local Supabase env (CASHFLOW_LOCAL_SUPABASE_URL, CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY, CASHFLOW_LOCAL_MAILPIT_URL).',
  );
}
