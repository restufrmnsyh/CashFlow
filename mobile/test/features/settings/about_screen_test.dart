import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/settings/presentation/about_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show viewport;
import '../../test_support.dart';

void main() {
  testWidgets(
    'AboutScreen renders genuine consumer copy with zero dev placeholder text and copies GitHub URL',
    (tester) async {
      viewport(tester, 390);
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<Object?, Object?>?;
            copiedText = args?['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final container = await pumpCashFlow(tester);
      container.read(appRouterProvider).push('/account/about');
      await tester.pumpAndSettle();

      expect(find.byType(AboutScreen), findsOneWidget);
      expect(find.text('Tentang CashFlow'), findsOneWidget);
      expect(find.text(CashFlowAppInfo.name), findsOneWidget);
      expect(find.text(CashFlowAppInfo.tagline), findsOneWidget);
      expect(find.text('Versi ${CashFlowAppInfo.version}'), findsOneWidget);
      expect(find.text('Tentang aplikasi'), findsOneWidget);
      expect(find.text('Privasi & penyimpanan'), findsOneWidget);
      expect(find.text(CashFlowAppInfo.developer), findsOneWidget);
      expect(find.text(CashFlowAppInfo.repositoryDisplay), findsOneWidget);

      // Zero dev placeholder / sample data copy.
      expect(find.textContaining('Pratinjau pengembangan'), findsNothing);
      expect(find.textContaining('tahap berikutnya'), findsNothing);
      expect(find.textContaining('adalah contoh'), findsNothing);

      final repoRow = find.text(CashFlowAppInfo.repositoryDisplay);
      await tester.scrollUntilVisible(
        repoRow,
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('/account/about')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(repoRow);
      await tester.pumpAndSettle();

      expect(copiedText, CashFlowAppInfo.repositoryUrl);
      expect(find.text('Tautan repositori disalin.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );

  for (final appearance in [
    AppearancePreference.light,
    AppearancePreference.dark,
  ]) {
    testWidgets(
      'AboutScreen stays overflow-free at 360dp and 200% font scale (${appearance.name})',
      (tester) async {
        viewport(tester, 360);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final container = await pumpCashFlow(
          tester,
          store: MemoryAppearanceStore()..value = appearance,
        );
        container.read(appRouterProvider).push('/account/about');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final aboutScrollable = find.descendant(
          of: find.byKey(const PageStorageKey('/account/about')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text(CashFlowAppInfo.repositoryDisplay),
          200,
          scrollable: aboutScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text(CashFlowAppInfo.developer), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
