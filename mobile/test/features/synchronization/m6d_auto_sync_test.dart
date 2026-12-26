import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/sync/sync_pull_protocol.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/synchronization/application/sync_auto_coordinator.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/features/synchronization/presentation/sync_center_screen.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_support.dart';
import '../auth/auth_fake_adapter.dart';

final _ownerA = OwnerIdentity.parse('11111111-1111-4111-8111-111111111111');
final _ownerB = OwnerIdentity.parse('22222222-2222-4222-8222-222222222222');

String _uuid(int n) =>
    'd0000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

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

final class _AutoSyncTestTransport
    implements SyncPushTransport, SyncPullTransport {
  _AutoSyncTestTransport(this.clock);

  final CashFlowClock clock;
  final List<SyncOperationEnvelope> pushedEnvelopes = <SyncOperationEnvelope>[];
  int pullCallCount = 0;
  int activePushCalls = 0;
  int maxConcurrentPushCalls = 0;
  int _nextSeq = 14;

  Completer<void>? pushGate;
  Future<SyncPushReceipt> Function(SyncOperationEnvelope envelope)?
  customPushHandler;
  Future<SyncPullPage> Function(SyncPullRequest request)? customPullHandler;

  @override
  Future<SyncPushReceipt> pushOperation({
    required SyncOperationEnvelope envelope,
    required SyncCancelToken cancelToken,
  }) async {
    activePushCalls++;
    if (activePushCalls > maxConcurrentPushCalls) {
      maxConcurrentPushCalls = activePushCalls;
    }
    try {
      if (pushGate != null) {
        await pushGate!.future;
      }
      if (customPushHandler != null) {
        return await customPushHandler!(envelope);
      }
      pushedEnvelopes.add(envelope);
      final nowMs = clock.nowEpochMs();
      final seq = _nextSeq++;
      return SyncPushReceipt(
        protocolVersion: kSyncProtocolVersion,
        outcome: SyncPushOutcome.accepted,
        reason: null,
        operationId: envelope.operationId,
        entityType: envelope.entityType,
        entityId: envelope.entityId,
        payloadHash: envelope.payloadHash,
        serverVersion: envelope.baseVersion + 1,
        seq: seq,
        serverSnapshot: <String, Object?>{
          ...envelope.payload,
          'version': envelope.baseVersion + 1,
          'created_at': nowMs,
          'updated_at': nowMs,
        },
        existingEntityId: null,
        committedAtMs: nowMs,
      );
    } finally {
      activePushCalls--;
    }
  }

  @override
  Future<SyncPullPage> pullPage({
    required SyncPullRequest request,
    required SyncCancelToken cancelToken,
  }) async {
    pullCallCount++;
    if (customPullHandler != null) {
      return customPullHandler!(request);
    }
    final cursor = request.cursor;
    return SyncPullPage.parse(<String, Object?>{
      'protocol_version': kSyncProtocolVersion,
      'owner_id': request.owner.userId,
      'high_water': request.highWater ?? cursor,
      'next_cursor': cursor,
      'complete': (request.highWater ?? cursor) == cursor,
      'entries': const <Object?>[],
    }, request);
  }
}

Future<void> _flushAsync([int rounds = 10]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<void> _seedInitializedCheckpoint(
  AppDatabase db, {
  required int nowMs,
  int cursor = 13,
  int? lastPullAtMs,
}) async {
  await db
      .into(db.syncCheckpoints)
      .insertOnConflictUpdate(
        SyncCheckpointsCompanion.insert(
          userId: db.owner.userId,
          cursor: Value(cursor),
          bootstrapHighWater: Value(cursor),
          initialized: const Value(true),
          lastPullAt: Value(lastPullAtMs ?? nowMs),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
}

Future<ProviderContainer> _createHarness({
  required OwnerIdentity owner,
  required FakeAuthAdapter fakeAuth,
  required InMemoryOwnerDatabaseFactory dbFactory,
  required _MutableClock clock,
  required _FakeTimerScheduler scheduler,
  required _AutoSyncTestTransport transport,
  AppBuildMode buildMode = AppBuildMode.debug,
  CashFlowEnvironment environment = CashFlowEnvironment.local,
  bool enableM6A = true,
  bool enableM6B = true,
  bool enableM6C = true,
  bool enableM6D = true,
  Set<String> stagingOwners = const <String>{},
  bool signIn = true,
  bool startOfflineReturningOwner = false,
  Directory? evidenceDir,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  fakeAuth.seedAccount(
    userId: owner.userId,
    email: '${owner.userId}@example.test',
    password: 'Password123!',
  );

  final config = SupabaseClientConfig(
    environment: environment,
    url: environment == CashFlowEnvironment.production
        ? Uri.parse('https://prod-placeholder.supabase.co')
        : Uri.parse('http://127.0.0.1:54321'),
    publishableKey: 'sb_publishable_local_test_key_123456789012345',
    authCallbackUri: cashFlowAuthCallbackUri,
  );
  final secureStore = InMemorySecureKeyValueStore();
  if (startOfflineReturningOwner) {
    final session = AuthSessionSnapshot(
      user: AuthUser(
        owner: owner,
        email: '${owner.userId}@example.test',
        emailConfirmed: true,
      ),
      expiresAtUtc: clock.nowUtc().add(const Duration(hours: 1)),
    );
    fakeAuth.restoreResult = AuthRestoreNetworkOffline(cachedSession: session);
    fakeAuth.nextRefreshResult = const AuthRefreshOffline(
      NetworkAuthFailure('Offline'),
    );
    final meta = AuthMetadataStore(secureStore);
    await meta.writeNormalSession(owner.userId);
    await meta.writeReturningOwner(
      ReturningOwnerRecord(
        owner: owner,
        email: '${owner.userId}@example.test',
        localStoreInitialized: true,
        lastAuthenticatedAtUtc: clock.nowUtc(),
      ),
    );
  }

  SyncPushPolicy policyFor(bool flag) => SyncPushPolicy(
    enableLocalPush: flag,
    enableStagingPush: flag,
    authorizedStagingOwnerIds: stagingOwners,
  );

  final container = ProviderContainer(
    overrides: [
      appBuildModeProvider.overrideWithValue(buildMode),
      appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
      authTerminationBarrierProvider.overrideWithValue(
        MemoryAuthTerminationBarrier(),
      ),
      supabaseConfigProvider.overrideWithValue(SupabaseConfigReady(config)),
      secureKeyValueStoreProvider.overrideWithValue(secureStore),
      authAdapterOverrideProvider.overrideWithValue(fakeAuth),
      ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
      cashFlowClockProvider.overrideWithValue(clock),
      syncPushPolicyProvider.overrideWithValue(policyFor(enableM6A)),
      syncPullPolicyProvider.overrideWithValue(policyFor(enableM6B)),
      syncConflictResolutionPolicyProvider.overrideWithValue(
        policyFor(enableM6C),
      ),
      syncAutoSyncPolicyProvider.overrideWithValue(policyFor(enableM6D)),
      syncPushTransportOverrideProvider.overrideWithValue(transport),
      syncPullTransportOverrideProvider.overrideWithValue(transport),
      syncAutoTimerFactoryProvider.overrideWithValue(scheduler.create),
      syncJitterRandomProvider.overrideWithValue(() => 1.0),
      if (evidenceDir != null)
        pullConflictEvidenceDirectoryProvider.overrideWithValue(
          () async => evidenceDir,
        ),
    ],
  );

  await container.read(coldStartBootstrapProvider.future);
  if (signIn && !startOfflineReturningOwner) {
    final failure = await container
        .read(authControllerProvider.notifier)
        .signIn(
          email: '${owner.userId}@example.test',
          password: 'Password123!',
        );
    expect(failure, isNull);
  }
  return container;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('M6D Fail-Closed Policy & Prerequisite Gating', () {
    test('denies default unflagged, production, release, unauthorized staging owner, and missing M6A/M6B/M6C prerequisites', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);

      // 1. Default unflagged M6D = false
      final cDefault = await _createHarness(
        owner: _ownerA,
        fakeAuth: FakeAuthAdapter(),
        dbFactory: InMemoryOwnerDatabaseFactory(),
        clock: clock,
        scheduler: scheduler,
        transport: transport,
        enableM6D: false,
      );
      addTearDown(cDefault.dispose);
      expect(cDefault.read(syncAutoSyncEnabledProvider), isFalse);
      expect(
        cDefault.read(syncCenterControllerProvider).autoSyncEnabled,
        isFalse,
      );

      // 2. Production environment unconditionally denied in debug & release even with all flags true
      for (final mode in [AppBuildMode.debug, AppBuildMode.release]) {
        final cProd = await _createHarness(
          owner: _ownerA,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
          buildMode: mode,
          environment: CashFlowEnvironment.production,
        );
        addTearDown(cProd.dispose);
        expect(cProd.read(syncPushAuthorizationProvider).isAuthorized, isFalse);
        expect(cProd.read(syncPullEnabledProvider), isFalse);
        expect(cProd.read(syncConflictResolutionEnabledProvider), isFalse);
        expect(cProd.read(syncAutoSyncEnabledProvider), isFalse);
      }

      // 3. Release + local unconditionally denied even with all flags true
      final cReleaseLocal = await _createHarness(
        owner: _ownerA,
        fakeAuth: FakeAuthAdapter(),
        dbFactory: InMemoryOwnerDatabaseFactory(),
        clock: clock,
        scheduler: scheduler,
        transport: transport,
        buildMode: AppBuildMode.release,
      );
      addTearDown(cReleaseLocal.dispose);
      expect(
        cReleaseLocal.read(syncPushAuthorizationProvider).isAuthorized,
        isFalse,
      );
      expect(cReleaseLocal.read(syncPullEnabledProvider), isFalse);
      expect(
        cReleaseLocal.read(syncConflictResolutionEnabledProvider),
        isFalse,
      );
      expect(cReleaseLocal.read(syncAutoSyncEnabledProvider), isFalse);

      // 4. Staging requires exact owner allowlist + explicit flag (works in both debug and release)
      for (final mode in [AppBuildMode.debug, AppBuildMode.release]) {
        final cStagingDeniedOwner = await _createHarness(
          owner: _ownerB,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
          buildMode: mode,
          environment: CashFlowEnvironment.staging,
          stagingOwners: <String>{_ownerA.userId},
        );
        addTearDown(cStagingDeniedOwner.dispose);
        expect(
          cStagingDeniedOwner.read(syncPushAuthorizationProvider).isAuthorized,
          isFalse,
        );
        expect(cStagingDeniedOwner.read(syncPullEnabledProvider), isFalse);
        expect(
          cStagingDeniedOwner.read(syncConflictResolutionEnabledProvider),
          isFalse,
        );
        expect(cStagingDeniedOwner.read(syncAutoSyncEnabledProvider), isFalse);

        final cStagingDeniedFlag = await _createHarness(
          owner: _ownerA,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
          buildMode: mode,
          environment: CashFlowEnvironment.staging,
          stagingOwners: <String>{_ownerA.userId},
          enableM6D: false,
        );
        addTearDown(cStagingDeniedFlag.dispose);
        expect(cStagingDeniedFlag.read(syncAutoSyncEnabledProvider), isFalse);

        final cStagingOk = await _createHarness(
          owner: _ownerA,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
          buildMode: mode,
          environment: CashFlowEnvironment.staging,
          stagingOwners: <String>{_ownerA.userId},
        );
        addTearDown(cStagingOk.dispose);
        expect(
          cStagingOk.read(syncPushAuthorizationProvider).isAuthorized,
          isTrue,
        );
        expect(cStagingOk.read(syncPullEnabledProvider), isTrue);
        expect(cStagingOk.read(syncConflictResolutionEnabledProvider), isTrue);
        expect(cStagingOk.read(syncAutoSyncEnabledProvider), isTrue);
      }

      // 5. Missing M6A, M6B, or M6C blocks M6D auto-sync
      for (final combo in const <(bool, bool, bool)>[
        (false, true, true),
        (true, false, true),
        (true, true, false),
      ]) {
        final cMissing = await _createHarness(
          owner: _ownerA,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
          enableM6A: combo.$1,
          enableM6B: combo.$2,
          enableM6C: combo.$3,
          enableM6D: true,
        );
        addTearDown(cMissing.dispose);
        expect(
          cMissing.read(syncAutoSyncEnabledProvider),
          isFalse,
          reason: 'M6D must fail closed when M6A/M6B/M6C = $combo',
        );
      }
    });
  });

  group('M6D Foreground Auto-Sync Coordinator Triggers & Guards', () {
    test('blocks before cloudBootstrapInitialized and coalesces rapid local mutations into one 2s debounced sync pass', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);
      final dbFactory = InMemoryOwnerDatabaseFactory();

      final container = await _createHarness(
        owner: _ownerA,
        fakeAuth: FakeAuthAdapter(),
        dbFactory: dbFactory,
        clock: clock,
        scheduler: scheduler,
        transport: transport,
      );
      addTearDown(container.dispose);

      // Mount coordinator and outbox summary stream
      final subAuto = container.listen(
        syncAutoCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final subOutbox = container.listen(
        outboxSummaryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subAuto.close);
      addTearDown(subOutbox.close);
      await _flushAsync();

      // Before M6B bootstrap (initialized=false): local write schedules 0 timers
      final walletRepo = container.read(walletRepositoryProvider);
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: _uuid(1),
          name: 'Dompet Awal',
          type: WalletTypeValues.cash,
          initialBalance: 100000,
          openedOn: JakartaDate.parse('2026-12-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      await _flushAsync();
      expect(scheduler.activeTimers, isEmpty);
      expect(transport.pushedEnvelopes, isEmpty);

      // Mark cloud bootstrap initialized -> coordinator arms 2s debounce timer
      final db = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());
      await _flushAsync();
      expect(scheduler.activeTimers, hasLength(1));
      final firstTimer = scheduler.activeTimers.single;
      expect(firstTimer.delay, const Duration(seconds: 2));

      // Commit 2 more rapid mutations within 2s -> previous timers cancelled & coalesced
      clock.advance(const Duration(milliseconds: 500));
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: _uuid(2),
          name: 'Dompet Bank',
          type: WalletTypeValues.bank,
          initialBalance: 250000,
          openedOn: JakartaDate.parse('2026-12-01'),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.green,
        ),
      );
      await _flushAsync();
      expect(firstTimer.isActive, isFalse);
      expect(scheduler.activeTimers, hasLength(1));
      final secondTimer = scheduler.activeTimers.single;

      clock.advance(const Duration(milliseconds: 500));
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: _uuid(3),
          name: 'Dompet Cadangan',
          type: WalletTypeValues.ewallet,
          initialBalance: 50000,
          openedOn: JakartaDate.parse('2026-12-01'),
          iconKey: WalletIconKeyValues.wallet,
          colorKey: ColorKeyValues.amber,
        ),
      );
      await _flushAsync();
      expect(secondTimer.isActive, isFalse);
      expect(scheduler.activeTimers, hasLength(1));
      expect(transport.pushedEnvelopes, isEmpty);

      // Fire the single coalesced 2s timer -> 1 auto pass pushes all 3 ops
      scheduler.activeTimers.single.fire();
      await _flushAsync();
      expect(transport.pushedEnvelopes, hasLength(3));
      expect(
        container.read(syncAutoCoordinatorProvider).lastTriggerReason,
        AutoSyncTriggerReason.mutationDebounce,
      );
      expect(container.read(syncAutoCoordinatorProvider).autoDispatchCount, 1);
    });

    test('onResume enforces 30s pull cooldown when clean and pushes immediately when pending ops exist', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);

      final container = await _createHarness(
        owner: _ownerA,
        fakeAuth: FakeAuthAdapter(),
        dbFactory: InMemoryOwnerDatabaseFactory(),
        clock: clock,
        scheduler: scheduler,
        transport: transport,
      );
      addTearDown(container.dispose);

      final db = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(
        db,
        nowMs: clock.nowEpochMs(),
        lastPullAtMs: clock.nowEpochMs(),
      );
      final subAuto = container.listen(
        syncAutoCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final subOutbox = container.listen(
        outboxSummaryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subAuto.close);
      addTearDown(subOutbox.close);
      await _flushAsync();

      final coordinator = container.read(syncAutoCoordinatorProvider.notifier);

      // Resume after 10s (< 30s cooldown) -> skipped cleanly
      clock.advance(const Duration(seconds: 10));
      coordinator.onAppPaused();
      coordinator.onAppResumed();
      await _flushAsync();
      expect(transport.pullCallCount, 0);

      // Resume after another 25s (35s total >= 30s cooldown) -> triggers pull
      clock.advance(const Duration(seconds: 25));
      coordinator.onAppPaused();
      coordinator.onAppResumed();
      await _flushAsync();
      expect(transport.pullCallCount, 1);
      expect(
        container.read(syncAutoCoordinatorProvider).lastTriggerReason,
        AutoSyncTriggerReason.appResumePull,
      );

      // Resume again 5s later -> blocked by 30s cooldown
      clock.advance(const Duration(seconds: 5));
      coordinator.onAppPaused();
      coordinator.onAppResumed();
      await _flushAsync();
      expect(transport.pullCallCount, 1);

      // Add pending local mutation while paused -> onAppResumed fires immediately
      coordinator.onAppPaused();
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: _uuid(10),
              name: 'Tunai Resume',
              type: WalletTypeValues.cash,
              initialBalance: 75000,
              openedOn: JakartaDate.parse('2026-12-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      await _flushAsync();
      // Still paused -> zero timers armed while backgrounded
      expect(scheduler.activeTimers, isEmpty);

      coordinator.onAppResumed();
      await _flushAsync();
      expect(transport.pushedEnvelopes, hasLength(1));
      expect(
        container.read(syncAutoCoordinatorProvider).lastTriggerReason,
        AutoSyncTriggerReason.appResumePending,
      );
    });

    test('triggers automatic sync when offlineReturningOwner reconnects to authenticated', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);
      final fakeAuth = FakeAuthAdapter();
      final dbFactory = InMemoryOwnerDatabaseFactory();

      final container = await _createHarness(
        owner: _ownerA,
        fakeAuth: fakeAuth,
        dbFactory: dbFactory,
        clock: clock,
        scheduler: scheduler,
        transport: transport,
        startOfflineReturningOwner: true,
      );
      addTearDown(container.dispose);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.offlineReturningOwner,
      );

      final db = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());

      final subAuto = container.listen(
        syncAutoCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final subOutbox = container.listen(
        outboxSummaryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subAuto.close);
      addTearDown(subOutbox.close);
      await _flushAsync();

      // Write offline mutation -> 0 timers and 0 network calls while offline
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: _uuid(20),
              name: 'Dompet Luring',
              type: WalletTypeValues.cash,
              initialBalance: 120000,
              openedOn: JakartaDate.parse('2026-12-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.amber,
            ),
          );
      await _flushAsync();
      expect(scheduler.activeTimers, isEmpty);
      expect(transport.pushedEnvelopes, isEmpty);

      // Network returns and session refreshes -> transitions to authenticated
      fakeAuth.nextRefreshResult = AuthRefreshSucceeded(
        AuthSessionSnapshot(
          user: AuthUser(
            owner: _ownerA,
            email: '${_ownerA.userId}@example.test',
            emailConfirmed: true,
          ),
          expiresAtUtc: clock.nowUtc().add(const Duration(hours: 1)),
        ),
      );
      await container.read(authControllerProvider.notifier).refreshSession();
      await _flushAsync();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );
      expect(transport.pushedEnvelopes, hasLength(1));
      expect(
        container.read(syncAutoCoordinatorProvider).lastTriggerReason,
        AutoSyncTriggerReason.reconnect,
      );
    });

    test('schedules foreground one-shot retry timer for earliestNextRetryAtMs and cancels cleanly on onAppPaused', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);
      var failFirstAttempt = true;
      transport.customPushHandler = (envelope) async {
        if (failFirstAttempt) {
          failFirstAttempt = false;
          throw const SyncNetworkException('Simulasi gangguan jaringan');
        }
        transport.pushedEnvelopes.add(envelope);
        final nowMs = clock.nowEpochMs();
        return SyncPushReceipt(
          protocolVersion: kSyncProtocolVersion,
          outcome: SyncPushOutcome.accepted,
          reason: null,
          operationId: envelope.operationId,
          entityType: envelope.entityType,
          entityId: envelope.entityId,
          payloadHash: envelope.payloadHash,
          serverVersion: 1,
          seq: 14,
          serverSnapshot: <String, Object?>{
            ...envelope.payload,
            'version': 1,
            'created_at': nowMs,
            'updated_at': nowMs,
          },
          existingEntityId: null,
          committedAtMs: nowMs,
        );
      };

      final container = await _createHarness(
        owner: _ownerA,
        fakeAuth: FakeAuthAdapter(),
        dbFactory: InMemoryOwnerDatabaseFactory(),
        clock: clock,
        scheduler: scheduler,
        transport: transport,
      );
      addTearDown(container.dispose);

      final db = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());

      final subAuto = container.listen(
        syncAutoCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final subOutbox = container.listen(
        outboxSummaryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subAuto.close);
      addTearDown(subOutbox.close);
      await _flushAsync();

      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: _uuid(30),
              name: 'Dompet Backoff',
              type: WalletTypeValues.cash,
              initialBalance: 90000,
              openedOn: JakartaDate.parse('2026-12-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.red,
            ),
          );
      await _flushAsync();

      // Fire 2s mutation debounce -> fails with transient network error -> schedules persisted retry
      scheduler.activeTimers.single.fire();
      await _flushAsync();

      final summary = container.read(outboxSummaryProvider).asData!.value;
      expect(summary.retryCount, 1);
      expect(summary.earliestNextRetryAtMs, isNotNull);
      expect(scheduler.activeTimers, hasLength(1));
      final retryTimer = scheduler.activeTimers.single;
      expect(
        retryTimer.delay,
        Duration(
          milliseconds: summary.earliestNextRetryAtMs! - clock.nowEpochMs(),
        ),
      );
      expect(
        container.read(syncAutoCoordinatorProvider).hasPendingRetryTimer,
        isTrue,
      );

      // App pauses -> retry timer MUST be cancelled immediately
      final coordinator = container.read(syncAutoCoordinatorProvider.notifier);
      coordinator.onAppPaused();
      expect(retryTimer.isActive, isFalse);
      expect(scheduler.activeTimers, isEmpty);
      expect(
        container.read(syncAutoCoordinatorProvider).hasPendingRetryTimer,
        isFalse,
      );

      // App resumes halfway through backoff -> re-arms for remaining delay
      clock.advance(const Duration(seconds: 1));
      coordinator.onAppResumed();
      await _flushAsync();
      expect(scheduler.activeTimers, hasLength(1));
      final resumedTimer = scheduler.activeTimers.single;
      expect(
        resumedTimer.delay,
        Duration(
          milliseconds: summary.earliestNextRetryAtMs! - clock.nowEpochMs(),
        ),
      );

      // Advance past next_attempt_at and fire retry timer -> succeeds cleanly
      clock.advance(resumedTimer.delay + const Duration(milliseconds: 50));
      resumedTimer.fire();
      await _flushAsync();
      expect(transport.pushedEnvelopes, hasLength(1));
      expect(
        container.read(syncAutoCoordinatorProvider).lastTriggerReason,
        AutoSyncTriggerReason.backoffRetry,
      );
    });

    test('serializes cleanly with in-flight manual sync and picks up edit-during-send afterward', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);
      final pushGate = Completer<void>();
      transport.pushGate = pushGate;

      final container = await _createHarness(
        owner: _ownerA,
        fakeAuth: FakeAuthAdapter(),
        dbFactory: InMemoryOwnerDatabaseFactory(),
        clock: clock,
        scheduler: scheduler,
        transport: transport,
      );
      addTearDown(container.dispose);

      final db = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());

      final subAuto = container.listen(
        syncAutoCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final subOutbox = container.listen(
        outboxSummaryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subAuto.close);
      addTearDown(subOutbox.close);
      await _flushAsync();

      final walletRepo = container.read(walletRepositoryProvider);
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: _uuid(40),
          name: 'Dompet Manual',
          type: WalletTypeValues.cash,
          initialBalance: 100000,
          openedOn: JakartaDate.parse('2026-12-01'),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      await _flushAsync();

      // Start manual sync pass (held mid-flight by pushGate)
      final manualFuture = container
          .read(syncCenterControllerProvider.notifier)
          .pushNow();
      await _flushAsync();
      expect(container.read(syncCenterControllerProvider).isPushing, isTrue);

      // Trigger onAppResumed and commit a second wallet while manual push is in flight
      container.read(syncAutoCoordinatorProvider.notifier).onAppResumed();
      clock.advance(const Duration(milliseconds: 200));
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: _uuid(41),
          name: 'Dompet Saat Kirim',
          type: WalletTypeValues.bank,
          initialBalance: 200000,
          openedOn: JakartaDate.parse('2026-12-01'),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.green,
        ),
      );
      await _flushAsync();
      // Fire any armed debounce timer while manual push is still active -> zero overlap
      for (final t in scheduler.activeTimers) {
        t.fire();
      }
      await _flushAsync();
      expect(transport.maxConcurrentPushCalls, 1);

      // Release manual push gate -> manual completes; remaining work is picked up without overlap
      transport.pushGate = null;
      pushGate.complete();
      await manualFuture;
      await _flushAsync();

      // If the second op wasn't already swept in the manual loop, fire follow-up debounce
      for (final t in scheduler.activeTimers) {
        t.fire();
      }
      await _flushAsync();
      expect(transport.maxConcurrentPushCalls, 1);
      expect(transport.pushedEnvelopes, hasLength(2));
    });

    test('halts cleanly on pausedServerUnauthorized, pausedAuthRequired, pausedProtocolError, and open conflicts without silent overwrite', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));

      // --- Case 1: pausedServerUnauthorized ---
      {
        final scheduler = _FakeTimerScheduler();
        final transport = _AutoSyncTestTransport(clock);
        var serverAuthorized = false;
        transport.customPushHandler = (envelope) async {
          if (!serverAuthorized) {
            return SyncPushReceipt(
              protocolVersion: kSyncProtocolVersion,
              outcome: SyncPushOutcome.rejected,
              reason: kSyncOwnerNotAuthorizedReason,
              operationId: envelope.operationId,
              entityType: envelope.entityType,
              entityId: envelope.entityId,
              payloadHash: envelope.payloadHash,
              serverVersion: 0,
              seq: null,
              serverSnapshot: null,
              existingEntityId: null,
              committedAtMs: clock.nowEpochMs(),
            );
          }
          transport.pushedEnvelopes.add(envelope);
          return SyncPushReceipt(
            protocolVersion: kSyncProtocolVersion,
            outcome: SyncPushOutcome.accepted,
            reason: null,
            operationId: envelope.operationId,
            entityType: envelope.entityType,
            entityId: envelope.entityId,
            payloadHash: envelope.payloadHash,
            serverVersion: 1,
            seq: 14,
            serverSnapshot: <String, Object?>{
              ...envelope.payload,
              'version': 1,
              'created_at': clock.nowEpochMs(),
              'updated_at': clock.nowEpochMs(),
            },
            existingEntityId: null,
            committedAtMs: clock.nowEpochMs(),
          );
        };

        final container = await _createHarness(
          owner: _ownerA,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
        );
        addTearDown(container.dispose);

        final db = container.read(ownerDatabaseProvider)!;
        await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());
        final subAuto = container.listen(
          syncAutoCoordinatorProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final subOutbox = container.listen(
          outboxSummaryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(subAuto.close);
        addTearDown(subOutbox.close);
        await _flushAsync();

        await container
            .read(walletRepositoryProvider)
            .createWallet(
              CreateWalletCommand(
                operationId: _uuid(50),
                name: 'Dompet Unauth',
                type: WalletTypeValues.cash,
                initialBalance: 50000,
                openedOn: JakartaDate.parse('2026-12-01'),
                iconKey: WalletIconKeyValues.cash,
                colorKey: ColorKeyValues.indigo,
              ),
            );
        await _flushAsync();
        scheduler.activeTimers.single.fire();
        await _flushAsync();

        expect(
          container.read(syncAutoCoordinatorProvider).haltedStatus,
          SyncPushPassStatus.pausedServerUnauthorized,
        );
        expect(scheduler.activeTimers, isEmpty);

        // Resume does NOT spam auto-sync while halted
        clock.advance(const Duration(minutes: 2));
        container.read(syncAutoCoordinatorProvider.notifier).onAppPaused();
        container.read(syncAutoCoordinatorProvider.notifier).onAppResumed();
        await _flushAsync();
        expect(
          container.read(syncAutoCoordinatorProvider).autoDispatchCount,
          1,
        );

        // Manual retry after admin authorization clears halt cleanly
        serverAuthorized = true;
        final report = await container
            .read(syncCenterControllerProvider.notifier)
            .pushNow(scheduleImmediateRetry: true);
        await _flushAsync();
        expect(report.status, SyncPushPassStatus.completed);
        expect(
          container.read(syncAutoCoordinatorProvider).haltedStatus,
          isNull,
        );
      }

      // --- Case 2: pausedAuthRequired & pausedProtocolError ---
      for (final errorMode in const <String>['auth', 'protocol']) {
        final scheduler = _FakeTimerScheduler();
        final transport = _AutoSyncTestTransport(clock);
        final fakeAuth = FakeAuthAdapter();
        transport.customPushHandler = (envelope) async {
          if (errorMode == 'auth') {
            throw const SyncAuthExpiredException('Token tidak berlaku');
          }
          throw const SyncProtocolFailure('Respons tidak valid');
        };

        final container = await _createHarness(
          owner: _ownerA,
          fakeAuth: fakeAuth,
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
        );
        addTearDown(container.dispose);

        final db = container.read(ownerDatabaseProvider)!;
        await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());
        final subAuto = container.listen(
          syncAutoCoordinatorProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final subOutbox = container.listen(
          outboxSummaryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(subAuto.close);
        addTearDown(subOutbox.close);
        await _flushAsync();

        // Make auth refresh fail offline so worker stops in pausedAuthRequired
        if (errorMode == 'auth') {
          fakeAuth.nextRefreshResult = const AuthRefreshOffline(
            NetworkAuthFailure('Refresh offline'),
          );
        }

        await container
            .read(walletRepositoryProvider)
            .createWallet(
              CreateWalletCommand(
                operationId: _uuid(errorMode == 'auth' ? 51 : 52),
                name: 'Dompet Error $errorMode',
                type: WalletTypeValues.cash,
                initialBalance: 50000,
                openedOn: JakartaDate.parse('2026-12-01'),
                iconKey: WalletIconKeyValues.cash,
                colorKey: ColorKeyValues.indigo,
              ),
            );
        await _flushAsync();
        scheduler.activeTimers.single.fire();
        await _flushAsync();

        expect(
          container.read(syncAutoCoordinatorProvider).haltedStatus,
          errorMode == 'auth'
              ? SyncPushPassStatus.pausedAuthRequired
              : SyncPushPassStatus.pausedProtocolError,
        );
        expect(scheduler.activeTimers, isEmpty);

        clock.advance(const Duration(minutes: 2));
        container.read(syncAutoCoordinatorProvider.notifier).onAppPaused();
        container.read(syncAutoCoordinatorProvider.notifier).onAppResumed();
        await _flushAsync();
        expect(
          container.read(syncAutoCoordinatorProvider).autoDispatchCount,
          1,
        );
      }

      // --- Case 3: Open conflict halts auto-sync without silent overwrite ---
      {
        final scheduler = _FakeTimerScheduler();
        final transport = _AutoSyncTestTransport(clock);
        final container = await _createHarness(
          owner: _ownerA,
          fakeAuth: FakeAuthAdapter(),
          dbFactory: InMemoryOwnerDatabaseFactory(),
          clock: clock,
          scheduler: scheduler,
          transport: transport,
        );
        addTearDown(container.dispose);

        final db = container.read(ownerDatabaseProvider)!;
        await _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs());

        final wallet = await container
            .read(walletRepositoryProvider)
            .createWallet(
              CreateWalletCommand(
                operationId: _uuid(53),
                name: 'Dompet Konflik',
                type: WalletTypeValues.cash,
                initialBalance: 100000,
                openedOn: JakartaDate.parse('2026-12-01'),
                iconKey: WalletIconKeyValues.cash,
                colorKey: ColorKeyValues.indigo,
              ),
            );
        final conflictPayload = jsonEncode(<String, Object?>{
          'id': wallet.id,
          'name': 'Dompet Cloud',
          'type': WalletTypeValues.cash,
          'initial_balance': 999000,
          'opened_on': '2026-12-01',
          'icon_key': WalletIconKeyValues.cash,
          'color_key': ColorKeyValues.indigo,
          'archived_at': null,
          'deleted_at': null,
          'version': 2,
        });
        await db
            .into(db.syncConflicts)
            .insert(
              SyncConflictsCompanion.insert(
                id: _uuid(54),
                userId: _ownerA.userId,
                entityType: SyncEntityTypeValues.wallets,
                entityId: wallet.id,
                operationId: _uuid(53),
                baseVersion: 1,
                localRevision: 1,
                serverVersion: 2,
                localPayload: conflictPayload,
                serverPayload: Value(conflictPayload),
                reason: ConflictReasonValues.version,
                status: ConflictStatusValues.open,
                createdAt: clock.nowEpochMs(),
                updatedAt: clock.nowEpochMs(),
              ),
            );

        final subAuto = container.listen(
          syncAutoCoordinatorProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final subOutbox = container.listen(
          outboxSummaryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(subAuto.close);
        addTearDown(subOutbox.close);
        await _flushAsync();

        expect(scheduler.activeTimers, isEmpty);
        clock.advance(const Duration(minutes: 2));
        container.read(syncAutoCoordinatorProvider.notifier).onAppPaused();
        container.read(syncAutoCoordinatorProvider.notifier).onAppResumed();
        await _flushAsync();

        expect(transport.pushedEnvelopes, isEmpty);
        expect(transport.pullCallCount, 0);
        final intactWallet = await container
            .read(walletRepositoryProvider)
            .getWallet(wallet.id);
        expect(intactWallet?.name, 'Dompet Konflik');
        expect(intactWallet?.initialBalance, 100000);
      }
    });

    test('Owner A -> Owner B switch and dispose cancel pending timers with zero cross-owner leakage', () async {
      final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));
      final scheduler = _FakeTimerScheduler();
      final transport = _AutoSyncTestTransport(clock);
      final fakeAuth = FakeAuthAdapter();
      final dbFactory = InMemoryOwnerDatabaseFactory();

      fakeAuth.seedAccount(
        userId: _ownerB.userId,
        email: '${_ownerB.userId}@example.test',
        password: 'Password123!',
      );

      final container = await _createHarness(
        owner: _ownerA,
        fakeAuth: fakeAuth,
        dbFactory: dbFactory,
        clock: clock,
        scheduler: scheduler,
        transport: transport,
      );

      final dbA = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(dbA, nowMs: clock.nowEpochMs());

      final subAuto = container.listen(
        syncAutoCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final subOutbox = container.listen(
        outboxSummaryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      await _flushAsync();

      // Owner A creates local wallet -> 2s timer armed
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: _uuid(60),
              name: 'Rahasia Owner A',
              type: WalletTypeValues.cash,
              initialBalance: 777000,
              openedOn: JakartaDate.parse('2026-12-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      await _flushAsync();
      expect(scheduler.activeTimers, hasLength(1));
      final ownerATimer = scheduler.activeTimers.single;

      // Owner A signs out -> timer immediately cancelled
      await container.read(authControllerProvider.notifier).signOut();
      await _flushAsync();
      expect(ownerATimer.isActive, isFalse);
      expect(scheduler.activeTimers, isEmpty);

      // Owner B signs in -> firing stale Owner A callback does nothing
      final loginB = await container
          .read(authControllerProvider.notifier)
          .signIn(
            email: '${_ownerB.userId}@example.test',
            password: 'Password123!',
          );
      expect(loginB, isNull);
      await _flushAsync();
      ownerATimer.callback();
      await _flushAsync();
      expect(transport.pushedEnvelopes, isEmpty);

      // Owner B creates own wallet -> timer armed, then container dispose cancels it
      final dbB = container.read(ownerDatabaseProvider)!;
      await _seedInitializedCheckpoint(dbB, nowMs: clock.nowEpochMs());
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: _uuid(61),
              name: 'Dompet Owner B',
              type: WalletTypeValues.cash,
              initialBalance: 123000,
              openedOn: JakartaDate.parse('2026-12-01'),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );
      await _flushAsync();
      expect(scheduler.activeTimers, hasLength(1));
      final ownerBTimer = scheduler.activeTimers.single;

      subAuto.close();
      subOutbox.close();
      container.dispose();
      expect(ownerBTimer.isActive, isFalse);
      expect(transport.pushedEnvelopes, isEmpty);
    });
  });

  group('M6D Sync Center UI Honesty & Responsive A11y', () {
    testWidgets(
      'displays honest auto-sync vs manual-only mode across 360dp, 200% text scale, light/dark, and offline states without overflow',
      (tester) async {
        final clock = _MutableClock(DateTime.utc(2026, 12, 23, 2, 0));

        Future<void> pumpSyncCenter({
          required bool enableM6D,
          required bool offline,
          required bool dark,
        }) async {
          final transport = _AutoSyncTestTransport(clock);
          final scheduler = _FakeTimerScheduler();
          final fakeAuth = FakeAuthAdapter();
          final dbFactory = InMemoryOwnerDatabaseFactory();

          final container = await tester.runAsync(
            () => _createHarness(
              owner: _ownerA,
              fakeAuth: fakeAuth,
              dbFactory: dbFactory,
              clock: clock,
              scheduler: scheduler,
              transport: transport,
              enableM6D: enableM6D,
              startOfflineReturningOwner: offline,
            ),
          );
          addTearDown(container!.dispose);

          final db = container.read(ownerDatabaseProvider)!;
          await tester.runAsync(
            () => _seedInitializedCheckpoint(db, nowMs: clock.nowEpochMs()),
          );

          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 800),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: MaterialApp(
                  theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
                  home: CashFlowFeedbackHost(
                    owner: _ownerA,
                    child: const SyncCenterScreen(),
                  ),
                ),
              ),
            ),
          );
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        }

        const manualFootnote =
            'Sinkronisasi berjalan manual saat Anda menekan tombol perbarui. Setiap konflik membutuhkan pilihan Anda sebelum data digantikan.';
        const autoFootnote =
            'Sinkronisasi berjalan otomatis saat aplikasi aktif dan terhubung ke internet. Anda tetap dapat memperbarui secara manual kapan saja, dan setiap konflik selalu membutuhkan pilihan Anda sebelum data digantikan.';

        // 1. M6D disabled (manual only, light & dark mode, 360dp, 200% text)
        for (final dark in [false, true]) {
          await pumpSyncCenter(enableM6D: false, offline: false, dark: dark);
          expect(find.text('Perbarui data cloud'), findsOneWidget);
          expect(find.text('Ringkasan sinkronisasi'), findsNothing);
          expect(find.text('Detail teknis'), findsNothing);
          await tester.scrollUntilVisible(
            find.text(manualFootnote),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text(manualFootnote), findsOneWidget);
          expect(find.text(autoFootnote), findsNothing);
          expect(tester.takeException(), isNull);
        }

        // 2. M6D enabled online (light & dark mode, 360dp, 200% text)
        for (final dark in [false, true]) {
          await pumpSyncCenter(enableM6D: true, offline: false, dark: dark);
          expect(find.text('Perbarui data cloud'), findsOneWidget);
          expect(find.text('Ringkasan sinkronisasi'), findsNothing);
          expect(find.text('Detail teknis'), findsNothing);
          await tester.scrollUntilVisible(
            find.text(autoFootnote),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text(autoFootnote), findsOneWidget);
          expect(find.text(manualFootnote), findsNothing);
          expect(tester.takeException(), isNull);
        }

        // 3. M6D enabled offline returning owner (light mode, 360dp, 200% text)
        await pumpSyncCenter(enableM6D: true, offline: true, dark: false);
        expect(find.text('Perbarui data cloud'), findsNothing);
        expect(find.text('Luring — tersimpan di perangkat'), findsOneWidget);
        expect(find.text('Ringkasan sinkronisasi'), findsNothing);
        expect(find.text('Detail teknis'), findsNothing);
        await tester.scrollUntilVisible(
          find.text(autoFootnote),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text(autoFootnote), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
