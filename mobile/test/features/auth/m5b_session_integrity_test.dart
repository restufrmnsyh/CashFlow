import 'dart:convert';

import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/data/supabase_auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';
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
}
