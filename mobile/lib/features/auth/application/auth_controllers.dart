import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/debug_preview.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/database/owner_identity.dart';
import '../../../shared/providers/repository_providers.dart';
import '../data/secure_auth_storage.dart';
import '../data/supabase_auth_adapter.dart';
import '../domain/auth_adapter.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_models.dart';
import '../domain/auth_validators.dart';

/// Platform-backed encrypted storage provider. Override in tests with
/// [InMemorySecureKeyValueStore].
final secureKeyValueStoreProvider = Provider<SecureKeyValueStore>(
  (ref) => FlutterSecureKeyValueStore(),
);

/// Metadata store for fail-closed recovery guard, returning owner, and PKCE flag.
final authMetadataStoreProvider = Provider<AuthMetadataStore>(
  (ref) => AuthMetadataStore(ref.watch(secureKeyValueStoreProvider)),
);

/// Optional override hook for injecting a fake or isolated [AuthAdapter] in
/// tests. When `null`, CashFlow resolves the adapter from [supabaseConfigProvider].
final authAdapterOverrideProvider = Provider<AuthAdapter?>((ref) => null);

/// Tracks whether an explicit PKCE flow is currently in flight in memory for
/// synchronous callback predicate verification.
final _pendingPkceContextProvider = Provider<_PendingPkceTracker>(
  (ref) => _PendingPkceTracker(),
);

final class _PendingPkceTracker {
  bool active = false;
}

/// Callback validator bound to exact Android custom scheme & pending PKCE state.
final authCallbackValidatorProvider = Provider<AuthCallbackValidator>((ref) {
  final tracker = ref.watch(_pendingPkceContextProvider);
  final config = ref.watch(supabaseConfigProvider);
  final expectedUri = config is SupabaseConfigReady
      ? config.config.authCallbackUri
      : cashFlowAuthCallbackUri;
  return AuthCallbackValidator(
    expectedCallbackUri: expectedUri,
    hasPendingAuthContext: () => tracker.active,
  );
});

/// Whether CashFlow is running in local M1–M4 debug preview mode (strictly
/// unavailable in profile/release builds, and automatically disabled whenever
/// real Supabase configuration or an explicit auth adapter override is present).
final authDebugPreviewActiveProvider = Provider<bool>((ref) {
  if (!ref.watch(debugPreviewEnabledProvider)) {
    return false;
  }
  if (ref.watch(authAdapterOverrideProvider) != null) {
    return false;
  }
  return ref.watch(supabaseConfigProvider) is! SupabaseConfigReady;
});

/// Resolves the active [AuthAdapter] asynchronously when real auth is active.
final authAdapterProvider = FutureProvider<AuthAdapter>((ref) async {
  final override = ref.watch(authAdapterOverrideProvider);
  if (override != null) {
    return override;
  }
  final resolution = ref.watch(supabaseConfigProvider);
  switch (resolution) {
    case SupabaseConfigReady(:final config):
      final adapter = await SupabaseAuthAdapter.initializeAppClient(
        config: config,
        secureStore: ref.watch(secureKeyValueStoreProvider),
        callbackValidator: ref.watch(authCallbackValidatorProvider),
      );
      ref.onDispose(() {
        unawaited(adapter.dispose());
      });
      return adapter;
    case SupabaseConfigMissing(:final message):
    case SupabaseConfigInvalid(:final message):
      return UnconfiguredAuthAdapter(message);
  }
});

/// Primary Riverpod provider for CashFlow authentication & session lifecycle.
final authControllerProvider = NotifierProvider<AuthController, AppAuthState>(
  AuthController.new,
);

/// Serialized authentication controller managing sign-up, OTP verification,
/// sign-in, password recovery, session refresh, offline returning-owner policy,
/// and deterministic owner-DB teardown on logout / account switch.
final class AuthController extends Notifier<AppAuthState> {
  static const Duration _resendCooldown = Duration(seconds: 60);

  Future<void> _operationQueue = Future<void>.value();
  StreamSubscription<AuthAdapterEvent>? _adapterEventsSub;
  AuthAdapter? _activeAdapter;
  bool _disposed = false;
  bool _initialized = false;

  @override
  AppAuthState build() {
    _disposed = false;
    _initialized = false;
    ref.onDispose(() {
      _disposed = true;
      unawaited(_adapterEventsSub?.cancel());
      _adapterEventsSub = null;
    });

    final useDebugPreview = ref.watch(authDebugPreviewActiveProvider);
    if (useDebugPreview) {
      final session = ref.watch(debugSessionProvider);
      final onboarded = ref.watch(debugOnboardingProvider);
      if (session == DebugSession.preview) {
        final debugOwner = DebugOwnerIdentity.resolve(
          ref.watch(appBuildModeProvider),
        );
        if (debugOwner != null) {
          return AppAuthState(
            status: AuthStatus.authenticated,
            user: AuthUser(
              owner: debugOwner,
              email: 'nadira@contoh.id',
              emailConfirmed: true,
            ),
            isDebugPreview: true,
            localStoreInitialized: onboarded,
          );
        }
      }
      return const AppAuthState.unauthenticated();
    }

    // Trigger real async bootstrap once per provider lifecycle.
    unawaited(bootstrap());
    return const AppAuthState.bootstrapping();
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final next = _operationQueue.then((_) => action());
    _operationQueue = next.then((_) {}, onError: (Object _) {});
    return next;
  }

  void _emit(AppAuthState next) {
    if (_disposed) return;
    state = next;
  }

  /// Resolves persisted secure session, recovery guard, and returning owner.
  Future<void> bootstrap() => _serialize(() async {
    if (_disposed) return;
    if (ref.read(authDebugPreviewActiveProvider)) return;
    if (_initialized && state.status != AuthStatus.bootstrapFailure) return;

    _emit(const AppAuthState.bootstrapping());
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      if (_disposed) return;
      _bindAdapterEvents(adapter);

      final metadata = ref.read(authMetadataStoreProvider);
      final recovery = await metadata.readRecoveryContext();
      final returningOwner = await metadata.readReturningOwner();
      final pendingPkce = await metadata.readPendingPkceFlow();
      ref.read(_pendingPkceContextProvider).active = pendingPkce;

      final restore = await adapter.restoreSession();
      if (_disposed) return;

      _initialized = true;

      // Fail-closed password recovery enforcement across restarts.
      if (recovery != null) {
        await _handleBootstrapWithRecovery(
          adapter: adapter,
          metadata: metadata,
          recovery: recovery,
          restore: restore,
        );
        return;
      }

      switch (restore) {
        case AuthRestoreNone():
          _emit(AppAuthState.unauthenticated());
        case AuthRestoreAuthenticated(:final session):
          if (session.isRecoverySession) {
            // Unexpected recovery session without matching context: fail closed.
            await adapter.signOut();
            _emit(
              const AppAuthState.unauthenticated(
                lastFailure: RecoveryContextInvalidFailure(),
              ),
            );
            return;
          }
          await _activateAuthenticatedOwner(
            session: session,
            returningOwner: returningOwner,
            justRegistered: false,
          );
        case AuthRestoreNetworkOffline(:final cachedSession):
          if (cachedSession != null &&
              returningOwner != null &&
              returningOwner.owner == cachedSession.user.owner &&
              returningOwner.localStoreInitialized) {
            _emit(
              AppAuthState(
                status: AuthStatus.offlineReturningOwner,
                user: cachedSession.user,
                returningOwner: returningOwner,
                localStoreInitialized: true,
              ),
            );
          } else if (cachedSession != null) {
            // Returning user whose local store was not initialized yet: keep
            // at honest authenticated handoff/offline state, never open empty
            // shell as proof of empty cloud account.
            _emit(
              AppAuthState(
                status: AuthStatus.offlineReturningOwner,
                user: cachedSession.user,
                returningOwner: returningOwner,
                localStoreInitialized: false,
              ),
            );
          } else {
            _emit(const AppAuthState.unauthenticated());
          }
        case AuthRestoreRevoked(:final failure):
          await _teardownActiveOwnerDatabase();
          _emit(
            AppAuthState(
              status: AuthStatus.sessionRevoked,
              returningOwner: returningOwner,
              lastFailure: failure,
            ),
          );
      }
    } on Object catch (error) {
      _initialized = false;
      _emit(
        AppAuthState(
          status: AuthStatus.bootstrapFailure,
          lastFailure: mapSupabaseAuthError(error),
        ),
      );
    }
  });

  Future<void> _handleBootstrapWithRecovery({
    required AuthAdapter adapter,
    required AuthMetadataStore metadata,
    required RecoveryContext recovery,
    required AuthRestoreResult restore,
  }) async {
    switch (restore) {
      case AuthRestoreAuthenticated(:final session):
        if (recovery.verified &&
            recovery.userId != null &&
            session.user.userId == recovery.userId) {
          _emit(
            AppAuthState(
              status: AuthStatus.passwordRecoveryVerified,
              pendingEmail: recovery.email,
              recoveryContext: recovery,
            ),
          );
        } else {
          // Mismatched or unverified session while recovery guard is active:
          // fail closed and never unlock the financial shell.
          await adapter.signOut();
          await metadata.clearRecoveryContext();
          _emit(
            const AppAuthState.unauthenticated(
              lastFailure: RecoveryContextInvalidFailure(),
            ),
          );
        }
      case AuthRestoreNone():
        if (!recovery.verified) {
          _emit(
            AppAuthState(
              status: AuthStatus.passwordRecoveryPending,
              pendingEmail: recovery.email,
              recoveryContext: recovery,
            ),
          );
        } else {
          await metadata.clearRecoveryContext();
          _emit(
            const AppAuthState.unauthenticated(
              lastFailure: RecoveryContextInvalidFailure(),
            ),
          );
        }
      case AuthRestoreNetworkOffline():
        if (!recovery.verified) {
          _emit(
            AppAuthState(
              status: AuthStatus.passwordRecoveryPending,
              pendingEmail: recovery.email,
              recoveryContext: recovery,
            ),
          );
        } else {
          _emit(
            AppAuthState(
              status: AuthStatus.passwordRecoveryVerified,
              pendingEmail: recovery.email,
              recoveryContext: recovery,
            ),
          );
        }
      case AuthRestoreRevoked():
        await metadata.clearRecoveryContext();
        _emit(
          const AppAuthState.unauthenticated(
            lastFailure: RecoveryContextInvalidFailure(),
          ),
        );
    }
  }

  void _bindAdapterEvents(AuthAdapter adapter) {
    if (identical(_activeAdapter, adapter) && _adapterEventsSub != null) {
      return;
    }
    _activeAdapter = adapter;
    unawaited(_adapterEventsSub?.cancel());
    _adapterEventsSub = adapter.events.listen((event) {
      unawaited(_handleAdapterEvent(event));
    });
  }

  Future<void> _handleAdapterEvent(AuthAdapterEvent event) =>
      _serialize(() async {
        if (_disposed || !_initialized) return;
        if (ref.read(authDebugPreviewActiveProvider)) return;

        final metadata = ref.read(authMetadataStoreProvider);
        final recovery = await metadata.readRecoveryContext();

        switch (event.kind) {
          case AuthAdapterEventKind.initialSession:
            // Handled explicitly in bootstrap().
            return;
          case AuthAdapterEventKind.passwordRecovery:
            final session = event.session;
            if (session == null) return;
            final nextRecovery = RecoveryContext(
              email: session.user.email.isNotEmpty
                  ? session.user.email
                  : (recovery?.email ?? state.pendingEmail ?? ''),
              userId: session.user.userId,
              verified: true,
              startedAtUtc:
                  recovery?.startedAtUtc ??
                  ref.read(cashFlowClockProvider).nowUtc(),
            );
            await metadata.writeRecoveryContext(nextRecovery);
            await _teardownActiveOwnerDatabase();
            _emit(
              AppAuthState(
                status: AuthStatus.passwordRecoveryVerified,
                pendingEmail: nextRecovery.email,
                recoveryContext: nextRecovery,
              ),
            );
          case AuthAdapterEventKind.signedIn:
          case AuthAdapterEventKind.tokenRefreshed:
          case AuthAdapterEventKind.userUpdated:
            final session = event.session;
            if (session == null) return;
            // CRITICAL: never exit password recovery mode on token refresh or
            // signedIn/userUpdated events until password update completes!
            if (recovery != null) {
              if (recovery.verified && recovery.userId == session.user.userId) {
                _emit(
                  AppAuthState(
                    status: AuthStatus.passwordRecoveryVerified,
                    pendingEmail: recovery.email,
                    recoveryContext: recovery,
                  ),
                );
                return;
              }
              // Mismatched recovery event -> fail closed.
              await _activeAdapter?.signOut();
              await metadata.clearRecoveryContext();
              await _teardownActiveOwnerDatabase();
              _emit(
                const AppAuthState.unauthenticated(
                  lastFailure: RecoveryContextInvalidFailure(),
                ),
              );
              return;
            }
            if (state.status == AuthStatus.authenticating) {
              // Explicit signIn/verifySignUp method handles state transition.
              return;
            }
            if (state.hasActiveOwnerSession &&
                state.user?.owner == session.user.owner) {
              _emit(
                state.copyWith(
                  status: AuthStatus.authenticated,
                  user: session.user,
                  lastFailure: null,
                ),
              );
            }
          case AuthAdapterEventKind.signedOut:
            if (state.status == AuthStatus.unauthenticated ||
                state.status == AuthStatus.sessionRevoked ||
                state.status == AuthStatus.passwordRecoveryPending) {
              return;
            }
            await _teardownActiveOwnerDatabase();
            _emit(const AppAuthState.unauthenticated());
          case AuthAdapterEventKind.sessionRevoked:
            await _teardownActiveOwnerDatabase();
            _emit(
              AppAuthState(
                status: AuthStatus.sessionRevoked,
                returningOwner: state.returningOwner,
                lastFailure: event.failure ?? const SessionRevokedFailure(),
              ),
            );
        }
      });

  /// Registers a new account and moves into pending email verification.
  Future<AuthFailure?> register({
    required String email,
    required String password,
  }) => _serialize(() async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    final previousState = state;
    _emit(
      state.copyWith(
        status: AuthStatus.authenticating,
        lastFailure: null,
        hasJustRegistered: false,
        hasJustResetPassword: false,
      ),
    );
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      _bindAdapterEvents(adapter);
      final result = await adapter.signUp(
        email: normalizedEmail,
        password: password,
      );
      if (!result.requiresEmailVerification && result.session != null) {
        final returning = await ref
            .read(authMetadataStoreProvider)
            .readReturningOwner();
        await _activateAuthenticatedOwner(
          session: result.session!,
          returningOwner: returning,
          justRegistered: true,
        );
        return null;
      }
      final cooldownUntil = ref
          .read(cashFlowClockProvider)
          .nowUtc()
          .add(_resendCooldown);
      _emit(
        AppAuthState(
          status: AuthStatus.pendingEmailVerification,
          pendingEmail: normalizedEmail,
          resendCooldownUntilUtc: cooldownUntil,
        ),
      );
      return null;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      _emit(
        previousState.copyWith(
          status: AuthStatus.unauthenticated,
          lastFailure: failure,
        ),
      );
      return failure;
    }
  });

  /// Verifies the 6-digit signup email OTP code.
  Future<AuthFailure?> verifyEmailOtp({required String code}) =>
      _serialize(() async {
        final email = state.pendingEmail;
        if (email == null || email.isEmpty) {
          const failure = InvalidOrExpiredOtpFailure(
            'Alamat email verifikasi tidak ditemukan. Daftar atau masuk kembali untuk melanjutkan.',
          );
          _emit(state.copyWith(lastFailure: failure));
          return failure;
        }
        final previousState = state;
        _emit(
          state.copyWith(status: AuthStatus.authenticating, lastFailure: null),
        );
        try {
          final adapter = await ref.read(authAdapterProvider.future);
          _bindAdapterEvents(adapter);
          final session = await adapter.verifySignUpOtp(
            email: email,
            token: AuthValidators.sanitizeOtp(code),
          );
          final returning = await ref
              .read(authMetadataStoreProvider)
              .readReturningOwner();
          await _activateAuthenticatedOwner(
            session: session,
            returningOwner: returning,
            justRegistered: true,
          );
          return null;
        } on Object catch (error) {
          final failure = mapSupabaseAuthError(error);
          _emit(
            previousState.copyWith(
              status: AuthStatus.pendingEmailVerification,
              lastFailure: failure,
            ),
          );
          return failure;
        }
      });

  /// Resends the 6-digit signup verification OTP, respecting local cooldown.
  Future<AuthFailure?> resendVerificationOtp() => _serialize(() async {
    final email = state.pendingEmail;
    if (email == null || email.isEmpty) {
      return const InvalidOrExpiredOtpFailure(
        'Alamat email verifikasi tidak ditemukan.',
      );
    }
    final now = ref.read(cashFlowClockProvider).nowUtc();
    final cooldown = state.resendCooldownUntilUtc;
    if (cooldown != null && now.isBefore(cooldown)) {
      final remaining = cooldown.difference(now).inSeconds.clamp(1, 600);
      return RateLimitFailure(
        retryAfterSeconds: remaining,
        message: 'Tunggu $remaining detik sebelum mengirim ulang kode.',
      );
    }
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      _bindAdapterEvents(adapter);
      await adapter.resendSignUpOtp(email: email);
      _emit(
        state.copyWith(
          lastFailure: null,
          resendCooldownUntilUtc: now.add(_resendCooldown),
        ),
      );
      return null;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      _emit(state.copyWith(lastFailure: failure));
      return failure;
    }
  });

  /// Signs in with email and password. Enforces safe owner-DB teardown when
  /// switching away from a prior owner.
  Future<AuthFailure?> signIn({
    required String email,
    required String password,
  }) => _serialize(() async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    _emit(
      state.copyWith(
        status: AuthStatus.authenticating,
        lastFailure: null,
        hasJustRegistered: false,
        hasJustResetPassword: false,
        remoteLogoutIncomplete: false,
      ),
    );
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      _bindAdapterEvents(adapter);
      final metadata = ref.read(authMetadataStoreProvider);
      await metadata.clearRecoveryContext();

      final session = await adapter.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      final returning = await metadata.readReturningOwner();
      await _activateAuthenticatedOwner(
        session: session,
        returningOwner: returning,
        justRegistered: false,
      );
      return null;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      if (failure is EmailNotConfirmedFailure) {
        _emit(
          AppAuthState(
            status: AuthStatus.pendingEmailVerification,
            pendingEmail: normalizedEmail,
            lastFailure: failure,
          ),
        );
      } else {
        _emit(AppAuthState.unauthenticated(lastFailure: failure));
      }
      return failure;
    }
  });

  /// Requests a 6-digit password recovery OTP email and stores a fail-closed
  /// [RecoveryContext] in secure storage.
  Future<AuthFailure?> requestPasswordRecovery({
    required String email,
  }) => _serialize(() async {
    final normalizedEmail = AuthValidators.normalizeEmail(email);
    final previousState = state;
    _emit(state.copyWith(status: AuthStatus.authenticating, lastFailure: null));
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      _bindAdapterEvents(adapter);
      await adapter.requestPasswordRecovery(email: normalizedEmail);
      final recovery = RecoveryContext(
        email: normalizedEmail,
        verified: false,
        startedAtUtc: ref.read(cashFlowClockProvider).nowUtc(),
      );
      await ref.read(authMetadataStoreProvider).writeRecoveryContext(recovery);
      _emit(
        AppAuthState(
          status: AuthStatus.passwordRecoveryPending,
          pendingEmail: normalizedEmail,
          recoveryContext: recovery,
        ),
      );
      return null;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      _emit(
        previousState.copyWith(
          status: AuthStatus.unauthenticated,
          lastFailure: failure,
        ),
      );
      return failure;
    }
  });

  /// Verifies the 6-digit recovery OTP and immediately updates the password
  /// (or if already verified after restart, updates the password directly),
  /// then terminates the recovery session cleanly.
  Future<AuthFailure?> submitPasswordReset({
    String? otpCode,
    required String newPassword,
  }) => _serialize(() async {
    final metadata = ref.read(authMetadataStoreProvider);
    var recovery =
        state.recoveryContext ?? await metadata.readRecoveryContext();
    if (recovery == null) {
      const failure = RecoveryContextInvalidFailure();
      _emit(const AppAuthState.unauthenticated(lastFailure: failure));
      return failure;
    }

    final previousStatus = recovery.verified
        ? AuthStatus.passwordRecoveryVerified
        : AuthStatus.passwordRecoveryPending;
    _emit(state.copyWith(status: AuthStatus.authenticating, lastFailure: null));

    try {
      final adapter = await ref.read(authAdapterProvider.future);
      _bindAdapterEvents(adapter);

      // Step 1: Verify recovery OTP if not already verified.
      if (!recovery.verified) {
        final cleanedOtp = AuthValidators.sanitizeOtp(otpCode ?? '');
        if (AuthValidators.validateOtp(cleanedOtp) != null) {
          const failure = InvalidOrExpiredOtpFailure();
          _emit(
            AppAuthState(
              status: AuthStatus.passwordRecoveryPending,
              pendingEmail: recovery.email,
              recoveryContext: recovery,
              lastFailure: failure,
            ),
          );
          return failure;
        }
        // Persist recovery guard BEFORE verifying so restart mid-call never
        // admits the recovery session into the financial shell.
        await metadata.writeRecoveryContext(recovery);
        final recoverySession = await adapter.verifyRecoveryOtp(
          email: recovery.email,
          token: cleanedOtp,
        );
        recovery = recovery.copyWith(
          userId: recoverySession.user.userId,
          verified: true,
        );
        await metadata.writeRecoveryContext(recovery);
      }

      // Step 2: Update password inside the verified recovery session.
      await adapter.updatePassword(newPassword: newPassword);

      // Step 3: Clear recovery guard and terminate recovery session so user
      // signs in cleanly with the new password (#1366).
      await metadata.clearRecoveryContext();
      await adapter.signOut();
      await _teardownActiveOwnerDatabase();
      _emit(const AppAuthState.unauthenticated(hasJustResetPassword: true));
      return null;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      _emit(
        AppAuthState(
          status: recovery!.verified
              ? AuthStatus.passwordRecoveryVerified
              : previousStatus,
          pendingEmail: recovery.email,
          recoveryContext: recovery,
          lastFailure: failure,
        ),
      );
      return failure;
    }
  });

  /// Cancels an active password recovery flow safely (clears guard and signs
  /// out any active recovery session).
  Future<void> cancelPasswordRecovery() => _serialize(() async {
    final metadata = ref.read(authMetadataStoreProvider);
    await metadata.clearRecoveryContext();
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      await adapter.signOut();
    } on Object {
      // Best-effort cleanup.
    }
    await _teardownActiveOwnerDatabase();
    _emit(const AppAuthState.unauthenticated());
  });

  /// Explicitly refreshes the current session (e.g., on app resume or manual
  /// retry from offline returning-owner state).
  Future<AuthFailure?> refreshSession() => _serialize(() async {
    if (!state.hasActiveOwnerSession || state.isDebugPreview) return null;
    final currentUser = state.user!;
    final previousInitialized = state.localStoreInitialized;
    final previousReturning = state.returningOwner;
    _emit(state.copyWith(status: AuthStatus.sessionRefreshPending));
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      final result = await adapter.refreshSession();
      switch (result) {
        case AuthRefreshSucceeded(:final session):
          _emit(
            state.copyWith(
              status: AuthStatus.authenticated,
              user: session.user,
              lastFailure: null,
            ),
          );
          return null;
        case AuthRefreshOffline(:final failure):
          // Network error MUST NOT sign out an initialized returning owner or
          // erase local ledger data.
          _emit(
            AppAuthState(
              status: AuthStatus.offlineReturningOwner,
              user: currentUser,
              returningOwner: previousReturning,
              localStoreInitialized: previousInitialized,
              lastFailure: failure,
            ),
          );
          return failure;
        case AuthRefreshRevoked(:final failure):
          await _teardownActiveOwnerDatabase();
          _emit(
            AppAuthState(
              status: AuthStatus.sessionRevoked,
              returningOwner: previousReturning,
              lastFailure: failure,
            ),
          );
          return failure;
      }
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      _emit(
        AppAuthState(
          status: AuthStatus.offlineReturningOwner,
          user: currentUser,
          returningOwner: previousReturning,
          localStoreInitialized: previousInitialized,
          lastFailure: failure,
        ),
      );
      return failure;
    }
  });

  /// Handles an incoming deep-link callback URI through strict PKCE validation.
  Future<AuthFailure?> handleCallbackUri(Uri uri) => _serialize(() async {
    final validator = ref.read(authCallbackValidatorProvider);
    if (!validator.isAllowedCallback(uri)) {
      const failure = CallbackRejectedFailure();
      _emit(state.copyWith(lastFailure: failure));
      return failure;
    }
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      await adapter.handleCallbackUri(uri);
      ref.read(_pendingPkceContextProvider).active = false;
      await ref.read(authMetadataStoreProvider).setPendingPkceFlow(false);
      return null;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      _emit(state.copyWith(lastFailure: failure));
      return failure;
    }
  });

  /// Acknowledges the post-registration success view (#1350) and continues to
  /// the honest M5B authenticated handoff screen.
  void acknowledgeRegistrationSuccess() {
    if (!state.hasJustRegistered) return;
    _emit(state.copyWith(hasJustRegistered: false));
  }

  /// Acknowledges the post-password-reset success view (#1366).
  void acknowledgePasswordResetSuccess() {
    if (!state.hasJustResetPassword) return;
    _emit(state.copyWith(hasJustResetPassword: false));
  }

  /// Clears pending email verification and returns to unauthenticated state.
  void clearPendingVerification() {
    if (state.status == AuthStatus.pendingEmailVerification) {
      _emit(const AppAuthState.unauthenticated());
    }
  }

  /// Clears transient inline error banners when user edits form inputs.
  void clearLastFailure() {
    if (state.lastFailure != null) {
      _emit(state.copyWith(lastFailure: null));
    }
  }

  /// Marks the active owner's local store as initialized (used by M5C/tests
  /// once onboarding or initial cloud replay completes).
  Future<void> markLocalStoreInitialized() => _serialize(() async {
    final currentUser = state.user;
    if (currentUser == null) return;
    final record = ReturningOwnerRecord(
      owner: currentUser.owner,
      email: currentUser.email,
      localStoreInitialized: true,
      lastAuthenticatedAtUtc: ref.read(cashFlowClockProvider).nowUtc(),
    );
    await ref.read(authMetadataStoreProvider).writeReturningOwner(record);
    _emit(state.copyWith(returningOwner: record, localStoreInitialized: true));
  });

  /// Signs out cleanly in strict teardown order:
  /// 1. Block old owner UI & clear active owner identity.
  /// 2. Dispose owner-scoped providers and await active SQLite `close()`.
  /// 3. Clear recovery guard & transient auth state (never delete SQLite DB
  ///    or pending outbox!).
  /// 4. Clear local session tokens and attempt remote revocation.
  Future<AuthSignOutResult> signOut({bool global = false}) => _serialize(
    () async {
      if (ref.read(authDebugPreviewActiveProvider)) {
        await _teardownActiveOwnerDatabase();
        ref
            .read(debugSessionProvider.notifier)
            .setSession(DebugSession.signedOut);
        return const AuthSignOutResult(localCleared: true, remoteRevoked: true);
      }

      // 1. Immediately clear active owner from UI & router state first.
      final previousReturning = state.returningOwner;
      _emit(
        AppAuthState(
          status: AuthStatus.authenticating,
          returningOwner: previousReturning,
        ),
      );

      // 2. Explicitly close and await the previous owner's SQLite handle.
      await _teardownActiveOwnerDatabase();

      // 3. Clear transient recovery context (keep returning-owner record and
      //    local SQLite file + outbox intact!).
      final metadata = ref.read(authMetadataStoreProvider);
      await metadata.clearRecoveryContext();
      await metadata.setPendingPkceFlow(false);
      ref.read(_pendingPkceContextProvider).active = false;

      // 4. Clear local session and attempt remote revocation.
      AuthSignOutResult result;
      try {
        final adapter = await ref.read(authAdapterProvider.future);
        result = await adapter.signOut(global: global);
      } on Object catch (error) {
        result = AuthSignOutResult(
          localCleared: true,
          remoteRevoked: false,
          remoteFailure: mapSupabaseAuthError(error),
        );
      }

      _emit(
        AppAuthState.unauthenticated(
          remoteLogoutIncomplete: !result.remoteRevoked,
        ),
      );
      return result;
    },
  );

  Future<void> _activateAuthenticatedOwner({
    required AuthSessionSnapshot session,
    required ReturningOwnerRecord? returningOwner,
    required bool justRegistered,
  }) async {
    final previousOwner = state.activeOwner;
    if (previousOwner != null && previousOwner != session.user.owner) {
      // Switching directly between owners: block old UI and await full SQLite
      // closure before binding the new owner identity.
      _emit(const AppAuthState(status: AuthStatus.authenticating));
      await _teardownActiveOwnerDatabase();
    }

    final isSameReturningOwner =
        returningOwner != null && returningOwner.owner == session.user.owner;
    final initialized = isSameReturningOwner
        ? returningOwner.localStoreInitialized
        : false;
    final updatedReturning = ReturningOwnerRecord(
      owner: session.user.owner,
      email: session.user.email,
      localStoreInitialized: initialized,
      lastAuthenticatedAtUtc: ref.read(cashFlowClockProvider).nowUtc(),
    );
    await ref
        .read(authMetadataStoreProvider)
        .writeReturningOwner(updatedReturning);

    _emit(
      AppAuthState(
        status: AuthStatus.authenticated,
        user: session.user,
        returningOwner: updatedReturning,
        hasJustRegistered: justRegistered,
        localStoreInitialized: initialized,
      ),
    );
  }

  /// Deterministically awaits closure of the active owner SQLite handle via
  /// the leaf [activeDatabaseTrackerProvider] (zero circular dependencies).
  Future<void> _teardownActiveOwnerDatabase() async {
    // Yield one microtask so Riverpod dependents detach before awaiting shared
    // SQLite close completion without introducing a Timer dependency.
    await Future<void>.microtask(() {});
    await ref.read(activeDatabaseTrackerProvider).closeActive();
  }
}
