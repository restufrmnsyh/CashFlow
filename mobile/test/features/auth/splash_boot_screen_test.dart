import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/features/auth/presentation/splash_boot_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget buildHarness({
    required Brightness brightness,
    bool disableAnimations = false,
    AsyncValue<BootstrapState> gateState = const AsyncValue.loading(),
  }) {
    return ProviderScope(
      overrides: [appGateStateProvider.overrideWithValue(gateState)],
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          disableAnimations: disableAnimations,
        ),
        child: MaterialApp(
          theme: CashFlowTheme.light,
          darkTheme: CashFlowTheme.dark,
          themeMode: brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          home: const SplashBootScreen(),
        ),
      ),
    );
  }

  testWidgets(
    'renders Flow Rupiah mark, CashFlow wordmark, and official tagline on indigo background',
    (tester) async {
      await tester.pumpWidget(buildHarness(brightness: Brightness.light));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('CashFlow'), findsOneWidget);
      expect(find.text('Kendalikan arus, tentukan arah.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFF3734A8));
    },
  );

  testWidgets(
    'respects reduced motion in dark mode without spinner animation or delay',
    (tester) async {
      await tester.pumpWidget(
        buildHarness(brightness: Brightness.dark, disableAnimations: true),
      );
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('CashFlow'), findsOneWidget);
      expect(find.text('Kendalikan arus, tentukan arah.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(Icons.hourglass_empty), findsOneWidget);

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFF3734A8));
    },
  );

  testWidgets('preserves error retry state when bootstrap fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildHarness(
        brightness: Brightness.light,
        gateState: AsyncValue.error(StateError('boot fail'), StackTrace.empty),
      ),
    );
    await tester.pump();

    expect(
      find.text('Pengaturan perangkat atau sesi akun belum dapat dibaca.'),
      findsOneWidget,
    );
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
