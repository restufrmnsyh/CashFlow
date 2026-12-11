import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'test_support.dart';

void main() {
  testWidgets(
    'allowlisted nested destination survives asynchronous bootstrap',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final ready = Completer<AppearancePreference>();
      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(
            DelayedAppearanceStore(ready.future),
          ),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = container.read(ownerDatabaseProvider);
        container.dispose();
        if (db != null) {
          await tester.runAsync(db.close);
        }
        await tester.pump(Duration.zero);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      container.read(appRouterProvider).go('/budget/manage');
      await tester.pump();
      expect(find.byType(CashFlowBottomNavigation), findsNothing);
      ready.complete(AppearancePreference.system);
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/budget/manage',
      );
      expect(find.text('Kelola anggaran'), findsOneWidget);
    },
  );

  testWidgets(
    'system theme follows platform brightness and explicit preference wins',
    (tester) async {
      final container = await pumpCashFlow(tester);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(CashFlowBottomNavigation)))
            .brightness,
        Brightness.dark,
      );
      await container
          .read(appearancePreferenceProvider.notifier)
          .setPreference(AppearancePreference.light);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(CashFlowBottomNavigation)))
            .brightness,
        Brightness.light,
      );
    },
  );
  testWidgets('five equal targets map to four actual branches without a FAB', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    final container = await pumpCashFlow(tester);
    final router = container.read(appRouterProvider);
    final shell = router.configuration.routes
        .whereType<StatefulShellRoute>()
        .single;
    expect(shell.branches.length, 4);
    expect(shell.branches.map((b) => (b.routes.first as GoRoute).path), [
      '/home',
      '/budget',
      '/activity',
      '/account',
    ]);
    expect(find.byType(FloatingActionButton), findsNothing);
    final nav = find.byType(CashFlowBottomNavigation);
    for (var i = 0; i < 5; i++) {
      expect(
        tester
            .getSemantics(
              find.descendant(
                of: nav,
                matching: find.bySemanticsLabel(
                  CashFlowBottomNavigation.labels[i],
                ),
              ),
            )
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(
        find.descendant(
          of: nav,
          matching: find.text(CashFlowBottomNavigation.labels[i]),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(ValueKey('nav-$i'))).width,
        tester.getSize(nav).width / 5,
      );
      expect(
        tester.getSize(find.byKey(ValueKey('nav-$i'))).height,
        greaterThanOrEqualTo(48),
      );
    }
    for (final entry in {
      0: '/home',
      1: '/budget',
      3: '/activity',
      4: '/account',
    }.entries) {
      await tester.tap(find.byKey(ValueKey('nav-${entry.key}')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, entry.value);
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'branch stacks and appearance survive switching; Back pops only active detail',
    (tester) async {
      final container = await pumpCashFlow(tester);
      final router = container.read(appRouterProvider);
      await tester.tap(find.byKey(const ValueKey('nav-1')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Kelola anggaran').hitTestable(),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('/budget')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Kelola anggaran'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/budget/manage');
      await tester.tap(find.byKey(const ValueKey('nav-4')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Tentang aplikasi').hitTestable(),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('/account')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Tentang aplikasi'));
      await tester.pumpAndSettle();
      await container
          .read(appearancePreferenceProvider.notifier)
          .setPreference(AppearancePreference.dark);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/account/about');
      await tester.tap(find.byKey(const ValueKey('nav-1')));
      await tester.pumpAndSettle();
      expect(find.text('Kelola anggaran'), findsOneWidget);
      expect(router.canPop(), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/budget');
      await tester.tap(find.byKey(const ValueKey('nav-4')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/account/about');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/account');
    },
  );

  testWidgets(
    'Quick Add closes via close, Back, scrim and drag without changing tab',
    (tester) async {
      final container = await pumpCashFlow(tester);
      final router = container.read(appRouterProvider);
      final visualIndices = [0, 1, 3, 4];
      for (var method = 0; method < 4; method++) {
        await tester.tap(find.byKey(ValueKey('nav-${visualIndices[method]}')));
        await tester.pumpAndSettle();
        final origin = router.state.uri;
        await tester.tap(find.byKey(const ValueKey('nav-2')));
        await tester.pumpAndSettle();
        for (final text in [
          'Tambah cepat',
          'Pengeluaran',
          'Pemasukan',
          'Transfer',
        ]) {
          expect(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text(text),
            ),
            findsOneWidget,
          );
        }
        switch (method) {
          case 0:
            await tester.tap(find.byTooltip('Tutup lembar'));
          case 1:
            await tester.binding.handlePopRoute();
          case 2:
            await tester.tapAt(const Offset(10, 10));
          case 3:
            await tester.fling(
              find.text('Tambah cepat'),
              const Offset(0, 500),
              1200,
            );
        }
        await tester.pumpAndSettle();
        expect(find.text('Tambah cepat'), findsNothing);
        expect(router.state.uri, origin);
      }
    },
  );

  testWidgets(
    'Quick Add opens real expense and transfer forms above four branches',
    (tester) async {
      final container = await pumpCashFlow(tester);
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pengeluaran'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tambah cepat'), findsNothing);
      expect(find.text('Tambah pengeluaran'), findsOneWidget);
      expect(find.text('Simpan transaksi'), findsOneWidget);
      expect(find.textContaining('berhasil'), findsNothing);
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/transactions/new',
      );
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/home');

      // Transfer now opens the real M3C transfer form above the four branches.
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Transfer'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tambah cepat'), findsNothing);
      expect(find.text('Transfer antardompet'), findsOneWidget);
      expect(find.text('Lanjutkan'), findsOneWidget);
      expect(find.text('Simpan belum tersedia'), findsNothing);
      expect(find.textContaining('berhasil'), findsNothing);
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/transfers/new',
      );
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/home');
    },
  );

  testWidgets('unknown route hides raw URI and returns safely', (tester) async {
    final container = await pumpCashFlow(tester);
    container.read(appRouterProvider).go('/missing/private-value');
    await tester.pumpAndSettle();
    expect(find.text('Halaman tidak ditemukan'), findsOneWidget);
    expect(find.textContaining('private-value'), findsNothing);
    await tester.tap(find.text('Kembali'));
    await tester.pumpAndSettle();
    expect(container.read(appRouterProvider).state.uri.path, '/home');
  });

  testWidgets('branch scroll positions survive a tab switch', (tester) async {
    tester.view.physicalSize = const Size(360, 300);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpCashFlow(tester);
    final homeScroll = find.byKey(const PageStorageKey('/home'));
    await tester.drag(homeScroll, const Offset(0, -150));
    await tester.pumpAndSettle();
    final state = tester.state<ScrollableState>(
      find.descendant(
        of: homeScroll,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
    );
    final offset = state.position.pixels;
    expect(offset, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pumpAndSettle();
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(
              of: homeScroll,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              ),
            ),
          )
          .position
          .pixels,
      offset,
    );
    expect(tester.takeException(), isNull);
  });

  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    testWidgets(
      '$mode cannot enable debug session, onboarding or shell through deep links',
      (tester) async {
        final container = await pumpCashFlow(tester, mode: mode);
        container
            .read(debugSessionProvider.notifier)
            .setSession(DebugSession.preview);
        container.read(debugOnboardingProvider.notifier).setCompleted(true);
        container.read(appRouterProvider).go('/budget/manage');
        await tester.pumpAndSettle();
        expect(container.read(debugSessionProvider), DebugSession.signedOut);
        expect(container.read(debugOnboardingProvider), isFalse);
        expect(
          await container.read(applicationBootstrapProvider.future),
          BootstrapState.signedOut,
        );
        expect(find.byType(CashFlowBottomNavigation), findsNothing);
        expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(CashFlowBottomNavigation), findsNothing);
      },
    );
  }

  testWidgets('bootstrap failure offers retry and never exposes a shell', (
    tester,
  ) async {
    final store = MemoryAppearanceStore()..failRead = true;
    await pumpCashFlow(tester, store: store);
    expect(find.text('Belum dapat memuat'), findsOneWidget);
    expect(find.byType(CashFlowBottomNavigation), findsNothing);
    store.failRead = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.byType(CashFlowBottomNavigation), findsOneWidget);
  });

  testWidgets('debug setup/session changes replace protected stacks', (
    tester,
  ) async {
    final container = await pumpCashFlow(tester);
    container.read(debugOnboardingProvider.notifier).setCompleted(false);
    await tester.pumpAndSettle();
    expect(find.text('Penyiapan akun belum tersedia'), findsOneWidget);
    container
        .read(debugSessionProvider.notifier)
        .setSession(DebugSession.signedOut);
    await tester.pumpAndSettle();
    expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
    expect(container.read(appRouterProvider).canPop(), isFalse);
  });
}

class DelayedAppearanceStore implements AppearanceStore {
  DelayedAppearanceStore(this.loaded);
  final Future<AppearancePreference> loaded;
  @override
  Future<AppearancePreference> read() => loaded;
  @override
  Future<void> write(AppearancePreference preference) async {}
}
