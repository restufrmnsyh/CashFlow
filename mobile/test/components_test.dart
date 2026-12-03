import 'dart:ui' show SemanticsAction;

import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/core/theme/foundations.dart';
import 'package:cashflow/shared/widgets/app_bar.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:cashflow/shared/widgets/buttons.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:cashflow/shared/widgets/inputs.dart';
import 'package:cashflow/shared/widgets/overlays.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host(
  Widget child, {
  bool dark = false,
  double scale = 1,
  bool reduced = false,
}) => MaterialApp(
  locale: const Locale('id', 'ID'),
  supportedLocales: const [Locale('id', 'ID')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: dark ? CashFlowTheme.dark : CashFlowTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      disableAnimations: reduced,
    ),
    child: child!,
  ),
  home: Scaffold(body: SafeArea(child: child)),
);

void main() {
  testWidgets('selection field exposes a screen-reader tap action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        CashFlowSelectionField(
          label: 'Tampilan',
          value: 'Ikuti sistem',
          onPressed: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Tampilan, Ikuti sistem'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    semantics.dispose();
  });
  testWidgets(
    'password visibility and search clear have usable labels and preserve input',
    (tester) async {
      final semantics = tester.ensureSemantics();

      final password = TextEditingController(text: 'contoh-kata-sandi');
      final search = TextEditingController(text: 'Makan siang');
      addTearDown(password.dispose);
      addTearDown(search.dispose);
      String? query;
      await tester.pumpWidget(
        host(
          ListView(
            padding: const EdgeInsets.all(20),
            children: [
              CashFlowPasswordInput(controller: password),
              CashFlowSearchInput(
                controller: search,
                onChanged: (value) => query = value,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tampilkan kata sandi'), findsOneWidget);
      await tester.tap(find.byTooltip('Tampilkan kata sandi'));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .obscureText,
        isFalse,
      );
      expect(password.text, 'contoh-kata-sandi');
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .enableSuggestions,
        isFalse,
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .enableIMEPersonalizedLearning,
        isFalse,
      );
      expect(find.byTooltip('Sembunyikan kata sandi'), findsOneWidget);
      await tester.tap(find.byTooltip('Hapus pencarian'));
      await tester.pump();
      expect(search.text, isEmpty);
      expect(query, '');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    },
  );

  test('currency UI accepts integer IDR and rejects fractional, malformed and oversized values', () {
    for (final value in [
      '0',
      '35000',
      '35.000',
      'Rp5.245.000',
      '1.000.000.000.000',
    ]) {
      expect(CashFlowCurrencyInput.validate(value), isNull);
    }
    for (final value in [
      '',
      '12.50',
      '12,50',
      '1e4',
      '-1',
      '+1',
      '1..000',
      '1000000000001',
    ]) {
      expect(CashFlowCurrencyInput.validate(value), isNotNull);
    }
  });

  testWidgets('loading and disabled buttons prevent duplicate callbacks', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      host(
        Column(
          children: [
            CashFlowButton(
              label: 'Simpan',
              loading: true,
              onPressed: () => calls++,
            ),
            const CashFlowButton(label: 'Lanjut', onPressed: null),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(FilledButton).first);
    await tester.tap(find.byType(FilledButton).last);
    expect(calls, 0);
  });

  for (final dark in [false, true]) {
    for (final width in [360.0, 390.0]) {
      testWidgets('components reflow at $width, 200% text, dark=$dark', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final search = TextEditingController();
        addTearDown(search.dispose);
        await tester.pumpWidget(
          host(
            ListView(
              padding: const EdgeInsets.all(20),
              children: [
                CashFlowAppBar(title: 'CashFlow', onBack: () {}),
                CashFlowButton(label: 'Simpan perubahan', onPressed: () {}),
                CashFlowButton(
                  label: 'Kelola anggaran',
                  kind: CashFlowButtonKind.secondary,
                  onPressed: () {},
                ),
                CashFlowButton(
                  label: 'Lupa kata sandi?',
                  kind: CashFlowButtonKind.text,
                  onPressed: () {},
                ),
                const CashFlowTextInput(
                  label: 'Nama',
                  errorText: 'Nama belum diisi.',
                ),
                const CashFlowPasswordInput(),
                const CashFlowCurrencyInput(),
                CashFlowSearchInput(controller: search),
                CashFlowSelectionField(
                  label: 'Tampilan',
                  value: 'Ikuti sistem',
                  onPressed: () {},
                ),
                const CashFlowOfflineBanner(),
                const CashFlowEmptyState(
                  title: 'Belum ada data',
                  message: 'Data akan muncul di sini.',
                ),
                const CashFlowLoadingState(),
                CashFlowErrorState(message: 'Coba lagi nanti.', onRetry: () {}),
                CashFlowBottomNavigation(
                  branchIndex: 0,
                  onBranchSelected: (_) {},
                  onAdd: () {},
                ),
              ],
            ),
            dark: dark,
            scale: 2,
            reduced: true,
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 10; i++) {
          await tester.drag(find.byType(ListView), const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  testWidgets(
    'modal scrolls above keyboard; reduced motion removes transition duration',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      late BuildContext appContext;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              appContext = context;
              return const Text('Pratinjau');
            },
          ),
          scale: 2,
          reduced: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        CashFlowMotion.resolve(appContext, CashFlowMotion.forward),
        Duration.zero,
      );
      final future = showCashFlowSheet<void>(
        context: appContext,
        title: 'Pilih tampilan',
        builder: (_) => const Column(
          children: [
            CashFlowTextInput(label: 'Nama'),
            CashFlowPasswordInput(),
            CashFlowCurrencyInput(),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await future;
    },
  );

  testWidgets(
    'confirmation cancel, Back and confirm return explicit safe results',
    (tester) async {
      late BuildContext appContext;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              appContext = context;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final method in ['Batal', 'back', 'Konfirmasi']) {
        final result = showCashFlowConfirmation(
          context: appContext,
          title: 'Konfirmasi perubahan',
          message: 'Periksa kembali pilihan Anda.',
          confirmLabel: 'Konfirmasi',
        );
        await tester.pumpAndSettle();
        if (method == 'back') {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.text(method));
        }
        await tester.pumpAndSettle();
        expect(await result, method == 'Konfirmasi');
      }
    },
  );
}
