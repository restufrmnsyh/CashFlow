import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/financial_queries.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/sync/sync_pull_protocol.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/outbox_store.dart';
import 'package:cashflow/features/synchronization/data/pull_store.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/features/wallets/data/wallet_repository.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/synchronization/presentation/sync_center_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_support.dart';
import '../auth/auth_fake_adapter.dart';

final _owner = OwnerIdentity.parse('11111111-1111-4111-8111-111111111111');
final _clock = FixedCashFlowClock(DateTime.utc(2026, 12, 17, 5));
final _now = _clock.nowEpochMs();
String _id(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

Map<String, Object?> _entry(
  int seq,
  String type,
  int id,
  Map<String, Object?> fields, {
  int version = 1,
  int? deletedAt,
}) => {
  'seq': seq,
  'entity_type': type,
  'entity_id': _id(id),
  'version': version,
  'snapshot': <String, Object?>{
    'id': _id(id),
    'version': version,
    'created_at': _now,
    'updated_at': _now,
    'deleted_at': deletedAt,
    ...fields,
  },
};

Map<String, Object?> _wallet(String type, int balance, {int? archivedAt}) => {
  'name': type == 'cash' ? 'Tunai' : 'Bank',
  'type': type,
  'initial_balance': balance,
  'opened_on': '2026-12-01',
  'icon_key': 'cash',
  'color_key': 'indigo',
  'archived_at': archivedAt,
};

Map<String, Object?> _category(String name, String kind, {String? system}) => {
  'name': name,
  'kind': kind,
  'icon_key': 'food',
  'color_key': 'indigo',
  'system_key': system,
  'archived_at': null,
};

Map<String, Object?> _transaction(
  int wallet,
  int category,
  String kind,
  int amount,
) => {
  'wallet_id': _id(wallet),
  'category_id': _id(category),
  'kind': kind,
  'amount': amount,
  'occurred_at': _now,
  'occurred_on': '2026-12-17',
  'note': '',
  'negative_balance_confirmed': false,
};

Map<String, Object?> _profile(String name) => {
  'display_name': name,
  'currency': 'IDR',
  'accounting_timezone': 'Asia/Jakarta',
  'appearance': 'light',
  'onboarding_completed_at': _now,
};

final _fixture = [
  _entry(1, 'wallets', 1, _wallet('cash', 500000)),
  _entry(2, 'profiles', 2, _profile('Satu')),
  _entry(3, 'wallets', 3, _wallet('bank', 1000000)),
  _entry(4, 'categories', 4, _category('Makan', 'expense')),
  _entry(5, 'categories', 5, _category('Gaji', 'income')),
  _entry(
    6,
    'categories',
    6,
    _category('Biaya transfer', 'expense', system: 'transfer_fee'),
  ),
  _entry(7, 'transactions', 7, _transaction(3, 5, 'income', 2000000)),
  _entry(8, 'transactions', 8, _transaction(1, 4, 'expense', 150000)),
  _entry(9, 'transfers', 9, {
    'source_wallet_id': _id(3),
    'destination_wallet_id': _id(1),
    'amount': 200000,
    'fee_amount': 2500,
    'fee_category_id': _id(6),
    'occurred_on': '2026-12-17',
    'occurred_at': _now,
    'note': '',
    'negative_balance_confirmed': false,
  }),
  _entry(10, 'budgets', 10, {
    'category_id': _id(4),
    'period_start': '2026-12-01',
    'limit_amount': 300000,
  }),
  _entry(11, 'safe_to_spend_configs', 11, {
    'selection_mode': 'selected',
    'wallet_ids': [_id(1), _id(3)],
    'planned_obligations': 300000,
    'emergency_reserve': 47500,
    'next_income_on': '2026-12-25',
  }),
  _entry(12, 'profiles', 2, _profile('Dua'), version: 2),
  _entry(13, 'transactions', 12, _transaction(1, 4, 'expense', 25000)),
];

Map<String, Object?> _wire(
  SyncPullRequest request,
  List<Map<String, Object?>> all, {
  int limit = 200,
}) {
  final high = request.highWater ?? all.length;
  final end = [
    request.cursor + limit,
    request.cursor + request.pageSize,
    high,
  ].reduce((a, b) => a < b ? a : b);
  return {
    'protocol_version': 1,
    'owner_id': request.owner.userId,
    'high_water': high,
    'next_cursor': end,
    'complete': end == high,
    'entries': all.sublist(request.cursor, end),
  };
}

final class _Pull implements SyncPullTransport {
  _Pull(this.entries, {this.limit = 200, this.failAt, this.hold});
  final List<Map<String, Object?>> entries;
  final int limit;
  final int? failAt;
  final Completer<void>? hold;
  final requests = <SyncPullRequest>[];

  @override
  Future<SyncPullPage> pullPage({
    required SyncPullRequest request,
    required SyncCancelToken cancelToken,
  }) async {
    requests.add(request);
    if (hold != null) {
      final cancelled = Completer<void>();
      void stop() => cancelled.complete();
      cancelToken.addListener(stop);
      await Future.any([hold!.future, cancelled.future]);
      cancelToken.removeListener(stop);
      if (cancelToken.isCancelled) throw const SyncCancelledException();
    }
    if (request.cursor == failAt) throw const SyncNetworkException('Offline');
    return SyncPullPage.parse(_wire(request, entries, limit: limit), request);
  }
}

SyncPushWorker _worker(
  AppDatabase db,
  PullStore store,
  SyncPullTransport transport,
) => SyncPushWorker(
  owner: db.owner,
  sessionGeneration: 1,
  store: OutboxStore(db),
  transport: null,
  clock: _clock,
  idGenerator: const UuidV4Generator(),
  isSessionCurrent: (o, g) => o == db.owner && g == 1,
  pullStore: store,
  pullTransport: transport,
);

Future<void> _financialFixture(AppDatabase db) async {
  final q = FinancialQueryService(db);
  expect(await q.getAllWalletBalances(), {_id(1): 525000, _id(3): 2797500});
  expect(await q.getTotalBalance(), 3322500);
  expect(await q.getMonthlyIncome(MonthPeriod(2026, 12)), 2000000);
  expect(await q.getMonthlyExpense(MonthPeriod(2026, 12)), 177500);
  expect(
    await q.getCategoryMonthlySpending(
      categoryId: _id(4),
      period: MonthPeriod(2026, 12),
    ),
    175000,
  );
  expect((await db.select(db.budgets).getSingle()).limitAmount, 300000);
  expect((await db.select(db.profiles).getSingle()).version, 2);
  expect((await db.select(db.transfers).getSingle()).feeAmount, 2500);
  expect(await db.select(db.transactions).get(), hasLength(3));
  expect(await db.select(db.safeToSpendWallets).get(), hasLength(2));
  expect(await db.select(db.entitySyncState).get(), hasLength(12));
}

Future<void> _waitForBootstrap(
  ProviderContainer container,
  OwnerBootstrapStatus wanted,
) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    final current = container.read(ownerBootstrapControllerProvider);
    if (current.status == wanted) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  final current = container.read(ownerBootstrapControllerProvider);
  final detail =
      current.authFailure?.userMessage ?? current.storageFailure?.message ?? '';
  fail('Bootstrap result differs: ${current.status.name} $detail');
}

ProviderContainer _routeContainer(
  FakeAuthAdapter fake,
  SyncPullTransport pull,
) {
  SharedPreferences.setMockInitialValues({});
  fake.seedAccount(
    userId: _owner.userId,
    email: 'm6b@example.test',
    password: 'Example123!',
  );
  return ProviderContainer(
    overrides: [
      appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
      appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
      authTerminationBarrierProvider.overrideWithValue(
        MemoryAuthTerminationBarrier(),
      ),
      secureKeyValueStoreProvider.overrideWithValue(
        InMemorySecureKeyValueStore(),
      ),
      authAdapterOverrideProvider.overrideWithValue(fake),
      ownerDatabaseFactoryProvider.overrideWithValue(
        const InMemoryOwnerDatabaseFactory(),
      ),
      supabaseConfigProvider.overrideWithValue(
        const SupabaseConfigMissing(
          'Local pull fixture',
          environment: CashFlowEnvironment.local,
        ),
      ),
      syncPullPolicyProvider.overrideWithValue(
        const SyncPushPolicy(enableLocalPush: true),
      ),
      syncPullTransportOverrideProvider.overrideWithValue(pull),
    ],
  );
}

Future<AuthController> _signIn(ProviderContainer container) async {
  await container.read(coldStartBootstrapProvider.future);
  final auth = container.read(authControllerProvider.notifier);
  expect(
    await auth.signIn(email: 'm6b@example.test', password: 'Example123!'),
    isNull,
  );
  return auth;
}

void main() {
  late Directory tmp;
  final ids = const UuidV4Generator();
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('cashflow_pull_');
  });
  tearDown(() => tmp.delete(recursive: true));

  PullStore storeFor(AppDatabase db) => PullStore(
    db,
    nextConflictId: ids.newUuid,
    evidenceDirectory: () async => tmp,
  );
  AppDatabase database() => AppDatabase.forFile(owner: _owner, rootDir: tmp);

  test(
    'empty bootstrap captures zero then checks incremental history',
    () async {
      final db = database();
      addTearDown(db.close);
      final store = storeFor(db);
      final transport = _Pull([]);
      expect(
        (await _worker(db, store, transport).runManualPushPass(bootstrap: true))
            .status,
        SyncPushPassStatus.completed,
      );
      final checkpoint = (await store.readCheckpoint())!;
      expect(
        (
          checkpoint.initialized,
          checkpoint.bootstrapHighWater,
          checkpoint.cursor,
        ),
        (true, 0, 0),
      );
      expect(transport.requests, hasLength(2));
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test('interrupted 13-entry replay resumes from the same durable high-water after reopen', () async {
    var db = database();
    var store = storeFor(db);
    final interrupted = _Pull(_fixture, limit: 4, failAt: 4);
    expect(
      (await _worker(db, store, interrupted).runManualPushPass(bootstrap: true))
          .status,
      SyncPushPassStatus.pausedRetriableError,
    );
    final checkpoint = (await store.readCheckpoint())!;
    expect(
      (
        checkpoint.cursor,
        checkpoint.bootstrapHighWater,
        checkpoint.initialized,
      ),
      (4, 13, false),
    );
    await db.close();
    db = database();
    addTearDown(db.close);
    store = storeFor(db);
    final resumed = _Pull(_fixture, limit: 3);
    final result = await _worker(
      db,
      store,
      resumed,
    ).runManualPushPass(bootstrap: true);
    expect(
      result.status,
      SyncPushPassStatus.completed,
      reason: result.lastErrorMessage,
    );
    expect(
      (resumed.requests.first.cursor, resumed.requests.first.highWater),
      (4, 13),
    );
    expect(resumed.requests.last.highWater, isNull);
    expect((await store.readCheckpoint())!.initialized, isTrue);
    await _financialFixture(db);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });

  test(
    'invalid foreign reference rolls back the whole batch and cursor',
    () async {
      final db = database();
      addTearDown(db.close);
      final store = storeFor(db);
      final transport = _Pull([
        _fixture.first,
        _entry(2, 'budgets', 10, {
          'category_id': _id(99),
          'period_start': '2026-12-01',
          'limit_amount': 300000,
        }),
      ]);
      expect(
        (await _worker(db, store, transport).runManualPushPass(bootstrap: true))
            .status,
        SyncPushPassStatus.pausedProtocolError,
      );
      final checkpoint = (await store.readCheckpoint())!;
      expect((checkpoint.cursor, checkpoint.initialized), (0, false));
      expect(await db.select(db.wallets).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      final sidecar = Directory(
        '${db.owner.resolveDatabaseFilePath(tmp)}.pull-conflicts',
      );
      expect(await sidecar.list().toList(), hasLength(1));
    },
  );

  test(
    'incremental pull preserves concurrent dirty intent and records conflict',
    () async {
      final db = database();
      addTearDown(db.close);
      final store = storeFor(db);
      final transport = _Pull([..._fixture]);
      final worker = _worker(db, store, transport);
      expect(
        (await worker.runManualPushPass(bootstrap: true)).status,
        SyncPushPassStatus.completed,
      );
      final wallets = DriftWalletRepository(
        db: db,
        mutationWriter: AtomicMutationWriter(db),
        queryService: FinancialQueryService(db),
        clock: _clock,
        idGenerator: ids,
      );
      final current = (await wallets.getWallet(_id(1)))!;
      await wallets.updateWallet(
        UpdateWalletCommand(
          operationId: ids.newUuid(),
          walletId: current.id,
          expectedLocalRevision: current.localRevision,
          name: 'Tunai lokal',
          type: current.type,
          initialBalance: current.initialBalance,
          openedOn: current.openedOn,
          iconKey: current.iconKey,
          colorKey: current.colorKey,
        ),
      );
      final prior = await db.select(db.syncOutbox).getSingle();
      transport.entries.add(
        _entry(14, 'wallets', 1, _wallet('cash', 600000), version: 2),
      );
      final result = await worker.runManualPushPass();
      expect(
        result.status,
        SyncPushPassStatus.completed,
        reason: result.lastErrorMessage,
      );
      expect((await wallets.getWallet(_id(1)))!.name, 'Tunai lokal');
      final op = await db.select(db.syncOutbox).getSingle();
      expect(
        (op.operationId, op.payload, op.status),
        (prior.operationId, prior.payload, 'conflict'),
      );
      final conflict = await db.select(db.syncConflicts).getSingle();
      expect(
        (conflict.serverVersion, conflict.localPayload),
        (2, prior.payload),
      );
      expect((await store.readCheckpoint())!.cursor, 14);
    },
  );

  test(
    'archive and transaction tombstone retain rows and adjust projections',
    () async {
      final db = database();
      addTearDown(db.close);
      final store = storeFor(db);
      final transport = _Pull([..._fixture]);
      final worker = _worker(db, store, transport);
      expect(
        (await worker.runManualPushPass(bootstrap: true)).status,
        SyncPushPassStatus.completed,
      );
      transport.entries.add(
        _entry(
          14,
          'transactions',
          12,
          _transaction(1, 4, 'expense', 25000),
          version: 2,
          deletedAt: _now,
        ),
      );
      transport.entries.add(
        _entry(
          15,
          'wallets',
          1,
          _wallet('cash', 500000, archivedAt: _now),
          version: 2,
        ),
      );
      final result = await worker.runManualPushPass();
      expect(
        result.status,
        SyncPushPassStatus.completed,
        reason: result.lastErrorMessage,
      );
      expect(await db.select(db.transactions).get(), hasLength(3));
      expect(await FinancialQueryService(db).getTotalBalance(), 3347500);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'malformed pages reject cross-owner, gaps, repeats, and a changed window',
    () {
      final request = SyncPullRequest(owner: _owner, cursor: 0, highWater: 13);
      final valid = _wire(request, _fixture, limit: 3);
      final invalid = [
        {...valid, 'owner_id': _id(999)},
        {...valid, 'high_water': 12},
        {...valid, 'next_cursor': 2},
        {
          ...valid,
          'entries': [_fixture[0], _fixture[0], _fixture[2]],
        },
        {
          ...valid,
          'entries': [_fixture[0], _fixture[2], _fixture[1]],
        },
        {
          ...valid,
          'entries': [
            _fixture[0],
            {..._fixture[1], 'version': 2},
            _fixture[2],
          ],
        },
        {
          ...valid,
          'entries': [
            _fixture[0],
            {..._fixture[1], 'seq': 4},
            _fixture[2],
          ],
        },
      ];
      for (final page in invalid) {
        expect(
          () => SyncPullPage.parse(page, request),
          throwsA(isA<SyncProtocolFailure>()),
        );
      }
    },
  );

  test('duplicate foreground actions serialize and teardown cancels the in-flight pull', () async {
    final db = database();
    addTearDown(db.close);
    final store = storeFor(db);
    final transport = _Pull(_fixture, hold: Completer<void>());
    final worker = _worker(db, store, transport);
    final first = worker.runManualPushPass(bootstrap: true);
    final second = worker.runManualPushPass(bootstrap: true);
    while (transport.requests.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await worker.cancelAndWait();
    expect((await first).status, SyncPushPassStatus.cancelled);
    expect((await second).status, SyncPushPassStatus.cancelled);
    expect(transport.requests, hasLength(1));
    expect(await store.readCheckpoint(), isNull);
  });

  test('pull rollout allows release+staging only with explicit flag and exact staging owner while denying production and release+local', () {
    final policy = SyncPushPolicy(
      enableLocalPush: true,
      enableStagingPush: true,
      authorizedStagingOwnerIds: {_owner.userId},
    );
    final noStagingFlag = SyncPushPolicy(
      enableLocalPush: true,
      enableStagingPush: false,
      authorizedStagingOwnerIds: {_owner.userId},
    );
    bool allowed(
      SyncPushPolicy activePolicy,
      AppBuildMode mode,
      CashFlowEnvironment env,
      OwnerIdentity owner,
    ) => activePolicy
        .evaluate(
          buildMode: mode,
          environment: env,
          owner: owner,
          isDebugPreview: false,
          isOnlineAuthenticated: true,
          hasValidSupabaseConfig: true,
        )
        .isAuthorized;
    expect(
      allowed(policy, AppBuildMode.debug, CashFlowEnvironment.staging, _owner),
      isTrue,
    );
    expect(
      allowed(
        policy,
        AppBuildMode.release,
        CashFlowEnvironment.staging,
        _owner,
      ),
      isTrue,
    );
    expect(
      allowed(
        noStagingFlag,
        AppBuildMode.release,
        CashFlowEnvironment.staging,
        _owner,
      ),
      isFalse,
    );
    expect(
      allowed(
        policy,
        AppBuildMode.release,
        CashFlowEnvironment.staging,
        OwnerIdentity.parse(_id(999)),
      ),
      isFalse,
    );
    expect(
      allowed(policy, AppBuildMode.release, CashFlowEnvironment.local, _owner),
      isFalse,
    );
    expect(
      allowed(
        policy,
        AppBuildMode.debug,
        CashFlowEnvironment.production,
        _owner,
      ),
      isFalse,
    );
    expect(
      allowed(
        policy,
        AppBuildMode.release,
        CashFlowEnvironment.production,
        _owner,
      ),
      isFalse,
    );
    expect(
      allowed(
        policy,
        AppBuildMode.debug,
        CashFlowEnvironment.staging,
        OwnerIdentity.parse(_id(999)),
      ),
      isFalse,
    );
  });

  for (final hasHistory in [false, true]) {
    test(
      'routing awaits replay and opens the correct destination ($hasHistory)',
      () async {
        final held = Completer<void>();
        final fake = FakeAuthAdapter();
        final container = _routeContainer(
          fake,
          _Pull(hasHistory ? _fixture : [], hold: held),
        );
        addTearDown(container.dispose);
        final auth = await _signIn(container);
        expect(
          container.read(appGateStateProvider).asData?.value,
          BootstrapState.ownerStoreLoading,
        );
        held.complete();
        final wanted = hasHistory
            ? OwnerBootstrapStatus.ready
            : OwnerBootstrapStatus.authorizedOnboarding;
        await _waitForBootstrap(container, wanted);
        expect(
          container.read(appGateStateProvider).asData?.value,
          hasHistory
              ? BootstrapState.previewReady
              : BootstrapState.authorizedOnboarding,
        );
        expect(
          container
              .read(ownerBootstrapControllerProvider)
              .cloudBootstrapComplete,
          isTrue,
        );
        if (hasHistory) {
          fake.nextRefreshResult = const AuthRefreshOffline(
            NetworkAuthFailure(),
          );
          await auth.refreshSession();
          expect(
            container.read(appGateStateProvider).asData?.value,
            BootstrapState.previewReady,
          );
          expect(
            container
                .read(ownerBootstrapControllerProvider)
                .isOfflineReturningOwner,
            isTrue,
          );
        }
      },
    );
  }

  testWidgets(
    'opted-in pull UI fits 360dp/390dp large-text screens in both themes, shows lastPullAt & 48dp button, and hides pull action when offline',
    (tester) async {
      final fake = FakeAuthAdapter();
      final container = _routeContainer(fake, _Pull(_fixture));
      addTearDown(container.dispose);
      late AuthController auth;
      await tester.runAsync(() async {
        auth = await _signIn(container);
        await _waitForBootstrap(container, OwnerBootstrapStatus.ready);
      });
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final width in [360.0, 390.0]) {
        await tester.binding.setSurfaceSize(Size(width, 780));
        for (final dark in [false, true]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: child!,
                ),
                home: const SyncCenterScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final buttonFinder = find.widgetWithText(
            FilledButton,
            'Perbarui data cloud',
          );
          expect(buttonFinder, findsOneWidget);
          expect(tester.getSize(buttonFinder).height, greaterThanOrEqualTo(48));
          expect(find.text('Ringkasan sinkronisasi'), findsOneWidget);
          expect(find.text('Perlu perhatian'), findsOneWidget);
          expect(find.text('Tidak ada'), findsOneWidget);
          expect(find.text('Pemeriksaan terakhir'), findsOneWidget);
          expect(find.textContaining('WIB'), findsWidgets);
          expect(find.textContaining('Kursor 13'), findsNothing);
          expect(find.text('Tersinkron'), findsNothing);

          // Raw diagnostics stay collapsed inside Detail teknis until expanded.
          expect(find.text('Siap diunggah / menunggu'), findsNothing);
          expect(find.text('Kursor perubahan cloud'), findsNothing);
          final detailsTile = find.byKey(
            const ValueKey('sync-technical-details-tile'),
          );
          await tester.scrollUntilVisible(
            detailsTile,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(detailsTile);
          await tester.pumpAndSettle();
          expect(find.text('Siap diunggah / menunggu'), findsOneWidget);
          expect(find.text('Terkonfirmasi server (unggah)'), findsOneWidget);
          expect(find.text('Kursor perubahan cloud'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }

      // Offline returning owner MUST NOT see an actionable manual pull button.
      await tester.runAsync(() async {
        fake.nextRefreshResult = const AuthRefreshOffline(NetworkAuthFailure());
        await auth.refreshSession();
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Luring — tersimpan di perangkat'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Luring — tersimpan di perangkat'), findsOneWidget);
      expect(find.text('Perbarui data cloud'), findsNothing);
      expect(
        container.read(syncCenterControllerProvider).canManuallyPush,
        isFalse,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'equal-version mismatch and stale versions stop without advancing',
    () async {
      final db = database();
      addTearDown(db.close);
      final store = storeFor(db);
      final transport = _Pull([..._fixture]);
      final worker = _worker(db, store, transport);
      expect(
        (await worker.runManualPushPass(bootstrap: true)).status,
        SyncPushPassStatus.completed,
      );
      transport.entries.add(
        _entry(14, 'profiles', 2, _profile('Mismatched'), version: 2),
      );
      expect(
        (await worker.runManualPushPass()).status,
        SyncPushPassStatus.pausedProtocolError,
      );
      transport.entries[13] = _entry(14, 'profiles', 2, _profile('Satu'));
      expect(
        (await worker.runManualPushPass()).status,
        SyncPushPassStatus.pausedProtocolError,
      );
      expect((await store.readCheckpoint())!.cursor, 13);
      expect((await db.select(db.profiles).getSingle()).displayName, 'Dua');
    },
  );

  test('bootstrap offline with no initialized checkpoint remains blocked and retryable', () async {
    final fake = FakeAuthAdapter();
    final transport = _Pull(_fixture, failAt: 0);
    final container = _routeContainer(fake, transport);
    addTearDown(container.dispose);
    final auth = await _signIn(container);
    await _waitForBootstrap(container, OwnerBootstrapStatus.bootstrapBlocked);
    expect(
      container.read(appGateStateProvider).asData?.value,
      BootstrapState.onboardingRequired,
    );
    fake.nextRefreshResult = const AuthRefreshOffline(NetworkAuthFailure());
    await auth.refreshSession();
    await _waitForBootstrap(container, OwnerBootstrapStatus.bootstrapBlocked);
    expect(
      container.read(ownerBootstrapControllerProvider).cloudBootstrapComplete,
      isFalse,
    );
    expect(
      container.read(appGateStateProvider).asData?.value,
      BootstrapState.onboardingRequired,
    );
  });

  test('returning owner whose sole wallet is archived completes cloud bootstrap and preserves balance', () async {
    final archivedHistory = [
      _entry(1, 'wallets', 1, _wallet('cash', 750000)),
      _entry(2, 'profiles', 2, _profile('Rani')),
      _entry(
        3,
        'wallets',
        1,
        _wallet('cash', 750000, archivedAt: _now + 60000),
        version: 2,
      ),
    ];
    final fake = FakeAuthAdapter();
    final container = _routeContainer(fake, _Pull(archivedHistory));
    addTearDown(container.dispose);
    await _signIn(container);
    await _waitForBootstrap(container, OwnerBootstrapStatus.ready);
    final db = container.read(requiredOwnerDatabaseProvider);
    final checkpoint = (await PullStore(
      db,
      nextConflictId: const UuidV4Generator().newUuid,
    ).readCheckpoint())!;
    expect((checkpoint.cursor, checkpoint.initialized), (3, true));
    final wallet = await db.select(db.wallets).getSingle();
    expect(wallet.archivedAt, _now + 60000);
    expect(await FinancialQueryService(db).getTotalBalance(), 750000);
  });

  test(
    'pull domain application invalidates reactive Drift streams immediately',
    () async {
      final db = database();
      addTearDown(db.close);
      final store = storeFor(db);
      final transport = _Pull([..._fixture]);
      final worker = _worker(db, store, transport);
      expect(
        (await worker.runManualPushPass(bootstrap: true)).status,
        SyncPushPassStatus.completed,
      );

      final balances = <int>[];
      final walletNames = <String>[];
      final balSub = FinancialQueryService(db)
          .watchTotalBalance()
          .listen(balances.add);
      final walletSub =
          (db.select(db.wallets)..where((t) => t.id.equals(_id(1))))
              .watchSingle()
              .listen((w) => walletNames.add(w.name));
      addTearDown(balSub.cancel);
      addTearDown(walletSub.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(balances, contains(3322500));
      expect(walletNames, contains('Tunai'));

      transport.entries.add(
        _entry(14, 'wallets', 1, {
          ..._wallet('cash', 600000),
          'name': 'Tunai Baru',
        }, version: 2),
      );
      expect(
        (await worker.runManualPushPass()).status,
        SyncPushPassStatus.completed,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(balances.last, 3422500);
      expect(walletNames.last, 'Tunai Baru');
    },
  );

  test('pull auth expiry with revoked refresh token escalates to AuthController termination barrier without deadlock', () async {
    final fake = FakeAuthAdapter();
    final transport = _AuthExpiringPull(_fixture);
    final container = _routeContainer(fake, transport);
    addTearDown(container.dispose);
    await _signIn(container);
    await _waitForBootstrap(container, OwnerBootstrapStatus.ready);

    transport.expireNext = true;
    fake.nextRefreshResult = const AuthRefreshRevoked(SessionRevokedFailure());
    final report = await container
        .read(syncCenterControllerProvider.notifier)
        .pushNow();
    expect(report.status, SyncPushPassStatus.pausedAuthRequired);

    // Escalated revocation completes asynchronously without deadlocking worker teardown.
    for (var i = 0; i < 50; i++) {
      if (container.read(authControllerProvider).status ==
          AuthStatus.sessionRevoked) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.sessionRevoked,
    );
  });

  test('loopback pull maps denial, rejects rotated session and bounds a stalled request', () async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previousOverrides);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var generation = 1;
    var status = HttpStatus.forbidden;
    var stall = false;
    final firstRead = Completer<void>();
    final reply = Completer<void>();
    server.listen((request) async {
      await request.drain<void>();
      if (stall) {
        await reply.future;
        await request.response.close();
        return;
      }
      request.response.statusCode = status;
      if (status == HttpStatus.forbidden) {
        request.response.write(
          jsonEncode({'message': 'sync_owner_not_authorized'}),
        );
      } else {
        generation++;
        request.response.write(
          jsonEncode(_wire(SyncPullRequest(owner: _owner, cursor: 0), [])),
        );
      }
      if (!firstRead.isCompleted) firstRead.complete();
      await request.response.close();
    });
    final transport = SupabaseSyncPushTransport(
      config: SupabaseClientConfig(
        environment: CashFlowEnvironment.local,
        url: Uri.parse('http://127.0.0.1:${server.port}'),
        publishableKey: 'local-pull-wire-fixture',
        authCallbackUri: cashFlowAuthCallbackUri,
      ),
      readAccessToken: (owner) => OwnerAccessTokenSnapshot(
        owner: owner,
        accessToken: 'loopback-fixture-token',
        sessionGeneration: generation,
      ),
      requestTimeout: const Duration(milliseconds: 250),
    );
    Future<SyncPullPage> fetch() => transport.pullPage(
      request: SyncPullRequest(owner: _owner, cursor: 0),
      cancelToken: SyncCancelToken(),
    );
    await expectLater(
      fetch(),
      throwsA(isA<SyncServerAuthorizationException>()),
    );
    await firstRead.future;
    status = HttpStatus.ok;
    await expectLater(fetch(), throwsA(isA<SyncCancelledException>()));
    stall = true;
    await expectLater(fetch(), throwsA(isA<SyncTimeoutException>()));
    reply.complete();
  });

  test('release+staging closed release candidate permits real cloud bootstrap for allowlisted owner while keeping M5C local fixture bypass disabled', () async {
    SharedPreferences.setMockInitialValues({});
    final fake = FakeAuthAdapter()
      ..seedAccount(
        userId: _owner.userId,
        email: 'm6b@example.test',
        password: 'Example123!',
      );

    // M5C local fixture bypass stays unconditionally denied in release
    final m5cDecision =
        LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
          authorizedOwnerIds: {_owner.userId},
        ).evaluate(
          buildMode: AppBuildMode.release,
          environment: CashFlowEnvironment.staging,
          owner: _owner,
        );
    expect(m5cDecision.isAuthorized, isFalse);
    expect(m5cDecision.blockReason, BootstrapBlockReason.productionNoBypass);

    // Authorized staging release candidate completes real M6B cloud replay
    final container = ProviderContainer(
      overrides: [
        appBuildModeProvider.overrideWithValue(AppBuildMode.release),
        appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
        authTerminationBarrierProvider.overrideWithValue(
          MemoryAuthTerminationBarrier(),
        ),
        secureKeyValueStoreProvider.overrideWithValue(
          InMemorySecureKeyValueStore(),
        ),
        authAdapterOverrideProvider.overrideWithValue(fake),
        ownerDatabaseFactoryProvider.overrideWithValue(
          const InMemoryOwnerDatabaseFactory(),
        ),
        supabaseConfigProvider.overrideWithValue(
          SupabaseConfigReady(
            SupabaseClientConfig(
              environment: CashFlowEnvironment.staging,
              url: Uri.parse('https://ccbskebmstxblwzcgaua.supabase.co'),
              publishableKey: 'sb_publishable_staging_test_key_123456789012345',
              authCallbackUri: cashFlowAuthCallbackUri,
            ),
          ),
        ),
        syncPullPolicyProvider.overrideWithValue(
          SyncPushPolicy(
            enableStagingPush: true,
            authorizedStagingOwnerIds: {_owner.userId},
          ),
        ),
        syncPullTransportOverrideProvider.overrideWithValue(_Pull(_fixture)),
      ],
    );
    addTearDown(container.dispose);

    await _signIn(container);
    await _waitForBootstrap(container, OwnerBootstrapStatus.ready);
    expect(container.read(syncPullEnabledProvider), isTrue);
    expect(
      container.read(ownerBootstrapControllerProvider).cloudBootstrapComplete,
      isTrue,
    );
    expect(
      container.read(appGateStateProvider).asData?.value,
      BootstrapState.previewReady,
    );
  });
}

final class _AuthExpiringPull implements SyncPullTransport {
  _AuthExpiringPull(this.entries);

  final List<Map<String, Object?>> entries;
  bool expireNext = false;

  @override
  Future<SyncPullPage> pullPage({
    required SyncPullRequest request,
    required SyncCancelToken cancelToken,
  }) async {
    if (expireNext) {
      throw const SyncAuthExpiredException();
    }
    return SyncPullPage.parse(_wire(request, entries), request);
  }
}
