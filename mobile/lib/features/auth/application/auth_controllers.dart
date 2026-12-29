import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/debug_preview.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/database/owner_identity.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../synchronization/application/sync_push_worker.dart';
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
  (ref) => AuthMetadataStore(
    ref.watch(secureKeyValueStoreProvider),
    keyNamespace: authStorageNamespaceForConfig(
      ref.watch(supabaseConfigProvider),
    ),
  ),
);

/// Durable device flag independent of the secure session store.
final authTerminationBarrierProvider = Provider<AuthTerminationBarrier>(
  (ref) => AuthTerminationBarrier(
    SharedPreferencesAsync(),
    keyNamespace: authStorageNamespaceForConfig(
      ref.watch(supabaseConfigProvider),
    ),
  ),
);

// Optional override hook for injecting a fake or isolated [AuthAdapter] in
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
  return true;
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
  bool _terminationPending = false;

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

    if (ref.watch(authAdapterOverrideProvider) == null) {
      final config = ref.watch(supabaseConfigProvider);
      final message = switch (config) {
        SupabaseConfigInvalid(:final message) => message,
        SupabaseConfigMissing(
          :final message,
          :final environment,
          :final hasAuthInput,
          :final explicitEnvironment,
        )
            when (explicitEnvironment &&
                    environment != CashFlowEnvironment.local) ||
                hasAuthInput =>
          message,
        _ => null,
      };
      if (message != null) {
        return AppAuthState(
          status: AuthStatus.bootstrapFailure,
          lastFailure: AuthConfigurationFailure(message),
        );
      }
      if (config is SupabaseConfigMissing) {
        return const AppAuthState.unauthenticated();
      }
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

  /// Resolve the durable guard before asking GoTrue to restore credentials.
  Future<void> bootstrap() => _serialize(() async {
    if (_disposed ||
        ref.read(authDebugPreviewActiveProvider) ||
        state.lastFailure is AuthConfigurationFailure) {
      return;
    }
    if (ref.read(authAdapterOverrideProvider) == null &&
        ref.read(supabaseConfigProvider) is! SupabaseConfigReady) {
      return;
    }
    if (_initialized && state.status != AuthStatus.bootstrapFailure) return;

    _emit(const AppAuthState.bootstrapping());
    final timer = kDebugMode ? (Stopwatch()..start()) : null;
    var stage = 'termination check';
    try {
      final metadata = ref.read(authMetadataStoreProvider);
      if (_terminationPending ||
          await ref.read(authTerminationBarrierProvider).isActive()) {
        await _terminateSession(reportRemote: false);
        return;
      }
      stage = 'secure lifecycle read';
      final lifecycle = await metadata.readLifecycle();
      if (lifecycle is StoredSessionTermination) {
        await _terminateSession(reportRemote: false);
        return;
      }
      stage = 'auth client initialization';
      final adapter = await ref.read(authAdapterProvider.future);
      if (_disposed) return;
      _bindAdapterEvents(adapter);

      if (lifecycle is NoStoredAuthLifecycle) {
        stage = 'secure session lookup';
        if (await adapter.hasStoredSession()) {
          // Old or orphaned credentials have no recorded sign-in provenance.
          await _terminateSession(
            reportRemote: false,
            notice: const RecoveryContextInvalidFailure(),
          );
        } else {
          _emit(const AppAuthState.unauthenticated());
          _initialized = true;
        }
        return;
      }

      stage = 'session restore';
      final restore = await adapter.restoreSession();
      if (_disposed) return;
      if (lifecycle case StoredRecoverySession(:final context)) {
        await _restoreRecovery(context, restore);
        _initialized = state.status != AuthStatus.bootstrapFailure;
        return;
      }

      final returning = await metadata.readReturningOwner();
      final userId = (lifecycle as StoredNormalSession).userId;
      switch (restore) {
        case AuthRestoreAuthenticated(:final session)
            when !session.isRecoverySession && session.user.userId == userId:
          await _activateAuthenticatedOwner(
            session: session,
            returningOwner: returning,
            justRegistered: false,
          );
        case AuthRestoreNetworkOffline(:final cachedSession)
            when cachedSession != null &&
                !cachedSession.isRecoverySession &&
                cachedSession.user.userId == userId:
          _emit(
            AppAuthState(
              status: AuthStatus.offlineReturningOwner,
              user: cachedSession.user,
              returningOwner: returning,
              localStoreInitialized:
                  returning?.owner == cachedSession.user.owner &&
                  returning!.localStoreInitialized,
            ),
          );
        case AuthRestoreRevoked(:final failure):
          await _terminateRevokedSession(
            failure: failure,
            returningOwner: returning,
          );
        case AuthRestoreNone():
          await _terminateSession(reportRemote: false);
        default:
          await _terminateSession(
            reportRemote: false,
            notice: const RecoveryContextInvalidFailure(),
          );
      }
      _initialized = state.status != AuthStatus.bootstrapFailure;
      if (timer != null) {
        debugPrint(
          'CashFlow auth bootstrap completed in ${timer.elapsedMilliseconds}ms (${state.status.name}).',
        );
      }
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('CashFlow auth bootstrap: $stage (${error.runtimeType}).');
      }
      _initialized = false;
      _emit(
        const AppAuthState(
          status: AuthStatus.bootstrapFailure,
          lastFailure: AuthStorageFailure(),
        ),
      );
    }
  });

  Future<void> _restoreRecovery(
    RecoveryContext context,
    AuthRestoreResult restore,
  ) async {
    final session = switch (restore) {
      AuthRestoreAuthenticated(:final session) => session,
      AuthRestoreNetworkOffline(:final cachedSession) => cachedSession,
      _ => null,
    };
    if (context.verified && session?.user.userId == context.userId ||
        !context.verified &&
            (restore is AuthRestoreNone ||
                restore is AuthRestoreNetworkOffline && session == null)) {
      _emitRecovery(context);
      return;
    }

    await _terminateSession(
      reportRemote: false,
      notice: const RecoveryContextInvalidFailure(),
    );
  }

  void _emitRecovery(RecoveryContext context, {AuthFailure? failure}) {
    _emit(
      AppAuthState(
        status: context.verified
            ? AuthStatus.passwordRecoveryVerified
            : AuthStatus.passwordRecoveryPending,
        pendingEmail: context.email,
        recoveryContext: context,
        lastFailure: failure,
      ),
    );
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
        if (_disposed ||
            !_initialized ||
            _terminationPending ||
            ref.read(authDebugPreviewActiveProvider)) {
          return;
        }

        final recovery = state.recoveryContext;
        final session = event.session;
        if (recovery != null) {
          // Only the explicit OTP operation may advance a pending recovery.
          if (recovery.verified &&
              session != null &&
              recovery.userId != session.user.userId) {
            await _terminateSession(
              reportRemote: false,
              notice: const RecoveryContextInvalidFailure(),
            );
          }
          return;
        }
        switch (event.kind) {
          case AuthAdapterEventKind.initialSession:
            return;
          case AuthAdapterEventKind.passwordRecovery:
            if (session != null &&
                (state.hasActiveOwnerSession ||
                    await (_activeAdapter?.hasStoredSession() ??
                        Future.value(false)))) {
              await _terminateSession(
                reportRemote: false,
                notice: const RecoveryContextInvalidFailure(),
              );
            }
          case AuthAdapterEventKind.signedIn:
          case AuthAdapterEventKind.tokenRefreshed:
          case AuthAdapterEventKind.userUpdated:
            if (state.hasActiveOwnerSession &&
                session != null &&
                !session.isRecoverySession &&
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
            if (state.hasActiveOwnerSession) {
              await _terminateSession(reportRemote: false);
            }
          case AuthAdapterEventKind.sessionRevoked:
            if (!state.hasActiveOwnerSession) return;
            final failure = event.failure ?? const SessionRevokedFailure();
            await _terminateRevokedSession(
              failure: failure,
              returningOwner: state.returningOwner,
            );
        }
      });

  bool get _interactiveAuthBlocked =>
      _terminationPending ||
      state.status == AuthStatus.bootstrapFailure ||
      state.recoveryContext != null;

  /// Registers a new account and moves into pending email verification.
  Future<AuthFailure?> register({
    required String email,
    required String password,
  }) => _serialize(() async {
    if (_interactiveAuthBlocked) return const AuthStorageFailure();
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
        if (_interactiveAuthBlocked) return const AuthStorageFailure();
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
    if (_interactiveAuthBlocked) return const AuthStorageFailure();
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
      await metadata.clearSessionLifecycle();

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
    if (_terminationPending ||
        state.status == AuthStatus.bootstrapFailure ||
        state.hasActiveOwnerSession) {
      return const AuthStorageFailure();
    }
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

  /// Keep the durable recovery marker ahead of any GoTrue session write.
  Future<AuthFailure?> submitPasswordReset({
    String? otpCode,
    required String newPassword,
  }) => _serialize(() async {
    if (_terminationPending || state.status == AuthStatus.bootstrapFailure) {
      return const CredentialCleanupFailure();
    }
    final metadata = ref.read(authMetadataStoreProvider);
    final initial = state.recoveryContext;
    if (initial == null) return const RecoveryContextInvalidFailure();
    var recovery = initial;
    var exchangeStarted = false;
    _emit(state.copyWith(status: AuthStatus.authenticating, lastFailure: null));
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      _bindAdapterEvents(adapter);
      if (!recovery.verified) {
        final cleanedOtp = AuthValidators.sanitizeOtp(otpCode ?? '');
        if (AuthValidators.validateOtp(cleanedOtp) != null) {
          const failure = InvalidOrExpiredOtpFailure();
          _emitRecovery(recovery, failure: failure);
          return failure;
        }
        await metadata.writeRecoveryContext(recovery);
        exchangeStarted = true;
        final session = await adapter.verifyRecoveryOtp(
          email: recovery.email,
          token: cleanedOtp,
        );
        if (AuthValidators.normalizeEmail(session.user.email) !=
            recovery.email) {
          throw const RecoveryContextInvalidFailure();
        }
        recovery = recovery.copyWith(
          userId: session.user.userId,
          verified: true,
        );
        await metadata.writeRecoveryContext(recovery);
        exchangeStarted = false;
      }

      await adapter.updatePassword(newPassword: newPassword);
      final result = await _terminateSession(passwordReset: true);
      return result.cleanupFailure;
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      if (exchangeStarted && failure is! InvalidOrExpiredOtpFailure) {
        // The server may already have issued a session even if persistence or
        // the response failed. Cancellation must retain a durable barrier.
        final result = await _terminateSession(
          notice: failure,
          reportRemote: false,
        );
        return result.cleanupFailure ?? failure;
      }
      _emitRecovery(recovery, failure: failure);
      return failure;
    }
  });

  Future<void> cancelPasswordRecovery() => _serialize(() async {
    await _terminateSession(reportRemote: false);
  });

  /// Explicitly refreshes the current session (e.g., on app resume or manual
  /// retry from offline returning-owner state).
  Future<AuthFailure?> refreshSession() => _serialize(() async {
    if (!state.hasActiveOwnerSession || state.isDebugPreview) return null;
    final previousStatus = state.status;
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
        case AuthRefreshStale():
          // Superseded by logout, account switch, or concurrent SDK refresh.
          // Never modify another owner's state, and never leave this owner
          // permanently stuck in `sessionRefreshPending`.
          if (state.status == AuthStatus.sessionRefreshPending &&
              state.user?.owner == currentUser.owner) {
            final restoredStatus =
                previousStatus == AuthStatus.sessionRefreshPending
                ? AuthStatus.authenticated
                : previousStatus;
            _emit(state.copyWith(status: restoredStatus));
          }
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
          return await _terminateRevokedSession(
            failure: failure,
            returningOwner: previousReturning,
          );
      }
    } on Object catch (error) {
      final failure = mapSupabaseAuthError(error);
      if (failure is NetworkAuthFailure) {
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
      return _terminateRevokedSession(
        failure: failure,
        returningOwner: previousReturning,
      );
    }
  });

  /// Escalates a session revocation observed outside [AuthController] (such as
  /// during a sync push/pull pass) into the unified M5B durable termination
  /// barrier, strictly scoped to [expectedOwner].
  Future<void> handleObservedSessionRevocation({
    required OwnerIdentity expectedOwner,
    required AuthFailure failure,
  }) => _serialize(() async {
    if (!state.hasActiveOwnerSession ||
        state.isDebugPreview ||
        state.activeOwner != expectedOwner) {
      return;
    }
    await _terminateRevokedSession(
      failure: failure,
      returningOwner: state.returningOwner,
    );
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
  /// once authorized local onboarding completes).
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

  /// Reconciles `ReturningOwnerRecord(localStoreInitialized: true)` for an
  /// active owner whose local SQLite store already has committed onboarding
  /// (e.g., after Owner B logged in/out and Owner A re-authenticated).
  ///
  /// Best-effort on encrypted metadata write failure: SQLite remains the source
  /// of truth for local onboarding completion and never marks cloud checkpoints
  /// initialized.
  Future<bool> syncReturningOwnerInitialized(OwnerIdentity expectedOwner) =>
      _serialize(() async {
        final currentUser = state.user;
        if (!state.hasActiveOwnerSession ||
            currentUser == null ||
            currentUser.owner != expectedOwner) {
          return false;
        }
        final record = ReturningOwnerRecord(
          owner: currentUser.owner,
          email: currentUser.email,
          localStoreInitialized: true,
          lastAuthenticatedAtUtc: ref.read(cashFlowClockProvider).nowUtc(),
        );
        var metadataPersisted = true;
        try {
          await ref.read(authMetadataStoreProvider).writeReturningOwner(record);
        } on Object {
          metadataPersisted = false;
        }
        if (state.hasActiveOwnerSession && state.user?.owner == expectedOwner) {
          _emit(
            state.copyWith(
              returningOwner: metadataPersisted ? record : state.returningOwner,
              localStoreInitialized: true,
            ),
          );
        }
        return metadataPersisted;
      });

  /// Requests a provider-issued 6-digit reauthentication nonce for an active
  /// authenticated session (used when Secure Password Change requires recent
  /// authentication). Respects resend cooldown.
  Future<AuthFailure?> requestReauthentication() => _serialize(() async {
    if (!state.hasActiveOwnerSession ||
        state.isDebugPreview ||
        state.status == AuthStatus.offlineReturningOwner) {
      return const NetworkAuthFailure(
        'Perubahan keamanan akun memerlukan sesi online yang aktif.',
      );
    }
    final now = ref.read(cashFlowClockProvider).nowUtc();
    final cooldown = state.resendCooldownUntilUtc;
    if (cooldown != null && now.isBefore(cooldown)) {
      final remaining = cooldown.difference(now).inSeconds.clamp(1, 60);
      return RateLimitFailure(
        retryAfterSeconds: remaining,
        message: 'Tunggu $remaining detik sebelum meminta kode baru.',
      );
    }
    final expectedOwner = state.activeOwner;
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      await adapter.requestReauthentication();
      if (state.activeOwner != expectedOwner) {
        return const SessionRevokedFailure();
      }
      _emit(
        state.copyWith(
          resendCooldownUntilUtc: ref
              .read(cashFlowClockProvider)
              .nowUtc()
              .add(_resendCooldown),
          lastFailure: null,
        ),
      );
      return null;
    } on Object catch (error) {
      if (state.activeOwner != expectedOwner) {
        return const SessionRevokedFailure();
      }
      final failure = mapSupabaseAuthError(error);
      if (failure is SessionRevokedFailure) {
        return await _terminateRevokedSession(
          failure: failure,
          returningOwner: state.returningOwner,
        );
      }
      if (failure is RateLimitFailure) {
        _emit(
          state.copyWith(
            resendCooldownUntilUtc: ref
                .read(cashFlowClockProvider)
                .nowUtc()
                .add(Duration(seconds: failure.retryAfterSeconds)),
            lastFailure: failure,
          ),
        );
      }
      return failure;
    }
  });

  /// Updates the password for an active online authenticated session using the
  /// provider's `updateUser(currentPassword, password, nonce)` contract.
  ///
  /// Never bypasses Secure Password Change policy, never stores passwords, and
  /// preserves the active owner's local ledger and outbox on both success and
  /// error. If the provider responds with [ReauthenticationRequiredFailure] on
  /// an attempt without a nonce, triggers `reauthenticate()` once so the user
  /// receives the 6-digit verification code.
  Future<AuthFailure?> changePassword({
    required String currentPassword,
    required String newPassword,
    String? nonce,
  }) => _serialize(() async {
    if (state.isDebugPreview) {
      return const AuthConfigurationFailure(
        'Ubah kata sandi hanya tersedia pada akun Supabase yang terautentikasi.',
      );
    }
    if (!state.hasActiveOwnerSession || state.recoveryContext != null) {
      return const SessionRevokedFailure();
    }
    if (state.status == AuthStatus.offlineReturningOwner) {
      return const NetworkAuthFailure(
        'Mengubah kata sandi memerlukan koneksi internet dan sesi aktif.',
      );
    }
    if (currentPassword.isEmpty) {
      return const CurrentPasswordIncorrectFailure(
        'Masukkan kata sandi saat ini.',
      );
    }
    final policyError = AuthValidators.validateNewPassword(newPassword);
    if (policyError != null) {
      return PasswordPolicyFailure(policyError);
    }
    if (currentPassword == newPassword) {
      return const PasswordPolicyFailure(
        'Kata sandi baru harus berbeda dari kata sandi saat ini.',
      );
    }
    final trimmedNonce = nonce?.trim();
    if (trimmedNonce != null && trimmedNonce.isNotEmpty) {
      final otpError = AuthValidators.validateOtp(trimmedNonce);
      if (otpError != null) {
        return InvalidOrExpiredOtpFailure(otpError);
      }
    }

    final expectedOwner = state.activeOwner;
    final previousReturning = state.returningOwner;
    try {
      final adapter = await ref.read(authAdapterProvider.future);
      await adapter.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
        nonce: trimmedNonce,
      );
      if (state.activeOwner != expectedOwner) {
        return const SessionRevokedFailure();
      }
      _emit(state.copyWith(lastFailure: null, resendCooldownUntilUtc: null));
      return null;
    } on Object catch (error) {
      if (state.activeOwner != expectedOwner) {
        return const SessionRevokedFailure();
      }
      final failure = mapSupabaseAuthError(error);
      if (failure is SessionRevokedFailure) {
        return await _terminateRevokedSession(
          failure: failure,
          returningOwner: previousReturning,
        );
      }
      if (failure is ReauthenticationRequiredFailure &&
          (trimmedNonce == null || trimmedNonce.isEmpty)) {
        // Automatically request a 6-digit reauthentication nonce once so the
        // UI can prompt the user without bypassing Secure Password Change.
        final now = ref.read(cashFlowClockProvider).nowUtc();
        final cooldown = state.resendCooldownUntilUtc;
        if (cooldown == null || !now.isBefore(cooldown)) {
          try {
            final adapter = await ref.read(authAdapterProvider.future);
            await adapter.requestReauthentication();
            if (state.activeOwner != expectedOwner) {
              return const SessionRevokedFailure();
            }
            _emit(
              state.copyWith(
                resendCooldownUntilUtc: ref
                    .read(cashFlowClockProvider)
                    .nowUtc()
                    .add(_resendCooldown),
              ),
            );
          } on Object catch (reauthError) {
            if (state.activeOwner != expectedOwner) {
              return const SessionRevokedFailure();
            }
            final mappedReauth = mapSupabaseAuthError(reauthError);
            if (mappedReauth is RateLimitFailure) {
              _emit(
                state.copyWith(
                  resendCooldownUntilUtc: ref
                      .read(cashFlowClockProvider)
                      .nowUtc()
                      .add(Duration(seconds: mappedReauth.retryAfterSeconds)),
                ),
              );
              return mappedReauth;
            }
          }
        }
      }
      return failure;
    }
  });

  Future<AuthSignOutResult> signOut({bool global = false}) =>
      _serialize(() async {
        if (ref.read(authDebugPreviewActiveProvider)) {
          await _teardownActiveOwnerDatabase();
          ref
              .read(debugSessionProvider.notifier)
              .setSession(DebugSession.signedOut);
          return const AuthSignOutResult(
            localCleared: true,
            remoteRevoked: false,
          );
        }
        return _terminateSession(global: global);
      });

  /// Terminates a revoked or storage-failed session through the exact same
  /// durable barrier and SQLite teardown path as logout, preserving the
  /// returning owner record, ledger, and pending outbox.
  ///
  /// Must only be called from within an already-serialized controller action.
  Future<AuthFailure> _terminateRevokedSession({
    required AuthFailure failure,
    required ReturningOwnerRecord? returningOwner,
  }) async {
    final result = await _terminateSession(
      reportRemote: false,
      notice: failure,
    );
    if (result.cleanupFailure != null ||
        state.status == AuthStatus.bootstrapFailure) {
      return result.cleanupFailure ?? const CredentialCleanupFailure();
    }
    _emit(
      AppAuthState(
        status: AuthStatus.sessionRevoked,
        returningOwner: returningOwner,
        lastFailure: failure,
      ),
    );
    return failure;
  }

  Future<AuthSignOutResult> _terminateSession({
    bool global = false,
    bool passwordReset = false,
    bool reportRemote = true,
    AuthFailure? notice,
  }) async {
    _terminationPending = true;
    _initialized = false;
    ref.read(_pendingPkceContextProvider).active = false;
    _emit(const AppAuthState(status: AuthStatus.authenticating));
    final metadata = ref.read(authMetadataStoreProvider);
    final barrier = ref.read(authTerminationBarrierProvider);

    // These writes are intentionally independent. Either fence is enough to
    // prevent restore, and a failed write must not skip credential cleanup.
    try {
      await barrier.activate();
    } on Object {
      // The encrypted termination record is a second persistence boundary.
    }
    try {
      await metadata.writeSessionTermination();
    } on Object {
      // The device flag can survive inaccessible encrypted storage.
    }

    AuthSignOutResult? result;
    try {
      await _teardownActiveOwnerDatabase();
      final adapter = await ref.read(authAdapterProvider.future);
      result = await adapter.signOut(global: global);
      if (result.localCleared) {
        await metadata.setPendingPkceFlow(false);
        if (await metadata.readPendingPkceFlow()) {
          throw const CredentialCleanupFailure();
        }
        await metadata.clearSessionLifecycle();
        if (await metadata.readLifecycle() is! NoStoredAuthLifecycle) {
          throw const CredentialCleanupFailure();
        }
        await barrier.clear();
        if (await barrier.isActive()) throw const CredentialCleanupFailure();

        _terminationPending = false;
        _initialized = true;
        _emit(
          AppAuthState.unauthenticated(
            lastFailure: notice,
            hasJustResetPassword: passwordReset,
            remoteLogoutIncomplete: reportRemote && !result.remoteRevoked,
          ),
        );
        return result;
      }
    } on Object {
      // Retain the in-memory block and any durable barrier until retry.
    }
    const failure = CredentialCleanupFailure();
    _emit(
      const AppAuthState(
        status: AuthStatus.bootstrapFailure,
        lastFailure: failure,
      ),
    );
    return AuthSignOutResult(
      localCleared: result?.localCleared ?? false,
      remoteRevoked: result?.remoteRevoked ?? false,
      remoteFailure: result?.remoteFailure,
      cleanupFailure: failure,
    );
  }

  Future<void> _activateAuthenticatedOwner({
    required AuthSessionSnapshot session,
    required ReturningOwnerRecord? returningOwner,
    required bool justRegistered,
  }) async {
    if (session.isRecoverySession || _terminationPending) {
      throw const RecoveryContextInvalidFailure();
    }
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
    await ref
        .read(authMetadataStoreProvider)
        .writeNormalSession(session.user.userId);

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

  /// Deterministically cancels any active foreground sync worker and awaits
  /// closure of the active owner SQLite handle via leaf trackers (zero circular
  /// dependencies).
  Future<void> _teardownActiveOwnerDatabase() async {
    await ref.read(activeSyncWorkerTrackerProvider).cancelAndWaitActive();
    // Yield one microtask so Riverpod dependents detach before awaiting shared
    // SQLite close completion without introducing a Timer dependency.
    await Future<void>.microtask(() {});
    await ref.read(activeDatabaseTrackerProvider).closeActive();
  }
}
