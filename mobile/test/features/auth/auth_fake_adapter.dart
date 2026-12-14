import 'dart:async';

import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/domain/auth_validators.dart';

/// Deterministic fake [AuthAdapter] exclusively for unit and widget tests.
///
/// Clearly distinct from real local Supabase + Mailpit integration tests in
/// `supabase_local_auth_integration_test.dart`.
final class FakeAuthAdapter implements AuthAdapter {
  FakeAuthAdapter({
    this.restoreResult = const AuthRestoreNone(),
    this.signUpRequiresVerification = true,
  });

  final StreamController<AuthAdapterEvent> _events =
      StreamController<AuthAdapterEvent>.broadcast();

  AuthRestoreResult restoreResult;
  bool signUpRequiresVerification;
  Completer<void>? pendingGate;

  final Map<String, _FakeAccount> _accounts = {};
  String? activeSignedInEmail;
  bool activeIsRecovery = false;

  AuthFailure? nextSignInFailure;
  AuthFailure? nextSignUpFailure;
  AuthFailure? nextVerifyOtpFailure;
  AuthFailure? nextResendFailure;
  AuthFailure? nextRecoveryFailure;
  AuthFailure? nextVerifyRecoveryFailure;
  AuthFailure? nextUpdatePasswordFailure;
  AuthRefreshResult? nextRefreshResult;
  Object? nextRefreshException;
  AuthSignOutResult? nextSignOutResult;

  int signUpCalls = 0;
  int signInCalls = 0;
  int verifySignUpCalls = 0;
  int resendCalls = 0;
  int recoveryRequestCalls = 0;
  int verifyRecoveryCalls = 0;
  int updatePasswordCalls = 0;
  int refreshCalls = 0;
  int signOutCalls = 0;
  int restoreCalls = 0;
  int callbackCalls = 0;

  void seedAccount({
    required String userId,
    required String email,
    required String password,
    bool confirmed = true,
    String signupOtp = '123456',
    String recoveryOtp = '654321',
  }) {
    final normalized = AuthValidators.normalizeEmail(email);
    _accounts[normalized] = _FakeAccount(
      userId: userId,
      email: normalized,
      password: password,
      confirmed: confirmed,
      signupOtp: signupOtp,
      recoveryOtp: recoveryOtp,
    );
  }

  void emitEvent(AuthAdapterEvent event) {
    if (!_events.isClosed) {
      _events.add(event);
    }
  }

  Future<void> _awaitGate() async {
    final gate = pendingGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
  }

  @override
  Stream<AuthAdapterEvent> get events => _events.stream;

  @override
  Future<bool> hasStoredSession() async =>
      restoreResult is! AuthRestoreNone || activeSignedInEmail != null;

  @override
  Future<AuthRestoreResult> restoreSession() async {
    await _awaitGate();
    restoreCalls++;
    return restoreResult;
  }

  @override
  Future<AuthSignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    await _awaitGate();
    if (nextSignUpFailure != null) {
      final failure = nextSignUpFailure!;
      nextSignUpFailure = null;
      throw failure;
    }
    final normalized = AuthValidators.normalizeEmail(email);
    final account = _accounts.putIfAbsent(
      normalized,
      () => _FakeAccount(
        userId: '11111111-1111-4111-8111-111111111111',
        email: normalized,
        password: password,
        confirmed: !signUpRequiresVerification,
        signupOtp: '123456',
        recoveryOtp: '654321',
      ),
    );
    if (!signUpRequiresVerification) {
      final session = _sessionFor(account);
      activeSignedInEmail = normalized;
      activeIsRecovery = false;
      return AuthSignUpResult(
        email: normalized,
        requiresEmailVerification: false,
        session: session,
      );
    }
    return AuthSignUpResult(email: normalized, requiresEmailVerification: true);
  }

  @override
  Future<AuthSessionSnapshot> signInWithPassword({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    await _awaitGate();
    if (nextSignInFailure != null) {
      final failure = nextSignInFailure!;
      nextSignInFailure = null;
      throw failure;
    }
    final normalized = AuthValidators.normalizeEmail(email);
    final account = _accounts[normalized];
    if (account == null || account.password != password) {
      throw const InvalidCredentialsFailure();
    }
    if (!account.confirmed) {
      throw const EmailNotConfirmedFailure();
    }
    activeSignedInEmail = normalized;
    activeIsRecovery = false;
    final session = _sessionFor(account);
    restoreResult = AuthRestoreAuthenticated(session);
    return session;
  }

  @override
  Future<AuthSessionSnapshot> verifySignUpOtp({
    required String email,
    required String token,
  }) async {
    verifySignUpCalls++;
    await _awaitGate();
    if (nextVerifyOtpFailure != null) {
      final failure = nextVerifyOtpFailure!;
      nextVerifyOtpFailure = null;
      throw failure;
    }
    final normalized = AuthValidators.normalizeEmail(email);
    final account = _accounts[normalized];
    if (account == null ||
        account.signupOtpUsed ||
        account.signupOtp != AuthValidators.sanitizeOtp(token)) {
      throw const InvalidOrExpiredOtpFailure();
    }
    account.confirmed = true;
    account.signupOtpUsed = true;
    activeSignedInEmail = normalized;
    activeIsRecovery = false;
    final session = _sessionFor(account);
    restoreResult = AuthRestoreAuthenticated(session);
    return session;
  }

  @override
  Future<void> resendSignUpOtp({required String email}) async {
    resendCalls++;
    await _awaitGate();
    if (nextResendFailure != null) {
      final failure = nextResendFailure!;
      nextResendFailure = null;
      throw failure;
    }
    final normalized = AuthValidators.normalizeEmail(email);
    final account = _accounts[normalized];
    if (account != null) {
      account.signupOtp = '246810';
      account.signupOtpUsed = false;
    }
  }

  @override
  Future<void> requestPasswordRecovery({required String email}) async {
    recoveryRequestCalls++;
    await _awaitGate();
    if (nextRecoveryFailure != null) {
      final failure = nextRecoveryFailure!;
      nextRecoveryFailure = null;
      throw failure;
    }
    final normalized = AuthValidators.normalizeEmail(email);
    final account = _accounts[normalized];
    if (account != null) {
      account.recoveryOtpUsed = false;
    }
  }

  @override
  Future<AuthSessionSnapshot> verifyRecoveryOtp({
    required String email,
    required String token,
  }) async {
    verifyRecoveryCalls++;
    await _awaitGate();
    if (nextVerifyRecoveryFailure != null) {
      final failure = nextVerifyRecoveryFailure!;
      nextVerifyRecoveryFailure = null;
      throw failure;
    }
    final normalized = AuthValidators.normalizeEmail(email);
    final account = _accounts[normalized];
    if (account == null ||
        account.recoveryOtpUsed ||
        account.recoveryOtp != AuthValidators.sanitizeOtp(token)) {
      throw const InvalidOrExpiredOtpFailure();
    }
    account.recoveryOtpUsed = true;
    activeSignedInEmail = normalized;
    activeIsRecovery = true;
    final session = _sessionFor(account, isRecovery: true);
    restoreResult = AuthRestoreAuthenticated(session);
    return session;
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {
    updatePasswordCalls++;
    await _awaitGate();
    if (nextUpdatePasswordFailure != null) {
      final failure = nextUpdatePasswordFailure!;
      nextUpdatePasswordFailure = null;
      throw failure;
    }
    final email = activeSignedInEmail;
    final account = email == null ? null : _accounts[email];
    if (account == null) {
      throw const SessionRevokedFailure();
    }
    if (account.password == newPassword) {
      throw const PasswordPolicyFailure();
    }
    account.password = newPassword;
  }

  AuthFailure? nextReauthenticateFailure;
  AuthFailure? nextChangePasswordFailure;
  bool requireReauthNonceForChangePassword = false;
  String validReauthNonce = '246810';
  bool verifyCurrentPasswordOnChange = true;
  CloudFootprintProbeResult nextFootprintProbeResult =
      const CloudFootprintEmpty();
  final Map<String, CloudFootprintProbeResult> footprintByOwnerId = {};
  int reauthenticateCalls = 0;
  int changePasswordCalls = 0;
  int footprintProbeCalls = 0;

  @override
  Future<void> requestReauthentication() async {
    reauthenticateCalls++;
    await _awaitGate();
    if (nextReauthenticateFailure != null) {
      final failure = nextReauthenticateFailure!;
      nextReauthenticateFailure = null;
      throw failure;
    }
    if (activeSignedInEmail == null) {
      throw const SessionRevokedFailure();
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? nonce,
  }) async {
    changePasswordCalls++;
    await _awaitGate();
    if (nextChangePasswordFailure != null) {
      final failure = nextChangePasswordFailure!;
      nextChangePasswordFailure = null;
      throw failure;
    }
    final email = activeSignedInEmail;
    final account = email == null ? null : _accounts[email];
    if (account == null) {
      throw const SessionRevokedFailure();
    }
    if (verifyCurrentPasswordOnChange && account.password != currentPassword) {
      throw const CurrentPasswordIncorrectFailure();
    }
    if (requireReauthNonceForChangePassword) {
      final trimmed = nonce?.trim() ?? '';
      if (trimmed.isEmpty) {
        throw const ReauthenticationRequiredFailure();
      }
      if (trimmed != validReauthNonce) {
        throw const InvalidOrExpiredOtpFailure(
          'Kode verifikasi reautentikasi tidak valid atau sudah kedaluwarsa. Minta kode baru.',
        );
      }
    }
    if (account.password == newPassword) {
      throw const PasswordPolicyFailure();
    }
    account.password = newPassword;
  }

  @override
  Future<CloudFootprintProbeResult> probeRemoteCloudFootprint({
    required OwnerIdentity expectedOwner,
  }) async {
    footprintProbeCalls++;
    await _awaitGate();
    final email = activeSignedInEmail;
    final account = email == null ? null : _accounts[email];
    if (account == null || account.userId != expectedOwner.userId) {
      return const CloudFootprintCheckFailed(SessionRevokedFailure());
    }
    return footprintByOwnerId[expectedOwner.userId] ?? nextFootprintProbeResult;
  }

  @override
  Future<AuthRefreshResult> refreshSession() async {
    refreshCalls++;
    await _awaitGate();
    if (nextRefreshException != null) {
      final error = nextRefreshException!;
      nextRefreshException = null;
      throw error;
    }
    if (nextRefreshResult != null) {
      final result = nextRefreshResult!;
      nextRefreshResult = null;
      return result;
    }
    final email = activeSignedInEmail;
    final account = email == null ? null : _accounts[email];
    if (account == null) {
      return const AuthRefreshRevoked(SessionRevokedFailure());
    }
    final session = _sessionFor(account, isRecovery: activeIsRecovery);
    restoreResult = AuthRestoreAuthenticated(session);
    return AuthRefreshSucceeded(session);
  }

  @override
  Future<AuthSignOutResult> signOut({bool global = false}) async {
    signOutCalls++;
    await _awaitGate();
    final result =
        nextSignOutResult ??
        const AuthSignOutResult(localCleared: true, remoteRevoked: true);
    nextSignOutResult = null;
    if (result.localCleared) {
      activeSignedInEmail = null;
      activeIsRecovery = false;
      restoreResult = const AuthRestoreNone();
    }
    return result;
  }

  @override
  Future<void> handleCallbackUri(Uri uri) async {
    callbackCalls++;
  }

  AuthSessionSnapshot _sessionFor(
    _FakeAccount account, {
    bool isRecovery = false,
  }) => AuthSessionSnapshot(
    user: AuthUser(
      owner: OwnerIdentity.parse(account.userId),
      email: account.email,
      emailConfirmed: account.confirmed,
    ),
    isRecoverySession: isRecovery,
  );

  @override
  Future<void> dispose() async {
    await _events.close();
  }
}

final class _FakeAccount {
  _FakeAccount({
    required this.userId,
    required this.email,
    required this.password,
    required this.confirmed,
    required this.signupOtp,
    required this.recoveryOtp,
  });

  final String userId;
  final String email;
  String password;
  bool confirmed;
  String signupOtp;
  bool signupOtpUsed = false;
  String recoveryOtp;
  bool recoveryOtpUsed = false;
}
