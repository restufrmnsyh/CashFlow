import 'package:cashflow/app/preview/financial_fixture.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:cashflow/shared/widgets/finance_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_support.dart';

void viewport(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> tab(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(ValueKey('nav-$index')));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'four main screens $width / $scale text / dark=$dark scroll without overflow',
          (tester) async {
            viewport(tester, width);
            final semantics = tester.ensureSemantics();
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            await pumpCashFlow(
              tester,
              store: MemoryAppearanceStore()
                ..value = dark
                    ? AppearancePreference.dark
                    : AppearancePreference.light,
            );
            for (final (index, path) in [
              (0, '/home'),
              (1, '/budget'),
              (3, '/activity'),
              (4, '/account'),
            ]) {
              await tab(tester, index);
              final scroll = find.byKey(PageStorageKey(path));
              expect(scroll, findsOneWidget);
              expect(tester.takeException(), isNull);
              if (scale == 1) {
                await expectLater(
                  tester,
                  meetsGuideline(androidTapTargetGuideline),
                );
                await expectLater(
                  tester,
                  meetsGuideline(labeledTapTargetGuideline),
                );
              }
              for (var i = 0; i < 5; i++) {
                await tester.drag(scroll, const Offset(0, -400));
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
              }
            }
            semantics.dispose();
          },
        );
      }
    }
  }

  testWidgets('balance masking and horizontal wallet position survive tabs', (
    tester,
  ) async {
    viewport(tester, 360);
    await pumpCashFlow(tester);
    expect(find.text('Rp5.245.000'), findsOneWidget);
    await tester.tap(find.byTooltip('Sembunyikan saldo'));
    await tester.pump();
    expect(find.text('Rp5.245.000'), findsNothing);
    final rail = find.byKey(const PageStorageKey('wallet-rail'));
    await tester.ensureVisible(rail);
    await tester.drag(rail, const Offset(-180, 0));
    await tester.pumpAndSettle();
    final scroll = find.descendant(of: rail, matching: find.byType(Scrollable));
    final offset = tester.state<ScrollableState>(scroll).position.pixels;
    expect(offset, greaterThan(0));
    await tab(tester, 3);
    await tab(tester, 0);
    expect(tester.state<ScrollableState>(scroll).position.pixels, offset);
    await tester.ensureVisible(find.byTooltip('Tampilkan saldo'));
    await tester.tap(find.byTooltip('Tampilkan saldo'));
    await tester.pump();
    expect(find.text('Rp5.245.000'), findsOneWidget);
  });

  testWidgets(
    'activity searches and applies wallet/type/date filters with clearable empty results',
    (tester) async {
      viewport(tester, 390);
      await pumpCashFlow(tester);
      await tab(tester, 3);
      expect(find.byType(TransactionRow), findsNWidgets(5));
      await tester.enterText(find.byType(TextFormField), 'MAKAN');
      await tester.pumpAndSettle();
      expect(find.byType(TransactionRow), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'tidak ditemukan');
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      await tester.tap(find.text('Hapus filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('DANA'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionRow), findsNWidgets(2));
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer').first);
      await tester.pump();
      await tester.ensureVisible(find.text('Terapkan'));
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionRow), findsOneWidget);
      expect(find.text('Isi saldo DANA'), findsOneWidget);
      await tester.tap(find.text('Tanggal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('23 November 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      await tab(tester, 0);
      await tab(tester, 3);
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
    },
  );

  testWidgets(
    'budget period empty state and reached/exceeded scenarios are honest',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester);
      await tab(tester, 1);
      expect(find.text('Rp895.000'), findsOneWidget);
      expect(find.text('87%'), findsOneWidget);
      await tester.tap(find.text('Nov 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Des 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada anggaran'), findsOneWidget);
      await tester.tap(find.text('Des 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nov 2026'));
      await tester.pumpAndSettle();
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.budgetReached);
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.budgetExceeded);
      await tester.pumpAndSettle();
      expect(find.text('130%'), findsOneWidget);
      expect(find.text('Melebihi batas Rp120.000.'), findsOneWidget);
    },
  );

  testWidgets(
    'loading, retryable error, empty and offline scenarios never fake cloud success',
    (tester) async {
      final container = await pumpCashFlow(tester);
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.loading);
      await tester.pump();
      expect(find.text('Memuat…'), findsOneWidget);
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.error);
      await tester.pumpAndSettle();
      expect(find.text('Belum dapat memuat'), findsOneWidget);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Rp5.245.000'), findsOneWidget);
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.empty);
      await tester.pumpAndSettle();
      expect(find.text('Belum ada dompet'), findsOneWidget);
      await tab(tester, 3);
      expect(find.text('Belum ada transaksi'), findsOneWidget);
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.offline);
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada koneksi internet.'), findsOneWidget);
      await tab(tester, 4);
      expect(find.text('• Luring'), findsOneWidget);
      expect(find.text('Tersinkron'), findsNothing);
    },
  );

  testWidgets(
    'appearance sheet changes theme and confirmed preview logout replaces all protected routes',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester);
      await tab(tester, 4);
      await tester.ensureVisible(find.text('Tampilan'));
      await tester.tap(find.text('Tampilan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelap'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      await tester.ensureVisible(find.text('Keluar dari akun'));
      await tester.tap(find.text('Keluar dari akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/account');
      await tester.tap(find.text('Keluar dari akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk belum tersedia'), findsOneWidget);
      expect(container.read(financialFixtureProvider), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CashFlowBottomNavigation), findsNothing);
    },
  );
}
