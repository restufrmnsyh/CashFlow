import 'package:flutter/foundation.dart';

import '../../../core/database/owner_identity.dart';
import 'auth_failure.dart';
import 'auth_models.dart';

/// Typed event emitted asynchronously by the underlying auth provider.
enum AuthAdapterEventKind {
  initialSession,
  signedIn,
  tokenRefreshed,
  passwordRecovery,
  userUpdated,
  signedOut,
  sessionRevoked,
}

@immutable
final class AuthAdapterEvent {
  const AuthAdapterEvent({required this.kind, this.session, this.failure});

  final AuthAdapterEventKind kind;
  final AuthSessionSnapshot? session;
  final AuthFailure? failure;
}

/// Outcome of restoring a persisted session during cold-start bootstrap.
@immutable
sealed class AuthRestoreResult {
  const AuthRestoreResult();
}

final class AuthRestoreNone extends AuthRestoreResult {
  const AuthRestoreNone();
}

final class AuthRestoreAuthenticated extends AuthRestoreResult {
  const AuthRestoreAuthenticated(this.session);

  final AuthSessionSnapshot session;
}

final class AuthRestoreNetworkOffline extends AuthRestoreResult {
  const AuthRestoreNetworkOffline({this.cachedSession});

  final AuthSessionSnapshot? cachedSession;
}

final class AuthRestoreRevoked extends AuthRestoreResult {
  const AuthRestoreRevoked(this.failure);

  final AuthFailure failure;
}

/// Outcome of email/password registration.
@immutable
final class AuthSignUpResult {
  const AuthSignUpResult({
    required this.email,
    required this.requiresEmailVerification,
    this.session,
  });

  final String email;
  final bool requiresEmailVerification;
  final AuthSessionSnapshot? session;
}

/// Outcome of an explicit or automatic session refresh attempt.
@immutable
sealed class AuthRefreshResult {
  const AuthRefreshResult();
}

final class AuthRefreshSucceeded extends AuthRefreshResult {
  const AuthRefreshSucceeded(this.session);

  final AuthSessionSnapshot session;
}

final class AuthRefreshOffline extends AuthRefreshResult {
  const AuthRefreshOffline(this.failure);

  final NetworkAuthFailure failure;
}

final class AuthRefreshRevoked extends AuthRefreshResult {
  const AuthRefreshRevoked(this.failure);

  final AuthFailure failure;
}

/// The refresh response or failure belonged to a session that was already
/// terminated or replaced by a newer owner session.
final class AuthRefreshStale extends AuthRefreshResult {
  const AuthRefreshStale();
}

/// Outcome of signing out locally and attempting remote session revocation.
@immutable
final class AuthSignOutResult {
  const AuthSignOutResult({
    required this.localCleared,
    required this.remoteRevoked,
    this.remoteFailure,
    this.cleanupFailure,
    this.localAccessBlocked = true,
  });

  final bool localAccessBlocked;
  final bool localCleared;
  final AuthFailure? cleanupFailure;
  final bool remoteRevoked;
  final AuthFailure? remoteFailure;
}

/// Outcome of probing remote cloud tables (read-only, owner-scoped via RLS)
/// to verify whether an authorized local/staging fixture has zero remote history.
///
/// Read-only probes are NEVER a substitute for transactional M6B initial cloud
/// replay and fail closed on any error or non-empty table/tombstone/journal.
@immutable
sealed class CloudFootprintProbeResult {
  const CloudFootprintProbeResult();
}

final class CloudFootprintEmpty extends CloudFootprintProbeResult {
  const CloudFootprintEmpty();
}

final class CloudFootprintHasRemoteHistory extends CloudFootprintProbeResult {
  const CloudFootprintHasRemoteHistory(this.detectedTables);

  final List<String> detectedTables;
}

final class CloudFootprintCheckFailed extends CloudFootprintProbeResult {
  const CloudFootprintCheckFailed(this.failure);

  final AuthFailure failure;
}

/// Domain-level authentication contract decoupling Flutter & financial layers
/// from Supabase SDK types.
abstract interface class AuthAdapter {
  /// Stream of auth lifecycle events from the provider.
  Stream<AuthAdapterEvent> get events;

  /// Restores and validates any persisted session on cold start.
  Future<AuthRestoreResult> restoreSession();

  Future<bool> hasStoredSession();

  /// Registers a new account with email and password.
  Future<AuthSignUpResult> signUp({
    required String email,
    required String password,
  });

  /// Signs in an existing confirmed account with email and password.
  Future<AuthSessionSnapshot> signInWithPassword({
    required String email,
    required String password,
  });

  /// Verifies a 6-digit signup email OTP code.
  Future<AuthSessionSnapshot> verifySignUpOtp({
    required String email,
    required String token,
  });

  /// Resends a signup confirmation OTP email.
  Future<void> resendSignUpOtp({required String email});

  /// Requests a 6-digit password recovery OTP email.
  Future<void> requestPasswordRecovery({required String email});

  /// Verifies a 6-digit password recovery OTP code and obtains a recovery session.
  Future<AuthSessionSnapshot> verifyRecoveryOtp({
    required String email,
    required String token,
  });

  /// Updates the user's password inside an active verified recovery session.
  Future<void> updatePassword({required String newPassword});

  /// Requests a provider-issued reauthentication OTP/nonce for an active
  /// authenticated session (required by Secure Password Change when login is
  /// outside the recent-authentication window).
  Future<void> requestReauthentication();

  /// Changes the password for an active authenticated session using the
  /// provider-supported `updateUser` contract (`currentPassword` and optional
  /// reauthentication `nonce`). Never bypasses Secure Password Change.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? nonce,
  });

  /// Executes an owner-scoped read-only probe across all 11 cloud tables
  /// (including tombstones and sync metadata) to detect existing remote history.
  Future<CloudFootprintProbeResult> probeRemoteCloudFootprint({
    required OwnerIdentity expectedOwner,
  });

  /// Explicitly refreshes the current session with the auth provider.
  Future<AuthRefreshResult> refreshSession();

  /// Clears local session tokens and attempts remote session revocation.
  Future<AuthSignOutResult> signOut({bool global = false});

  /// Handles a validated incoming PKCE auth callback URI.
  Future<void> handleCallbackUri(Uri uri);

  /// Releases subscriptions and client resources.
  Future<void> dispose();
}
