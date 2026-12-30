import 'dart:io';

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_support.dart';
import '../auth/auth_fake_adapter.dart';

void main() {
  const ownerAId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const ownerBId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  ProviderContainer buildAppContainer({
    required FakeAuthAdapter adapter,
    InMemorySecureKeyValueStore? secureStore,
    OwnerDatabaseFactory? dbFactory,
    AppearancePreference initialAppearance = AppearancePreference.light,
    LocalOnboardingAuthorizationPolicy policy =
        const LocalOnboardingAuthorizationPolicy(
          allowDisposableLocalFixtures: true,
        ),
  }) {
    final appearanceStore = MemoryAppearanceStore()..value = initialAppearance;
    return ProviderContainer(
      overrides: [
        appearanceStoreProvider.overrideWithValue(appearanceStore),
        authTerminationBarrierProvider.overrideWithValue(
          MemoryAuthTerminationBarrier(),
        ),
        secureKeyValueStoreProvider.overrideWithValue(
          secureStore ?? InMemorySecureKeyValueStore(),
        ),
        authAdapterOverrideProvider.overrideWithValue(adapter),
        ownerDatabaseFactoryProvider.overrideWithValue(
          dbFactory ?? const InMemoryOwnerDatabaseFactory(),
        ),
        localOnboardingAuthorizationPolicyProvider.overrideWithValue(policy),
        cashFlowClockProvider.overrideWithValue(
          FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 0)),
        ),
      ],
    );
  }

  group('M5C.2 & M5C.3 — Onboarding UI & Android Back Safety', () {
    testWidgets(
      'full onboarding journey: #1406 -> #1414/#1438 validation -> #1422/#1446 validation -> #1430 -> /home; Back cannot reopen onboarding',
      (tester) async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'restu@contoh.id',
            password: 'PasswordA123!',
          );
        final container = buildAppContainer(adapter: adapter);
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const CashFlowApp(),
          ),
        );
        await tester.pumpAndSettle();

        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'restu@contoh.id', password: 'PasswordA123!');
        await tester.pumpAndSettle();

        // #1406 Onboarding Welcome
        expect(container.read(appRouterProvider).state.uri.path, '/onboarding');
        expect(find.text('Selamat datang di CashFlow'), findsOneWidget);
        expect(find.text('Profil pribadi'), findsOneWidget);
        expect(find.text('Dompet pertama'), findsOneWidget);

        await tester.tap(find.text('Atur profil'));
        await tester.pumpAndSettle();

        // #1414 / #1438 Profile setup & empty validation
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/onboarding/profile',
        );
        expect(find.text('Langkah 1 dari 2'), findsOneWidget);
        expect(find.text('Rupiah Indonesia'), findsOneWidget);
        expect(find.text('IDR'), findsOneWidget);

        await tester.tap(find.text('Lanjut ke dompet'));
        await tester.pumpAndSettle();
        expect(find.text('Isi nama panggilan Anda.'), findsOneWidget);

        // Enter name and test dirty-draft Back confirmation -> Lanjut mengisi
        await tester.enterText(find.byType(TextFormField).first, 'Restu Putra');
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Buang perubahan?'), findsOneWidget);
        await tester.tap(find.text('Lanjut mengisi'));
        await tester.pumpAndSettle();
        expect(find.text('Restu Putra'), findsOneWidget);

        // Continue to step 2
        await tester.tap(find.text('Lanjut ke dompet'));
        await tester.pumpAndSettle();

        // #1422 / #1446 First wallet setup & empty name + invalid amount validation
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/onboarding/wallet',
        );
        expect(find.text('Langkah 2 dari 2'), findsOneWidget);
        await tester.tap(find.text('Buat dompet'));
        await tester.pumpAndSettle();
        expect(
          find.text('Isi nama untuk membedakan dompet Anda.'),
          findsOneWidget,
        );

        // Fractional input must fail and retain input
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Dompet harian',
        );
        await tester.enterText(find.byType(TextFormField).at(1), '10.5');
        await tester.tap(find.text('Buat dompet'));
        await tester.pumpAndSettle();
        expect(find.textContaining('rupiah bulat'), findsOneWidget);
        expect(find.text('Dompet harian'), findsOneWidget);

        // Select Rekening bank, enter Rp1.500.000, and submit
        await tester.tap(find.text('Rekening bank'));
        await tester.enterText(find.byType(TextFormField).at(1), '1.500.000');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Buat dompet'));
        await tester.pumpAndSettle();

        // #1430 Onboarding complete
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/onboarding/complete',
        );
        expect(find.text('Dompet Anda sudah siap'), findsOneWidget);
        expect(find.text('Dompet harian'), findsOneWidget);
        expect(find.text('Rekening bank'), findsOneWidget);
        expect(find.text('Rp1.500.000'), findsOneWidget);

        // Open Beranda -> replaces stack
        await tester.tap(find.text('Buka beranda'));
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/home');
        expect(find.text('Halo, Restu'), findsOneWidget);
        expect(find.text('RP'), findsOneWidget);
        expect(find.text('Rp1.500.000'), findsWidgets);

        // Android Back cannot revisit onboarding
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/home');

        // Direct deep-link to /onboarding redirects back to /home
        container.read(appRouterProvider).go('/onboarding');
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/home');
      },
    );
  });

  group('M5C.4 — Profile Management (/account/profile, #2368)', () {
    testWidgets(
      'displays live display name & dynamic initials (not NP), edits atomically with outbox, updates Account & Home reactively, and isolates Owner A/B',
      (tester) async {
        final secureStore = InMemorySecureKeyValueStore();
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'restu@contoh.id',
            password: 'PasswordA123!',
          )
          ..seedAccount(
            userId: ownerBId,
            email: 'budi@contoh.id',
            password: 'PasswordB123!',
          );

        final container = buildAppContainer(
          adapter: adapter,
          secureStore: secureStore,
        );
        addTearDown(container.dispose);

        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const CashFlowApp(),
          ),
        );
        await tester.pumpAndSettle();

        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'restu@contoh.id', password: 'PasswordA123!');
        await tester.pumpAndSettle();

        // Complete onboarding atomically through OwnerBootstrapController
        final result = await container
            .read(ownerBootstrapControllerProvider.notifier)
            .completeOnboarding(
              draft: const OnboardingDraft(
                displayName: 'Restu Firmansyah',
                walletName: 'Tunai',
                walletType: WalletTypeValues.cash,
              ),
              initialBalance: 500000,
            );
        expect(result.failure, isNull);
        expect(result.summary, isNotNull);
        container
            .read(ownerBootstrapControllerProvider.notifier)
            .acknowledgeOnboardingComplete();
        await tester.pumpAndSettle();

        // Switch to Account tab -> verify live name & RF initials (NOT NP)
        container.read(appRouterProvider).go('/account');
        await tester.pumpAndSettle();
        expect(find.text('Restu Firmansyah'), findsOneWidget);
        expect(find.text('restu@contoh.id'), findsOneWidget);
        expect(find.text('RF'), findsOneWidget);
        expect(find.text('NP'), findsNothing);

        // Open Edit Profile (#2368)
        await tester.tap(find.text('Restu Firmansyah'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/account/profile',
        );
        expect(find.text('Edit profil'), findsOneWidget);
        expect(find.text('restu@contoh.id'), findsOneWidget);
        expect(find.text('IDR'), findsOneWidget);

        // Empty name validation
        await tester.enterText(find.byType(TextFormField).first, '   ');
        await tester.tap(find.text('Simpan profil'));
        await tester.pumpAndSettle();
        expect(find.text('Nama lengkap wajib diisi.'), findsOneWidget);

        // Dirty draft confirmation -> Lanjut mengisi
        await tester.enterText(find.byType(TextFormField).first, 'Raka Wijaya');
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Buang perubahan?'), findsOneWidget);
        await tester.tap(find.text('Lanjut mengisi'));
        await tester.pumpAndSettle();

        // Save updated profile
        await tester.tap(find.text('Simpan profil'));
        await tester.pumpAndSettle();

        // Reactive update on Account & Home
        expect(find.text('Raka Wijaya'), findsOneWidget);
        expect(find.text('RW'), findsOneWidget);
        expect(find.text('Profil tersimpan di perangkat.'), findsOneWidget);

        container.read(appRouterProvider).go('/home');
        await tester.pumpAndSettle();
        expect(find.text('Halo, Raka'), findsOneWidget);

        // Verify local_revision incremented and outbox update queued
        final db = container.read(requiredOwnerDatabaseProvider);
        final outbox = await db.select(db.syncOutbox).get();
        expect(
          outbox.where(
            (r) =>
                r.entityType == SyncEntityTypeValues.profiles &&
                r.action == OutboxActionValues.update,
          ),
          hasLength(1),
        );

        // Logout Owner A via AccountScreen -> #2392 confirmation sheet
        container.read(appRouterProvider).go('/account');
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Keluar dari akun'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keluar dari akun'));
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari CashFlow?'), findsOneWidget);
        expect(find.text('Sinkronisasi belum selesai'), findsOneWidget);
        await tester.tap(find.text('Tetap keluar'));
        await tester.pumpAndSettle();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        // Login Owner B -> no Owner A profile leaks
        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'budi@contoh.id', password: 'PasswordB123!');
        await tester.pumpAndSettle();
        expect(find.text('Raka Wijaya'), findsNothing);
        expect(find.text('Selamat datang di CashFlow'), findsOneWidget);
      },
    );

    test('file-backed SQLite persists edited profile across DB close/reopen, Owner B switch, and Owner A re-login without repeating onboarding', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m5c_profile_file_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbFactory = FileOwnerDatabaseFactory(tempDir);
      final secureStore = InMemorySecureKeyValueStore();
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'restu@contoh.id',
          password: 'PasswordA123!',
        )
        ..seedAccount(
          userId: ownerBId,
          email: 'budi@contoh.id',
          password: 'PasswordB123!',
        );

      final container = buildAppContainer(
        adapter: adapter,
        secureStore: secureStore,
        dbFactory: dbFactory,
      );
      addTearDown(container.dispose);

      await container
          .read(authControllerProvider.notifier)
          .signIn(email: 'restu@contoh.id', password: 'PasswordA123!');
      await container
          .read(profileRepositoryProvider)
          .completeInitialOnboarding(
            const CompleteInitialOnboardingCommand(
              profileOperationId: '11111111-1111-4111-8111-111111111111',
              walletOperationId: '22222222-2222-4222-8222-222222222222',
              displayName: 'Restu Firmansyah',
              walletName: 'Tunai',
              walletType: WalletTypeValues.cash,
              initialBalance: 500000,
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );
      final profile = await container
          .read(profileRepositoryProvider)
          .getProfile();
      await container
          .read(profileRepositoryProvider)
          .updateProfile(
            UpdateProfileCommand(
              operationId: '33333333-3333-4333-8333-333333333333',
              expectedLocalRevision: profile!.localRevision,
              displayName: 'Raka Wijaya',
              appearance: profile.appearance,
            ),
          );

      // Logout A, login B (isolated), logout B, re-login A -> A restores Raka Wijaya & skips onboarding!
      await container.read(authControllerProvider.notifier).signOut();
      await container
          .read(authControllerProvider.notifier)
          .signIn(email: 'budi@contoh.id', password: 'PasswordB123!');
      expect(
        await container.read(profileRepositoryProvider).getProfile(),
        isNull,
      );
      await container.read(authControllerProvider.notifier).signOut();

      await container
          .read(authControllerProvider.notifier)
          .signIn(email: 'restu@contoh.id', password: 'PasswordA123!');
      final restored = await container
          .read(profileRepositoryProvider)
          .getProfile();
      expect(restored?.displayName, 'Raka Wijaya');
      expect(restored?.localRevision, 2);
      expect(restored?.isOnboardingCompleted, isTrue);
    });
  });

  group('M5C.5 — Account Security (/account/security & password)', () {
    testWidgets(
      'account security shows #2384 with zero dead CTAs, validates password change, handles wrong password, network error, reauthentication nonce, and revocation cleanly',
      (tester) async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'restu@contoh.id',
            password: 'OldPassword123!',
          );
        final container = buildAppContainer(adapter: adapter);
        addTearDown(container.dispose);

        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const CashFlowApp(),
          ),
        );
        await tester.pumpAndSettle();

        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'restu@contoh.id', password: 'OldPassword123!');
        await container
            .read(authControllerProvider.notifier)
            .markLocalStoreInitialized();
        await tester.pumpAndSettle();

        container.read(appRouterProvider).go('/account');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Keamanan dan privasi'));
        await tester.tap(find.text('Keamanan dan privasi'));
        await tester.pumpAndSettle();

        // #2384 Keamanan akun
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/account/security',
        );
        expect(find.text('Keamanan akun'), findsOneWidget);
        expect(find.text('Akses akun'), findsOneWidget);
        expect(find.text('Email dan kata sandi'), findsOneWidget);
        expect(find.text('Kata sandi'), findsOneWidget);
        // Deferred items MUST NOT appear as dead CTAs
        expect(find.textContaining('Google'), findsNothing);
        expect(find.textContaining('Hapus akun'), findsNothing);
        expect(find.textContaining('Ubah email'), findsNothing);

        // Open #2376 Ubah kata sandi
        await tester.tap(find.text('Kata sandi'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/account/security/password',
        );
        expect(find.text('Ubah kata sandi'), findsOneWidget);

        // 1. Validation: empty fields & short/mismatch password
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(find.text('Masukkan kata sandi saat ini.'), findsOneWidget);

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'OldPassword123!',
        );
        await tester.enterText(find.byType(TextFormField).at(1), 'short');
        await tester.enterText(find.byType(TextFormField).at(2), 'mismatch');
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);
        expect(find.text('Konfirmasi kata sandi tidak cocok.'), findsOneWidget);

        // 2. Wrong current password
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'WrongCurrent123!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'NewPassword456!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'NewPassword456!',
        );
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Kata sandi saat ini tidak sesuai'),
          findsOneWidget,
        );

        // 3. Network failure preserves active session
        adapter.nextChangePasswordFailure = const NetworkAuthFailure();
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'OldPassword123!',
        );
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Tidak dapat terhubung ke layanan autentikasi'),
          findsWidgets,
        );
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );

        // 4. Reauthentication nonce required -> auto-requests nonce -> invalid nonce rejected -> valid nonce succeeds!
        adapter.requireReauthNonceForChangePassword = true;
        adapter.validReauthNonce = '246810';
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(adapter.reauthenticateCalls, 1);
        expect(
          find.text('Kode verifikasi reautentikasi (6 digit)'),
          findsOneWidget,
        );

        // Invalid nonce rejected
        await tester.enterText(find.byType(TextFormField).at(3), '000000');
        await tester.ensureVisible(find.text('Simpan kata sandi'));
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Kode verifikasi reautentikasi tidak valid'),
          findsOneWidget,
        );

        // Valid nonce succeeds & pops back to /account/security with active session intact
        await tester.enterText(find.byType(TextFormField).at(3), '246810');
        await tester.ensureVisible(find.text('Simpan kata sandi'));
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/account/security',
        );
        expect(find.text('Kata sandi berhasil diperbarui.'), findsOneWidget);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );

        // 5. Session revocation during password change engages termination barrier
        await tester.tap(find.text('Kata sandi'));
        await tester.pumpAndSettle();
        adapter.nextChangePasswordFailure = const SessionRevokedFailure();
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'NewPassword456!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'AnotherPass789!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(2),
          'AnotherPass789!',
        );
        await tester.ensureVisible(find.text('Simpan kata sandi'));
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.sessionRevoked,
        );
        expect(
          container.read(appRouterProvider).state.uri.path,
          anyOf('/auth/welcome', '/auth/login'),
        );
      },
    );
  });

  group('M5C — Responsive, Dark/Light, 200% Text Scale & A11y Matrix', () {
    for (final width in const [360.0, 390.0]) {
      for (final scale in const [1.0, 2.0]) {
        for (final dark in const [false, true]) {
          testWidgets(
            'M5C onboarding, profile, and security screens have zero overflow and >=48dp targets ($width / ${scale}x / dark=$dark)',
            (tester) async {
              tester.view.devicePixelRatio = 1.0;
              tester.view.physicalSize = Size(width, 844);
              tester.view.viewInsets = const FakeViewPadding(bottom: 240);
              addTearDown(() {
                tester.view.resetPhysicalSize();
                tester.view.resetDevicePixelRatio();
                tester.view.resetViewInsets();
              });

              final adapter = FakeAuthAdapter()
                ..seedAccount(
                  userId: ownerAId,
                  email: 'restu@contoh.id',
                  password: 'PasswordA123!',
                );
              final container = buildAppContainer(
                adapter: adapter,
                initialAppearance: dark
                    ? AppearancePreference.dark
                    : AppearancePreference.light,
              );
              addTearDown(container.dispose);

              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: container,
                  child: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 844),
                      textScaler: TextScaler.linear(scale),
                      viewInsets: const EdgeInsets.only(bottom: 240),
                    ),
                    child: const CashFlowApp(),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              await container
                  .read(authControllerProvider.notifier)
                  .signIn(email: 'restu@contoh.id', password: 'PasswordA123!');
              await tester.pumpAndSettle();

              // /onboarding (#1406)
              expect(tester.takeException(), isNull);
              expect(
                tester
                    .getSize(find.widgetWithText(FilledButton, 'Atur profil'))
                    .height,
                greaterThanOrEqualTo(48),
              );

              // /onboarding/profile (#1414)
              await tester.ensureVisible(find.text('Atur profil'));
              await tester.tap(find.text('Atur profil'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await tester.enterText(find.byType(TextFormField).first, 'Restu');
              await tester.ensureVisible(find.text('Lanjut ke dompet'));
              await tester.tap(find.text('Lanjut ke dompet'));
              await tester.pumpAndSettle();

              // /onboarding/wallet (#1422)
              expect(tester.takeException(), isNull);
              await tester.enterText(find.byType(TextFormField).at(0), 'Tunai');
              await tester.ensureVisible(find.text('Buat dompet'));
              await tester.tap(find.text('Buat dompet'));
              await tester.pumpAndSettle();

              // /onboarding/complete (#1430)
              expect(tester.takeException(), isNull);
              await tester.ensureVisible(find.text('Buka beranda'));
              await tester.tap(find.text('Buka beranda'));
              await tester.pumpAndSettle();

              // /account/profile (#2368)
              container.read(appRouterProvider).push('/account/profile');
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);

              // /account/security (#2384)
              container.read(appRouterProvider).push('/account/security');
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);

              // /account/security/password (#2376)
              container
                  .read(appRouterProvider)
                  .push('/account/security/password');
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  });
}
