import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../test_support.dart';
import 'auth_fake_adapter.dart';

const lifecycleKey = 'cashflow_auth_recovery_context_v1';
const ownerId = '540c3a6e-1500-4032-ba4e-f5a143d15562';
const email = 'recovery@example.invalid';
const fakePassword = 'fake-password-only';
const failedDeletion = AuthSignOutResult(
  localCleared: false,
  remoteRevoked: false,
  cleanupFailure: CredentialCleanupFailure(),
);

class FaultStore implements SecureKeyValueStore {
  final _store = InMemorySecureKeyValueStore();

  set failRead(bool value) => _store.failRead = value;

  @override
  Future<String?> read(String key) => _store.read(key);

  bool Function(String, String)? rejectWrite;
  bool Function(String)? rejectDelete;

  @override
  Future<void> write(String key, String value) async {
    if (rejectWrite?.call(key, value) ?? false) throw StateError('write fault');
    await _store.write(key, value);
  }

  @override
  Future<void> delete(String key) async {
    if (rejectDelete?.call(key) ?? false) throw StateError('delete fault');
    await _store.delete(key);
  }
}

RecoveryContext recovery({bool verified = false, String id = ownerId}) =>
    RecoveryContext(
      email: email,
      verified: verified,
      userId: verified ? id : null,
      startedAtUtc: DateTime.utc(2026, 12, 11),
    );

AuthSessionSnapshot session() => AuthSessionSnapshot(
  user: AuthUser(
    owner: OwnerIdentity.parse(ownerId),
    email: email,
    emailConfirmed: true,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FaultStore store;
  late MemoryAuthTerminationBarrier barrier;
  late FakeAuthAdapter adapter;
  late AuthMetadataStore metadata;

  setUp(() {
    store = FaultStore();
    barrier = MemoryAuthTerminationBarrier();
    adapter = FakeAuthAdapter()
      ..seedAccount(userId: ownerId, email: email, password: fakePassword);
    metadata = AuthMetadataStore(store);
    addTearDown(adapter.dispose);
  });

  Future<ProviderContainer> boot() async {
    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(store),
        authTerminationBarrierProvider.overrideWithValue(barrier),
        authAdapterOverrideProvider.overrideWithValue(adapter),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.notifier).bootstrap();
    return container;
  }

  AuthController controller(ProviderContainer c) =>
      c.read(authControllerProvider.notifier);

  void expectClosed(ProviderContainer c) {
    expect(c.read(activeOwnerIdentityProvider), isNull);
    expect(c.read(ownerDatabaseProvider), isNull);
    expect(c.read(authControllerProvider).canEnterFinancialShell, isFalse);
  }

  Future<AuthFailure?> reset(ProviderContainer c) => controller(c)
      .submitPasswordReset(otpCode: '654321', newPassword: 'new-fake-password');

  test(
    'Flutter SDK initializes a fresh global client before accessing it',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.llfbandit.app_links/events');
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final config = SupabaseClientConfig(
        environment: CashFlowEnvironment.local,
        url: Uri.parse('http://127.0.0.1:54321'),
        publishableKey: 'sb_publishable_A7jK5zQ8VvWy2Ro3mN6aX4b7Te9',
        authCallbackUri: cashFlowAuthCallbackUri,
      );
      final adapter = await SupabaseAuthAdapter.initializeAppClient(
        config: config,
        secureStore: store,
        callbackValidator: AuthCallbackValidator(
          hasPendingAuthContext: () => false,
        ),
      );
      addTearDown(Supabase.instance.dispose);
      addTearDown(adapter.dispose);
      expect(await adapter.hasStoredSession(), isFalse);
      expect(await adapter.restoreSession(), isA<AuthRestoreNone>());
    },
  );

  test('failure to persist recovery marker prevents OTP exchange', () async {
    final c = await boot();
    expect(await controller(c).requestPasswordRecovery(email: email), isNull);
    store.rejectWrite = (key, _) => key == lifecycleKey;
    expect(await reset(c), isA<AuthFailure>());
    expect(adapter.verifyRecoveryCalls, 0);
    expect(adapter.updatePasswordCalls, 0);
    expectClosed(c);
  });

  test(
    'OTP succeeds but failed verified marker cannot promote its session',
    () async {
      final c = await boot();
      await controller(c).requestPasswordRecovery(email: email);
      store.rejectWrite = (key, value) =>
          key == lifecycleKey && (jsonDecode(value) as Map)['verified'] == true;
      adapter.nextSignOutResult = failedDeletion;
      expect(await reset(c), isA<CredentialCleanupFailure>());
      expect(adapter.verifyRecoveryCalls, 1);
      expect(adapter.updatePasswordCalls, 0);
      expect(barrier.active, isTrue);
      expectClosed(c);
      expectClosed(await boot());
      expect(adapter.restoreCalls, 0);
    },
  );

  for (final scenario in [
    'pending marker',
    'missing marker',
    'owner mismatch',
  ]) {
    test(
      'restart after recovery session receipt with $scenario stays closed',
      () async {
        adapter.restoreResult = AuthRestoreAuthenticated(session());
        if (scenario == 'pending marker') {
          await metadata.writeRecoveryContext(recovery());
        } else if (scenario == 'owner mismatch') {
          await metadata.writeRecoveryContext(
            recovery(
              verified: true,
              id: 'f4546deb-345b-4ea1-bcaf-7d98879ef367',
            ),
          );
        }
        expectClosed(await boot());
        expect(adapter.signOutCalls, 1);
        expect(await adapter.hasStoredSession(), isFalse);
        if (scenario == 'missing marker') expect(adapter.restoreCalls, 0);
      },
    );
  }

  for (final scenario in ['corrupt lifecycle', 'secure read failure']) {
    test('bootstrap closes on $scenario', () async {
      adapter.restoreResult = AuthRestoreAuthenticated(session());
      if (scenario == 'corrupt lifecycle') {
        await store.write(lifecycleKey, '{');
      } else {
        store.failRead = true;
      }
      final c = await boot();
      expectClosed(c);
      expect(
        c.read(authControllerProvider).lastFailure,
        isA<AuthStorageFailure>(),
      );
      expect(adapter.restoreCalls, 0);
      store.failRead = false;
      expect((await controller(c).signOut()).cleanupFailure, isNull);
      expect(await adapter.hasStoredSession(), isFalse);
    });
  }

  test(
    'password updated before cleanup interruption is fenced across restart',
    () async {
      final c = await boot();
      await controller(c).requestPasswordRecovery(email: email);
      adapter.nextSignOutResult = failedDeletion;
      expect(await reset(c), isA<CredentialCleanupFailure>());
      expect(adapter.updatePasswordCalls, 1);
      expect(await metadata.readLifecycle(), isA<StoredSessionTermination>());
      expect(barrier.active, isTrue);
      final restarted = await boot();
      expectClosed(restarted);
      expect(adapter.restoreCalls, 0);
      expect(barrier.active, isFalse);
      expect(await adapter.hasStoredSession(), isFalse);
      expect(
        await controller(restarted)
            .signIn(email: email, password: 'new-fake-password'),
        isNull,
      );
      expect(restarted.read(activeOwnerIdentityProvider)?.userId, ownerId);
    },
  );

  test(
    'cancel and stale auth events stay blocked until cleanup retry',
    () async {
      final c = await boot();
      await controller(c).requestPasswordRecovery(email: email);
      adapter.nextUpdatePasswordFailure = const NetworkAuthFailure();
      expect(await reset(c), isA<NetworkAuthFailure>());
      for (final kind in [
        AuthAdapterEventKind.signedIn,
        AuthAdapterEventKind.tokenRefreshed,
      ]) {
        adapter.emitEvent(AuthAdapterEvent(kind: kind, session: session()));
      }
      await Future<void>.delayed(Duration.zero);
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.passwordRecoveryVerified,
      );
      expectClosed(c);
      adapter.nextSignOutResult = failedDeletion;
      await controller(c).cancelPasswordRecovery();
      adapter.emitEvent(
        AuthAdapterEvent(
          kind: AuthAdapterEventKind.signedIn,
          session: session(),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expectClosed(c);
      expect(
        c.read(authControllerProvider).lastFailure,
        isA<CredentialCleanupFailure>(),
      );
      expect(barrier.active, isTrue);
      await controller(c).bootstrap();
      expectClosed(c);
      expect(barrier.active, isFalse);
    },
  );

  test(
    'failed metadata deletion keeps barrier even after credentials cleared',
    () async {
      final c = await boot();
      await controller(c).requestPasswordRecovery(email: email);
      store.rejectDelete = (key) => key == lifecycleKey;
      expect(await reset(c), isA<CredentialCleanupFailure>());
      expect(await adapter.hasStoredSession(), isFalse);
      expect(barrier.active, isTrue);
      expectClosed(await boot());
      store.rejectDelete = null;
      expectClosed(await boot());
      expect(barrier.active, isFalse);
      expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
    },
  );

  test(
    'separate fence survives secure termination-marker write failure',
    () async {
      final c = await boot();
      await controller(c).signIn(email: email, password: fakePassword);
      store.rejectWrite = (key, _) => key == lifecycleKey;
      adapter.nextSignOutResult = failedDeletion;
      final result = await controller(c).signOut();
      expect(result.localAccessBlocked, isTrue);
      expect(result.localCleared, isFalse);
      expect(barrier.active, isTrue);
      expect(await metadata.readLifecycle(), isA<StoredNormalSession>());
      expectClosed(c);
      expectClosed(await boot());
      expect(adapter.restoreCalls, 0);
    },
  );

  for (final scenario in ['session', 'PKCE']) {
    test('GoTrue adapter reports partial cleanup of $scenario data', () async {
      final url = Uri.parse('http://127.0.0.1:54321');
      final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(url);
      const verifierKey = 'cashflow_pkce_supabase.auth.token-code-verifier';
      await store.write(sessionKey, 'opaque-test-record');
      await store.write(verifierKey, 'opaque-test-record');
      final realAdapter = SupabaseAuthAdapter.isolated(
        config: SupabaseClientConfig(
          environment: CashFlowEnvironment.local,
          url: url,
          publishableKey: 'sb_publishable_A7jK5zQ8VvWy2Ro3mN6aX4b7Te9',
          authCallbackUri: cashFlowAuthCallbackUri,
        ),
        secureStore: store,
        callbackValidator: AuthCallbackValidator(
          hasPendingAuthContext: () => false,
        ),
      );
      addTearDown(realAdapter.dispose);
      final failed = scenario == 'session' ? sessionKey : verifierKey;
      final other = scenario == 'session' ? verifierKey : sessionKey;
      store.rejectDelete = (key) => key == failed;
      final result = await realAdapter.signOut();
      expect(result.localCleared, isFalse);
      expect(result.cleanupFailure, isA<CredentialCleanupFailure>());
      expect(result.remoteRevoked, isFalse);
      expect(await store.read(failed), isNotNull);
      expect(await store.read(other), isNull);
      store.rejectDelete = null;
      expect((await realAdapter.signOut()).localCleared, isTrue);
      expect(await store.read(failed), isNull);
    });
  }

  group('M5B-FIN-03: revocation cleanup barrier & exception classification', () {
    test('explicit refresh revocation routes through termination barrier and preserves returning owner', () async {
      final c = await boot();
      expect(
        await controller(c).signIn(email: email, password: fakePassword),
        isNull,
      );
      await controller(c).markLocalStoreInitialized();
      expect(await metadata.readLifecycle(), isA<StoredNormalSession>());

      adapter.nextRefreshResult = const AuthRefreshRevoked(
        SessionRevokedFailure(),
      );
      adapter.nextSignOutResult = const AuthSignOutResult(
        localCleared: true,
        remoteRevoked: false,
      );

      final failure = await controller(c).refreshSession();
      expect(failure, isA<SessionRevokedFailure>());
      expect(c.read(authControllerProvider).status, AuthStatus.sessionRevoked);
      expect(
        c.read(authControllerProvider).returningOwner?.owner.userId,
        ownerId,
      );
      expectClosed(c);
      expect(adapter.signOutCalls, 1);
      expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
      expect(await metadata.readReturningOwner(), isNotNull);
      expect(barrier.active, isFalse);
    });

    test('explicit refresh revocation with failed credential deletion keeps durable barrier across restart until retry succeeds', () async {
      final c = await boot();
      expect(
        await controller(c).signIn(email: email, password: fakePassword),
        isNull,
      );
      await controller(c).markLocalStoreInitialized();

      adapter.nextRefreshResult = const AuthRefreshRevoked(
        SessionRevokedFailure(),
      );
      adapter.nextSignOutResult = failedDeletion;

      final failure = await controller(c).refreshSession();
      expect(failure, isA<CredentialCleanupFailure>());
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.bootstrapFailure,
      );
      expect(
        c.read(authControllerProvider).lastFailure,
        isA<CredentialCleanupFailure>(),
      );
      expect(barrier.active, isTrue);
      expect(await metadata.readLifecycle(), isA<StoredSessionTermination>());
      expectClosed(c);

      // Concurrent signedOut event must not clear the failed-cleanup barrier.
      adapter.emitEvent(
        const AuthAdapterEvent(kind: AuthAdapterEventKind.signedOut),
      );
      await Future<void>.delayed(Duration.zero);
      expect(barrier.active, isTrue);
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.bootstrapFailure,
      );

      // Restart sees the durable barrier, skips restoreSession, and retries cleanup.
      final restarted = await boot();
      expect(adapter.restoreCalls, 0);
      expect(barrier.active, isFalse);
      expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
      expect(await adapter.hasStoredSession(), isFalse);
      expect(
        restarted.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
      expect(await metadata.readReturningOwner(), isNotNull);
    });

    test('background revocation event engages durable barrier on deletion failure and survives concurrent signedOut', () async {
      final c = await boot();
      expect(
        await controller(c).signIn(email: email, password: fakePassword),
        isNull,
      );
      await controller(c).markLocalStoreInitialized();

      adapter.nextSignOutResult = failedDeletion;
      adapter.emitEvent(
        const AuthAdapterEvent(
          kind: AuthAdapterEventKind.sessionRevoked,
          failure: SessionRevokedFailure(),
        ),
      );
      adapter.emitEvent(
        const AuthAdapterEvent(kind: AuthAdapterEventKind.signedOut),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(barrier.active, isTrue);
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.bootstrapFailure,
      );
      expectClosed(c);

      // Retry cleanup via bootstrap clears barrier cleanly.
      await controller(c).bootstrap();
      expect(barrier.active, isFalse);
      expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
    });

    test('storage failure thrown during explicit refresh is never misclassified as offlineReturningOwner, while network failure preserves offline access', () async {
      final c = await boot();
      expect(
        await controller(c).signIn(email: email, password: fakePassword),
        isNull,
      );
      await controller(c).markLocalStoreInitialized();

      // Ordinary network error keeps returning owner offline access.
      adapter.nextRefreshException = const NetworkAuthFailure();
      expect(await controller(c).refreshSession(), isA<NetworkAuthFailure>());
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.offlineReturningOwner,
      );
      expect(c.read(activeOwnerIdentityProvider)?.userId, ownerId);

      // Storage failure must terminate session safely, never keep offline access.
      adapter.nextRefreshException = const AuthStorageFailure();
      expect(await controller(c).refreshSession(), isA<AuthStorageFailure>());
      expect(c.read(authControllerProvider).status, AuthStatus.sessionRevoked);
      expectClosed(c);
      expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
      expect(await metadata.readReturningOwner(), isNotNull);
    });

    test('file-backed SQLite ledger and pending outbox survive revocation cleanup failure, restart retry, and Owner A/B isolation', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      const ownerBId = 'f4546deb-345b-4ea1-bcaf-7d98879ef367';
      const emailB = 'ownerb@example.invalid';
      adapter.seedAccount(
        userId: ownerBId,
        email: emailB,
        password: fakePassword,
      );

      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m5b_fin03_iso_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      Future<ProviderContainer> bootFileBacked() async {
        final c = ProviderContainer(
          overrides: [
            secureKeyValueStoreProvider.overrideWithValue(store),
            authTerminationBarrierProvider.overrideWithValue(barrier),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            ownerDatabaseFactoryProvider.overrideWithValue(
              FileOwnerDatabaseFactory(tempDir),
            ),
          ],
        );
        addTearDown(() async {
          final db = c.read(ownerDatabaseProvider);
          c.dispose();
          if (db != null) await db.close();
        });
        await c.read(authControllerProvider.notifier).bootstrap();
        return c;
      }

      final c1 = await bootFileBacked();
      expect(
        await controller(c1).signIn(email: email, password: fakePassword),
        isNull,
      );
      await controller(c1).markLocalStoreInitialized();

      final dbA = c1.read(requiredOwnerDatabaseProvider);
      await c1
          .read(walletRepositoryProvider)
          .createWallet(
            const CreateWalletCommand(
              walletId: 'a1000000-0000-4000-8000-000000000009',
              operationId: 'a2000000-0000-4000-8000-000000000009',
              name: 'Dompet Revoke Barrier',
              type: 'bank',
              colorKey: 'indigo',
              iconKey: 'bank',
              initialBalance: 880000,
            ),
          );
      expect(
        await c1
            .read(financialQueryServiceProvider)
            .watchPendingSyncCount()
            .first,
        1,
      );

      // Explicit refresh revoked while secure storage deletion fails.
      adapter.nextRefreshResult = const AuthRefreshRevoked(
        SessionRevokedFailure(),
      );
      adapter.nextSignOutResult = failedDeletion;
      expect(
        await controller(c1).refreshSession(),
        isA<CredentialCleanupFailure>(),
      );
      expect(dbA.isClosed, isTrue);
      expect(barrier.active, isTrue);
      expectClosed(c1);

      // Restart retries cleanup and clears barrier cleanly.
      final c2 = await bootFileBacked();
      expect(barrier.active, isFalse);
      expect(
        c2.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );

      // Owner B signs in -> completely isolated empty ledger & 0 outbox.
      expect(
        await controller(c2).signIn(email: emailB, password: fakePassword),
        isNull,
      );
      expect(
        await c2.read(walletRepositoryProvider).watchWallets().first,
        isEmpty,
      );
      expect(
        await c2
            .read(financialQueryServiceProvider)
            .watchPendingSyncCount()
            .first,
        0,
      );
      await controller(c2).signOut();

      // Owner A signs back in -> ledger & pending outbox are completely intact.
      expect(
        await controller(c2).signIn(email: email, password: fakePassword),
        isNull,
      );
      final walletsA = await c2
          .read(walletRepositoryProvider)
          .watchWallets()
          .first;
      expect(walletsA, hasLength(1));
      expect(walletsA.single.name, 'Dompet Revoke Barrier');
      expect(walletsA.single.initialBalance, 880000);
      expect(
        await c2
            .read(financialQueryServiceProvider)
            .watchPendingSyncCount()
            .first,
        1,
      );
    });
  });

  group('M5B-FIN-01 & M5B-FIN-02: offline stale refresh & blackholed logout', () {
    test('AuthRefreshStale never revokes, clears, or leaves an active owner stuck in sessionRefreshPending', () async {
      final c = await boot();
      expect(
        await controller(c).signIn(email: email, password: fakePassword),
        isNull,
      );
      expect(c.read(authControllerProvider).status, AuthStatus.authenticated);

      adapter.nextRefreshResult = const AuthRefreshStale();
      expect(await controller(c).refreshSession(), isNull);
      expect(c.read(authControllerProvider).status, AuthStatus.authenticated);
      expect(c.read(activeOwnerIdentityProvider)?.userId, ownerId);
      expect(barrier.active, isFalse);

      // Also verify stale refresh from offlineReturningOwner restores
      // offlineReturningOwner (not sessionRefreshPending, not authenticated).
      adapter.nextRefreshResult = const AuthRefreshOffline(
        NetworkAuthFailure(),
      );
      expect(await controller(c).refreshSession(), isA<NetworkAuthFailure>());
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.offlineReturningOwner,
      );

      adapter.nextRefreshResult = const AuthRefreshStale();
      expect(await controller(c).refreshSession(), isNull);
      expect(
        c.read(authControllerProvider).status,
        AuthStatus.offlineReturningOwner,
      );
      expect(c.read(activeOwnerIdentityProvider)?.userId, ownerId);
      expect(barrier.active, isFalse);
    });

    test('blackholed /auth/v1/logout aborts at transport timeout, finishes local cleanup, ignores late server write, and fences deletion failure', () async {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() {
        HttpOverrides.global = previousOverrides;
      });

      final logoutArrived = Completer<void>();
      final releaseBlackhole = Completer<void>();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      String buildFakeJwt(String sub) {
        String b64(Map<String, Object> m) =>
            base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
        final exp =
            (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
        return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.'
            '${b64({'sub': sub, 'exp': exp, 'role': 'authenticated'})}.'
            'sig';
      }

      server.listen((req) async {
        if (req.uri.path.endsWith('/auth/v1/token')) {
          await req.drain<void>();
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'access_token': buildFakeJwt(ownerId),
              'token_type': 'bearer',
              'expires_in': 3600,
              'refresh_token': 'synthetic-rt-blackhole',
              'user': {
                'id': ownerId,
                'aud': 'authenticated',
                'email': email,
                'email_confirmed_at': '2026-12-12T00:00:00Z',
                'created_at': '2026-12-12T00:00:00Z',
              },
            }),
          );
          await req.response.close();
          return;
        }
        if (req.uri.path.endsWith('/auth/v1/logout')) {
          await req.drain<void>();
          if (!logoutArrived.isCompleted) {
            logoutArrived.complete();
          }
          // Hold open without writing headers/body to simulate blackholed TCP.
          await releaseBlackhole.future;
          try {
            req.response.statusCode = 204;
            await req.response.close();
          } on Object {
            // Expected: client forcibly closed socket on timeout.
          }
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      final url = Uri.parse('http://127.0.0.1:${server.port}');
      final config = SupabaseClientConfig(
        environment: CashFlowEnvironment.local,
        url: url,
        publishableKey: 'sb_publishable_A7jK5zQ8VvWy2Ro3mN6aX4b7Te9',
        authCallbackUri: cashFlowAuthCallbackUri,
      );
      final sessionKey = SecureSupabaseLocalStorage.sessionKeyForUrl(url);
      final realAdapter = SupabaseAuthAdapter.isolated(
        config: config,
        secureStore: store,
        callbackValidator: AuthCallbackValidator(
          hasPendingAuthContext: () => false,
        ),
        logoutTimeout: const Duration(milliseconds: 400),
      );
      addTearDown(realAdapter.dispose);

      final c = ProviderContainer(
        overrides: [
          secureKeyValueStoreProvider.overrideWithValue(store),
          authTerminationBarrierProvider.overrideWithValue(barrier),
          authAdapterOverrideProvider.overrideWithValue(realAdapter),
        ],
      );
      addTearDown(c.dispose);
      await c.read(authControllerProvider.notifier).bootstrap();

      expect(
        await c
            .read(authControllerProvider.notifier)
            .signIn(email: email, password: fakePassword),
        isNull,
      );
      expect(await store.read(sessionKey), isNotNull);

      final sw = Stopwatch()..start();
      final result = await c.read(authControllerProvider.notifier).signOut();
      sw.stop();

      expect(logoutArrived.isCompleted, isTrue);
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(350));
      expect(sw.elapsedMilliseconds, lessThan(2500));
      expect(result.localAccessBlocked, isTrue);
      expect(result.localCleared, isTrue);
      expect(result.remoteRevoked, isFalse);
      expect(result.remoteFailure, isA<NetworkAuthFailure>());
      expect(result.cleanupFailure, isNull);
      expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
      expect(c.read(authControllerProvider).remoteLogoutIncomplete, isTrue);
      expect(await store.read(sessionKey), isNull);
      expect(await metadata.readLifecycle(), isA<NoStoredAuthLifecycle>());
      expect(barrier.active, isFalse);

      // Release late server write AFTER timeout -> cannot affect client state.
      releaseBlackhole.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
      expect(await store.read(sessionKey), isNull);
    });
  });
}
