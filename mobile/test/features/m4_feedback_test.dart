import 'package:cashflow/core/theme/cashflow_colors.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/features/settings/presentation/settings_widgets.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:cashflow/shared/widgets/overlays.dart';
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

  testWidgets(
    'Floating SnackBar uses dark elevated surface, does not shift layout, and auto-dismisses',
    (tester) async {
      viewport(tester, 390);
      await tester.pumpWidget(
        MaterialApp(
          theme: CashFlowTheme.light,
          darkTheme: CashFlowTheme.dark,
          themeMode: ThemeMode.dark,
          builder: (context, child) =>
              CashFlowFeedbackHost(owner: null, child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              appBar: AppBar(title: const Text('Kategori')),
              body: Center(
                child: FilledButton(
                  onPressed: () => showCashFlowFeedback(
                    context,
                    'Kategori tersimpan di perangkat.',
                  ),
                  child: const Text('Simpan'),
                ),
              ),
            ),
          ),
        ),
      );
      final appBarTopBefore = tester.getTopLeft(find.byType(AppBar)).dy;
      await tester.tap(find.text('Simpan'));
      await tester.pump();

      expect(find.text('Kategori tersimpan di perangkat.'), findsOneWidget);
      // Floating overlay never shifts the AppBar downward.
      expect(tester.getTopLeft(find.byType(AppBar)).dy, appBarTopBefore);

      // Dark theme uses elevated dark surface, never stark light ink (#F2F3FA).
      final snackMaterial = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Kategori tersimpan di perangkat.'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(snackMaterial.color, const Color(0xFF252A3F));
      expect(snackMaterial.color, isNot(CashFlowColors.dark.ink));

      // Auto-dismisses cleanly after 3 seconds.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Kategori tersimpan di perangkat.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scenario in [
    (width: 390.0, scale: 1.0, mode: ThemeMode.dark),
    (width: 360.0, scale: 2.0, mode: ThemeMode.dark),
    (width: 360.0, scale: 2.0, mode: ThemeMode.light),
  ]) {
    testWidgets(
      'Buang perubahan? dialog separates TextButton and destructive FilledButton cleanly at ${scenario.width}dp / ${scenario.scale}x / ${scenario.mode}',
      (tester) async {
        viewport(tester, scenario.width);
        tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            theme: CashFlowTheme.light,
            darkTheme: CashFlowTheme.dark,
            themeMode: scenario.mode,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      result = await showCashFlowConfirmation(
                        context: context,
                        title: 'Buang perubahan?',
                        message: 'Perubahan nama profil yang belum disimpan akan dibatalkan.',
                        confirmLabel: 'Buang perubahan',
                        cancelLabel: 'Lanjut mengisi',
                        isDestructive: true,
                      );
                    },
                    child: const Text('Buka dialog'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka dialog'));
        await tester.pumpAndSettle();

        expect(find.text('Buang perubahan?'), findsOneWidget);
        final confirmBtn = find.widgetWithText(FilledButton, 'Buang perubahan');
        final cancelBtn = find.widgetWithText(TextButton, 'Lanjut mengisi');
        expect(confirmBtn, findsOneWidget);
        expect(cancelBtn, findsOneWidget);

        final confirmRect = tester.getRect(confirmBtn);
        final cancelRect = tester.getRect(cancelBtn);
        expect(confirmRect.height, greaterThanOrEqualTo(48));
        expect(cancelRect.height, greaterThanOrEqualTo(48));
        // Stacked buttons have equal width and explicit >=10dp vertical gap.
        expect(confirmRect.width, closeTo(cancelRect.width, 0.5));
        expect(cancelRect.top - confirmRect.bottom, greaterThanOrEqualTo(10));
        expect(tester.takeException(), isNull);

        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();
        expect(result, isFalse);
      },
    );
  }

  testWidgets('SynchronizationStatusIndicator mirrors honest SyncUiStatus', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CashFlowTheme.dark,
        home: const Scaffold(
          body: Column(
            children: [
              SynchronizationStatusIndicator(syncStatus: SyncUiStatus.synced),
              SynchronizationStatusIndicator(
                syncStatus: SyncUiStatus.localOnly,
              ),
              SynchronizationStatusIndicator(offline: true),
              SynchronizationStatusIndicator(
                pendingCount: 2,
                syncStatus: SyncUiStatus.pendingUpload,
              ),
              SynchronizationStatusIndicator(syncStatus: SyncUiStatus.conflict),
            ],
          ),
        ),
      ),
    );
    expect(find.text('• Tersinkron'), findsOneWidget);
    expect(find.text('• Lokal'), findsOneWidget);
    expect(find.text('• Luring'), findsOneWidget);
    expect(find.text('• 2 tertunda'), findsOneWidget);
    expect(find.text('• Konflik'), findsOneWidget);
  });
}
