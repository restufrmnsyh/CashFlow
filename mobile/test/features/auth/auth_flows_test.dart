import 'dart:async';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test_support.dart';
import 'auth_fake_adapter.dart';

void main() {
  group('SupabaseConfigResolver & AuthCallbackValidator (unit)', () {
    test('separates local, staging, and production config and blocks staging fallback or secret keys', () {
      final missing = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.release,
        rawEnvironment: '',
        rawUrl: '',
        rawPublishableKey: '',
      );
      expect(missing, isA<SupabaseConfigMissing>());

      final prodUsingStaging = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.release,
        rawEnvironment: 'production',
        rawUrl: 'https://ccbskebmstxblwzcgaua.supabase.co',
        rawPublishableKey: 'sb_publishable_A7jK5zQ8VvWy2Ro3mN6aX4b7Te9',
      );
      expect(prodUsingStaging, isA<SupabaseConfigInvalid>());

      final releaseUsingLocal = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.release,
        rawEnvironment: 'local',
        rawUrl: 'http://127.0.0.1:54321',
        rawPublishableKey: 'sb_publishable_A7jK5zQ8VvWy2Ro3mN6aX4b7Te9',
      );
      expect(releaseUsingLocal, isA<SupabaseConfigInvalid>());

      final secretKeyRejected = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.debug,
        rawEnvironment: 'staging',
        rawUrl: 'https://ccbskebmstxblwzcgaua.supabase.co',
        rawPublishableKey: 'sb_secret_should_never_be_shipped',
      );
      expect(secretKeyRejected, isA<SupabaseConfigInvalid>());

      final stagingOk = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.debug,
        rawEnvironment: 'staging',
        rawUrl: 'https://ccbskebmstxblwzcgaua.supabase.co',
        rawPublishableKey: 'sb_publishable_P4b6H2u9NrW8X3s1QzY7tK5cVe0',
      );
      expect(stagingOk, isA<SupabaseConfigReady>());
      final config = (stagingOk as SupabaseConfigReady).config;
      expect(config.environment, CashFlowEnvironment.staging);
      expect(
        config.authCallbackUri.toString(),
        'com.restufrmnsyh.cashflow://auth-callback',
      );
      // Key must never leak into toString diagnostics.
      expect(config.toString(), isNot(contains('sb_publishable')));
    });

    test('AuthCallbackValidator enforces exact scheme/host, blocks implicit token injection, and requires PKCE context', () {
      var pendingPkce = false;
      final validator = AuthCallbackValidator(
        hasPendingAuthContext: () => pendingPkce,
      );

      // No pending PKCE context -> even exact URI with code is rejected.
      expect(
        validator.isAllowedCallback(
          Uri.parse('com.restufrmnsyh.cashflow://auth-callback?code=abc123'),
        ),
        isFalse,
      );

      pendingPkce = true;
      // Exact scheme + host + PKCE code with active context -> accepted.
      expect(
        validator.isAllowedCallback(
          Uri.parse('com.restufrmnsyh.cashflow://auth-callback?code=abc123'),
        ),
        isTrue,
      );
      // Old provisional scheme -> rejected.
      expect(
        validator.isAllowedCallback(
          Uri.parse('com.example.cashflow://auth-callback?code=abc123'),
        ),
        isFalse,
      );
      // Arbitrary host/path -> rejected.
      expect(
        validator.isAllowedCallback(
          Uri.parse('com.restufrmnsyh.cashflow://evil-host?code=abc123'),
        ),
        isFalse,
      );
      expect(
        validator.isAllowedCallback(
          Uri.parse(
            'com.restufrmnsyh.cashflow://auth-callback/extra?code=abc123',
          ),
        ),
        isFalse,
      );
      // Implicit fragment token injection -> rejected even when PKCE active.
      expect(
        validator.isAllowedCallback(
          Uri.parse(
            'com.restufrmnsyh.cashflow://auth-callback#access_token=injected&refresh_token=bad',
          ),
        ),
        isFalse,
      );
      // Query access_token injection -> rejected.
      expect(
        validator.isAllowedCallback(
          Uri.parse(
            'com.restufrmnsyh.cashflow://auth-callback?access_token=injected',
          ),
        ),
        isFalse,
      );
    });
  });

  group('Auth UI flows (fake adapter widget tests)', () {
    testWidgets(
      'Register -> OTP validation/paste/resend cooldown -> #1350 success -> honest M5B handoff; Google CTA hidden',
      (tester) async {
        final clock = FixedCashFlowClock(DateTime.utc(2026, 12, 11, 10, 0, 0));
        final adapter = FakeAuthAdapter();
        final container = await pumpCashFlow(
          tester,
          authAdapter: adapter,
          clock: clock,
        );

        // Welcome screen (#1254) without Google CTA.
        expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
        expect(find.textContaining('Google'), findsNothing);

        await tester.tap(find.text('Buat akun'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/auth/register',
        );
        expect(find.textContaining('Google'), findsNothing);

        // Invalid email and short password blocked inline.
        await tester.enterText(find.byType(TextFormField).at(0), 'invalid');
        await tester.enterText(find.byType(TextFormField).at(1), 'short');
        await tester.tap(find.text('Daftar dengan email'));
        await tester.pumpAndSettle();
        expect(find.text('Format email belum valid.'), findsOneWidget);
        expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);
        expect(adapter.signUpCalls, 0);

        // Valid signup -> transitions to /auth/verify without email in route URL.
        await tester.enterText(
          find.byType(TextFormField).at(0),
          '  Nadira@Contoh.ID ',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'SandiAman123',
        );
        await tester.tap(find.text('Daftar dengan email'));
        await tester.pumpAndSettle();

        final verifyUri = container.read(appRouterProvider).state.uri;
        expect(verifyUri.path, '/auth/verify');
        expect(verifyUri.toString(), isNot(contains('nadira')));
        expect(find.text('Verifikasi email'), findsWidgets);
        expect(find.text('nadira@contoh.id'), findsOneWidget);

        // Resend is locked during cooldown.
        expect(
          find.textContaining('Kirim ulang kode (60 dtk)'),
          findsOneWidget,
        );

        // Wrong OTP shows safe Indonesian error.
        await tester.enterText(find.byType(TextFormField).first, '000000');
        await tester.tap(find.widgetWithText(FilledButton, 'Verifikasi email'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Kode verifikasi tidak valid'),
          findsOneWidget,
        );

        // Advance clock past cooldown and resend OTP (fake adapter rotates OTP to 246810).
        clock.advance(const Duration(seconds: 61));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Kirim ulang kode'));
        await tester.pumpAndSettle();
        expect(adapter.resendCalls, 1);

        // Paste formatted OTP ("246 810") -> formatter strips whitespace to "246810".
        await tester.enterText(find.byType(TextFormField).first, '246 810');
        await tester.pump();
        expect(find.text('246810'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Verifikasi email'));
        await tester.pumpAndSettle();

        // Frozen frame #1350 (`Akun berhasil dibuat`) shown before handoff.
        expect(find.text('Akun berhasil dibuat'), findsOneWidget);
        await tester.tap(find.text('Siapkan profil saya'));
        await tester.pumpAndSettle();

        // Honest M5B authenticated handoff screen at /onboarding (never opens
        // empty shell claiming cloud account is empty).
        expect(container.read(appRouterProvider).state.uri.path, '/onboarding');
        expect(find.text('Sesi akun aktif'), findsOneWidget);
        expect(find.text('nadira@contoh.id'), findsOneWidget);
        expect(
          find.textContaining(
            'Penyiapan akun memerlukan pemulihan awal data cloud',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Login handles invalid credentials, duplicate submit lock, and unconfirmed email redirect',
      (tester) async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: '22222222-2222-4222-8222-222222222222',
            email: 'belum@contoh.id',
            password: 'Password123!',
            confirmed: false,
          )
          ..seedAccount(
            userId: '33333333-3333-4333-8333-333333333333',
            email: 'aktif@contoh.id',
            password: 'Password123!',
            confirmed: true,
          );
        final container = await pumpCashFlow(tester, authAdapter: adapter);

        await tester.tap(find.text('Masuk ke akun'));
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/auth/login');
        expect(find.textContaining('Google'), findsNothing);

        // Duplicate submission guard while request is in flight.
        final gate = Completer<void>();
        adapter.pendingGate = gate;
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'aktif@contoh.id',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'SalahPassword',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
        await tester.pump();
        // Second tap while busy must be ignored.
        await tester.tap(find.byType(FilledButton).first, warnIfMissed: false);
        await tester.pump();
        expect(adapter.signInCalls, 1);

        gate.complete();
        adapter.pendingGate = null;
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Email atau kata sandi tidak sesuai'),
          findsOneWidget,
        );

        // Unconfirmed account login shows clear inline notice with direct CTA to /auth/verify.
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'belum@contoh.id',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'Password123!',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
        await tester.pumpAndSettle();
        expect(find.text('Masukkan kode verifikasi'), findsOneWidget);
        await tester.tap(find.text('Masukkan kode verifikasi'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/auth/verify',
        );
        expect(find.text('belum@contoh.id'), findsOneWidget);
      },
    );

    testWidgets(
      'Forgot password -> neutral #1358 sent state -> Reset password (#1294) -> #1366 success -> back to login',
      (tester) async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: '44444444-4444-4444-8444-444444444444',
            email: 'pulih@contoh.id',
            password: 'OldPassword123!',
            confirmed: true,
            recoveryOtp: '987654',
          );
        final container = await pumpCashFlow(tester, authAdapter: adapter);

        // Direct navigation to /auth/reset without recovery context shows safe unavailable state.
        container.read(appRouterProvider).go('/auth/reset');
        await tester.pumpAndSettle();
        expect(find.text('Sesi pemulihan tidak tersedia'), findsOneWidget);

        await tester.tap(find.text('Minta kode pemulihan'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/auth/forgot',
        );

        await tester.enterText(
          find.byType(TextFormField).first,
          'pulih@contoh.id',
        );
        await tester.tap(find.text('Kirim kode pemulihan'));
        await tester.pumpAndSettle();

        // Neutral anti-enumeration confirmation (#1358).
        expect(find.text('Periksa email Anda'), findsOneWidget);
        expect(find.textContaining('Jika email terdaftar'), findsOneWidget);

        await tester.tap(find.text('Masukkan kode'));
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/auth/reset');

        // Mismatched confirmation password rejected inline.
        await tester.enterText(find.byType(TextFormField).at(0), '987654');
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'NewPassword123!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'Different123!',
        );
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(find.text('Konfirmasi kata sandi tidak cocok.'), findsOneWidget);
        expect(adapter.verifyRecoveryCalls, 0);

        // Valid recovery OTP + matching new password -> #1366 success -> recovery session ended.
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'NewPassword123!',
        );
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();

        expect(find.text('Kata sandi diperbarui'), findsOneWidget);
        expect(adapter.verifyRecoveryCalls, 1);
        expect(adapter.updatePasswordCalls, 1);
        expect(adapter.signOutCalls, 1);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        await tester.tap(find.text('Kembali ke masuk'));
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/auth/login');
      },
    );

    testWidgets(
      'Missing Supabase configuration shows honest safe error on Welcome and Login without crashing',
      (tester) async {
        final container = await pumpCashFlow(
          tester,
          mode: AppBuildMode.release,
          supabaseConfig: const SupabaseConfigMissing(
            'Layanan autentikasi belum dikonfigurasi pada build ini.',
            environment: CashFlowEnvironment.local,
            hasAuthInput: false,
          ),
        );

        expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
        expect(
          find.textContaining('Layanan autentikasi belum dikonfigurasi'),
          findsOneWidget,
        );

        await tester.tap(find.text('Masuk ke akun'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'user@contoh.id',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'Password123!',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
        await tester.pumpAndSettle();

        expect(
          container.read(authControllerProvider).lastFailure,
          isA<AuthConfigurationFailure>(),
        );
        expect(
          find.textContaining('Layanan autentikasi belum dikonfigurasi'),
          findsOneWidget,
        );
      },
    );
  });
}
