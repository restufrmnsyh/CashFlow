import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../../../core/config/supabase_config.dart';
import '../../../core/database/owner_identity.dart';
import '../../synchronization/data/supabase_sync_push_transport.dart';
import '../domain/auth_adapter.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_models.dart';
import '../domain/auth_validators.dart';
import 'secure_auth_storage.dart';

/// Adapter used when build-time Supabase configuration is missing or invalid.
final class UnconfiguredAuthAdapter implements AuthAdapter {
  UnconfiguredAuthAdapter(this.message);

  final String message;

  @override
  Stream<AuthAdapterEvent> get events => const Stream<AuthAdapterEvent>.empty();

  Never _fail() => throw AuthConfigurationFailure(message);

  @override
  Future<AuthRestoreResult> restoreSession() async => const AuthRestoreNone();

  @override
  Future<bool> hasStoredSession() async => false;

  @override
  Future<AuthSignUpResult> signUp({
    required String email,
    required String password,
  }) async => _fail();

  @override
  Future<AuthSessionSnapshot> signInWithPassword({
    required String email,
    required String password,
  }) async => _fail();

  @override
  Future<AuthSessionSnapshot> verifySignUpOtp({
    required String email,
    required String token,
  }) async => _fail();

  @override
  Future<void> resendSignUpOtp({required String email}) async => _fail();

  @override
  Future<void> requestPasswordRecovery({required String email}) async =>
      _fail();

  @override
  Future<AuthSessionSnapshot> verifyRecoveryOtp({
    required String email,
    required String token,
  }) async => _fail();

  @override
  Future<void> updatePassword({required String newPassword}) async => _fail();

  @override
  Future<void> requestReauthentication() async => _fail();

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? nonce,
  }) async => _fail();

  @override
  Future<CloudFootprintProbeResult> probeRemoteCloudFootprint({
    required OwnerIdentity expectedOwner,
  }) async => CloudFootprintCheckFailed(AuthConfigurationFailure(message));

  @override
  Future<AuthRefreshResult> refreshSession() async =>
      AuthRefreshRevoked(AuthConfigurationFailure(message));

  @override
  Future<AuthSignOutResult> signOut({bool global = false}) async =>
      const AuthSignOutResult(localCleared: true, remoteRevoked: true);

  @override
  Future<void> handleCallbackUri(Uri uri) async => _fail();

  @override
  Future<void> dispose() async {}
}

/// Real Supabase Authentication adapter wrapping `supabase_flutter` / `gotrue`.
///
/// Enforces:
/// - Public publishable key only (`Supabase.initialize` / `SupabaseClient`).
/// - PKCE flow and strict callback URI validation.
/// - Encrypted [SecureSupabaseLocalStorage] and [SecureGotrueAsyncStorage].
/// - Monotonic session generation guards across all async boundaries so late
///   refresh responses/errors cannot resurrect credentials or disturb newer
///   owner sessions (`M5B-FIN-01`).
/// - Transport-level bounded remote logout cancellation via
///   [_BoundedLogoutHttpClient] so blackholed mobile networks cannot stall
///   local logout cleanup indefinitely (`M5B-FIN-02`).
/// - Strict canonical UUID owner validation (`OwnerIdentity.parse`).
/// - Typed Indonesian [AuthFailure] mapping with zero token/password leakage.
final class SupabaseAuthAdapter implements AuthAdapter, SyncAccessTokenSource {
  /// Default upper bound for remote GoTrue `/auth/v1/logout` revocation before
  /// forcibly closing the ephemeral transport socket and finishing local cleanup.
  static const Duration defaultLogoutTimeout = Duration(seconds: 5);

  SupabaseAuthAdapter._(
    this._client,
    this._localStorage,
    this._pkceStorage,
    this._callbackValidator,
    this._callbackUri,
    this._ownsClient,
    this._ownedHttpClient,
  ) {
    _subscription = _client.auth.onAuthStateChange.listen(
      (authState) {
        final session = authState.session;
        if (authState.event == AuthChangeEvent.tokenRefreshed &&
            session != null &&
            _persistRefreshes &&
            identical(_client.auth.currentSession, session)) {
          final expectedGeneration = _sessionGeneration;
          // SDK session storage is disabled. Serialize approved refresh writes
          // with generation and termination checks so no delayed write can
          // resurrect a cleared session or overwrite a newer owner's session.
          unawaited(
            _enqueueSessionWrite(
              session,
              expectedGeneration: expectedGeneration,
            ).onError((Object _, StackTrace _) {
              if (!_eventController.isClosed &&
                  _persistRefreshes &&
                  _sessionGeneration == expectedGeneration) {
                _eventController.add(
                  const AuthAdapterEvent(
                    kind: AuthAdapterEventKind.sessionRevoked,
                    failure: AuthStorageFailure(),
                  ),
                );
              }
            }),
          );
        }
        final mapped = _mapAuthStateEvent(authState);
        if (mapped != null && !_eventController.isClosed) {
          _eventController.add(mapped);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        final failure = mapSupabaseAuthError(error);
        if (!_eventController.isClosed && failure is SessionRevokedFailure) {
          _eventController.add(
            AuthAdapterEvent(
              kind: AuthAdapterEventKind.sessionRevoked,
              failure: failure,
            ),
          );
        }
      },
    );
  }

  /// Initializes the global Flutter `Supabase` singleton cleanly with encrypted
  /// storage, bounded logout HTTP transport, and strict PKCE callback filtering.
  static Future<SupabaseAuthAdapter> initializeAppClient({
    required SupabaseClientConfig config,
    required SecureKeyValueStore secureStore,
    required AuthCallbackValidator callbackValidator,
    Duration logoutTimeout = defaultLogoutTimeout,
  }) async {
    final localStorage = SecureSupabaseLocalStorage(
      store: secureStore,
      persistSessionKey: SecureSupabaseLocalStorage.sessionKeyForUrl(
        config.url,
      ),
    );
    final pkceStorage = SecureGotrueAsyncStorage(
      store: secureStore,
      keyNamespace: authStorageNamespaceForConfig(SupabaseConfigReady(config)),
    );
    final httpClient = _BoundedLogoutHttpClient(logoutTimeout: logoutTimeout);

    // The pinned SDK makes initialize idempotent. Supabase.instance asserts
    // before the first initialization in debug builds.
    final supabase = await Supabase.initialize(
      url: config.url.toString(),
      publishableKey: config.publishableKey,
      httpClient: httpClient,
      debug: false,
      authOptions: FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        autoRefreshToken: true,
        persistSession: false,
        pkceAsyncStorage: pkceStorage,
        detectSessionInUri: true,
        detectSessionInUriPredicate: callbackValidator.isAllowedCallback,
      ),
    );

    return SupabaseAuthAdapter._(
      supabase.client,
      localStorage,
      pkceStorage,
      callbackValidator,
      config.authCallbackUri,
      false,
      null,
    );
  }

  /// Creates an isolated [SupabaseAuthAdapter] backed by a dedicated
  /// [SupabaseClient] (used by real local Supabase + Mailpit integration tests
  /// without mutating the global `Supabase.instance` singleton).
  factory SupabaseAuthAdapter.isolated({
    required SupabaseClientConfig config,
    required SecureKeyValueStore secureStore,
    required AuthCallbackValidator callbackValidator,
    Duration logoutTimeout = defaultLogoutTimeout,
    bool autoRefreshToken = false,
  }) {
    final localStorage = SecureSupabaseLocalStorage(
      store: secureStore,
      persistSessionKey: SecureSupabaseLocalStorage.sessionKeyForUrl(
        config.url,
      ),
    );
    final pkceStorage = SecureGotrueAsyncStorage(
      store: secureStore,
      keyNamespace: authStorageNamespaceForConfig(SupabaseConfigReady(config)),
    );
    final httpClient = _BoundedLogoutHttpClient(logoutTimeout: logoutTimeout);
    final client = SupabaseClient(
      config.url.toString(),
      config.publishableKey,
      httpClient: httpClient,
      authOptions: AuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        autoRefreshToken: autoRefreshToken,
        pkceAsyncStorage: pkceStorage,
      ),
    );
    return SupabaseAuthAdapter._(
      client,
      localStorage,
      pkceStorage,
      callbackValidator,
      config.authCallbackUri,
      true,
      httpClient,
    );
  }

  final SupabaseClient _client;
  final SecureSupabaseLocalStorage _localStorage;
  final SecureGotrueAsyncStorage _pkceStorage;
  Future<void> _sessionWrites = Future<void>.value();
  bool _persistRefreshes = false;
  int _sessionGeneration = 0;
  final AuthCallbackValidator _callbackValidator;
  final Uri _callbackUri;
  final bool _ownsClient;
  final http.Client? _ownedHttpClient;
  final StreamController<AuthAdapterEvent> _eventController =
      StreamController<AuthAdapterEvent>.broadcast();
  StreamSubscription<AuthState>? _subscription;

  @override
  Stream<AuthAdapterEvent> get events => _eventController.stream;

  @override
  Future<bool> hasStoredSession() async =>
      _client.auth.currentSession != null ||
      await _localStorage.accessToken() != null;

  @override
  Future<AuthRestoreResult> restoreSession() async {
    final expectedGeneration = _sessionGeneration;
    final current = _client.auth.currentSession;
    if (current != null) {
      final snapshot = _tryBuildSnapshot(current);
      if (snapshot == null) {
        await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
        return const AuthRestoreRevoked(SessionRevokedFailure());
      }
      if (!current.isExpired) {
        if (expectedGeneration != _sessionGeneration ||
            !identical(_client.auth.currentSession, current)) {
          return const AuthRestoreNone();
        }
        _persistRefreshes = true;
        return AuthRestoreAuthenticated(snapshot);
      }
      return _refreshOnRestore(cachedSnapshot: snapshot);
    }

    final rawPersisted = await _localStorage.accessToken();
    if (expectedGeneration != _sessionGeneration) {
      return const AuthRestoreNone();
    }
    if (rawPersisted == null || rawPersisted.isEmpty) {
      return const AuthRestoreNone();
    }

    Session? parsed;
    try {
      final decoded = jsonDecode(rawPersisted);
      if (decoded is Map<String, dynamic>) {
        parsed = Session.fromJson(decoded);
      }
    } on Object {
      parsed = null;
    }

    if (parsed == null) {
      await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
      return const AuthRestoreNone();
    }

    final cachedSnapshot = _tryBuildSnapshot(parsed);
    if (cachedSnapshot == null) {
      await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
      return const AuthRestoreRevoked(SessionRevokedFailure());
    }

    try {
      final recovered = await _client.auth.recoverSession(rawPersisted);
      final session = recovered.session;
      if (expectedGeneration != _sessionGeneration) {
        return const AuthRestoreNone();
      }
      if (session != null && identical(_client.auth.currentSession, session)) {
        await _persistSessionSafe(
          session,
          expectedGeneration: expectedGeneration,
        );
        if (expectedGeneration != _sessionGeneration ||
            !identical(_client.auth.currentSession, session)) {
          return const AuthRestoreNone();
        }
        final verifiedSnapshot = _tryBuildSnapshot(session);
        if (verifiedSnapshot != null) {
          return AuthRestoreAuthenticated(verifiedSnapshot);
        }
      }
      await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
      return const AuthRestoreRevoked(SessionRevokedFailure());
    } on Object catch (error) {
      if (expectedGeneration != _sessionGeneration) {
        return const AuthRestoreNone();
      }
      final failure = mapSupabaseAuthError(error);
      if (failure is NetworkAuthFailure) {
        return AuthRestoreNetworkOffline(cachedSession: cachedSnapshot);
      }
      await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
      return AuthRestoreRevoked(
        failure is SessionRevokedFailure || failure is AuthStorageFailure
            ? failure
            : const SessionRevokedFailure(),
      );
    }
  }

  Future<AuthRestoreResult> _refreshOnRestore({
    required AuthSessionSnapshot cachedSnapshot,
  }) async {
    final result = await refreshSession();
    return switch (result) {
      AuthRefreshSucceeded(:final session) => AuthRestoreAuthenticated(session),
      AuthRefreshOffline() => AuthRestoreNetworkOffline(
        cachedSession: cachedSnapshot,
      ),
      AuthRefreshRevoked(:final failure) => AuthRestoreRevoked(failure),
      AuthRefreshStale() => const AuthRestoreNone(),
    };
  }

  @override
  Future<AuthSignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    final opGeneration = ++_sessionGeneration;
    try {
      final response = await _client.auth.signUp(
        email: normalizedEmail,
        password: password,
        emailRedirectTo: _callbackUri.toString(),
      );
      final session = response.session;
      if (session != null) {
        if (opGeneration != _sessionGeneration ||
            !identical(_client.auth.currentSession, session)) {
          throw const SessionRevokedFailure();
        }
        await _persistSessionSafe(session, expectedGeneration: opGeneration);
        final snapshot = _buildSnapshotOrThrow(session);
        return AuthSignUpResult(
          email: normalizedEmail,
          requiresEmailVerification: false,
          session: snapshot,
        );
      }
      // Note: When confirm email is enabled, Supabase returns user with null
      // session for new signups AND an obfuscated user (empty identities) for
      // already-registered emails. Both transition cleanly to email verification
      // without leaking whether the email already exists.
      return AuthSignUpResult(
        email: normalizedEmail,
        requiresEmailVerification: true,
      );
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<AuthSessionSnapshot> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    final opGeneration = ++_sessionGeneration;
    try {
      final response = await _client.auth.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      final session = response.session;
      if (session == null) {
        throw const InvalidCredentialsFailure();
      }
      if (opGeneration != _sessionGeneration ||
          !identical(_client.auth.currentSession, session)) {
        throw const SessionRevokedFailure();
      }
      await _persistSessionSafe(session, expectedGeneration: opGeneration);
      return _buildSnapshotOrThrow(session);
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<AuthSessionSnapshot> verifySignUpOtp({
    required String email,
    required String token,
  }) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    final cleanedToken = AuthValidators.sanitizeOtp(token);
    final opGeneration = ++_sessionGeneration;
    try {
      final response = await _client.auth.verifyOTP(
        email: normalizedEmail,
        token: cleanedToken,
        type: OtpType.signup,
      );
      final session = response.session;
      if (session == null) {
        throw const InvalidOrExpiredOtpFailure();
      }
      if (opGeneration != _sessionGeneration ||
          !identical(_client.auth.currentSession, session)) {
        throw const SessionRevokedFailure();
      }
      await _persistSessionSafe(session, expectedGeneration: opGeneration);
      return _buildSnapshotOrThrow(session);
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<void> resendSignUpOtp({required String email}) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    try {
      await _client.auth.resend(
        email: normalizedEmail,
        type: OtpType.signup,
        emailRedirectTo: _callbackUri.toString(),
      );
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<void> requestPasswordRecovery({required String email}) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    try {
      await _client.auth.resetPasswordForEmail(
        normalizedEmail,
        redirectTo: _callbackUri.toString(),
      );
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<AuthSessionSnapshot> verifyRecoveryOtp({
    required String email,
    required String token,
  }) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    final cleanedToken = AuthValidators.sanitizeOtp(token);
    final opGeneration = ++_sessionGeneration;
    try {
      final response = await _client.auth.verifyOTP(
        email: normalizedEmail,
        token: cleanedToken,
        type: OtpType.recovery,
      );
      final session = response.session;
      if (session == null) {
        throw const InvalidOrExpiredOtpFailure();
      }
      if (opGeneration != _sessionGeneration ||
          !identical(_client.auth.currentSession, session)) {
        throw const SessionRevokedFailure();
      }
      await _persistSessionSafe(session, expectedGeneration: opGeneration);
      return _buildSnapshotOrThrow(session, isRecoverySession: true);
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<void> requestReauthentication() async {
    final expectedGeneration = _sessionGeneration;
    if (_client.auth.currentSession == null) {
      throw const SessionRevokedFailure();
    }
    try {
      await _client.auth.reauthenticate();
      if (expectedGeneration != _sessionGeneration ||
          _client.auth.currentSession == null) {
        throw const SessionRevokedFailure();
      }
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? nonce,
  }) async {
    final expectedGeneration = _sessionGeneration;
    if (_client.auth.currentSession == null) {
      throw const SessionRevokedFailure();
    }
    try {
      // Provider-supported password update: sends `current_password` and
      // optional reauthentication `nonce` without calling `signInWithPassword`
      // or bypassing Secure Password Change policy.
      final trimmedNonce = nonce?.trim();
      await _client.auth.updateUser(
        UserAttributes(
          password: newPassword,
          currentPassword: currentPassword.isEmpty ? null : currentPassword,
          nonce: (trimmedNonce == null || trimmedNonce.isEmpty)
              ? null
              : trimmedNonce,
        ),
      );
      if (expectedGeneration != _sessionGeneration ||
          _client.auth.currentSession == null) {
        throw const SessionRevokedFailure();
      }
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  static const List<({String table, String column})> _cloudFootprintChecks = [
    (table: 'profiles', column: 'id'),
    (table: 'wallets', column: 'id'),
    (table: 'categories', column: 'id'),
    (table: 'transactions', column: 'id'),
    (table: 'transfers', column: 'id'),
    (table: 'budgets', column: 'id'),
    (table: 'safe_to_spend_configs', column: 'id'),
    (table: 'safe_to_spend_wallets', column: 'wallet_id'),
    (table: 'sync_changes', column: 'seq'),
    (table: 'sync_operation_receipts', column: 'operation_id'),
  ];

  @override
  Future<CloudFootprintProbeResult> probeRemoteCloudFootprint({
    required OwnerIdentity expectedOwner,
  }) async {
    final expectedGeneration = _sessionGeneration;
    final current = _client.auth.currentSession;
    if (current == null || current.user.id != expectedOwner.userId) {
      return const CloudFootprintCheckFailed(SessionRevokedFailure());
    }
    try {
      final detectedTables = <String>[];
      // Check all domain tables (including tombstones — intentionally NO
      // deleted_at IS NULL filter) plus sync journal and operation receipts.
      for (final check in _cloudFootprintChecks) {
        if (expectedGeneration != _sessionGeneration ||
            _client.auth.currentSession?.user.id != expectedOwner.userId) {
          return const CloudFootprintCheckFailed(SessionRevokedFailure());
        }
        final rows = await _client
            .from(check.table)
            .select(check.column)
            .eq('user_id', expectedOwner.userId)
            .limit(1);
        if (rows.isNotEmpty) {
          detectedTables.add(check.table);
        }
      }

      // Check sync_counters for any committed sequence > 0.
      if (expectedGeneration != _sessionGeneration ||
          _client.auth.currentSession?.user.id != expectedOwner.userId) {
        return const CloudFootprintCheckFailed(SessionRevokedFailure());
      }
      final counterRows = await _client
          .from('sync_counters')
          .select('last_seq')
          .eq('user_id', expectedOwner.userId)
          .gt('last_seq', 0)
          .limit(1);
      if (counterRows.isNotEmpty) {
        detectedTables.add('sync_counters');
      }

      if (expectedGeneration != _sessionGeneration ||
          _client.auth.currentSession?.user.id != expectedOwner.userId) {
        return const CloudFootprintCheckFailed(SessionRevokedFailure());
      }
      if (detectedTables.isNotEmpty) {
        return CloudFootprintHasRemoteHistory(
          List<String>.unmodifiable(detectedTables),
        );
      }
      return const CloudFootprintEmpty();
    } on Object catch (error) {
      return CloudFootprintCheckFailed(mapSupabaseAuthError(error));
    }
  }

  @override
  OwnerAccessTokenSnapshot? readActiveAccessTokenForOwner(
    OwnerIdentity expectedOwner,
  ) {
    final session = _client.auth.currentSession;
    if (session == null ||
        !_persistRefreshes ||
        session.user.id != expectedOwner.userId ||
        session.accessToken.isEmpty) {
      return null;
    }
    return OwnerAccessTokenSnapshot(
      owner: expectedOwner,
      accessToken: session.accessToken,
      sessionGeneration: _sessionGeneration,
    );
  }

  @override
  Future<AuthRefreshResult> refreshSession() async {
    final expectedGeneration = _sessionGeneration;
    final initialSession = _client.auth.currentSession;
    if (initialSession == null) {
      return const AuthRefreshRevoked(SessionRevokedFailure());
    }
    try {
      final response = await _client.auth.refreshSession();
      final session = response.session;

      // M5B-FIN-01: GoTrue 2.27.3 skips `_saveSession` when `_sessionVersion`
      // changed during an in-flight refresh (e.g., concurrent signOut or
      // account switch), yet still returns the parsed `AuthResponse`. Guard
      // with BOTH monotonic generation AND `identical(currentSession, session)`
      // so stale responses never re-enable persistence or claim success.
      if (expectedGeneration != _sessionGeneration) {
        return const AuthRefreshStale();
      }
      if (session == null) {
        await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
        return const AuthRefreshRevoked(SessionRevokedFailure());
      }
      if (!identical(_client.auth.currentSession, session)) {
        return const AuthRefreshStale();
      }

      await _persistSessionSafe(
        session,
        expectedGeneration: expectedGeneration,
      );
      if (expectedGeneration != _sessionGeneration ||
          !identical(_client.auth.currentSession, session)) {
        return const AuthRefreshStale();
      }
      return AuthRefreshSucceeded(_buildSnapshotOrThrow(session));
    } on Object catch (error) {
      // A delayed error from a superseded session must never clear or revoke
      // a newer owner's session.
      if (expectedGeneration != _sessionGeneration) {
        return const AuthRefreshStale();
      }
      final failure = mapSupabaseAuthError(error);
      if (failure is NetworkAuthFailure) {
        return AuthRefreshOffline(failure);
      }
      await _clearLocalSessionSafe(expectedGeneration: expectedGeneration);
      return AuthRefreshRevoked(
        failure is SessionRevokedFailure || failure is AuthStorageFailure
            ? failure
            : const SessionRevokedFailure(),
      );
    }
  }

  @override
  Future<AuthSignOutResult> signOut({bool global = false}) async {
    final scope = global ? SignOutScope.global : SignOutScope.local;
    final signOutGeneration = ++_sessionGeneration;
    final hadLiveSession = _client.auth.currentSession != null;
    AuthFailure? remoteFailure;
    var remoteRevoked = false;
    _persistRefreshes = false;
    await _sessionWrites;
    try {
      // GoTrue 2.27.3 synchronously clears `_currentSession`, deletes the PKCE
      // verifier, and notifies subscribers BEFORE posting `/auth/v1/logout`.
      // `_BoundedLogoutHttpClient` enforces transport-level socket cancellation
      // at `logoutTimeout` (default 5s) so blackholed networks never hang.
      await _client.auth.signOut(scope: scope);
      remoteRevoked = hadLiveSession;
    } on Object catch (error) {
      remoteFailure = mapSupabaseAuthError(error);
    }

    final localCleared = await _clearLocalSessionSafe(
      expectedGeneration: signOutGeneration,
    );
    return AuthSignOutResult(
      localCleared: localCleared,
      remoteRevoked: remoteRevoked,
      remoteFailure: remoteFailure,
      cleanupFailure: localCleared ? null : const CredentialCleanupFailure(),
    );
  }

  @override
  Future<void> handleCallbackUri(Uri uri) async {
    if (!_callbackValidator.isAllowedCallback(uri)) {
      throw const CallbackRejectedFailure();
    }
    final opGeneration = ++_sessionGeneration;
    try {
      final response = await _client.auth.getSessionFromUrl(uri);
      if (opGeneration != _sessionGeneration ||
          !identical(_client.auth.currentSession, response.session)) {
        throw const SessionRevokedFailure();
      }
      await _persistSessionSafe(
        response.session,
        expectedGeneration: opGeneration,
      );
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  Future<void> _persistSessionSafe(
    Session session, {
    required int expectedGeneration,
  }) async {
    if (_sessionGeneration != expectedGeneration ||
        !identical(_client.auth.currentSession, session)) {
      return;
    }
    _persistRefreshes = true;
    try {
      await _enqueueSessionWrite(
        session,
        expectedGeneration: expectedGeneration,
      );
    } on Object {
      if (_sessionGeneration == expectedGeneration) {
        _persistRefreshes = false;
      }
      throw const AuthStorageFailure();
    }
  }

  Future<void> _enqueueSessionWrite(
    Session session, {
    required int expectedGeneration,
  }) {
    final write = _sessionWrites.then((_) async {
      if (!_persistRefreshes ||
          _sessionGeneration != expectedGeneration ||
          !identical(_client.auth.currentSession, session)) {
        return;
      }
      await _localStorage.persistSession(jsonEncode(session.toJson()));
    });
    _sessionWrites = write.onError((Object _, StackTrace _) {});
    return write;
  }

  Future<bool> _clearLocalSessionSafe({required int expectedGeneration}) async {
    if (_sessionGeneration != expectedGeneration) {
      return false;
    }
    _persistRefreshes = false;
    await _sessionWrites;
    if (_sessionGeneration != expectedGeneration) {
      return false;
    }
    var sessionCleared = false;
    var pkceCleared = false;
    try {
      await _localStorage.removePersistedSession();
      sessionCleared = await _localStorage.accessToken() == null;
    } on Object {
      // Leave the durable controller barrier active until retry succeeds.
    }
    try {
      pkceCleared = await _pkceStorage.clearVerifier();
    } on Object {
      // Verify both records independently even if deleting one fails.
    }
    return sessionCleared &&
        pkceCleared &&
        _client.auth.currentSession == null &&
        _sessionGeneration == expectedGeneration;
  }

  AuthAdapterEvent? _mapAuthStateEvent(AuthState authState) {
    final session = authState.session;
    final snapshot = session == null
        ? null
        : _tryBuildSnapshot(
            session,
            isRecoverySession:
                authState.event == AuthChangeEvent.passwordRecovery,
          );
    if (session != null && snapshot == null) {
      return const AuthAdapterEvent(
        kind: AuthAdapterEventKind.sessionRevoked,
        failure: SessionRevokedFailure(),
      );
    }
    return switch (authState.event) {
      AuthChangeEvent.initialSession => AuthAdapterEvent(
        kind: AuthAdapterEventKind.initialSession,
        session: snapshot,
      ),
      AuthChangeEvent.signedIn => AuthAdapterEvent(
        kind: AuthAdapterEventKind.signedIn,
        session: snapshot,
      ),
      AuthChangeEvent.tokenRefreshed => AuthAdapterEvent(
        kind: AuthAdapterEventKind.tokenRefreshed,
        session: snapshot,
      ),
      AuthChangeEvent.passwordRecovery => AuthAdapterEvent(
        kind: AuthAdapterEventKind.passwordRecovery,
        session: snapshot,
      ),
      AuthChangeEvent.userUpdated => AuthAdapterEvent(
        kind: AuthAdapterEventKind.userUpdated,
        session: snapshot,
      ),
      AuthChangeEvent.signedOut => const AuthAdapterEvent(
        kind: AuthAdapterEventKind.signedOut,
      ),
      AuthChangeEvent.mfaChallengeVerified => null,
      // ignore: deprecated_member_use
      AuthChangeEvent.userDeleted => const AuthAdapterEvent(
        kind: AuthAdapterEventKind.sessionRevoked,
        failure: SessionRevokedFailure(),
      ),
    };
  }

  AuthSessionSnapshot? _tryBuildSnapshot(
    Session session, {
    bool isRecoverySession = false,
  }) {
    try {
      return _buildSnapshotOrThrow(
        session,
        isRecoverySession: isRecoverySession,
      );
    } on Object {
      return null;
    }
  }

  AuthSessionSnapshot _buildSnapshotOrThrow(
    Session session, {
    bool isRecoverySession = false,
  }) {
    final owner = OwnerIdentity.parse(session.user.id);
    final email = AuthValidators.normalizeEmail(session.user.email ?? '');
    final expiresAt = session.expiresAt != null
        ? DateTime.fromMillisecondsSinceEpoch(
            session.expiresAt! * 1000,
            isUtc: true,
          )
        : null;
    final lastSignIn = session.user.lastSignInAt != null
        ? DateTime.tryParse(session.user.lastSignInAt!)?.toUtc()
        : null;
    return AuthSessionSnapshot(
      user: AuthUser(
        owner: owner,
        email: email,
        emailConfirmed: session.user.emailConfirmedAt != null,
        lastSignInAtUtc: lastSignIn,
      ),
      expiresAtUtc: expiresAt,
      isRecoverySession: isRecoverySession,
    );
  }

  @override
  Future<void> dispose() async {
    ++_sessionGeneration;
    _persistRefreshes = false;
    await _subscription?.cancel();
    await _eventController.close();
    if (_ownsClient) {
      await _client.dispose();
      _ownedHttpClient?.close();
    }
  }
}

/// Custom [http.BaseClient] that delegates normal Supabase requests to a shared
/// [IOClient], while executing GoTrue `POST .../auth/v1/logout` on an isolated
/// ephemeral [HttpClient] with hard transport-level cancellation at
/// [logoutTimeout] (`rawClient.close(force: true)`).
///
/// Unlike Dart's `Future.timeout`, forcing the ephemeral `dart:io` [HttpClient]
/// closed physically aborts the underlying TCP socket so blackholed requests
/// terminate immediately and late responses cannot arrive after timeout.
final class _BoundedLogoutHttpClient extends http.BaseClient {
  _BoundedLogoutHttpClient({required this.logoutTimeout, http.Client? delegate})
    : _delegate = delegate ?? IOClient();

  final Duration logoutTimeout;
  final http.Client _delegate;

  bool _isLogoutRequest(http.BaseRequest request) =>
      request.method.toUpperCase() == 'POST' &&
      request.url.path.endsWith('/auth/v1/logout');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (!_isLogoutRequest(request)) {
      return _delegate.send(request);
    }
    return _sendBoundedLogout(request);
  }

  Future<http.StreamedResponse> _sendBoundedLogout(
    http.BaseRequest request,
  ) async {
    final rawClient = HttpClient()..connectionTimeout = logoutTimeout;
    final ephemeralClient = IOClient(rawClient);
    var timedOut = false;
    final timer = Timer(logoutTimeout, () {
      timedOut = true;
      rawClient.close(force: true);
    });
    try {
      final response = await ephemeralClient.send(request);
      final bodyBytes = await response.stream.toBytes();
      timer.cancel();
      rawClient.close(force: true);
      return http.StreamedResponse(
        Stream<List<int>>.value(bodyBytes),
        response.statusCode,
        contentLength: bodyBytes.length,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } on Object {
      timer.cancel();
      rawClient.close(force: true);
      if (timedOut) {
        throw TimeoutException(
          'Remote logout timed out after ${logoutTimeout.inMilliseconds}ms.',
          logoutTimeout,
        );
      }
      rethrow;
    }
  }

  @override
  void close() {
    _delegate.close();
    super.close();
  }
}

/// Maps Supabase/GoTrue/network exceptions to safe typed [AuthFailure] values.
AuthFailure mapSupabaseAuthError(Object error) {
  if (error is AuthFailure) return error;

  if (error is AuthRetryableFetchException ||
      error is SocketException ||
      error is HandshakeException ||
      error is HttpException ||
      error is TimeoutException ||
      error.runtimeType.toString().contains('ClientException')) {
    return const NetworkAuthFailure();
  }

  if (error is AuthSessionMissingException) {
    return const SessionRevokedFailure();
  }

  if (error is AuthPKCEGrantCodeExchangeError) {
    return const CallbackRejectedFailure();
  }

  if (error is PostgrestException) {
    final code = (error.code ?? '').trim().toUpperCase();
    if (code == 'PGRST301' || code == 'PGRST302' || code == '42501') {
      return const SessionRevokedFailure();
    }
    return const NetworkAuthFailure(
      'Tidak dapat memverifikasi data akun di server saat ini. Coba lagi saat koneksi tersedia.',
    );
  }

  if (error is AuthException) {
    final code = (error.code ?? '').trim().toLowerCase();
    final msg = error.message.trim().toLowerCase();
    final status = int.tryParse(error.statusCode ?? '');

    if (status == 429 ||
        code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        msg.contains('rate limit') ||
        msg.contains('for security purposes, you can only request this')) {
      return const RateLimitFailure();
    }

    if (code == 'reauthentication_needed' ||
        (msg.contains('reauthentication') &&
            !msg.contains('not valid') &&
            !msg.contains('invalid') &&
            !msg.contains('expired'))) {
      return const ReauthenticationRequiredFailure();
    }

    if (code == 'reauthentication_not_valid' ||
        (msg.contains('reauthentication') &&
            (msg.contains('not valid') ||
                msg.contains('invalid') ||
                msg.contains('expired')))) {
      return const InvalidOrExpiredOtpFailure(
        'Kode verifikasi reautentikasi tidak valid atau sudah kedaluwarsa. Minta kode baru.',
      );
    }

    if (code == 'current_password_mismatch' ||
        msg.contains('current password') &&
            (msg.contains('incorrect') ||
                msg.contains('invalid') ||
                msg.contains('mismatch') ||
                msg.contains('required'))) {
      return const CurrentPasswordIncorrectFailure();
    }

    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return const EmailNotConfirmedFailure();
    }

    if (code == 'invalid_credentials' ||
        msg.contains('invalid login credentials')) {
      return const InvalidCredentialsFailure();
    }

    if (code == 'otp_expired' ||
        code == 'otp_disabled' ||
        msg.contains('token has expired') ||
        msg.contains('invalid token') ||
        msg.contains('otp')) {
      return const InvalidOrExpiredOtpFailure();
    }

    if (code == 'same_password' ||
        code == 'weak_password' ||
        msg.contains('different from the old password') ||
        msg.contains('password should be at least')) {
      return const PasswordPolicyFailure();
    }

    if (code == 'refresh_token_not_found' ||
        code == 'refresh_token_already_used' ||
        code == 'session_not_found' ||
        code == 'session_expired' ||
        code == 'user_banned' ||
        code == 'bad_jwt' ||
        msg.contains('invalid refresh token') ||
        msg.contains('refresh token not found') ||
        msg.contains('session from session_id claim') ||
        status == 401 ||
        status == 403) {
      return const SessionRevokedFailure();
    }

    if (status != null && status >= 500) {
      return const NetworkAuthFailure();
    }
  }

  return const AuthUnknownFailure();
}
