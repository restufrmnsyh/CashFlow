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
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/sync/sync_crypto.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/sync/sync_pull_protocol.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/features/synchronization/presentation/sync_center_screen.dart';
import 'package:cashflow/features/synchronization/presentation/sync_conflict_screen.dart';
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
final _clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 40));
final _nowMs = _clock.nowEpochMs();

String _uuid(int n) =>
    'a0000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

final class _MockDualTransport implements SyncPushTransport, SyncPullTransport {
  _MockDualTransport();

  final List<SyncOperationEnvelope> pushedEnvelopes = <SyncOperationEnvelope>[];

  @override
  Future<SyncPushReceipt> pushOperation({
    required SyncOperationEnvelope envelope,
    required SyncCancelToken cancelToken,
  }) async {
    pushedEnvelopes.add(envelope);
    final isAccept = envelope.action == OutboxActionValues.acceptRemote;
    return SyncPushReceipt(
      protocolVersion: kSyncProtocolVersion,
      outcome: SyncPushOutcome.accepted,
      reason: null,
      operationId: envelope.operationId,
      entityType: envelope.entityType,
      entityId: envelope.entityId,
      payloadHash: envelope.payloadHash,
      serverVersion: isAccept ? envelope.baseVersion : envelope.baseVersion + 1,
      seq: isAccept ? null : 15,
      serverSnapshot: <String, Object?>{
        ...envelope.payload,
        'version': isAccept ? envelope.baseVersion : envelope.baseVersion + 1,
        'created_at': _nowMs,
        'updated_at': _nowMs + 1000,
      },
      existingEntityId: null,
      committedAtMs: _nowMs + 1000,
    );
  }

  @override
  Future<SyncPullPage> pullPage({
    required SyncPullRequest request,
    required SyncCancelToken cancelToken,
  }) async {
    final highWater = request.highWater ?? 13;
    return SyncPullPage.parse(<String, Object?>{
      'protocol_version': kSyncProtocolVersion,
      'owner_id': request.owner.userId,
      'cursor': request.cursor,
      'high_water': highWater,
      'next_cursor': highWater,
      'has_more': false,
      'entries': const <Object?>[],
    }, request);
  }
}

Future<ProviderContainer> _buildSignedInContainer({
  required OwnerIdentity owner,
  required FakeAuthAdapter fakeAuth,
  required InMemoryOwnerDatabaseFactory dbFactory,
  AppBuildMode buildMode = AppBuildMode.debug,
  CashFlowEnvironment environment = CashFlowEnvironment.local,
  bool enableM6A = true,
  bool enableM6B = true,
  bool enableM6C = true,
  _MockDualTransport? transport,
  Directory? evidenceDir,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  fakeAuth.seedAccount(
    userId: owner.userId,
    email: '${owner.userId}@example.test',
    password: 'Password123!',
  );

  final activeTransport = transport ?? _MockDualTransport();
  final config = SupabaseClientConfig(
    environment: environment,
    url: environment == CashFlowEnvironment.production
        ? Uri.parse('https://prod-placeholder.supabase.co')
        : Uri.parse('http://127.0.0.1:54321'),
    publishableKey: 'sb_publishable_local_test_key_123456789012345',
    authCallbackUri: cashFlowAuthCallbackUri,
  );

  final container = ProviderContainer(
    overrides: [
      appBuildModeProvider.overrideWithValue(buildMode),
      appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
      supabaseConfigProvider.overrideWithValue(SupabaseConfigReady(config)),
      cashFlowClockProvider.overrideWithValue(_clock),
      syncPushPolicyProvider.overrideWithValue(
        SyncPushPolicy(
          enableLocalPush: enableM6A,
          enableStagingPush: enableM6A,
          authorizedStagingOwnerIds: <String>{owner.userId},
        ),
      ),
      syncPullPolicyProvider.overrideWithValue(
        SyncPushPolicy(
          enableLocalPush: enableM6B,
          enableStagingPush: enableM6B,
          authorizedStagingOwnerIds: <String>{owner.userId},
        ),
      ),
      syncConflictResolutionPolicyProvider.overrideWithValue(
        SyncPushPolicy(
          enableLocalPush: enableM6C,
          enableStagingPush: enableM6C,
          authorizedStagingOwnerIds: <String>{owner.userId},
        ),
      ),
      localOnboardingAuthorizationPolicyProvider.overrideWithValue(
        const LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        ),
      ),
      authTerminationBarrierProvider.overrideWithValue(
        MemoryAuthTerminationBarrier(),
      ),
      secureKeyValueStoreProvider.overrideWithValue(
        InMemorySecureKeyValueStore(),
      ),
      authAdapterOverrideProvider.overrideWithValue(fakeAuth),
      ownerDatabaseFactoryProvider.overrideWithValue(dbFactory),
      syncPushTransportOverrideProvider.overrideWithValue(activeTransport),
      syncPullTransportOverrideProvider.overrideWithValue(activeTransport),
      if (evidenceDir != null)
        pullConflictEvidenceDirectoryProvider.overrideWithValue(
          () async => evidenceDir,
        ),
    ],
  );

  await container.read(coldStartBootstrapProvider.future);
  final authCtrl = container.read(authControllerProvider.notifier);
  await authCtrl.signIn(
    email: '${owner.userId}@example.test',
    password: 'Password123!',
  );
  return container;
}

Future<void> _seedBaseOwnerLedger(
  AppDatabase db, {
  bool cloudInitialized = true,
  int cursor = 13,
}) async {
  final ownerId = db.owner.userId;
  await db
      .into(db.profiles)
      .insert(
        ProfilesCompanion.insert(
          id: _uuid(1),
          userId: ownerId,
          displayName: 'Budi',
          onboardingCompletedAt: Value(_nowMs),
          createdAt: _nowMs,
          updatedAt: _nowMs,
          version: const Value(1),
        ),
      );
  await db
      .into(db.wallets)
      .insert(
        WalletsCompanion.insert(
          id: _uuid(2),
          userId: ownerId,
          name: 'Dompet Tunai',
          type: WalletTypeValues.cash,
          initialBalance: const Value(500000),
          openedOn: '2026-10-01',
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.indigo,
          createdAt: _nowMs,
          updatedAt: _nowMs,
          version: const Value(1),
        ),
      );
  await db
      .into(db.categories)
      .insert(
        CategoriesCompanion.insert(
          id: _uuid(3),
          userId: ownerId,
          name: 'Makan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
          createdAt: _nowMs,
          updatedAt: _nowMs,
          version: const Value(1),
        ),
      );
  if (cloudInitialized) {
    await db
        .into(db.syncCheckpoints)
        .insert(
          SyncCheckpointsCompanion.insert(
            userId: ownerId,
            stream: const Value(SyncStreamValues.domain),
            cursor: Value(cursor),
            initialized: const Value(true),
            lastPullAt: Value(_nowMs),
            createdAt: _nowMs,
            updatedAt: _nowMs,
          ),
        );
  }
}

Future<String> _seedTransactionConflict(
  AppDatabase db, {
  String reason = ConflictReasonValues.version,
  String? conflictId,
  int localAmount = 35000,
  int remoteAmount = 38000,
  int? remoteDeletedAt,
}) async {
  final ownerId = db.owner.userId;
  final txId = _uuid(10);
  final opId = _uuid(11);
  final cid = conflictId ?? _uuid(12);
  final localMap = <String, Object?>{
    'id': txId,
    'wallet_id': _uuid(2),
    'category_id': _uuid(3),
    'kind': TransactionKindValues.expense,
    'amount': localAmount,
    'occurred_at': _nowMs,
    'occurred_on': '2026-11-24',
    'note': 'Makan siang',
    'negative_balance_confirmed': false,
    'deleted_at': null,
  };
  final remoteMap = <String, Object?>{
    'id': txId,
    'wallet_id': _uuid(2),
    'category_id': _uuid(3),
    'kind': TransactionKindValues.expense,
    'amount': remoteAmount,
    'occurred_at': _nowMs + 300000,
    'occurred_on': '2026-11-24',
    'note': 'Makan siang cloud',
    'negative_balance_confirmed': false,
    'created_at': _nowMs,
    'updated_at': _nowMs + 300000,
    'deleted_at': remoteDeletedAt,
    'version': 2,
  };
  final localJson = encodeSyncCanonicalJson(localMap);
  final remoteJson = encodeSyncCanonicalJson(remoteMap);

  await db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          id: txId,
          userId: ownerId,
          walletId: _uuid(2),
          categoryId: _uuid(3),
          kind: TransactionKindValues.expense,
          amount: localAmount,
          occurredAt: _nowMs,
          occurredOn: '2026-11-24',
          note: const Value('Makan siang'),
          createdAt: _nowMs,
          updatedAt: _nowMs,
          version: const Value(1),
        ),
      );
  await db
      .into(db.entitySyncState)
      .insert(
        EntitySyncStateCompanion.insert(
          userId: ownerId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: txId,
          localRevision: 2,
          acknowledgedLocalRevision: const Value(1),
          serverVersion: const Value(2),
          remotePayload: Value(remoteJson),
          dirty: const Value(true),
        ),
      );
  await db
      .into(db.syncOutbox)
      .insert(
        SyncOutboxCompanion.insert(
          operationId: opId,
          userId: ownerId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: txId,
          action: OutboxActionValues.update,
          localRevision: 2,
          baseVersion: const Value(1),
          payload: localJson,
          payloadHash: Value(sha256Utf8Hex(localJson)),
          sealedAt: Value(_nowMs),
          status: OutboxStatusValues.conflict,
          createdAt: _nowMs,
        ),
      );
  await db
      .into(db.syncConflicts)
      .insert(
        SyncConflictsCompanion.insert(
          id: cid,
          userId: ownerId,
          operationId: opId,
          entityType: SyncEntityTypeValues.transactions,
          entityId: txId,
          reason: reason,
          baseVersion: 1,
          serverVersion: 2,
          localRevision: 2,
          localPayload: localJson,
          serverPayload: Value(remoteJson),
          status: ConflictStatusValues.open,
          createdAt: _nowMs,
          updatedAt: _nowMs,
        ),
      );
  return cid;
}

Widget _wrapRouterApp(
  ProviderContainer container, {
  bool dark = false,
  double textScale = 1.0,
}) => UncontrolledProviderScope(
  container: container,
  child: Consumer(
    builder: (context, ref, _) {
      final router = ref.watch(appRouterProvider);
      final owner = ref.watch(activeOwnerIdentityProvider);
      return MaterialApp.router(
        theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: CashFlowFeedbackHost(owner: owner, child: child!),
        ),
      );
    },
  ),
);

Future<void> _waitForOwnerReady(ProviderContainer container) async {
  container.read(ownerBootstrapControllerProvider);
  for (var i = 0; i < 60; i++) {
    if (container.read(ownerBootstrapControllerProvider).status ==
        OwnerBootstrapStatus.ready) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<void> _pumpAsyncSettled(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('M6C Conflict Routing, Ownership Isolation & Fail-Closed Gating', () {
    testWidgets(
      '/account/sync/conflicts/:id loads valid owner conflict and renders neutral unavailable for invalid, missing, and foreign IDs',
      (tester) async {
        final fakeAuth = FakeAuthAdapter();
        final dbFactory = const InMemoryOwnerDatabaseFactory();
        late ProviderContainer container;
        late String conflictId;
        await tester.runAsync(() async {
          container = await _buildSignedInContainer(
            owner: _ownerA,
            fakeAuth: fakeAuth,
            dbFactory: dbFactory,
          );
          final dbA = container.read(requiredOwnerDatabaseProvider);
          await _seedBaseOwnerLedger(dbA);
          conflictId = await _seedTransactionConflict(dbA);
          await _waitForOwnerReady(container);
        });
        addTearDown(container.dispose);

        await tester.pumpWidget(_wrapRouterApp(container));
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);

        // 1. Valid owner conflict displays resolved financial fields
        router.go('/account/sync/conflicts/$conflictId');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Selesaikan konflik'), findsOneWidget);
        expect(find.text('Makan siang'), findsWidgets);
        expect(find.text('Versi perangkat'), findsOneWidget);
        expect(find.text('Versi cloud'), findsOneWidget);
        expect(find.text('−Rp35.000'), findsOneWidget);
        expect(find.text('−Rp38.000'), findsOneWidget);
        expect(find.text('Dompet Tunai'), findsNWidgets(2));
        expect(find.text('Makan'), findsNWidgets(2));
        expect(find.text('Belum dipilih'), findsOneWidget);

        // 2. Invalid UUID -> neutral unavailable
        router.go('/account/sync/conflicts/not-a-valid-uuid');
        await tester.pumpAndSettle();
        expect(find.text('Konflik tidak tersedia'), findsOneWidget);
        expect(find.text('Kembali'), findsOneWidget);

        // 3. Missing UUID -> neutral unavailable
        router.go('/account/sync/conflicts/${_uuid(999)}');
        await tester.pumpAndSettle();
        expect(find.text('Konflik tidak tersedia'), findsOneWidget);

        // 4. Switch to Owner B -> Owner A's conflict UUID is neutral unavailable
        fakeAuth.seedAccount(
          userId: _ownerB.userId,
          email: '${_ownerB.userId}@example.test',
          password: 'Password123!',
        );
        await tester.runAsync(() async {
          await container.read(authControllerProvider.notifier).signOut();
          await container
              .read(authControllerProvider.notifier)
              .signIn(
                email: '${_ownerB.userId}@example.test',
                password: 'Password123!',
              );
          final dbB = container.read(requiredOwnerDatabaseProvider);
          await _seedBaseOwnerLedger(dbB);
          await _waitForOwnerReady(container);
        });
        await tester.pumpAndSettle();

        router.go('/account/sync/conflicts/$conflictId');
        await tester.pumpAndSettle();
        expect(find.text('Konflik tidak tersedia'), findsOneWidget);
        expect(find.text('Makan siang'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'M6C fails closed in production and release+local builds (conflicts read-only, detail route unavailable)',
      (tester) async {
        for (final scenario in [
          (mode: AppBuildMode.release, env: CashFlowEnvironment.local),
          (mode: AppBuildMode.debug, env: CashFlowEnvironment.production),
          (mode: AppBuildMode.release, env: CashFlowEnvironment.production),
        ]) {
          final fakeAuth = FakeAuthAdapter();
          final dbFactory = const InMemoryOwnerDatabaseFactory();
          late ProviderContainer container;
          late String cid;
          await tester.runAsync(() async {
            container = await _buildSignedInContainer(
              owner: _ownerA,
              fakeAuth: fakeAuth,
              dbFactory: dbFactory,
              buildMode: scenario.mode,
              environment: scenario.env,
              enableM6A: true,
              enableM6B: true,
              enableM6C: true,
            );
            final db = container.read(requiredOwnerDatabaseProvider);
            await _seedBaseOwnerLedger(db);
            cid = await _seedTransactionConflict(db);
          });
          addTearDown(container.dispose);

          expect(
            container.read(syncConflictResolutionEnabledProvider),
            isFalse,
          );

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: CashFlowTheme.light,
                home: CashFlowFeedbackHost(
                  owner: _ownerA,
                  child: const SyncCenterScreen(),
                ),
              ),
            ),
          );
          await _pumpAsyncSettled(tester);

          expect(find.text('Periksa konflik'), findsNothing);
          expect(find.text('Tersinkron'), findsNothing);
          await tester.scrollUntilVisible(
            find.textContaining(
              'Penyelesaian konflik belum aktif pada build ini',
            ),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.textContaining(
              'Penyelesaian konflik belum aktif pada build ini',
            ),
            findsOneWidget,
          );

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: CashFlowTheme.light,
                home: CashFlowFeedbackHost(
                  owner: _ownerA,
                  child: SyncConflictScreen(conflictId: cid),
                ),
              ),
            ),
          );
          await _pumpAsyncSettled(tester);
          expect(find.text('Konflik tidak tersedia'), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  });

  group('M6C Resolution Flow, Guardrails & Confirmation Dialogs', () {
    testWidgets(
      'enforces no-default-selection, transitions Versi perangkat & Versi cloud to resolution_pending (never instant resolved), and syncs accept_remote to completion',
      (tester) async {
        final fakeAuth = FakeAuthAdapter();
        final dbFactory = const InMemoryOwnerDatabaseFactory();
        final transport = _MockDualTransport();
        late ProviderContainer container;
        late AppDatabase db;
        late String cid;
        await tester.runAsync(() async {
          container = await _buildSignedInContainer(
            owner: _ownerA,
            fakeAuth: fakeAuth,
            dbFactory: dbFactory,
            transport: transport,
          );
          db = container.read(requiredOwnerDatabaseProvider);
          await _seedBaseOwnerLedger(db);
          cid = await _seedTransactionConflict(db);
        });
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: CashFlowTheme.light,
              home: CashFlowFeedbackHost(
                owner: _ownerA,
                child: SyncConflictScreen(conflictId: cid),
              ),
            ),
          ),
        );
        await _pumpAsyncSettled(tester);

        // Initially no choice selected -> primary CTA disabled
        expect(find.text('Belum dipilih'), findsOneWidget);
        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Gunakan versi ini',
        );
        expect(ctaFinder, findsOneWidget);
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNull);

        // Tap Versi cloud -> CTA enabled, Pilihan updated
        await tester.tap(find.byKey(const ValueKey('conflict-card-remote')));
        await tester.pumpAndSettle();
        expect(find.text('Belum dipilih'), findsNothing);
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNotNull);

        // Submit -> transitions to resolution_pending (NOT resolved) & local tx untouched!
        await tester.ensureVisible(ctaFinder);
        await tester.tap(ctaFinder);
        await _pumpAsyncSettled(tester);

        expect(find.text('Menunggu konfirmasi server'), findsOneWidget);
        expect(find.text('Sinkronkan sekarang'), findsOneWidget);
        final conflictPending = await tester.runAsync(
          () => (db.select(
            db.syncConflicts,
          )..where((t) => t.id.equals(cid))).getSingle(),
        );
        expect(conflictPending!.status, ConflictStatusValues.resolutionPending);
        expect(conflictPending.resolution, ConflictResolutionValues.server);
        final txBeforeAck = await tester.runAsync(
          () => (db.select(
            db.transactions,
          )..where((t) => t.id.equals(_uuid(10)))).getSingle(),
        );
        expect(txBeforeAck!.amount, 35000);

        // Tap Sinkronkan sekarang -> sends accept_remote -> resolves conflict & updates local tx
        final syncBtn = find.widgetWithText(
          FilledButton,
          'Sinkronkan sekarang',
        );
        await tester.tap(syncBtn);
        await _pumpAsyncSettled(tester);

        expect(transport.pushedEnvelopes, hasLength(1));
        expect(
          transport.pushedEnvelopes.single.action,
          OutboxActionValues.acceptRemote,
        );
        final conflictResolved = await tester.runAsync(
          () => (db.select(
            db.syncConflicts,
          )..where((t) => t.id.equals(cid))).getSingle(),
        );
        expect(conflictResolved!.status, ConflictStatusValues.resolved);
        final txAfterAck = await tester.runAsync(
          () => (db.select(
            db.transactions,
          )..where((t) => t.id.equals(_uuid(10)))).getSingle(),
        );
        expect(txAfterAck!.amount, 38000);
        expect(find.text('Konflik telah diselesaikan'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'tombstone restore requires explicit confirmation dialog, cancel writes nothing, and non-restorable wallet blocks Versi perangkat',
      (tester) async {
        final fakeAuth = FakeAuthAdapter();
        final dbFactory = const InMemoryOwnerDatabaseFactory();
        late ProviderContainer container;
        late AppDatabase db;
        late String txCid;
        await tester.runAsync(() async {
          container = await _buildSignedInContainer(
            owner: _ownerA,
            fakeAuth: fakeAuth,
            dbFactory: dbFactory,
          );
          db = container.read(requiredOwnerDatabaseProvider);
          await _seedBaseOwnerLedger(db);
          txCid = await _seedTransactionConflict(
            db,
            reason: ConflictReasonValues.deleted,
            remoteDeletedAt: _nowMs + 300000,
          );
        });
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: CashFlowTheme.light,
              home: CashFlowFeedbackHost(
                owner: _ownerA,
                child: SyncConflictScreen(conflictId: txCid),
              ),
            ),
          ),
        );
        await _pumpAsyncSettled(tester);

        expect(find.text('Dihapus di cloud'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('conflict-card-local')));
        await tester.pumpAndSettle();

        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Gunakan versi ini',
        );
        await tester.ensureVisible(ctaFinder);
        await tester.tap(ctaFinder);
        await tester.pumpAndSettle();

        // Explicit tombstone confirmation dialog appears
        expect(find.text('Pulihkan catatan dari perangkat?'), findsOneWidget);
        // Cancel -> conflict stays open
        await tester.tap(find.widgetWithText(FilledButton, 'Batal'));
        await tester.pumpAndSettle();
        var conflictRow = await tester.runAsync(
          () => (db.select(
            db.syncConflicts,
          )..where((t) => t.id.equals(txCid))).getSingle(),
        );
        expect(conflictRow!.status, ConflictStatusValues.open);

        // Confirm -> transitions to resolution_pending with update op
        await tester.tap(ctaFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Tetap pulihkan'));
        await _pumpAsyncSettled(tester);

        conflictRow = await tester.runAsync(
          () => (db.select(
            db.syncConflicts,
          )..where((t) => t.id.equals(txCid))).getSingle(),
        );
        expect(conflictRow!.status, ConflictStatusValues.resolutionPending);
        expect(conflictRow.resolution, ConflictResolutionValues.local);
        expect(find.text('Menunggu konfirmasi server'), findsOneWidget);

        // Unmount txCid screen cleanly before seeding and mounting walletCid
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        // Non-restorable deleted wallet disables Versi perangkat
        final walletCid = _uuid(40);
        await tester.runAsync(() async {
          final walletLocal = encodeSyncCanonicalJson(<String, Object?>{
            'id': _uuid(2),
            'name': 'Dompet Tunai Baru',
            'type': WalletTypeValues.cash,
            'initial_balance': 500000,
            'opened_on': '2026-10-01',
            'icon_key': WalletIconKeyValues.cash,
            'color_key': ColorKeyValues.indigo,
            'archived_at': null,
            'deleted_at': null,
          });
          final walletRemote = encodeSyncCanonicalJson(<String, Object?>{
            'id': _uuid(2),
            'name': 'Dompet Tunai',
            'type': WalletTypeValues.cash,
            'initial_balance': 500000,
            'opened_on': '2026-10-01',
            'icon_key': WalletIconKeyValues.cash,
            'color_key': ColorKeyValues.indigo,
            'archived_at': null,
            'created_at': _nowMs,
            'updated_at': _nowMs + 1000,
            'deleted_at': _nowMs + 1000,
            'version': 2,
          });
          await db.transaction(() async {
            await db
                .into(db.entitySyncState)
                .insert(
                  EntitySyncStateCompanion.insert(
                    userId: _ownerA.userId,
                    entityType: SyncEntityTypeValues.wallets,
                    entityId: _uuid(2),
                    localRevision: 2,
                    serverVersion: const Value(2),
                    dirty: const Value(true),
                  ),
                );
            await db
                .into(db.syncOutbox)
                .insert(
                  SyncOutboxCompanion.insert(
                    operationId: _uuid(41),
                    userId: _ownerA.userId,
                    entityType: SyncEntityTypeValues.wallets,
                    entityId: _uuid(2),
                    action: OutboxActionValues.update,
                    localRevision: 2,
                    baseVersion: const Value(1),
                    payload: walletLocal,
                    payloadHash: Value(sha256Utf8Hex(walletLocal)),
                    sealedAt: Value(_nowMs),
                    status: OutboxStatusValues.conflict,
                    createdAt: _nowMs,
                  ),
                );
            await db
                .into(db.syncConflicts)
                .insert(
                  SyncConflictsCompanion.insert(
                    id: walletCid,
                    userId: _ownerA.userId,
                    operationId: _uuid(41),
                    entityType: SyncEntityTypeValues.wallets,
                    entityId: _uuid(2),
                    reason: ConflictReasonValues.deleted,
                    baseVersion: 1,
                    serverVersion: 2,
                    localRevision: 2,
                    localPayload: walletLocal,
                    serverPayload: Value(walletRemote),
                    status: ConflictStatusValues.open,
                    createdAt: _nowMs,
                    updatedAt: _nowMs,
                  ),
                );
          });
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: CashFlowTheme.light,
              home: CashFlowFeedbackHost(
                owner: _ownerA,
                child: SyncConflictScreen(conflictId: walletCid),
              ),
            ),
          ),
        );
        await _pumpAsyncSettled(tester);

        expect(
          find.text(
            'Catatan ini telah dihapus di cloud dan tidak dapat dipulihkan.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('conflict-card-local')));
        await tester.pumpAndSettle();
        expect(find.text('Belum dipilih'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'distinct-ID unique conflict prompts explicit duplicate retirement confirmation mentioning dependent local transfers',
      (tester) async {
        final fakeAuth = FakeAuthAdapter();
        final dbFactory = const InMemoryOwnerDatabaseFactory();
        late ProviderContainer container;
        late AppDatabase db;
        final feeCid = _uuid(24);
        await tester.runAsync(() async {
          container = await _buildSignedInContainer(
            owner: _ownerA,
            fakeAuth: fakeAuth,
            dbFactory: dbFactory,
          );
          db = container.read(requiredOwnerDatabaseProvider);
          await _seedBaseOwnerLedger(db);
          // Second wallet for transfer
          await db
              .into(db.wallets)
              .insert(
                WalletsCompanion.insert(
                  id: _uuid(20),
                  userId: _ownerA.userId,
                  name: 'Rekening Bank',
                  type: WalletTypeValues.bank,
                  initialBalance: const Value(1000000),
                  openedOn: '2026-10-01',
                  iconKey: WalletIconKeyValues.bank,
                  colorKey: ColorKeyValues.green,
                  createdAt: _nowMs,
                  updatedAt: _nowMs,
                  version: const Value(1),
                ),
              );
          // Local duplicate transfer_fee category + dependent transfer
          final localFeeId = _uuid(21);
          final remoteFeeId = _uuid(22);
          final feeOpId = _uuid(23);
          await db
              .into(db.categories)
              .insert(
                CategoriesCompanion.insert(
                  id: localFeeId,
                  userId: _ownerA.userId,
                  name: 'Biaya transfer',
                  kind: CategoryKindValues.expense,
                  iconKey: CategoryIconKeyValues.transfer,
                  colorKey: ColorKeyValues.indigo,
                  systemKey: const Value(CategorySystemKeyValues.transferFee),
                  createdAt: _nowMs,
                  updatedAt: _nowMs,
                  version: const Value(0),
                ),
              );
          await db
              .into(db.transfers)
              .insert(
                TransfersCompanion.insert(
                  id: _uuid(25),
                  userId: _ownerA.userId,
                  sourceWalletId: _uuid(20),
                  destinationWalletId: _uuid(2),
                  amount: 100000,
                  feeAmount: const Value(2500),
                  feeCategoryId: Value(localFeeId),
                  occurredAt: _nowMs,
                  occurredOn: '2026-11-24',
                  createdAt: _nowMs,
                  updatedAt: _nowMs,
                  version: const Value(0),
                ),
              );
          final localFeeJson = encodeSyncCanonicalJson(<String, Object?>{
            'id': localFeeId,
            'name': 'Biaya transfer',
            'kind': CategoryKindValues.expense,
            'icon_key': CategoryIconKeyValues.transfer,
            'color_key': ColorKeyValues.indigo,
            'system_key': CategorySystemKeyValues.transferFee,
            'archived_at': null,
            'deleted_at': null,
          });
          final remoteFeeJson = jsonEncode(<String, Object?>{
            '_existing_entity_id': remoteFeeId,
            'id': remoteFeeId,
            'name': 'Biaya transfer',
            'kind': CategoryKindValues.expense,
            'icon_key': CategoryIconKeyValues.transfer,
            'color_key': ColorKeyValues.indigo,
            'system_key': CategorySystemKeyValues.transferFee,
            'archived_at': null,
            'created_at': _nowMs,
            'updated_at': _nowMs,
            'deleted_at': null,
            'version': 1,
          });
          await db
              .into(db.entitySyncState)
              .insert(
                EntitySyncStateCompanion.insert(
                  userId: _ownerA.userId,
                  entityType: SyncEntityTypeValues.categories,
                  entityId: localFeeId,
                  localRevision: 1,
                  serverVersion: const Value(0),
                  dirty: const Value(true),
                ),
              );
          await db
              .into(db.syncOutbox)
              .insert(
                SyncOutboxCompanion.insert(
                  operationId: feeOpId,
                  userId: _ownerA.userId,
                  entityType: SyncEntityTypeValues.categories,
                  entityId: localFeeId,
                  action: OutboxActionValues.create,
                  localRevision: 1,
                  baseVersion: const Value(0),
                  payload: localFeeJson,
                  payloadHash: Value(sha256Utf8Hex(localFeeJson)),
                  sealedAt: Value(_nowMs),
                  status: OutboxStatusValues.conflict,
                  createdAt: _nowMs,
                ),
              );
          await db
              .into(db.syncConflicts)
              .insert(
                SyncConflictsCompanion.insert(
                  id: feeCid,
                  userId: _ownerA.userId,
                  operationId: feeOpId,
                  entityType: SyncEntityTypeValues.categories,
                  entityId: localFeeId,
                  reason: ConflictReasonValues.unique,
                  baseVersion: 0,
                  serverVersion: 1,
                  localRevision: 1,
                  localPayload: localFeeJson,
                  serverPayload: Value(remoteFeeJson),
                  status: ConflictStatusValues.open,
                  createdAt: _nowMs,
                  updatedAt: _nowMs,
                ),
              );
        });
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: CashFlowTheme.light,
              home: CashFlowFeedbackHost(
                owner: _ownerA,
                child: SyncConflictScreen(conflictId: feeCid),
              ),
            ),
          ),
        );
        await _pumpAsyncSettled(tester);

        await tester.tap(find.byKey(const ValueKey('conflict-card-remote')));
        await tester.pumpAndSettle();
        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Gunakan versi ini',
        );
        await tester.ensureVisible(ctaFinder);
        await tester.tap(ctaFinder);
        await tester.pumpAndSettle();

        expect(find.text('Gabungkan data duplikat?'), findsOneWidget);
        expect(find.textContaining('1 transfer lokal'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Lanjutkan'));
        await _pumpAsyncSettled(tester);

        final updated = await tester.runAsync(
          () => (db.select(
            db.syncConflicts,
          )..where((t) => t.id.equals(feeCid))).getSingle(),
        );
        expect(updated!.status, ConflictStatusValues.resolutionPending);
        expect(updated.resolution, ConflictResolutionValues.server);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'rejects stale review when entity localRevision changes underneath open screen',
      (tester) async {
        final fakeAuth = FakeAuthAdapter();
        final dbFactory = const InMemoryOwnerDatabaseFactory();
        late ProviderContainer container;
        late AppDatabase db;
        late String cid;
        await tester.runAsync(() async {
          container = await _buildSignedInContainer(
            owner: _ownerA,
            fakeAuth: fakeAuth,
            dbFactory: dbFactory,
          );
          db = container.read(requiredOwnerDatabaseProvider);
          await _seedBaseOwnerLedger(db);
          cid = await _seedTransactionConflict(db);
        });
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: CashFlowTheme.light,
              home: CashFlowFeedbackHost(
                owner: _ownerA,
                child: SyncConflictScreen(conflictId: cid),
              ),
            ),
          ),
        );
        await _pumpAsyncSettled(tester);

        // Select Versi perangkat while screen captured reviewedLocalRevision=2
        await tester.tap(find.byKey(const ValueKey('conflict-card-local')));
        await tester.pumpAndSettle();

        // Simulate concurrent local edit bumping localRevision to 3 underneath!
        await tester.runAsync(
          () =>
              (db.update(db.entitySyncState)..where(
                    (t) =>
                        t.userId.equals(_ownerA.userId) &
                        t.entityType.equals(SyncEntityTypeValues.transactions) &
                        t.entityId.equals(_uuid(10)),
                  ))
                  .write(
                    const EntitySyncStateCompanion(localRevision: Value(3)),
                  ),
        );

        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Gunakan versi ini',
        );
        await tester.ensureVisible(ctaFinder);
        await tester.tap(ctaFinder);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Muat ulang perbandingan'), findsOneWidget);
        final stillOpen = await tester.runAsync(
          () => (db.select(
            db.syncConflicts,
          )..where((t) => t.id.equals(cid))).getSingle(),
        );
        expect(stillOpen!.status, ConflictStatusValues.open);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group(
    'M6C SyncCenterScreen Tersinkron Gate, .pull-conflicts & A11y Matrix',
    () {
      testWidgets(
        'Tersinkron gate unlocks ONLY when M6A + M6B + M6C enabled and all queues/conflicts/evidence are clean',
        (tester) async {
          final tempDir = Directory.systemTemp.createTempSync('m6c_gate_test_');
          addTearDown(() {
            if (tempDir.existsSync()) {
              tempDir.deleteSync(recursive: true);
            }
          });

          // 1. M6A + M6B enabled, M6C disabled -> Data cloud tersedia (NOT Tersinkron)
          final fakeAuth1 = FakeAuthAdapter();
          final dbFactory1 = const InMemoryOwnerDatabaseFactory();
          late ProviderContainer cNoM6c;
          await tester.runAsync(() async {
            cNoM6c = await _buildSignedInContainer(
              owner: _ownerA,
              fakeAuth: fakeAuth1,
              dbFactory: dbFactory1,
              enableM6A: true,
              enableM6B: true,
              enableM6C: false,
              evidenceDir: tempDir,
            );
            await _seedBaseOwnerLedger(
              cNoM6c.read(requiredOwnerDatabaseProvider),
            );
          });
          addTearDown(cNoM6c.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: cNoM6c,
              child: MaterialApp(
                theme: CashFlowTheme.light,
                home: CashFlowFeedbackHost(
                  owner: _ownerA,
                  child: const SyncCenterScreen(),
                ),
              ),
            ),
          );
          await _pumpAsyncSettled(tester);
          expect(find.text('Data cloud tersedia'), findsOneWidget);
          expect(find.text('Tersinkron'), findsNothing);

          // 2. M6A + M6B + M6C all enabled and clean -> Tersinkron with WIB!
          final fakeAuth2 = FakeAuthAdapter();
          final dbFactory2 = const InMemoryOwnerDatabaseFactory();
          late ProviderContainer cAll;
          await tester.runAsync(() async {
            cAll = await _buildSignedInContainer(
              owner: _ownerA,
              fakeAuth: fakeAuth2,
              dbFactory: dbFactory2,
              enableM6A: true,
              enableM6B: true,
              enableM6C: true,
              evidenceDir: tempDir,
            );
            final db2 = cAll.read(requiredOwnerDatabaseProvider);
            await _seedBaseOwnerLedger(db2);
          });
          addTearDown(cAll.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: cAll,
              child: MaterialApp(
                theme: CashFlowTheme.light,
                home: CashFlowFeedbackHost(
                  owner: _ownerA,
                  child: const SyncCenterScreen(),
                ),
              ),
            ),
          );
          await _pumpAsyncSettled(tester);
          expect(find.text('Tersinkron'), findsOneWidget);
          expect(find.textContaining('WIB'), findsWidgets);

          // 3. Add owner-scoped .pull-conflicts/ evidence (+ foreign file ignored) -> blocks Tersinkron!
          final evidenceFolder = Directory(
            '${_ownerA.resolveDatabaseFilePath(tempDir)}.pull-conflicts',
          )..createSync(recursive: true);
          final ownerFile = File('${evidenceFolder.path}/13-14.json')
            ..writeAsStringSync(
              jsonEncode(<String, Object?>{
                'owner_id': _ownerA.userId,
                'cursor': 13,
                'high_water': 14,
                'entries': [
                  {
                    'seq': 14,
                    'entity_type': 'budgets',
                    'entity_id': _uuid(50),
                    'version': 2,
                  },
                ],
              }),
            );
          File('${evidenceFolder.path}/13-15.json').writeAsStringSync(
            jsonEncode(<String, Object?>{
              'owner_id': _ownerB.userId,
              'cursor': 13,
              'high_water': 15,
              'entries': [
                {
                  'seq': 15,
                  'entity_type': 'wallets',
                  'entity_id': _uuid(51),
                  'version': 2,
                },
              ],
            }),
          );

          await tester.runAsync(
            () => cAll
                .read(syncCenterControllerProvider.notifier)
                .refreshDiagnostics(),
          );
          await _pumpAsyncSettled(tester);

          expect(find.text('Tersinkron'), findsNothing);
          expect(find.text('Konflik terdeteksi'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Coba perbarui lagi'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Perubahan cloud tertahan'), findsOneWidget);
          expect(
            find.text('Pembaruan cloud tertahan (1 catatan)'),
            findsOneWidget,
          );
          expect(find.textContaining('Anggaran'), findsWidgets);
          // Foreign owner's evidence must never appear!
          expect(find.textContaining('Dompet'), findsNothing);
          expect(find.text('Coba perbarui lagi'), findsOneWidget);
          // Evidence file is NEVER silently deleted by displaying it
          expect(ownerFile.existsSync(), isTrue);

          // 4. Going offline hides manual retry & sync CTAs honestly
          await tester.runAsync(() async {
            fakeAuth2.nextRefreshResult = const AuthRefreshOffline(
              NetworkAuthFailure(),
            );
            await cAll.read(authControllerProvider.notifier).refreshSession();
          });
          await _pumpAsyncSettled(tester);
          expect(find.text('Coba perbarui lagi'), findsNothing);
          expect(find.text('Perbarui data cloud'), findsNothing);
          await tester.scrollUntilVisible(
            find.text('Luring — tersimpan di perangkat'),
            -200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Luring — tersimpan di perangkat'), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );

      testWidgets(
        'SyncCenterScreen and SyncConflictScreen pass 360dp/390dp x 200% text scale x light/dark with zero overflow and >=48dp touch targets',
        (tester) async {
          final tempDir = Directory.systemTemp.createTempSync('m6c_a11y_test_');
          addTearDown(() {
            if (tempDir.existsSync()) {
              tempDir.deleteSync(recursive: true);
            }
          });
          addTearDown(() => tester.binding.setSurfaceSize(null));

          final fakeAuth = FakeAuthAdapter();
          final dbFactory = const InMemoryOwnerDatabaseFactory();
          late ProviderContainer container;
          late String cid;
          await tester.runAsync(() async {
            container = await _buildSignedInContainer(
              owner: _ownerA,
              fakeAuth: fakeAuth,
              dbFactory: dbFactory,
              evidenceDir: tempDir,
            );
            final db = container.read(requiredOwnerDatabaseProvider);
            await _seedBaseOwnerLedger(db);
            cid = await _seedTransactionConflict(db);
            final evidenceFolder = Directory(
              '${_ownerA.resolveDatabaseFilePath(tempDir)}.pull-conflicts',
            )..createSync(recursive: true);
            File('${evidenceFolder.path}/13-14.json').writeAsStringSync(
              jsonEncode(<String, Object?>{
                'owner_id': _ownerA.userId,
                'cursor': 13,
                'high_water': 14,
                'entries': [
                  {
                    'seq': 14,
                    'entity_type': 'transactions',
                    'entity_id': _uuid(10),
                    'version': 2,
                  },
                ],
              }),
            );
          });
          addTearDown(container.dispose);

          for (final width in [360.0, 390.0]) {
            await tester.binding.setSurfaceSize(Size(width, 780));
            for (final dark in [false, true]) {
              // SyncCenterScreen with open conflict + pull evidence
              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: container,
                  child: MaterialApp(
                    theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: const TextScaler.linear(2.0)),
                      child: CashFlowFeedbackHost(
                        owner: _ownerA,
                        child: child!,
                      ),
                    ),
                    home: const SyncCenterScreen(),
                  ),
                ),
              );
              await tester.pump();
              await tester.runAsync(
                () => container
                    .read(syncCenterControllerProvider.notifier)
                    .refreshDiagnostics(),
              );
              await _pumpAsyncSettled(tester);
              expect(tester.takeException(), isNull);

              final reviewBtn = find.widgetWithText(
                FilledButton,
                'Periksa konflik',
              );
              expect(reviewBtn, findsOneWidget);
              expect(
                tester.getSize(reviewBtn).height,
                greaterThanOrEqualTo(48),
              );

              // SyncConflictScreen in open state
              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: container,
                  child: MaterialApp(
                    theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: const TextScaler.linear(2.0)),
                      child: CashFlowFeedbackHost(
                        owner: _ownerA,
                        child: child!,
                      ),
                    ),
                    home: SyncConflictScreen(conflictId: cid),
                  ),
                ),
              );
              await _pumpAsyncSettled(tester);
              expect(tester.takeException(), isNull);

              final localCard = find.byKey(
                const ValueKey('conflict-card-local'),
              );
              final remoteCard = find.byKey(
                const ValueKey('conflict-card-remote'),
              );
              final useBtn = find.widgetWithText(
                FilledButton,
                'Gunakan versi ini',
              );
              expect(
                tester.getSize(localCard).height,
                greaterThanOrEqualTo(48),
              );
              expect(
                tester.getSize(remoteCard).height,
                greaterThanOrEqualTo(48),
              );
              expect(tester.getSize(useBtn).height, greaterThanOrEqualTo(48));
            }
          }
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    },
  );
}
