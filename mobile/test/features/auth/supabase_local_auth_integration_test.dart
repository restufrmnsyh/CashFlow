import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/financial_queries.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/wallets/data/wallet_repository.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../test_support.dart' show MemoryAuthTerminationBarrier;

/// REAL local Supabase GoTrue + Mailpit integration tests (NOT a fake adapter!).
///
/// Requires a running disposable local Supabase stack (`supabase start`) with
/// Mailpit enabled and environment variables:
/// - `CASHFLOW_LOCAL_SUPABASE_URL` (e.g. `http://127.0.0.1:54321`)
/// - `CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY`
/// - `CASHFLOW_LOCAL_MAILPIT_URL` (e.g. `http://127.0.0.1:54324`)
///
/// Automatically skipped during offline `flutter test` when local Docker
/// Supabase env vars are not provided.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final supabaseUrl =
      Platform.environment['CASHFLOW_LOCAL_SUPABASE_URL']?.trim() ?? '';
  final publishableKey =
      Platform.environment['CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY']?.trim() ??
      '';
  final mailpitUrl =
      Platform.environment['CASHFLOW_LOCAL_MAILPIT_URL']?.trim() ?? '';

  final localStackConfigured =
      supabaseUrl.isNotEmpty &&
      publishableKey.isNotEmpty &&
      mailpitUrl.isNotEmpty;

  group(
    'Real local Supabase GoTrue + Mailpit integration (M5B)',
    () {
      late SupabaseClientConfig baseConfig;
      late _MailpitClient mailpit;
      late _GoTrueDirectProbe directProbe;

      setUpAll(() {
        HttpOverrides.global = null;
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        final resolved = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.debug,
          rawEnvironment: 'local',
          rawUrl: supabaseUrl,
          rawPublishableKey: publishableKey,
        );
        expect(resolved, isA<SupabaseConfigReady>());
        baseConfig = (resolved as SupabaseConfigReady).config;
        mailpit = _MailpitClient(Uri.parse(mailpitUrl));
        directProbe = _GoTrueDirectProbe(
          baseUri: baseConfig.url,
          publishableKey: baseConfig.publishableKey,
        );
      });

      tearDownAll(() {
        mailpit.close();
        directProbe.close();
      });

      test('1. Full end-to-end auth lifecycle: signup -> Mailpit 6-digit OTP -> resend -> verify -> login -> refresh -> cold-start restore -> recovery OTP -> fail-closed restart -> reset password + local notification -> Owner A/B SQLite isolation', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final emailA = 'm5b.owner.a.$runId@cashflow.local';
        final emailB = 'm5b.owner.b.$runId@cashflow.local';
        final initialPasswordA = 'CashFlowInit1!$runId';
        final newPasswordA = 'CashFlowNext2@$runId';
        final passwordB = 'CashFlowOwnerB3#$runId';

        final secureStoreA = InMemorySecureKeyValueStore();
        final adapterA = _isolatedAdapter(baseConfig, secureStoreA);
        addTearDown(adapterA.dispose);

        // 1. Real signup with email confirmations enabled -> requires OTP.
        final signUpA = await adapterA.signUp(
          email: emailA,
          password: initialPasswordA,
        );
        expect(signUpA.requiresEmailVerification, isTrue);
        expect(signUpA.session, isNull);

        // 2. Unconfirmed login MUST be rejected with EmailNotConfirmedFailure.
        await expectLater(
          () => adapterA.signInWithPassword(
            email: emailA,
            password: initialPasswordA,
          ),
          throwsA(isA<EmailNotConfirmedFailure>()),
        );

        // 3. Fetch real 6-digit signup OTP from Mailpit (confirm_signup.html).
        final firstMsg = await mailpit.waitForLatestMessage(recipient: emailA);
        expect(firstMsg.subject, 'Kode verifikasi CashFlow');
        final firstOtp = mailpit.extractSixDigitOtp(firstMsg.body);
        expect(firstOtp, matches(RegExp(r'^\d{6}$')));

        // 4. Wrong 6-digit OTP rejected cleanly.
        final wrongOtp = firstOtp == '000000' ? '111111' : '000000';
        await expectLater(
          () => adapterA.verifySignUpOtp(email: emailA, token: wrongOtp),
          throwsA(isA<InvalidOrExpiredOtpFailure>()),
        );

        // 5. Resend signup OTP after 1.2s (local max_frequency = 1s).
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        await adapterA.resendSignUpOtp(email: emailA);
        final resentMsg = await mailpit.waitForLatestMessage(
          recipient: emailA,
          afterMessageIds: {firstMsg.id},
        );
        final resentOtp = mailpit.extractSixDigitOtp(resentMsg.body);
        expect(resentOtp, matches(RegExp(r'^\d{6}$')));

        // 6. Verify real 6-digit signup OTP -> real authenticated session!
        final verifiedSessionA = await adapterA.verifySignUpOtp(
          email: emailA,
          token: resentOtp,
        );
        final ownerA = verifiedSessionA.user.owner;
        expect(verifiedSessionA.user.email, emailA);
        expect(verifiedSessionA.user.emailConfirmed, isTrue);

        // 7. Reusing the already-verified OTP MUST fail.
        await expectLater(
          () => adapterA.verifySignUpOtp(email: emailA, token: resentOtp),
          throwsA(isA<InvalidOrExpiredOtpFailure>()),
        );

        // 8. Refresh session succeeds on real GoTrue and rotates persisted token.
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          baseConfig.url,
        );
        final tokensBeforeRefresh = _readStoredTokens(secureStoreA, sessionKey);
        expect(tokensBeforeRefresh.refreshToken, isNotEmpty);

        final refreshed = await adapterA.refreshSession();
        expect(refreshed, isA<AuthRefreshSucceeded>());
        final tokensAfterRefresh = _readStoredTokens(secureStoreA, sessionKey);
        expect(
          tokensAfterRefresh.refreshToken != tokensBeforeRefresh.refreshToken,
          isTrue,
          reason: 'Refresh must rotate and persist a new refresh token.',
        );

        // 9. Simulated cold-start restore from encrypted SecureSupabaseLocalStorage.
        final adapterAColdStart = _isolatedAdapter(baseConfig, secureStoreA);
        addTearDown(adapterAColdStart.dispose);
        final restored = await adapterAColdStart.restoreSession();
        expect(restored, isA<AuthRestoreAuthenticated>());
        expect(
          (restored as AuthRestoreAuthenticated).session.user.owner,
          ownerA,
        );

        // 10. Real logout clears local secure storage.
        final signOutResult = await adapterAColdStart.signOut();
        expect(signOutResult.localCleared, isTrue);
        expect(signOutResult.remoteRevoked, isTrue);
        expect(
          await adapterAColdStart.restoreSession(),
          isA<AuthRestoreNone>(),
        );

        // 11. Real login with verified credentials succeeds.
        final loginSessionA = await adapterA.signInWithPassword(
          email: emailA,
          password: initialPasswordA,
        );
        expect(loginSessionA.user.owner, ownerA);
        await adapterA.signOut();

        // 12. Real password recovery via Mailpit 6-digit OTP + fail-closed restart!
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        await adapterA.requestPasswordRecovery(email: emailA);
        final recoveryMsg = await mailpit.waitForLatestMessage(
          recipient: emailA,
          afterMessageIds: {firstMsg.id, resentMsg.id},
        );
        expect(recoveryMsg.subject, 'Kode pemulihan kata sandi CashFlow');
        final recoveryOtp = mailpit.extractSixDigitOtp(recoveryMsg.body);
        expect(recoveryOtp, matches(RegExp(r'^\d{6}$')));

        final metadataA = AuthMetadataStore(secureStoreA);
        await metadataA.writeRecoveryContext(
          RecoveryContext(
            email: emailA,
            verified: false,
            startedAtUtc: DateTime.now().toUtc(),
          ),
        );
        final recoverySession = await adapterA.verifyRecoveryOtp(
          email: emailA,
          token: recoveryOtp,
        );
        expect(recoverySession.isRecoverySession, isTrue);
        expect(recoverySession.user.owner, ownerA);
        await metadataA.writeRecoveryContext(
          RecoveryContext(
            email: emailA,
            userId: ownerA.userId,
            verified: true,
            startedAtUtc: DateTime.now().toUtc(),
          ),
        );

        // Simulated app restart mid-recovery MUST lock AuthController in
        // passwordRecoveryVerified with null activeOwner!
        final restartAdapter = _isolatedAdapter(baseConfig, secureStoreA);
        addTearDown(restartAdapter.dispose);
        final restartContainer = _createAuthContainer(
          secureStore: secureStoreA,
          barrier: MemoryAuthTerminationBarrier(),
          adapter: restartAdapter,
        );
        addTearDown(restartContainer.dispose);
        await restartContainer
            .read(authControllerProvider.notifier)
            .bootstrap();
        final restartAuth = restartContainer.read(authControllerProvider);
        expect(restartAuth.status, AuthStatus.passwordRecoveryVerified);
        expect(restartAuth.activeOwner, isNull);
        expect(restartContainer.read(ownerDatabaseProvider), isNull);

        // Complete password reset through AuthController -> clears recovery
        // guard, updates password on GoTrue, and terminates recovery session.
        final resetFailure = await restartContainer
            .read(authControllerProvider.notifier)
            .submitPasswordReset(newPassword: newPasswordA);
        expect(resetFailure, isNull);
        expect(await metadataA.readRecoveryContext(), isNull);
        expect(
          restartContainer.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        // Verify local GoTrue sends password_changed security notification to Mailpit.
        final passwordChangedMsg = await mailpit.waitForLatestMessage(
          recipient: emailA,
          afterMessageIds: {firstMsg.id, resentMsg.id, recoveryMsg.id},
        );
        expect(passwordChangedMsg.subject, 'Kata sandi CashFlow telah diubah');

        // 13. Old password MUST fail; new password MUST succeed!
        await expectLater(
          () => adapterA.signInWithPassword(
            email: emailA,
            password: initialPasswordA,
          ),
          throwsA(isA<InvalidCredentialsFailure>()),
        );
        final postResetLogin = await adapterA.signInWithPassword(
          email: emailA,
          password: newPasswordA,
        );
        expect(postResetLogin.user.owner, ownerA);

        // 14. Register & verify second real Supabase owner (Owner B) and
        // prove file-backed SQLite isolation between real GoTrue UUIDs!
        final secureStoreB = InMemorySecureKeyValueStore();
        final adapterB = _isolatedAdapter(baseConfig, secureStoreB);
        addTearDown(adapterB.dispose);

        await adapterB.signUp(email: emailB, password: passwordB);
        final msgB = await mailpit.waitForLatestMessage(recipient: emailB);
        final otpB = mailpit.extractSixDigitOtp(msgB.body);
        final sessionB = await adapterB.verifySignUpOtp(
          email: emailB,
          token: otpB,
        );
        final ownerB = sessionB.user.owner;
        expect(ownerB, isNot(ownerA));

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_real_iso_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final manager = OwnerDatabaseManager(FileOwnerDatabaseFactory(tempDir));
        addTearDown(manager.dispose);

        final dbA = await manager.openForOwner(ownerA);
        await _walletRepoFor(dbA).createWallet(
          const CreateWalletCommand(
            walletId: 'a1000000-0000-4000-8000-000000000001',
            operationId: 'a2000000-0000-4000-8000-000000000001',
            name: 'Dompet Real A',
            type: 'cash',
            colorKey: 'indigo',
            iconKey: 'wallet',
            initialBalance: 500000,
          ),
        );
        final dbB = await manager.openForOwner(ownerB);
        expect(dbA.isClosed, isTrue);
        expect(await _walletRepoFor(dbB).watchWallets().first, isEmpty);

        final reopenedA = await manager.openForOwner(ownerA);
        final walletsA = await _walletRepoFor(reopenedA).watchWallets().first;
        expect(walletsA, hasLength(1));
        expect(walletsA.single.name, 'Dompet Real A');
        expect(walletsA.single.initialBalance, 500000);
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('2. Controlled token refresh updates persisted session and cold-start restores latest session (including expired-JWT auto-refresh via initializeAppClient)', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final email = 'm5b.refresh.$runId@cashflow.local';
        final password = 'CashFlowRef1!$runId';

        final owner = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: email,
          password: password,
        );

        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          baseConfig.url,
        );

        // Session 1: sign in via AuthController and confirm StoredNormalSession + session JSON.
        final adapter1 = _isolatedAdapter(baseConfig, secureStore);
        addTearDown(adapter1.dispose);
        final container1 = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: adapter1,
        );
        addTearDown(container1.dispose);
        await container1.read(authControllerProvider.notifier).bootstrap();

        expect(
          await container1
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        expect(
          container1.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );
        expect(
          await AuthMetadataStore(secureStore).readLifecycle(),
          isA<StoredNormalSession>().having(
            (s) => s.userId,
            'userId',
            owner.userId,
          ),
        );

        final tokens1 = _readStoredTokens(secureStore, sessionKey);
        expect(tokens1.refreshToken, isNotEmpty);

        // Controlled refresh rotates refresh token and persists updated JSON.
        expect(
          await container1
              .read(authControllerProvider.notifier)
              .refreshSession(),
          isNull,
        );
        expect(
          container1.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );
        final tokens2 = _readStoredTokens(secureStore, sessionKey);
        expect(tokens2.refreshToken, isNotEmpty);
        expect(tokens2.refreshToken != tokens1.refreshToken, isTrue);

        // Session 2: cold-start restore uses the latest persisted session (tokens2).
        final adapter2 = _isolatedAdapter(baseConfig, secureStore);
        addTearDown(adapter2.dispose);
        final container2 = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: adapter2,
        );
        addTearDown(container2.dispose);

        await container2.read(authControllerProvider.notifier).bootstrap();
        expect(
          container2.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );
        expect(container2.read(activeOwnerIdentityProvider), owner);

        // Subsequent refresh succeeds with the restored rotated token.
        expect(
          await container2
              .read(authControllerProvider.notifier)
              .refreshSession(),
          isNull,
        );
        final tokens3 = _readStoredTokens(secureStore, sessionKey);
        expect(tokens3.refreshToken, isNotEmpty);
        expect(tokens3.refreshToken != tokens2.refreshToken, isTrue);

        // Session 3: simulate an expired access token JWT (`exp` in the past)
        // in secure storage on cold start through the real production
        // `SupabaseAuthAdapter.initializeAppClient` path
        // (`autoRefreshToken: true`, `persistSession: false`).
        final decoded = jsonDecode(
          (await secureStore.read(sessionKey))!,
        ) as Map<String, dynamic>;
        decoded['access_token'] = _withExpiredJwtExp(
          decoded['access_token'] as String,
        );
        await secureStore.write(sessionKey, jsonEncode(decoded));

        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channel = MethodChannel('com.llfbandit.app_links/events');
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final appAdapter = await SupabaseAuthAdapter.initializeAppClient(
          config: baseConfig,
          secureStore: secureStore,
          callbackValidator: AuthCallbackValidator(
            hasPendingAuthContext: () => false,
          ),
        );
        addTearDown(Supabase.instance.dispose);
        addTearDown(appAdapter.dispose);

        final container3 = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: appAdapter,
        );
        addTearDown(container3.dispose);
        await container3.read(authControllerProvider.notifier).bootstrap();

        expect(
          container3.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );
        expect(container3.read(activeOwnerIdentityProvider), owner);
        final tokens4 = _readStoredTokens(secureStore, sessionKey);
        expect(tokens4.refreshToken, isNotEmpty);
        expect(
          tokens4.refreshToken != tokens3.refreshToken,
          isTrue,
          reason: 'Expired-JWT cold start must call real GoTrue refresh and persist the rotated refresh token.',
        );
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('3. Online logout verifies remote refresh-token revocation on GoTrue while preserving local SQLite ledger and outbox', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final email = 'm5b.revoke.$runId@cashflow.local';
        final password = 'CashFlowRev1!$runId';

        final owner = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: email,
          password: password,
        );

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_revoke_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final adapter = _isolatedAdapter(baseConfig, secureStore);
        addTearDown(adapter.dispose);

        final container = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: adapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = container.read(ownerDatabaseProvider);
          container.dispose();
          if (db != null) await db.close();
        });

        await container.read(authControllerProvider.notifier).bootstrap();
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        await container
            .read(authControllerProvider.notifier)
            .markLocalStoreInitialized();

        // Write real wallet + durable outbox record before logout.
        final dbBefore = container.read(requiredOwnerDatabaseProvider);
        await container
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: 'b1000000-0000-4000-8000-000000000001',
                operationId: 'b2000000-0000-4000-8000-000000000001',
                name: 'Dompet Revoke',
                type: 'bank',
                colorKey: 'indigo',
                iconKey: 'bank',
                initialBalance: 750000,
              ),
            );
        expect(
          await container
              .read(financialQueryServiceProvider)
              .watchPendingSyncCount()
              .first,
          1,
        );

        // Capture session credentials in memory only (never printed).
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          baseConfig.url,
        );
        final preLogoutTokens = _readStoredTokens(secureStore, sessionKey);
        expect(preLogoutTokens.refreshToken, isNotEmpty);

        // Online logout clears local storage, closes SQLite, and revokes remotely.
        final signOutResult = await container
            .read(authControllerProvider.notifier)
            .signOut();
        expect(signOutResult.localAccessBlocked, isTrue);
        expect(signOutResult.localCleared, isTrue);
        expect(signOutResult.remoteRevoked, isTrue);
        expect(signOutResult.cleanupFailure, isNull);
        expect(dbBefore.isClosed, isTrue);
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(
          container.read(authControllerProvider).remoteLogoutIncomplete,
          isFalse,
        );
        expect(await secureStore.read(sessionKey), isNull);
        expect(
          await AuthMetadataStore(secureStore).readLifecycle(),
          isA<NoStoredAuthLifecycle>(),
        );
        expect(await barrier.isActive(), isFalse);

        // Independent remote revocation verification on local GoTrue:
        // Refresh token MUST be rejected after logout (session removed in auth.sessions).
        final refreshStatus = await directProbe.attemptRefreshToken(
          preLogoutTokens.refreshToken,
        );
        expect(refreshStatus, greaterThanOrEqualTo(400));
        expect(refreshStatus, lessThan(500));

        // GoTrue's stateful /auth/v1/user endpoint also rejects the revoked session.
        final userCheckStatus = await directProbe.attemptGetUser(
          preLogoutTokens.accessToken,
        );
        expect(userCheckStatus, anyOf(401, 403));

        // Distinction check: PostgREST validates JWT signature & `exp` statelessly,
        // so an unexpired access token is NOT immediately invalidated at the REST layer
        // merely because the refresh token was revoked (returns 200 empty own rows).
        final restStatus = await directProbe.attemptStatelessRestSelect(
          preLogoutTokens.accessToken,
        );
        expect(restStatus, 200);

        // Re-login as same owner -> ledger & durable pending outbox preserved!
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        expect(container.read(activeOwnerIdentityProvider), owner);
        final wallets = await container
            .read(walletRepositoryProvider)
            .watchWallets()
            .first;
        expect(wallets, hasLength(1));
        expect(wallets.single.name, 'Dompet Revoke');
        expect(wallets.single.initialBalance, 750000);
        expect(
          await container
              .read(financialQueryServiceProvider)
              .watchPendingSyncCount()
              .first,
          1,
        );
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('4. Concurrent refresh & logout and stale post-logout events cannot resurrect credentials or owner access', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final email = 'm5b.race.$runId@cashflow.local';
        final password = 'CashFlowRace1!$runId';

        await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: email,
          password: password,
        );

        final proxy = await _LocalGoTrueProxy.start(baseConfig.url);
        addTearDown(proxy.close);
        final proxyConfig = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: proxy.uri,
          publishableKey: baseConfig.publishableKey,
          authCallbackUri: cashFlowAuthCallbackUri,
        );

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_race_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        // Part A: AuthController concurrent refreshSession() + signOut().
        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final realAdapter = _isolatedAdapter(proxyConfig, secureStore);
        final eventProxyAdapter = _EventInjectingAdapter(realAdapter);
        addTearDown(eventProxyAdapter.dispose);
        final container = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: eventProxyAdapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = container.read(ownerDatabaseProvider);
          container.dispose();
          if (db != null) await db.close();
        });

        await container.read(authControllerProvider.notifier).bootstrap();
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        final signedInUser = container.read(authControllerProvider).user!;
        final db = container.read(requiredOwnerDatabaseProvider);
        await container
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: 'c1000000-0000-4000-8000-000000000001',
                operationId: 'c2000000-0000-4000-8000-000000000001',
                name: 'Dompet Race',
                type: 'cash',
                colorKey: 'green',
                iconKey: 'cash',
                initialBalance: 120000,
              ),
            );

        final releaseRefresh = proxy.pauseNextRefreshRequest();
        final refreshFuture = container
            .read(authControllerProvider.notifier)
            .refreshSession();
        await proxy.refreshRequestArrived.future;
        final logoutFuture = container
            .read(authControllerProvider.notifier)
            .signOut();

        releaseRefresh.complete();
        await refreshFuture;
        final signOutResult = await logoutFuture;

        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          proxyConfig.url,
        );
        expect(signOutResult.localCleared, isTrue);
        expect(db.isClosed, isTrue);
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(await secureStore.read(sessionKey), isNull);
        expect(
          await AuthMetadataStore(secureStore).readLifecycle(),
          isA<NoStoredAuthLifecycle>(),
        );
        expect(await barrier.isActive(), isFalse);

        // Part B: Stale post-logout session events (`tokenRefreshed`, `signedIn`)
        // delivered after signOut MUST be ignored by AuthController.
        final staleSnapshot = AuthSessionSnapshot(user: signedInUser);
        eventProxyAdapter.injectEvent(
          AuthAdapterEvent(
            kind: AuthAdapterEventKind.tokenRefreshed,
            session: staleSnapshot,
          ),
        );
        eventProxyAdapter.injectEvent(
          AuthAdapterEvent(
            kind: AuthAdapterEventKind.signedIn,
            session: staleSnapshot,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(await secureStore.read(sessionKey), isNull);

        // Cold-start restart after concurrent refresh+logout and stale events
        // MUST remain unauthenticated.
        final restartAdapter = _isolatedAdapter(proxyConfig, secureStore);
        addTearDown(restartAdapter.dispose);
        final restartContainer = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: restartAdapter,
        );
        addTearDown(restartContainer.dispose);
        await restartContainer
            .read(authControllerProvider.notifier)
            .bootstrap();
        expect(
          restartContainer.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(restartContainer.read(activeOwnerIdentityProvider), isNull);

        // Part C: M5B-FIN-01 — Direct adapter-level race where a 200 OK refresh
        // response arrives AFTER signOut completes. Must return AuthRefreshStale,
        // keep encrypted storage empty, and never re-enable refresh persistence.
        final storeB = InMemorySecureKeyValueStore();
        final adapterB = _isolatedAdapter(proxyConfig, storeB);
        addTearDown(adapterB.dispose);
        await adapterB.signInWithPassword(email: email, password: password);
        expect(await storeB.read(sessionKey), isNotNull);

        final releaseDirectRefresh = proxy.pauseNextRefreshResponse();
        final directRefreshFuture = adapterB.refreshSession();
        await proxy.refreshResponseReady.future;
        final directSignOut = await adapterB.signOut();
        expect(directSignOut.localCleared, isTrue);
        expect(await storeB.read(sessionKey), isNull);

        releaseDirectRefresh.complete();
        final directRefreshResult = await directRefreshFuture;

        expect(directRefreshResult, isA<AuthRefreshStale>());
        expect(await storeB.read(sessionKey), isNull);
        expect(await adapterB.hasStoredSession(), isFalse);
        expect(await adapterB.restoreSession(), isA<AuthRestoreNone>());
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('5. Offline logout clears local credentials, closes SQLite, reports remoteLogoutIncomplete honestly, and preserves ledger + outbox', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final email = 'm5b.offline.$runId@cashflow.local';
        final password = 'CashFlowOff1!$runId';

        final owner = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: email,
          password: password,
        );

        final proxy = await _LocalGoTrueProxy.start(baseConfig.url);
        addTearDown(proxy.close);
        final proxyConfig = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: proxy.uri,
          publishableKey: baseConfig.publishableKey,
          authCallbackUri: cashFlowAuthCallbackUri,
        );

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_offline_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final secureStore = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final adapter = _isolatedAdapter(proxyConfig, secureStore);
        addTearDown(adapter.dispose);

        final container = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: adapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = container.read(ownerDatabaseProvider);
          container.dispose();
          if (db != null) await db.close();
        });

        await container.read(authControllerProvider.notifier).bootstrap();
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        await container
            .read(authControllerProvider.notifier)
            .markLocalStoreInitialized();

        final dbBefore = container.read(requiredOwnerDatabaseProvider);
        await container
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: 'd1000000-0000-4000-8000-000000000001',
                operationId: 'd2000000-0000-4000-8000-000000000001',
                name: 'Dompet Offline',
                type: 'ewallet',
                colorKey: 'amber',
                iconKey: 'wallet',
                initialBalance: 330000,
              ),
            );

        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          proxyConfig.url,
        );
        final preLogoutTokens = _readStoredTokens(secureStore, sessionKey);

        // Drop network by closing the forwarding proxy before signOut.
        await proxy.close();

        final result = await container
            .read(authControllerProvider.notifier)
            .signOut();
        expect(result.localAccessBlocked, isTrue);
        expect(result.localCleared, isTrue);
        expect(result.remoteRevoked, isFalse);
        expect(result.remoteFailure, isA<NetworkAuthFailure>());
        expect(result.cleanupFailure, isNull);
        expect(dbBefore.isClosed, isTrue);
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(
          container.read(authControllerProvider).remoteLogoutIncomplete,
          isTrue,
        );
        expect(await secureStore.read(sessionKey), isNull);
        expect(
          await AuthMetadataStore(secureStore).readLifecycle(),
          isA<NoStoredAuthLifecycle>(),
        );
        expect(await barrier.isActive(), isFalse);

        // Cold start stays unauthenticated.
        final restartAdapter = _isolatedAdapter(proxyConfig, secureStore);
        addTearDown(restartAdapter.dispose);
        final restartContainer = _createAuthContainer(
          secureStore: secureStore,
          barrier: barrier,
          adapter: restartAdapter,
        );
        addTearDown(restartContainer.dispose);
        await restartContainer
            .read(authControllerProvider.notifier)
            .bootstrap();
        expect(
          restartContainer.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        // Honesty check: because logout happened offline, the old refresh token
        // is STILL valid on GoTrue (matching `remoteLogoutIncomplete: true`).
        final refreshStatus = await directProbe.attemptRefreshToken(
          preLogoutTokens.refreshToken,
        );
        expect(refreshStatus, 200);

        // Re-login online using direct URL -> verify SQLite ledger & outbox intact.
        final onlineStore = InMemorySecureKeyValueStore();
        final onlineAdapter = _isolatedAdapter(baseConfig, onlineStore);
        addTearDown(onlineAdapter.dispose);
        final onlineContainer = _createAuthContainer(
          secureStore: onlineStore,
          barrier: MemoryAuthTerminationBarrier(),
          adapter: onlineAdapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = onlineContainer.read(ownerDatabaseProvider);
          onlineContainer.dispose();
          if (db != null) await db.close();
        });
        await onlineContainer.read(authControllerProvider.notifier).bootstrap();
        expect(
          await onlineContainer
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        expect(onlineContainer.read(activeOwnerIdentityProvider), owner);
        final wallets = await onlineContainer
            .read(walletRepositoryProvider)
            .watchWallets()
            .first;
        expect(wallets, hasLength(1));
        expect(wallets.single.name, 'Dompet Offline');
        expect(wallets.single.initialBalance, 330000);
        expect(
          await onlineContainer
              .read(financialQueryServiceProvider)
              .watchPendingSyncCount()
              .first,
          1,
        );
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('6. Recovery metadata persistence, pending/verified controller restarts, recovery cancellation (revoking recovery session), and single-submit password reset termination', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final email = 'm5b.recov.$runId@cashflow.local';
        final oldPassword = 'CashFlowRec1!$runId';
        final newPassword = 'CashFlowRec2@$runId';

        final owner = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: email,
          password: passwordFor(oldPassword),
        );
        final seenMailIds = await mailpit.allMessageIdsFor(email);

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_recov_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        // Seed local ledger & outbox for owner before testing recovery flows.
        final seedStore = InMemorySecureKeyValueStore();
        final seedAdapter = _isolatedAdapter(baseConfig, seedStore);
        addTearDown(seedAdapter.dispose);
        final seedContainer = _createAuthContainer(
          secureStore: seedStore,
          barrier: MemoryAuthTerminationBarrier(),
          adapter: seedAdapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = seedContainer.read(ownerDatabaseProvider);
          seedContainer.dispose();
          if (db != null) await db.close();
        });
        await seedContainer.read(authControllerProvider.notifier).bootstrap();
        expect(
          await seedContainer
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: oldPassword),
          isNull,
        );
        await seedContainer
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: 'e1000000-0000-4000-8000-000000000001',
                operationId: 'e2000000-0000-4000-8000-000000000001',
                name: 'Dompet Recovery',
                type: 'cash',
                colorKey: 'indigo',
                iconKey: 'wallet',
                initialBalance: 450000,
              ),
            );
        await seedContainer.read(authControllerProvider.notifier).signOut();

        // 6a. Recovery metadata persistence & restart while pending (before OTP).
        final store = InMemorySecureKeyValueStore();
        final barrier = MemoryAuthTerminationBarrier();
        final metadata = AuthMetadataStore(store);
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          baseConfig.url,
        );

        final adapter1 = _isolatedAdapter(baseConfig, store);
        addTearDown(adapter1.dispose);
        final container1 = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: adapter1,
        );
        addTearDown(container1.dispose);
        await container1.read(authControllerProvider.notifier).bootstrap();

        await Future<void>.delayed(const Duration(milliseconds: 1200));
        expect(
          await container1
              .read(authControllerProvider.notifier)
              .requestPasswordRecovery(email: email),
          isNull,
        );
        final recMsg1 = await mailpit.waitForLatestMessage(
          recipient: email,
          afterMessageIds: seenMailIds,
        );
        seenMailIds.add(recMsg1.id);

        final lifecyclePending = await metadata.readLifecycle();
        expect(lifecyclePending, isA<StoredRecoverySession>());
        expect(
          (lifecyclePending as StoredRecoverySession).context.verified,
          isFalse,
        );

        // Restart controller while recovery is pending -> stays passwordRecoveryPending.
        final adapter2 = _isolatedAdapter(baseConfig, store);
        addTearDown(adapter2.dispose);
        final container2 = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: adapter2,
        );
        addTearDown(container2.dispose);
        await container2.read(authControllerProvider.notifier).bootstrap();
        expect(
          container2.read(authControllerProvider).status,
          AuthStatus.passwordRecoveryPending,
        );
        expect(container2.read(activeOwnerIdentityProvider), isNull);
        expect(container2.read(ownerDatabaseProvider), isNull);

        // 6b. Cancel pending recovery -> clears metadata and returns to unauthenticated.
        await container2
            .read(authControllerProvider.notifier)
            .cancelPasswordRecovery();
        expect(
          container2.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
        expect(await barrier.isActive(), isFalse);

        // 6c. Recovery verified -> controller restart -> cancellation revokes
        // the real GoTrue recovery session without changing the password!
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        expect(
          await container2
              .read(authControllerProvider.notifier)
              .requestPasswordRecovery(email: email),
          isNull,
        );
        final recMsg2 = await mailpit.waitForLatestMessage(
          recipient: email,
          afterMessageIds: seenMailIds,
        );
        seenMailIds.add(recMsg2.id);
        final otp2 = mailpit.extractSixDigitOtp(recMsg2.body);

        final verifiedRecSession = await adapter2.verifyRecoveryOtp(
          email: email,
          token: otp2,
        );
        expect(verifiedRecSession.user.owner, owner);
        await metadata.writeRecoveryContext(
          RecoveryContext(
            email: email,
            userId: owner.userId,
            verified: true,
            startedAtUtc: DateTime.now().toUtc(),
          ),
        );
        final recoveryTokens = _readStoredTokens(store, sessionKey);
        expect(recoveryTokens.refreshToken, isNotEmpty);

        // Controller restart stays strictly locked in passwordRecoveryVerified.
        final adapter3 = _isolatedAdapter(baseConfig, store);
        addTearDown(adapter3.dispose);
        final container3 = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: adapter3,
        );
        addTearDown(container3.dispose);
        await container3.read(authControllerProvider.notifier).bootstrap();
        expect(
          container3.read(authControllerProvider).status,
          AuthStatus.passwordRecoveryVerified,
        );
        expect(container3.read(activeOwnerIdentityProvider), isNull);
        expect(container3.read(ownerDatabaseProvider), isNull);

        // Cancel verified recovery -> clears local session + revokes recovery token!
        await container3
            .read(authControllerProvider.notifier)
            .cancelPasswordRecovery();
        expect(
          container3.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(await store.read(sessionKey), isNull);
        expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
        expect(await barrier.isActive(), isFalse);

        final cancelledRefreshStatus = await directProbe.attemptRefreshToken(
          recoveryTokens.refreshToken,
        );
        expect(cancelledRefreshStatus, greaterThanOrEqualTo(400));
        expect(cancelledRefreshStatus, lessThan(500));

        // 6d. Complete single-submit password reset through AuthController ->
        // terminates recovery session, sends local password_changed notification,
        // rejects old password, accepts new password, and preserves ledger + outbox.
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        expect(
          await container3
              .read(authControllerProvider.notifier)
              .requestPasswordRecovery(email: email),
          isNull,
        );
        final recMsg3 = await mailpit.waitForLatestMessage(
          recipient: email,
          afterMessageIds: seenMailIds,
        );
        seenMailIds.add(recMsg3.id);
        final otp3 = mailpit.extractSixDigitOtp(recMsg3.body);

        final resetFailure = await container3
            .read(authControllerProvider.notifier)
            .submitPasswordReset(otpCode: otp3, newPassword: newPassword);
        expect(resetFailure, isNull);
        expect(
          container3.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(
          container3.read(authControllerProvider).hasJustResetPassword,
          isTrue,
        );
        expect(await store.read(sessionKey), isNull);
        expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
        expect(await barrier.isActive(), isFalse);

        final changedNotice = await mailpit.waitForLatestMessage(
          recipient: email,
          afterMessageIds: seenMailIds,
        );
        expect(changedNotice.subject, 'Kata sandi CashFlow telah diubah');

        // Old password fails, new password succeeds, ledger + outbox intact.
        final verifyStore = InMemorySecureKeyValueStore();
        final verifyAdapter = _isolatedAdapter(baseConfig, verifyStore);
        addTearDown(verifyAdapter.dispose);
        final verifyContainer = _createAuthContainer(
          secureStore: verifyStore,
          barrier: MemoryAuthTerminationBarrier(),
          adapter: verifyAdapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = verifyContainer.read(ownerDatabaseProvider);
          verifyContainer.dispose();
          if (db != null) await db.close();
        });
        await verifyContainer.read(authControllerProvider.notifier).bootstrap();

        expect(
          await verifyContainer
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: oldPassword),
          isA<InvalidCredentialsFailure>(),
        );
        expect(
          await verifyContainer
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: newPassword),
          isNull,
        );
        expect(verifyContainer.read(activeOwnerIdentityProvider), owner);
        final wallets = await verifyContainer
            .read(walletRepositoryProvider)
            .watchWallets()
            .first;
        expect(wallets, hasLength(1));
        expect(wallets.single.name, 'Dompet Recovery');
        expect(wallets.single.initialBalance, 450000);
        expect(
          await verifyContainer
              .read(financialQueryServiceProvider)
              .watchPendingSyncCount()
              .first,
          1,
        );
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('7. M5B-FIN-01 real GoTrue races: delayed refresh 200 and delayed refresh 400 failure after account switch return AuthRefreshStale without disturbing Owner B', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final emailA = 'm5b.fin01.a.$runId@cashflow.local';
        final emailB = 'm5b.fin01.b.$runId@cashflow.local';
        final passA = 'CashFlowF1A!$runId';
        final passB = 'CashFlowF1B!$runId';

        final ownerA = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: emailA,
          password: passA,
        );
        final ownerB = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: emailB,
          password: passB,
        );
        expect(ownerA, isNot(ownerB));

        final proxy = await _LocalGoTrueProxy.start(baseConfig.url);
        addTearDown(proxy.close);
        final proxyConfig = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: proxy.uri,
          publishableKey: baseConfig.publishableKey,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          proxyConfig.url,
        );

        // 7a. Delayed HTTP 200 refresh from Owner A arrives AFTER Owner B signs in.
        final store = InMemorySecureKeyValueStore();
        final adapter = _isolatedAdapter(proxyConfig, store);
        addTearDown(adapter.dispose);

        final sessionA = await adapter.signInWithPassword(
          email: emailA,
          password: passA,
        );
        expect(sessionA.user.owner, ownerA);

        final releaseRefreshA200 = proxy.pauseNextRefreshResponse();
        final staleRefreshA200 = adapter.refreshSession();
        await proxy.refreshResponseReady.future;

        // Switch directly to Owner B while Owner A's 200 OK refresh is still held.
        final sessionB = await adapter.signInWithPassword(
          email: emailB,
          password: passB,
        );
        expect(sessionB.user.owner, ownerB);
        final tokensB1 = _readStoredTokens(store, sessionKey);
        expect(tokensB1.userId, ownerB.userId);

        releaseRefreshA200.complete();
        final resultA200 = await staleRefreshA200;
        expect(resultA200, isA<AuthRefreshStale>());

        // Owner B's persisted session must be completely undisturbed and refreshable.
        final tokensBAfter200 = _readStoredTokens(store, sessionKey);
        expect(tokensBAfter200.userId, ownerB.userId);
        expect(tokensBAfter200.refreshToken == tokensB1.refreshToken, isTrue);

        final refreshB = await adapter.refreshSession();
        expect(refreshB, isA<AuthRefreshSucceeded>());
        final tokensB2 = _readStoredTokens(store, sessionKey);
        expect(tokensB2.userId, ownerB.userId);
        expect(tokensB2.refreshToken != tokensB1.refreshToken, isTrue);

        // 7b. Delayed HTTP 400 refresh failure from Owner A arrives AFTER Owner B signs in.
        await adapter.signOut();
        await adapter.signInWithPassword(email: emailA, password: passA);
        final tokensAForRevoke = _readStoredTokens(store, sessionKey);

        final releaseRefreshAFail = proxy.pauseNextRefreshRequest();
        final staleRefreshAFail = adapter.refreshSession();
        await proxy.refreshRequestArrived.future;

        // Revoke Owner A remotely on GoTrue so its held refresh will return HTTP 400,
        // then sign in Owner B on the adapter BEFORE releasing Owner A's failing refresh!
        final remoteRevokeStatus = await directProbe.attemptRemoteLogout(
          tokensAForRevoke.accessToken,
        );
        expect(remoteRevokeStatus, anyOf(200, 204));

        final sessionB2 = await adapter.signInWithPassword(
          email: emailB,
          password: passB,
        );
        expect(sessionB2.user.owner, ownerB);
        final tokensBActive = _readStoredTokens(store, sessionKey);
        expect(tokensBActive.userId, ownerB.userId);

        releaseRefreshAFail.complete();
        final resultAFail = await staleRefreshAFail;
        expect(
          resultAFail,
          isA<AuthRefreshStale>(),
          reason: 'A delayed 400 refresh failure from Owner A must return AuthRefreshStale and never clear or revoke Owner B.',
        );

        // Owner B's stored session must still exist and refresh cleanly!
        final tokensBStillIntact = _readStoredTokens(store, sessionKey);
        expect(tokensBStillIntact.userId, ownerB.userId);
        expect(
          tokensBStillIntact.refreshToken == tokensBActive.refreshToken,
          isTrue,
        );
        final postRaceRefreshB = await adapter.refreshSession();
        expect(postRaceRefreshB, isA<AuthRefreshSucceeded>());

        // Cold-start restore recovers Owner B cleanly.
        final coldAdapterB = _isolatedAdapter(proxyConfig, store);
        addTearDown(coldAdapterB.dispose);
        final restoredB = await coldAdapterB.restoreSession();
        expect(restoredB, isA<AuthRestoreAuthenticated>());
        expect(
          (restoredB as AuthRestoreAuthenticated).session.user.owner,
          ownerB,
        );
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('8. M5B-FIN-02 real GoTrue blackholed logout aborts within bounded timeout, permits immediate Owner B login, handles deletion failure barrier, and preserves Owner A SQLite ledger/outbox', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final emailA = 'm5b.fin02.a.$runId@cashflow.local';
        final emailB = 'm5b.fin02.b.$runId@cashflow.local';
        final passA = 'CashFlowF2A!$runId';
        final passB = 'CashFlowF2B!$runId';

        final ownerA = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: emailA,
          password: passA,
        );
        final ownerB = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: emailB,
          password: passB,
        );

        final proxy = await _LocalGoTrueProxy.start(baseConfig.url);
        addTearDown(proxy.close);
        final proxyConfig = SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: proxy.uri,
          publishableKey: baseConfig.publishableKey,
          authCallbackUri: cashFlowAuthCallbackUri,
        );
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          proxyConfig.url,
        );

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_fin02_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final store = _FaultableSecureStore();
        final barrier = MemoryAuthTerminationBarrier();
        final adapter = _isolatedAdapter(
          proxyConfig,
          store,
          logoutTimeout: const Duration(milliseconds: 600),
        );
        addTearDown(adapter.dispose);
        final container = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: adapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = container.read(ownerDatabaseProvider);
          container.dispose();
          if (db != null) await db.close();
        });

        await container.read(authControllerProvider.notifier).bootstrap();
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: emailA, password: passA),
          isNull,
        );
        await container
            .read(authControllerProvider.notifier)
            .markLocalStoreInitialized();

        final dbA = container.read(requiredOwnerDatabaseProvider);
        await container
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: 'f1000000-0000-4000-8000-000000000001',
                operationId: 'f2000000-0000-4000-8000-000000000001',
                name: 'Dompet Blackhole A',
                type: 'cash',
                colorKey: 'indigo',
                iconKey: 'wallet',
                initialBalance: 640000,
              ),
            );

        // Hold /auth/v1/logout open with zero response bytes (blackholed TCP).
        final releaseBlackhole = proxy.blackholeNextLogoutRequest();
        final sw = Stopwatch()..start();
        final signOutResult = await container
            .read(authControllerProvider.notifier)
            .signOut();
        sw.stop();

        expect(proxy.logoutBlackholeArrived.isCompleted, isTrue);
        expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(500));
        expect(sw.elapsedMilliseconds, lessThan(2500));
        expect(signOutResult.localAccessBlocked, isTrue);
        expect(signOutResult.localCleared, isTrue);
        expect(signOutResult.remoteRevoked, isFalse);
        expect(signOutResult.remoteFailure, isA<NetworkAuthFailure>());
        expect(signOutResult.cleanupFailure, isNull);
        expect(dbA.isClosed, isTrue);
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(
          container.read(authControllerProvider).remoteLogoutIncomplete,
          isTrue,
        );
        expect(await store.read(sessionKey), isNull);
        expect(
          await AuthMetadataStore(store).readLifecycle(),
          isA<NoStoredAuthLifecycle>(),
        );
        expect(await barrier.isActive(), isFalse);

        // Immediately sign in Owner B BEFORE releasing the late server write.
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: emailB, password: passB),
          isNull,
        );
        expect(container.read(activeOwnerIdentityProvider), ownerB);
        expect(
          await container.read(walletRepositoryProvider).watchWallets().first,
          isEmpty,
        );

        // Now release the late blackholed response -> cannot touch Owner B!
        releaseBlackhole.complete();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(container.read(activeOwnerIdentityProvider), ownerB);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );
        expect(
          await container
              .read(authControllerProvider.notifier)
              .refreshSession(),
          isNull,
        );

        // Now test blackholed logout WITH local credential deletion failure:
        // barrier must stay active across controller restart until retry succeeds.
        final releaseBlackhole2 = proxy.blackholeNextLogoutRequest();
        addTearDown(() {
          if (!releaseBlackhole2.isCompleted) releaseBlackhole2.complete();
        });
        store.rejectDelete = (key) => key == sessionKey;
        final failedResult = await container
            .read(authControllerProvider.notifier)
            .signOut();
        expect(failedResult.localAccessBlocked, isTrue);
        expect(failedResult.localCleared, isFalse);
        expect(failedResult.remoteRevoked, isFalse);
        expect(failedResult.cleanupFailure, isA<CredentialCleanupFailure>());
        expect(await barrier.isActive(), isTrue);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.bootstrapFailure,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);

        // Restart clears deletion fault and completes cleanup deterministically.
        store.rejectDelete = null;
        final restartAdapter = _isolatedAdapter(proxyConfig, store);
        addTearDown(restartAdapter.dispose);
        final restartContainer = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: restartAdapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = restartContainer.read(ownerDatabaseProvider);
          restartContainer.dispose();
          if (db != null) await db.close();
        });
        await restartContainer
            .read(authControllerProvider.notifier)
            .bootstrap();
        expect(await barrier.isActive(), isFalse);
        expect(await store.read(sessionKey), isNull);
        expect(
          restartContainer.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        // Re-login Owner A -> SQLite ledger and pending outbox are 100% intact.
        expect(
          await restartContainer
              .read(authControllerProvider.notifier)
              .signIn(email: emailA, password: passA),
          isNull,
        );
        expect(restartContainer.read(activeOwnerIdentityProvider), ownerA);
        final walletsA = await restartContainer
            .read(walletRepositoryProvider)
            .watchWallets()
            .first;
        expect(walletsA, hasLength(1));
        expect(walletsA.single.name, 'Dompet Blackhole A');
        expect(walletsA.single.initialBalance, 640000);
        expect(
          await restartContainer
              .read(financialQueryServiceProvider)
              .watchPendingSyncCount()
              .first,
          1,
        );
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('9. M5B-FIN-03 real GoTrue explicit refresh revocation activates durable termination barrier on storage deletion failure, fences restart, and preserves ledger + outbox', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final email = 'm5b.fin03.$runId@cashflow.local';
        final password = 'CashFlowF3!$runId';

        final owner = await _registerAndConfirmUser(
          config: baseConfig,
          mailpit: mailpit,
          email: email,
          password: password,
        );

        final tempDir = await Directory.systemTemp.createTemp(
          'cashflow_m5b_fin03_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final store = _FaultableSecureStore();
        final barrier = MemoryAuthTerminationBarrier();
        final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(
          baseConfig.url,
        );
        final adapter = _isolatedAdapter(baseConfig, store);
        addTearDown(adapter.dispose);
        final container = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: adapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = container.read(ownerDatabaseProvider);
          container.dispose();
          if (db != null) await db.close();
        });

        await container.read(authControllerProvider.notifier).bootstrap();
        expect(
          await container
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        await container
            .read(authControllerProvider.notifier)
            .markLocalStoreInitialized();

        final dbBefore = container.read(requiredOwnerDatabaseProvider);
        await container
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: 'e5000000-0000-4000-8000-000000000001',
                operationId: 'e6000000-0000-4000-8000-000000000001',
                name: 'Dompet FIN03 Live',
                type: 'bank',
                colorKey: 'green',
                iconKey: 'bank',
                initialBalance: 910000,
              ),
            );

        // Revoke session directly on real GoTrue server.
        final activeTokens = _readStoredTokens(store.inner, sessionKey);
        final revokeStatus = await directProbe.attemptRemoteLogout(
          activeTokens.accessToken,
        );
        expect(revokeStatus, anyOf(200, 204));

        // Simulate secure storage deletion failure during revocation cleanup.
        store.rejectDelete = (key) => key == sessionKey;
        final refreshFailure = await container
            .read(authControllerProvider.notifier)
            .refreshSession();

        expect(refreshFailure, isA<CredentialCleanupFailure>());
        expect(dbBefore.isClosed, isTrue);
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.bootstrapFailure,
        );
        expect(await barrier.isActive(), isTrue);
        expect(
          await AuthMetadataStore(store).readLifecycle(),
          isA<StoredSessionTermination>(),
        );
        expect(await store.read(sessionKey), isNotNull);

        // Cold-start restart sees barrier, clears storage once fault recovers,
        // and keeps ReturningOwnerRecord + SQLite ledger & outbox intact.
        store.rejectDelete = null;
        final restartAdapter = _isolatedAdapter(baseConfig, store);
        addTearDown(restartAdapter.dispose);
        final restartContainer = _createAuthContainer(
          secureStore: store,
          barrier: barrier,
          adapter: restartAdapter,
          dbDir: tempDir,
        );
        addTearDown(() async {
          final db = restartContainer.read(ownerDatabaseProvider);
          restartContainer.dispose();
          if (db != null) await db.close();
        });

        await restartContainer
            .read(authControllerProvider.notifier)
            .bootstrap();
        expect(await barrier.isActive(), isFalse);
        expect(await store.read(sessionKey), isNull);
        expect(
          await AuthMetadataStore(store).readLifecycle(),
          isA<NoStoredAuthLifecycle>(),
        );
        expect(await AuthMetadataStore(store).readReturningOwner(), isNotNull);
        expect(
          restartContainer.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        // Re-login restores Owner's wallet and durable pending outbox intact.
        expect(
          await restartContainer
              .read(authControllerProvider.notifier)
              .signIn(email: email, password: password),
          isNull,
        );
        expect(restartContainer.read(activeOwnerIdentityProvider), owner);
        final wallets = await restartContainer
            .read(walletRepositoryProvider)
            .watchWallets()
            .first;
        expect(wallets, hasLength(1));
        expect(wallets.single.name, 'Dompet FIN03 Live');
        expect(wallets.single.initialBalance, 910000);
        expect(
          await restartContainer
              .read(financialQueryServiceProvider)
              .watchPendingSyncCount()
              .first,
          1,
        );
      }, timeout: const Timeout(Duration(seconds: 90)));
    },
    skip: localStackConfigured ? false : 'Skipped offline: set CASHFLOW_LOCAL_SUPABASE_URL, CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY, and CASHFLOW_LOCAL_MAILPIT_URL against local Supabase + Mailpit.',
  );
}

String passwordFor(String password) => password;

SupabaseAuthAdapter _isolatedAdapter(
  SupabaseClientConfig config,
  SecureKeyValueStore store, {
  Duration logoutTimeout = SupabaseAuthAdapter.defaultLogoutTimeout,
}) => SupabaseAuthAdapter.isolated(
  config: config,
  secureStore: store,
  callbackValidator: AuthCallbackValidator(hasPendingAuthContext: () => false),
  logoutTimeout: logoutTimeout,
);

ProviderContainer _createAuthContainer({
  required SecureKeyValueStore secureStore,
  required AuthTerminationBarrier barrier,
  required AuthAdapter adapter,
  Directory? dbDir,
}) => ProviderContainer(
  overrides: [
    appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
    authTerminationBarrierProvider.overrideWithValue(barrier),
    secureKeyValueStoreProvider.overrideWithValue(secureStore),
    authAdapterOverrideProvider.overrideWithValue(adapter),
    if (dbDir != null)
      ownerDatabaseFactoryProvider.overrideWithValue(
        FileOwnerDatabaseFactory(dbDir),
      ),
  ],
);

Future<OwnerIdentity> _registerAndConfirmUser({
  required SupabaseClientConfig config,
  required _MailpitClient mailpit,
  required String email,
  required String password,
}) async {
  final store = InMemorySecureKeyValueStore();
  final adapter = _isolatedAdapter(config, store);
  try {
    final res = await adapter.signUp(email: email, password: password);
    expect(res.requiresEmailVerification, isTrue);
    final msg = await mailpit.waitForLatestMessage(recipient: email);
    final otp = mailpit.extractSixDigitOtp(msg.body);
    final session = await adapter.verifySignUpOtp(email: email, token: otp);
    await adapter.signOut();
    return session.user.owner;
  } finally {
    await adapter.dispose();
  }
}

({String accessToken, String refreshToken, String userId}) _readStoredTokens(
  InMemorySecureKeyValueStore store,
  String key,
) {
  final raw = store.snapshot[key];
  if (raw == null || raw.isEmpty) {
    throw StateError('Expected persisted session JSON in secure storage.');
  }
  final map = jsonDecode(raw) as Map<String, dynamic>;
  final userMap = map['user'] as Map<String, dynamic>? ?? const {};
  return (
    accessToken: map['access_token'] as String? ?? '',
    refreshToken: map['refresh_token'] as String? ?? '',
    userId: userMap['id'] as String? ?? '',
  );
}

final class _FaultableSecureStore implements SecureKeyValueStore {
  final InMemorySecureKeyValueStore inner = InMemorySecureKeyValueStore();
  bool Function(String key)? rejectDelete;

  @override
  Future<String?> read(String key) => inner.read(key);

  @override
  Future<void> write(String key, String value) => inner.write(key, value);

  @override
  Future<void> delete(String key) async {
    if (rejectDelete?.call(key) ?? false) {
      throw StateError('Simulated secure storage delete failure.');
    }
    await inner.delete(key);
  }
}

String _withExpiredJwtExp(String jwt) {
  final parts = jwt.split('.');
  if (parts.length != 3) {
    throw StateError('Expected 3-part JWT.');
  }
  final normalized = base64Url.normalize(parts[1]);
  final payload = jsonDecode(
    utf8.decode(base64Url.decode(normalized)),
  ) as Map<String, dynamic>;
  payload['exp'] = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) - 60;
  final encodedPayload = base64Url
      .encode(utf8.encode(jsonEncode(payload)))
      .replaceAll('=', '');
  return '${parts[0]}.$encodedPayload.${parts[2]}';
}

WalletRepository _walletRepoFor(AppDatabase db) {
  const clock = SystemCashFlowClock();
  return DriftWalletRepository(
    db: db,
    mutationWriter: AtomicMutationWriter(db),
    queryService: FinancialQueryService(db),
    clock: clock,
    idGenerator: const UuidV4Generator(),
  );
}

final class _GoTrueDirectProbe {
  _GoTrueDirectProbe({required this.baseUri, required this.publishableKey});

  final Uri baseUri;
  final String publishableKey;
  final HttpClient _http = HttpClient();

  Future<int> attemptRefreshToken(String refreshToken) async {
    final uri = baseUri.resolve('/auth/v1/token?grant_type=refresh_token');
    final req = await _http.postUrl(uri);
    req.headers.set('apikey', publishableKey);
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'refresh_token': refreshToken}));
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  }

  Future<int> attemptRemoteLogout(String accessToken) async {
    final uri = baseUri.resolve('/auth/v1/logout?scope=local');
    final req = await _http.postUrl(uri);
    req.headers.set('apikey', publishableKey);
    req.headers.set('Authorization', 'Bearer $accessToken');
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  }

  Future<int> attemptGetUser(String accessToken) async {
    final uri = baseUri.resolve('/auth/v1/user');
    final req = await _http.getUrl(uri);
    req.headers.set('apikey', publishableKey);
    req.headers.set('Authorization', 'Bearer $accessToken');
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  }

  Future<int> attemptStatelessRestSelect(String accessToken) async {
    final uri = baseUri.resolve('/rest/v1/wallets?select=id');
    final req = await _http.getUrl(uri);
    req.headers.set('apikey', publishableKey);
    req.headers.set('Authorization', 'Bearer $accessToken');
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  }

  void close() {
    _http.close(force: true);
  }
}

/// Thin forwarding wrapper over a real [SupabaseAuthAdapter] that allows
/// injecting a synthetic stale event after logout without mocking any GoTrue call.
final class _EventInjectingAdapter implements AuthAdapter {
  _EventInjectingAdapter(this._inner) {
    _sub = _inner.events.listen(_controller.add);
  }

  final AuthAdapter _inner;
  final StreamController<AuthAdapterEvent> _controller =
      StreamController<AuthAdapterEvent>.broadcast();
  late final StreamSubscription<AuthAdapterEvent> _sub;

  void injectEvent(AuthAdapterEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  Stream<AuthAdapterEvent> get events => _controller.stream;

  @override
  Future<AuthRestoreResult> restoreSession() => _inner.restoreSession();

  @override
  Future<bool> hasStoredSession() => _inner.hasStoredSession();

  @override
  Future<AuthSignUpResult> signUp({
    required String email,
    required String password,
  }) => _inner.signUp(email: email, password: password);

  @override
  Future<AuthSessionSnapshot> signInWithPassword({
    required String email,
    required String password,
  }) => _inner.signInWithPassword(email: email, password: password);

  @override
  Future<AuthSessionSnapshot> verifySignUpOtp({
    required String email,
    required String token,
  }) => _inner.verifySignUpOtp(email: email, token: token);

  @override
  Future<void> resendSignUpOtp({required String email}) =>
      _inner.resendSignUpOtp(email: email);

  @override
  Future<void> requestPasswordRecovery({required String email}) =>
      _inner.requestPasswordRecovery(email: email);

  @override
  Future<AuthSessionSnapshot> verifyRecoveryOtp({
    required String email,
    required String token,
  }) => _inner.verifyRecoveryOtp(email: email, token: token);

  @override
  Future<void> updatePassword({required String newPassword}) =>
      _inner.updatePassword(newPassword: newPassword);

  @override
  Future<void> requestReauthentication() => _inner.requestReauthentication();

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? nonce,
  }) => _inner.changePassword(
    currentPassword: currentPassword,
    newPassword: newPassword,
    nonce: nonce,
  );

  @override
  Future<CloudFootprintProbeResult> probeRemoteCloudFootprint({
    required OwnerIdentity expectedOwner,
  }) => _inner.probeRemoteCloudFootprint(expectedOwner: expectedOwner);

  @override
  Future<AuthRefreshResult> refreshSession() => _inner.refreshSession();

  @override
  Future<AuthSignOutResult> signOut({bool global = false}) =>
      _inner.signOut(global: global);

  @override
  Future<void> handleCallbackUri(Uri uri) => _inner.handleCallbackUri(uri);

  @override
  Future<void> dispose() async {
    await _sub.cancel();
    await _controller.close();
    await _inner.dispose();
  }
}

/// Minimal localhost HTTP forwarding proxy to real local GoTrue for deterministic
/// concurrent refresh/logout coordination, blackholed logout, and offline socket failures.
final class _LocalGoTrueProxy {
  _LocalGoTrueProxy._(this._server, this._target);

  final HttpServer _server;
  final Uri _target;
  final HttpClient _client = HttpClient();
  Completer<void>? _refreshGate;
  Completer<void>? _refreshResponseGate;
  Completer<void>? _logoutBlackholeGate;
  Completer<void> refreshRequestArrived = Completer<void>();
  Completer<void> refreshResponseReady = Completer<void>();
  Completer<void> logoutBlackholeArrived = Completer<void>();

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}');

  static Future<_LocalGoTrueProxy> start(Uri target) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = _LocalGoTrueProxy._(server, target);
    server.listen(proxy._handle);
    return proxy;
  }

  Completer<void> pauseNextRefreshRequest() {
    refreshRequestArrived = Completer<void>();
    final gate = Completer<void>();
    _refreshGate = gate;
    return gate;
  }

  Completer<void> pauseNextRefreshResponse() {
    refreshResponseReady = Completer<void>();
    final gate = Completer<void>();
    _refreshResponseGate = gate;
    return gate;
  }

  Completer<void> blackholeNextLogoutRequest() {
    logoutBlackholeArrived = Completer<void>();
    final gate = Completer<void>();
    _logoutBlackholeGate = gate;
    return gate;
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final isLogout =
          request.method.toUpperCase() == 'POST' &&
          request.uri.path.endsWith('/auth/v1/logout');
      if (isLogout && _logoutBlackholeGate != null) {
        final gate = _logoutBlackholeGate!;
        _logoutBlackholeGate = null;
        await request.drain<void>();
        if (!logoutBlackholeArrived.isCompleted) {
          logoutBlackholeArrived.complete();
        }
        await gate.future;
        try {
          request.response.statusCode = HttpStatus.noContent;
          await request.response.close();
        } on Object {
          // Expected when client aborted the blackholed socket at timeout.
        }
        return;
      }

      final isRefresh =
          request.uri.path.endsWith('/token') &&
          request.uri.queryParameters['grant_type'] == 'refresh_token';
      if (isRefresh && _refreshGate != null) {
        final gate = _refreshGate!;
        _refreshGate = null;
        if (!refreshRequestArrived.isCompleted) {
          refreshRequestArrived.complete();
        }
        await gate.future;
      }

      final targetUri = _target.replace(
        path: request.uri.path,
        query: request.uri.hasQuery ? request.uri.query : null,
      );
      final outbound = await _client.openUrl(request.method, targetUri);
      request.headers.forEach((name, values) {
        if (name.toLowerCase() == 'host') return;
        for (final v in values) {
          outbound.headers.add(name, v);
        }
      });
      await outbound.addStream(request);
      final upstream = await outbound.close();
      final bodyBytes = await upstream.fold<List<int>>(
        <int>[],
        (acc, chunk) => acc..addAll(chunk),
      );
      if (isRefresh && _refreshResponseGate != null) {
        final gate = _refreshResponseGate!;
        _refreshResponseGate = null;
        if (!refreshResponseReady.isCompleted) {
          refreshResponseReady.complete();
        }
        await gate.future;
      }
      request.response.statusCode = upstream.statusCode;
      upstream.headers.forEach((name, values) {
        if (name.toLowerCase() == 'transfer-encoding') return;
        for (final v in values) {
          request.response.headers.add(name, v);
        }
      });
      request.response.add(bodyBytes);
      await request.response.close();
    } on Object {
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } on Object {
        // Ignore teardown race when proxy closes intentionally.
      }
    }
  }

  Future<void> close() async {
    await _server.close(force: true);
    _client.close(force: true);
  }
}

final class _MailpitMessage {
  const _MailpitMessage({
    required this.id,
    required this.subject,
    required this.body,
  });
  final String id;
  final String subject;
  final String body;
}

final class _MailpitClient {
  _MailpitClient(this.baseUri);

  final Uri baseUri;
  final HttpClient _http = HttpClient();

  Future<Set<String>> allMessageIdsFor(String recipient) async {
    final normalizedRecipient = recipient.trim().toLowerCase();
    final listJson = await _getJson(baseUri.resolve('/api/v1/messages'));
    final messages = (listJson['messages'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final ids = <String>{};
    for (final msg in messages) {
      final id = msg['ID'] as String? ?? '';
      final toList = (msg['To'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final matches = toList.any(
        (entry) =>
            (entry['Address'] as String? ?? '').trim().toLowerCase() ==
            normalizedRecipient,
      );
      if (id.isNotEmpty && matches) {
        ids.add(id);
      }
    }
    return ids;
  }

  Future<_MailpitMessage> waitForLatestMessage({
    required String recipient,
    Set<String> afterMessageIds = const {},
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    final normalizedRecipient = recipient.trim().toLowerCase();

    while (DateTime.now().isBefore(deadline)) {
      final listJson = await _getJson(baseUri.resolve('/api/v1/messages'));
      final messages = (listJson['messages'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final msg in messages) {
        final id = msg['ID'] as String? ?? '';
        if (id.isEmpty || afterMessageIds.contains(id)) continue;
        final toList = (msg['To'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        final matches = toList.any(
          (entry) =>
              (entry['Address'] as String? ?? '').trim().toLowerCase() ==
              normalizedRecipient,
        );
        if (matches) {
          final detail = await _getJson(baseUri.resolve('/api/v1/message/$id'));
          final subject = detail['Subject'] as String? ?? '';
          final html = detail['HTML'] as String? ?? '';
          final text = detail['Text'] as String? ?? '';
          return _MailpitMessage(
            id: id,
            subject: subject,
            body: '$text\n$html',
          );
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError('Timed out waiting for Mailpit message to $recipient');
  }

  String extractSixDigitOtp(String body) {
    final match = RegExp(r'\b(\d{6})\b').firstMatch(body);
    if (match == null) {
      throw StateError('No 6-digit OTP found in Mailpit message body.');
    }
    return match.group(1)!;
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final req = await _http.getUrl(uri);
    final res = await req.close();
    final body = await utf8.decodeStream(res);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Mailpit HTTP ${res.statusCode} for $uri', uri: uri);
    }
    return jsonDecode(body) as Map<String, dynamic>;
  }

  void close() {
    _http.close(force: true);
  }
}
