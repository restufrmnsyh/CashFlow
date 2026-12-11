import 'package:flutter/foundation.dart';

import '../../../core/database/owner_identity.dart';
import 'auth_failure.dart';

/// Distinct lifecycle states for CashFlow authentication & session management.
enum AuthStatus {
  /// Resolving stored session, recovery context, and device preferences.
  bootstrapping,

  /// No active authenticated session.
  unauthenticated,

  /// Signup completed remotely; waiting for 6-digit email OTP verification.
  pendingEmailVerification,

  /// An interactive auth command (sign in / sign up / OTP / reset) is running.
  authenticating,

  /// Recovery OTP requested; awaiting 6-digit recovery code submission.
  passwordRecoveryPending,

  /// Recovery OTP verified; recovery session MUST NOT unlock financial shell
  /// until a new password is saved and the recovery session is terminated.
  passwordRecoveryVerified,

  /// Verified authenticated owner with active remote session.
  authenticated,

  /// Returning owner session is being refreshed in the background.
  sessionRefreshPending,

  /// Returning initialized owner continuing offline while token refresh failed
  /// due to network unavailability (not revocation).
  offlineReturningOwner,

  /// Stored session was rejected/revoked by the auth server; local DB remains
  /// preserved and inaccessible until the owner re-authenticates.
  sessionRevoked,

  /// Fatal bootstrap or local database initialization failure requiring retry.
  bootstrapFailure,
}

/// Authenticated user identity bound to a validated canonical UUID.
@immutable
final class AuthUser {
  const AuthUser({
    required this.owner,
    required this.email,
    required this.emailConfirmed,
    this.lastSignInAtUtc,
  });

  final OwnerIdentity owner;
  final String email;
  final bool emailConfirmed;
  final DateTime? lastSignInAtUtc;

  String get userId => owner.userId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthUser &&
          other.owner == owner &&
          other.email == email &&
          other.emailConfirmed == emailConfirmed;

  @override
  int get hashCode => Object.hash(owner, email, emailConfirmed);

  @override
  String toString() =>
      'AuthUser(owner: ${owner.userId}, emailConfirmed: $emailConfirmed)';
}

/// Snapshot of an active remote session from the auth adapter.
///
/// Raw access/refresh tokens are deliberately excluded from domain state.
@immutable
final class AuthSessionSnapshot {
  const AuthSessionSnapshot({
    required this.user,
    this.expiresAtUtc,
    this.isRecoverySession = false,
  });

  final AuthUser user;
  final DateTime? expiresAtUtc;
  final bool isRecoverySession;
}

/// Persisted fail-closed password recovery guard.
///
/// Ensures a verified recovery session can never enter the financial shell
/// across app restarts, process death, or token refresh events.
@immutable
final class RecoveryContext {
  const RecoveryContext({
    required this.email,
    required this.verified,
    required this.startedAtUtc,
    this.userId,
  });

  final String email;
  final String? userId;
  final bool verified;
  final DateTime startedAtUtc;

  Map<String, Object?> toJson() => {
    'email': email,
    'user_id': userId,
    'verified': verified,
    'started_at_utc': startedAtUtc.toUtc().toIso8601String(),
  };

  static RecoveryContext? tryFromJson(Map<String, dynamic> json) {
    final email = json['email'];
    final verified = json['verified'];
    final startedRaw = json['started_at_utc'];
    final userId = json['user_id'];
    if (email is! String ||
        email.trim().isEmpty ||
        verified is! bool ||
        startedRaw is! String) {
      return null;
    }
    final startedAt = DateTime.tryParse(startedRaw)?.toUtc();
    if (startedAt == null) return null;
    if (userId != null && userId is! String) return null;
    return RecoveryContext(
      email: email.trim().toLowerCase(),
      userId: userId as String?,
      verified: verified,
      startedAtUtc: startedAt,
    );
  }

  RecoveryContext copyWith({
    String? email,
    String? userId,
    bool? verified,
    DateTime? startedAtUtc,
  }) => RecoveryContext(
    email: email ?? this.email,
    userId: userId ?? this.userId,
    verified: verified ?? this.verified,
    startedAtUtc: startedAtUtc ?? this.startedAtUtc,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecoveryContext &&
          other.email == email &&
          other.userId == userId &&
          other.verified == verified &&
          other.startedAtUtc == startedAtUtc;

  @override
  int get hashCode => Object.hash(email, userId, verified, startedAtUtc);
}

/// Metadata persisted in secure storage for returning offline owner recognition.
@immutable
final class ReturningOwnerRecord {
  const ReturningOwnerRecord({
    required this.owner,
    required this.email,
    required this.localStoreInitialized,
    required this.lastAuthenticatedAtUtc,
  });

  final OwnerIdentity owner;
  final String email;
  final bool localStoreInitialized;
  final DateTime lastAuthenticatedAtUtc;

  Map<String, Object?> toJson() => {
    'user_id': owner.userId,
    'email': email,
    'local_store_initialized': localStoreInitialized,
    'last_authenticated_at_utc': lastAuthenticatedAtUtc
        .toUtc()
        .toIso8601String(),
  };

  static ReturningOwnerRecord? tryFromJson(Map<String, dynamic> json) {
    final userId = json['user_id'];
    final email = json['email'];
    final initialized = json['local_store_initialized'];
    final lastAuthRaw = json['last_authenticated_at_utc'];
    if (userId is! String ||
        email is! String ||
        initialized is! bool ||
        lastAuthRaw is! String) {
      return null;
    }
    final lastAuth = DateTime.tryParse(lastAuthRaw)?.toUtc();
    if (lastAuth == null) return null;
    try {
      final owner = OwnerIdentity.parse(userId);
      return ReturningOwnerRecord(
        owner: owner,
        email: email.trim().toLowerCase(),
        localStoreInitialized: initialized,
        lastAuthenticatedAtUtc: lastAuth,
      );
    } on Object {
      return null;
    }
  }

  ReturningOwnerRecord copyWith({
    bool? localStoreInitialized,
    DateTime? lastAuthenticatedAtUtc,
  }) => ReturningOwnerRecord(
    owner: owner,
    email: email,
    localStoreInitialized: localStoreInitialized ?? this.localStoreInitialized,
    lastAuthenticatedAtUtc:
        lastAuthenticatedAtUtc ?? this.lastAuthenticatedAtUtc,
  );
}

/// Authoritative application authentication state observed by router and UI.
@immutable
final class AppAuthState {
  const AppAuthState({
    required this.status,
    this.user,
    this.pendingEmail,
    this.recoveryContext,
    this.returningOwner,
    this.lastFailure,
    this.resendCooldownUntilUtc,
    this.hasJustRegistered = false,
    this.hasJustResetPassword = false,
    this.remoteLogoutIncomplete = false,
    this.isDebugPreview = false,
    this.localStoreInitialized = false,
  });

  const AppAuthState.bootstrapping() : this(status: AuthStatus.bootstrapping);

  const AppAuthState.unauthenticated({
    AuthFailure? lastFailure,
    bool hasJustResetPassword = false,
    bool remoteLogoutIncomplete = false,
  }) : this(
         status: AuthStatus.unauthenticated,
         lastFailure: lastFailure,
         hasJustResetPassword: hasJustResetPassword,
         remoteLogoutIncomplete: remoteLogoutIncomplete,
       );

  final AuthStatus status;
  final AuthUser? user;
  final String? pendingEmail;
  final RecoveryContext? recoveryContext;
  final ReturningOwnerRecord? returningOwner;
  final AuthFailure? lastFailure;
  final DateTime? resendCooldownUntilUtc;
  final bool hasJustRegistered;
  final bool hasJustResetPassword;
  final bool remoteLogoutIncomplete;
  final bool isDebugPreview;
  final bool localStoreInitialized;

  /// Whether an authenticated owner identity may bind to the local database.
  ///
  /// Recovery sessions, pending email verifications, revoked sessions, and
  /// signed-out states NEVER expose an active owner identity.
  bool get hasActiveOwnerSession =>
      user != null &&
      (status == AuthStatus.authenticated ||
          status == AuthStatus.sessionRefreshPending ||
          status == AuthStatus.offlineReturningOwner);

  /// Active owner identity, or `null` whenever owner access is forbidden.
  OwnerIdentity? get activeOwner => hasActiveOwnerSession ? user!.owner : null;

  /// Whether the authenticated owner can enter the 4-branch financial shell.
  ///
  /// Both debug preview (`debugOnboardingProvider`) and real Supabase accounts
  /// require `localStoreInitialized == true` before entering `/home`.
  bool get canEnterFinancialShell =>
      hasActiveOwnerSession && localStoreInitialized;

  AppAuthState copyWith({
    AuthStatus? status,
    Object? user = _sentinel,
    Object? pendingEmail = _sentinel,
    Object? recoveryContext = _sentinel,
    Object? returningOwner = _sentinel,
    Object? lastFailure = _sentinel,
    Object? resendCooldownUntilUtc = _sentinel,
    bool? hasJustRegistered,
    bool? hasJustResetPassword,
    bool? remoteLogoutIncomplete,
    bool? isDebugPreview,
    bool? localStoreInitialized,
  }) => AppAuthState(
    status: status ?? this.status,
    user: identical(user, _sentinel) ? this.user : user as AuthUser?,
    pendingEmail: identical(pendingEmail, _sentinel)
        ? this.pendingEmail
        : pendingEmail as String?,
    recoveryContext: identical(recoveryContext, _sentinel)
        ? this.recoveryContext
        : recoveryContext as RecoveryContext?,
    returningOwner: identical(returningOwner, _sentinel)
        ? this.returningOwner
        : returningOwner as ReturningOwnerRecord?,
    lastFailure: identical(lastFailure, _sentinel)
        ? this.lastFailure
        : lastFailure as AuthFailure?,
    resendCooldownUntilUtc: identical(resendCooldownUntilUtc, _sentinel)
        ? this.resendCooldownUntilUtc
        : resendCooldownUntilUtc as DateTime?,
    hasJustRegistered: hasJustRegistered ?? this.hasJustRegistered,
    hasJustResetPassword: hasJustResetPassword ?? this.hasJustResetPassword,
    remoteLogoutIncomplete:
        remoteLogoutIncomplete ?? this.remoteLogoutIncomplete,
    isDebugPreview: isDebugPreview ?? this.isDebugPreview,
    localStoreInitialized: localStoreInitialized ?? this.localStoreInitialized,
  );
}

const Object _sentinel = Object();
