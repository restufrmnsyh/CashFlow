import 'dart:convert';
import 'dart:io';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/financial_queries.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// REAL local Supabase GoTrue + Mailpit integration test (NOT a fake adapter!).
///
/// Requires a running disposable local Supabase stack (`supabase start`) with
/// Mailpit enabled and environment variables:
/// - `CASHFLOW_LOCAL_SUPABASE_URL` (e.g. `http://127.0.0.1:54321`)
/// - `CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY`
/// - `CASHFLOW_LOCAL_MAILPIT_URL` (e.g. `http://127.0.0.1:54324`)
///
/// Automatically skipped during offline `flutter test` when local Docker
/// Supabase env vars are not provided.
import '../../test_support.dart' show MemoryAuthTerminationBarrier;

void main() {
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
      setUpAll(() {
        HttpOverrides.global = null;
      });

      test('Full end-to-end auth lifecycle: signup -> Mailpit 6-digit OTP -> resend -> verify -> login -> refresh -> cold-start restore -> recovery OTP -> fail-closed restart -> reset password -> Owner A/B SQLite isolation', () async {
        final runId = DateTime.now().toUtc().millisecondsSinceEpoch;
        final emailA = 'm5b.owner.a.$runId@cashflow.local';
        final emailB = 'm5b.owner.b.$runId@cashflow.local';
        final initialPasswordA = 'CashFlowInit1!$runId';
        final newPasswordA = 'CashFlowNext2@$runId';
        final passwordB = 'CashFlowOwnerB3#$runId';

        final resolved = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.debug,
          rawEnvironment: 'local',
          rawUrl: supabaseUrl,
          rawPublishableKey: publishableKey,
        );
        expect(resolved, isA<SupabaseConfigReady>());
        final config = (resolved as SupabaseConfigReady).config;

        final secureStoreA = InMemorySecureKeyValueStore();
        final adapterA = SupabaseAuthAdapter.isolated(
          config: config,
          secureStore: secureStoreA,
          callbackValidator: AuthCallbackValidator(
            hasPendingAuthContext: () => false,
          ),
        );
        addTearDown(adapterA.dispose);

        final mailpit = _MailpitClient(Uri.parse(mailpitUrl));
        addTearDown(mailpit.close);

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
          afterMessageId: firstMsg.id,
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

        // 8. Refresh session succeeds on real GoTrue.
        final refreshed = await adapterA.refreshSession();
        expect(refreshed, isA<AuthRefreshSucceeded>());

        // 9. Simulated cold-start restore from encrypted SecureSupabaseLocalStorage!
        final adapterAColdStart = SupabaseAuthAdapter.isolated(
          config: config,
          secureStore: secureStoreA,
          callbackValidator: AuthCallbackValidator(
            hasPendingAuthContext: () => false,
          ),
        );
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
          afterMessageId: resentMsg.id,
        );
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
        final restartAdapter = SupabaseAuthAdapter.isolated(
          config: config,
          secureStore: secureStoreA,
          callbackValidator: AuthCallbackValidator(
            hasPendingAuthContext: () => false,
          ),
        );
        addTearDown(restartAdapter.dispose);
        final restartContainer = ProviderContainer(
          overrides: [
            appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
            authTerminationBarrierProvider.overrideWithValue(
              MemoryAuthTerminationBarrier(),
            ),
            secureKeyValueStoreProvider.overrideWithValue(secureStoreA),
            authAdapterOverrideProvider.overrideWithValue(restartAdapter),
          ],
        );
        addTearDown(restartContainer.dispose);
        await restartContainer
            .read(authControllerProvider.notifier)
            .bootstrap();
        final restartAuth = restartContainer.read(authControllerProvider);
        expect(restartAuth.status, AuthStatus.passwordRecoveryVerified);
        expect(restartAuth.activeOwner, isNull);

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
        final adapterB = SupabaseAuthAdapter.isolated(
          config: config,
          secureStore: secureStoreB,
          callbackValidator: AuthCallbackValidator(
            hasPendingAuthContext: () => false,
          ),
        );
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
    },
    skip: localStackConfigured ? false : 'Skipped offline: set CASHFLOW_LOCAL_SUPABASE_URL, CASHFLOW_LOCAL_SUPABASE_PUBLISHABLE_KEY, and CASHFLOW_LOCAL_MAILPIT_URL against local Supabase + Mailpit.',
  );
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

final class _MailpitMessage {
  const _MailpitMessage({required this.id, required this.body});
  final String id;
  final String body;
}

final class _MailpitClient {
  _MailpitClient(this.baseUri);

  final Uri baseUri;
  final HttpClient _http = HttpClient();

  Future<_MailpitMessage> waitForLatestMessage({
    required String recipient,
    String? afterMessageId,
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
        if (id.isEmpty || id == afterMessageId) continue;
        final toList = (msg['To'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        final matches = toList.any(
          (entry) =>
              (entry['Address'] as String? ?? '').trim().toLowerCase() ==
              normalizedRecipient,
        );
        if (matches) {
          final detail = await _getJson(baseUri.resolve('/api/v1/message/$id'));
          final html = detail['HTML'] as String? ?? '';
          final text = detail['Text'] as String? ?? '';
          return _MailpitMessage(id: id, body: '$text\n$html');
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
