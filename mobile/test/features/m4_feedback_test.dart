import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../main_screens_test.dart' show viewport;

void main() {
  for (final width in [360.0, 390.0]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'Local feedback preserves hit targets at $width / $mode / 2×',
        (tester) async {
          viewport(tester, width);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          var actionCount = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: CashFlowTheme.light,
              darkTheme: CashFlowTheme.dark,
              themeMode: mode,
              builder: (context, child) =>
                  CashFlowFeedbackHost(owner: null, child: child!),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Column(
                    children: [
                      const Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: TextField(),
                        ),
                      ),
                      TextButton(
                        onPressed: () => actionCount++,
                        child: const Text('Tambah dompet'),
                      ),
                    ],
                  ),
                  bottomNavigationBar: TextButton(
                    child: const Text('Akun'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => Scaffold(appBar: AppBar()),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.showKeyboard(find.byType(EditableText));
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          addTearDown(tester.view.resetViewInsets);
          final context = tester.element(find.byType(EditableText));
          showCashFlowFeedback(context, 'Dompet tersimpan di perangkat.');
          showCashFlowFeedback(
            context,
            'Perubahan transaksi tersimpan di perangkat.',
          );
          await tester.pumpAndSettle();
          expect(find.text('Dompet tersimpan di perangkat.'), findsNothing);
          expect(
            find.text('Perubahan transaksi tersimpan di perangkat.'),
            findsOneWidget,
          );
          expect(tester.testTextInput.isVisible, isTrue);
          final action = find.text('Tambah dompet').hitTestable();
          expect(action, findsOneWidget);
          await tester.tap(action);
          expect(actionCount, 1);
          expect(tester.takeException(), isNull);

          tester.view.resetViewInsets();
          await tester.tap(find.text('Akun').hitTestable());
          await tester.pumpAndSettle();
          expect(find.byType(BackButton).hitTestable(), findsOneWidget);
          expect(
            find.text('Perubahan transaksi tersimpan di perangkat.'),
            findsOneWidget,
          );
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Tutup').hitTestable());
          await tester.pumpAndSettle();
          expect(
            find.text('Perubahan transaksi tersimpan di perangkat.'),
            findsNothing,
          );
          expect(find.text('Akun'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
