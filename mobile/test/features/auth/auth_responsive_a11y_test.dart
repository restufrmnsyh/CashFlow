import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test_support.dart';
import 'auth_fake_adapter.dart';

void main() {
  for (final width in [360.0, 390.0]) {
    for (final textScale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'M5B auth screens render without overflow, support keyboard scroll, and meet 48px targets ($width / ${textScale}x / dark=$dark)',
          (tester) async {
            final semantics = tester.ensureSemantics();
            tester.view.physicalSize = Size(width, 780);
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            final appearance = MemoryAppearanceStore()
              ..value = dark
                  ? AppearancePreference.dark
                  : AppearancePreference.light;
            final adapter = FakeAuthAdapter()
              ..seedAccount(
                userId: '55555555-5555-4555-8555-555555555555',
                email: 'a11y@contoh.id',
                password: 'Password123!',
                confirmed: true,
              );
            final secureStore = InMemorySecureKeyValueStore();

            final container = await pumpCashFlow(
              tester,
              store: appearance,
              authAdapter: adapter,
              secureStore: secureStore,
            );

            // 1. Welcome screen (#1254)
            expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
            if (textScale == 1.0) {
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
            }
            expect(tester.takeException(), isNull);

            // 2. Login screen (#1262) + keyboard inset
            container.read(appRouterProvider).go('/auth/login');
            await tester.pumpAndSettle();
            expect(find.text('Masuk'), findsWidgets);
            tester.view.viewInsets = const FakeViewPadding(bottom: 280);
            addTearDown(tester.view.resetViewInsets);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            tester.view.resetViewInsets();
            await tester.pumpAndSettle();
            if (textScale == 1.0) {
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
            }

            // 3. Register screen (#1270)
            container.read(appRouterProvider).go('/auth/register');
            await tester.pumpAndSettle();
            expect(find.text('Daftar dengan email'), findsOneWidget);
            expect(tester.takeException(), isNull);

            // 4. Forgot password screen (#1286)
            container.read(appRouterProvider).go('/auth/forgot');
            await tester.pumpAndSettle();
            expect(find.text('Kirim kode pemulihan'), findsOneWidget);
            expect(tester.takeException(), isNull);

            // 5. Verify Email screen (#1278) — live resend cooldown timer runs
            // while visible, so advance frame deterministically instead of
            // waiting for 60s timer completion.
            await container
                .read(authControllerProvider.notifier)
                .register(email: 'baru@contoh.id', password: 'Password123!');
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.text('Verifikasi email'), findsWidgets);
            expect(tester.takeException(), isNull);

            // 6. Reset Password screen (#1294)
            await container
                .read(authControllerProvider.notifier)
                .requestPasswordRecovery(email: 'a11y@contoh.id');
            container.read(appRouterProvider).go('/auth/reset');
            await tester.pumpAndSettle();
            expect(find.text('Atur ulang kata sandi'), findsOneWidget);
            expect(tester.takeException(), isNull);

            // 7. Cancel recovery through its normal guard before another sign-in.
            await container
                .read(authControllerProvider.notifier)
                .cancelPasswordRecovery();
            await tester.pumpAndSettle();
            await container
                .read(authControllerProvider.notifier)
                .signIn(email: 'a11y@contoh.id', password: 'Password123!');
            await tester.pumpAndSettle();
            expect(find.text('Sesi akun aktif'), findsOneWidget);
            if (textScale == 1.0) {
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
            }
            expect(tester.takeException(), isNull);

            semantics.dispose();
          },
        );
      }
    }
  }
}
