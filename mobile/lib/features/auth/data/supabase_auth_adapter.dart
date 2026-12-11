import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../../../core/config/supabase_config.dart';
import '../../../core/database/owner_identity.dart';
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
/// - Strict canonical UUID owner validation (`OwnerIdentity.parse`).
/// - Typed Indonesian [AuthFailure] mapping with zero token/password leakage.
final class SupabaseAuthAdapter implements AuthAdapter {
  SupabaseAuthAdapter._(
    this._client,
    this._localStorage,
    this._pkceStorage,
    this._callbackValidator,
    this._callbackUri,
    this._ownsClient,
  ) {
    _subscription = _client.auth.onAuthStateChange.listen(
      (authState) {
        final session = authState.session;
        if (authState.event == AuthChangeEvent.tokenRefreshed &&
            session != null &&
            _persistRefreshes) {
          // SDK session storage is disabled. Serialize approved refresh writes
          // with termination so no delayed write can resurrect a cleared session.
          unawaited(
            _enqueueSessionWrite(session).onError((Object _, StackTrace _) {
              if (!_eventController.isClosed && _persistRefreshes) {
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
  /// storage and strict PKCE callback filtering.
  static Future<SupabaseAuthAdapter> initializeAppClient({
    required SupabaseClientConfig config,
    required SecureKeyValueStore secureStore,
    required AuthCallbackValidator callbackValidator,
  }) async {
    final localStorage = SecureSupabaseLocalStorage(
      store: secureStore,
      persistSessionKey: SecureSupabaseLocalStorage.sessionKeyForUrl(
        config.url,
      ),
    );
    final pkceStorage = SecureGotrueAsyncStorage(store: secureStore);

    // The pinned SDK makes initialize idempotent. Supabase.instance asserts
    // before the first initialization in debug builds.
    final supabase = await Supabase.initialize(
      url: config.url.toString(),
      publishableKey: config.publishableKey,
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
    );
  }

  /// Creates an isolated [SupabaseAuthAdapter] backed by a dedicated
  /// [SupabaseClient] (used by real local Supabase + Mailpit integration tests
  /// without mutating the global `Supabase.instance` singleton).
  factory SupabaseAuthAdapter.isolated({
    required SupabaseClientConfig config,
    required SecureKeyValueStore secureStore,
    required AuthCallbackValidator callbackValidator,
  }) {
    final localStorage = SecureSupabaseLocalStorage(
      store: secureStore,
      persistSessionKey: SecureSupabaseLocalStorage.sessionKeyForUrl(
        config.url,
      ),
    );
    final pkceStorage = SecureGotrueAsyncStorage(store: secureStore);
    final client = SupabaseClient(
      config.url.toString(),
      config.publishableKey,
      authOptions: AuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        autoRefreshToken: false,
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
    );
  }

  final SupabaseClient _client;
  final SecureSupabaseLocalStorage _localStorage;
  final SecureGotrueAsyncStorage _pkceStorage;
  Future<void> _sessionWrites = Future<void>.value();
  bool _persistRefreshes = false;
  final AuthCallbackValidator _callbackValidator;
  final Uri _callbackUri;
  final bool _ownsClient;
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
    final current = _client.auth.currentSession;
    if (current != null) {
      final snapshot = _tryBuildSnapshot(current);
      if (snapshot == null) {
        await _clearLocalSessionSafe();
        return const AuthRestoreRevoked(SessionRevokedFailure());
      }
      if (!current.isExpired) {
        _persistRefreshes = true;
        return AuthRestoreAuthenticated(snapshot);
      }
      return _refreshOnRestore(cachedSnapshot: snapshot);
    }

    final rawPersisted = await _localStorage.accessToken();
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
      await _clearLocalSessionSafe();
      return const AuthRestoreNone();
    }

    final cachedSnapshot = _tryBuildSnapshot(parsed);
    if (cachedSnapshot == null) {
      await _clearLocalSessionSafe();
      return const AuthRestoreRevoked(SessionRevokedFailure());
    }

    try {
      final recovered = await _client.auth.recoverSession(rawPersisted);
      final session = recovered.session;
      if (session != null) {
        await _persistSessionSafe(session);
        final verifiedSnapshot = _tryBuildSnapshot(session);
        if (verifiedSnapshot != null) {
          return AuthRestoreAuthenticated(verifiedSnapshot);
        }
      }
      await _clearLocalSessionSafe();
      return const AuthRestoreRevoked(SessionRevokedFailure());
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      if (failure is NetworkAuthFailure) {
        return AuthRestoreNetworkOffline(cachedSession: cachedSnapshot);
      }
      await _clearLocalSessionSafe();
      return AuthRestoreRevoked(
        failure is SessionRevokedFailure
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
    };
  }

  @override
  Future<AuthSignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    try {
      final response = await _client.auth.signUp(
        email: normalizedEmail,
        password: password,
        emailRedirectTo: _callbackUri.toString(),
      );
      final session = response.session;
      if (session != null) {
        await _persistSessionSafe(session);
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
    try {
      final response = await _client.auth.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      final session = response.session;
      if (session == null) {
        throw const InvalidCredentialsFailure();
      }
      await _persistSessionSafe(session);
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
      await _persistSessionSafe(session);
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
      await _persistSessionSafe(session);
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
  Future<AuthRefreshResult> refreshSession() async {
    try {
      final response = await _client.auth.refreshSession();
      final session = response.session;
      if (session == null) {
        await _clearLocalSessionSafe();
        return const AuthRefreshRevoked(SessionRevokedFailure());
      }
      await _persistSessionSafe(session);
      return AuthRefreshSucceeded(_buildSnapshotOrThrow(session));
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      if (failure is NetworkAuthFailure) {
        return AuthRefreshOffline(failure);
      }
      await _clearLocalSessionSafe();
      return AuthRefreshRevoked(
        failure is SessionRevokedFailure
            ? failure
            : const SessionRevokedFailure(),
      );
    }
  }

  @override
  Future<AuthSignOutResult> signOut({bool global = false}) async {
    final scope = global ? SignOutScope.global : SignOutScope.local;
    final hadLiveSession = _client.auth.currentSession != null;
    AuthFailure? remoteFailure;
    var remoteRevoked = false;
    _persistRefreshes = false;
    await _sessionWrites;
    try {
      await _client.auth.signOut(scope: scope);
      remoteRevoked = hadLiveSession;
    } on Object catch (error) {
      remoteFailure = mapSupabaseAuthError(error);
    }

    final localCleared = await _clearLocalSessionSafe();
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
    try {
      final response = await _client.auth.getSessionFromUrl(uri);
      await _persistSessionSafe(response.session);
    } on Object catch (error) {
      throw mapSupabaseAuthError(error);
    }
  }

  Future<void> _persistSessionSafe(Session session) async {
    _persistRefreshes = true;
    try {
      await _enqueueSessionWrite(session);
    } on Object {
      _persistRefreshes = false;
      throw const AuthStorageFailure();
    }
  }

  Future<void> _enqueueSessionWrite(Session session) {
    final write = _sessionWrites.then((_) async {
      if (!_persistRefreshes || _client.auth.currentSession != session) return;
      await _localStorage.persistSession(jsonEncode(session.toJson()));
    });
    _sessionWrites = write.onError((Object _, StackTrace _) {});
    return write;
  }

  Future<bool> _clearLocalSessionSafe() async {
    _persistRefreshes = false;
    await _sessionWrites;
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
    return sessionCleared && pkceCleared && _client.auth.currentSession == null;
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
    await _subscription?.cancel();
    await _eventController.close();
    if (_ownsClient) {
      await _client.dispose();
    }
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
