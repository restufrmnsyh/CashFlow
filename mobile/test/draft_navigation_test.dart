import 'package:cashflow/app/preview/financial_fixture.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/features/transactions/presentation/draft_preview_screen.dart';
import 'package:cashflow/features/transactions/presentation/transaction_form_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'main_screens_test.dart' show viewport, tab;
import 'test_support.dart';

void main() {
  for (final action in ['Pengeluaran', 'Pemasukan', 'Transfer']) {
    testWidgets(
      '$action opens above each branch and unchanged Back preserves origin',
      (tester) async {
        viewport(tester, 390);
        final container = await pumpCashFlow(tester);
        for (final (index, path) in [
          (0, '/home'),
          (1, '/budget'),
          (3, '/activity'),
          (4, '/account'),
        ]) {
          await tab(tester, index);
          await tester.tap(find.byKey(const ValueKey('nav-2')));
          await tester.pumpAndSettle();
          await tester.tap(find.text(action).last);
          await tester.pumpAndSettle();
          expect(find.text('Tambah cepat'), findsNothing);
          expect(
            find.byType(
              action == 'Transfer' ? DraftPreviewScreen : TransactionFormScreen,
            ),
            findsOneWidget,
          );
          expect(
            container.read(appRouterProvider).state.uri.path,
            action == 'Transfer' ? '/transfers/new' : '/transactions/new',
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(container.read(appRouterProvider).state.uri.path, path);
          expect(find.text('Buang perubahan?'), findsNothing);
        }
      },
    );
  }

  testWidgets(
    'dirty Back/Cancel retain or discard draft explicitly; no financial write occurs',
    (tester) async {
      viewport(tester, 360);
      final container = await pumpCashFlow(tester);
      final before = container.read(financialFixtureProvider)!.visibleEntries;
      await tab(tester, 3);
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pengeluaran').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '35000');
      await tester.pump();
      tester.testTextInput.hide();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Lanjut mengisi'));
      await tester.pumpAndSettle();
      expect(find.text('35000'), findsOneWidget);
      await tester.ensureVisible(find.text('Batal'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/activity');
      expect(container.read(financialFixtureProvider)!.visibleEntries, before);
      expect(find.textContaining('Tersimpan'), findsNothing);
    },
  );

  testWidgets(
    'transfer scaffold remains scrollable with keyboard and 200% text',
    (tester) async {
      viewport(tester, 360);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final container = await pumpCashFlow(tester);
      container.read(appRouterProvider).push('/transfers/new');
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      await tester.ensureVisible(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/home');
    },
  );
}
