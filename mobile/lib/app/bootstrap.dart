import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/application/auth_controllers.dart';
import '../features/auth/domain/auth_models.dart';
import '../features/settings/application/appearance.dart';

/// Authoritative application gate state used by GoRouter redirects.
enum BootstrapState {
  /// No authenticated owner; user may browse auth routes (`/auth/*`).
  signedOut,

  /// Signup completed remotely; awaiting 6-digit email OTP verification.
  pendingEmailVerification,

  /// Password recovery requested; awaiting 6-digit recovery OTP.
  passwordRecoveryPending,

  /// Recovery OTP verified; locked on `/auth/reset` until password update.
  passwordRecoveryVerified,

  /// Stored session was rejected/revoked; prompt re-login on `/auth/login`.
  sessionRevoked,

  /// Authenticated owner awaiting M5C onboarding / M6B initial cloud replay
  /// (or debug onboarding gate).
  onboardingRequired,

  /// Authenticated owner whose local store is ready (or debug preview ready).
  previewReady,

  /// Fatal bootstrap / storage initialization failure requiring retry on `/boot`.
  bootstrapFailure,
}

BootstrapState mapAuthStateToBootstrap(AppAuthState auth) {
  switch (auth.status) {
    case AuthStatus.bootstrapping:
      return BootstrapState.signedOut;
    case AuthStatus.unauthenticated:
      return BootstrapState.signedOut;
    case AuthStatus.pendingEmailVerification:
      return BootstrapState.pendingEmailVerification;
    case AuthStatus.authenticating:
      if (auth.recoveryContext != null) {
        return auth.recoveryContext!.verified
            ? BootstrapState.passwordRecoveryVerified
            : BootstrapState.passwordRecoveryPending;
      }
      if (auth.pendingEmail != null && !auth.hasActiveOwnerSession) {
        return BootstrapState.pendingEmailVerification;
      }
      if (auth.hasActiveOwnerSession) {
        return auth.canEnterFinancialShell
            ? BootstrapState.previewReady
            : BootstrapState.onboardingRequired;
      }
      return BootstrapState.signedOut;
    case AuthStatus.passwordRecoveryPending:
      return BootstrapState.passwordRecoveryPending;
    case AuthStatus.passwordRecoveryVerified:
      return BootstrapState.passwordRecoveryVerified;
    case AuthStatus.sessionRevoked:
      return BootstrapState.sessionRevoked;
    case AuthStatus.bootstrapFailure:
      return BootstrapState.bootstrapFailure;
    case AuthStatus.authenticated:
    case AuthStatus.sessionRefreshPending:
    case AuthStatus.offlineReturningOwner:
      if (auth.hasJustRegistered) {
        return BootstrapState.pendingEmailVerification;
      }
      return auth.canEnterFinancialShell
          ? BootstrapState.previewReady
          : BootstrapState.onboardingRequired;
  }
}

/// Runs one-time cold-start initialization (appearance preference + persisted
/// auth restore) without re-entering loading state on later auth transitions.
final coldStartBootstrapProvider = FutureProvider<void>((ref) async {
  // Read once: changing appearance must never reset branch stacks via /boot.
  await ref.read(appearancePreferenceProvider.future);
  if (!ref.watch(authDebugPreviewActiveProvider)) {
    await ref.read(authControllerProvider.notifier).bootstrap();
  }
});

/// Synchronous router gate derived from [coldStartBootstrapProvider] and
/// [authControllerProvider]. Prevents spurious `/boot` redirects during
/// in-flight login/register/OTP/logout transitions.
final appGateStateProvider = Provider<AsyncValue<BootstrapState>>((ref) {
  final coldStart = ref.watch(coldStartBootstrapProvider);
  if (coldStart.isLoading) {
    return const AsyncValue.loading();
  }
  if (coldStart.hasError) {
    return AsyncValue.error(coldStart.error!, coldStart.stackTrace!);
  }
  final auth = ref.watch(authControllerProvider);
  if (auth.status == AuthStatus.bootstrapping) {
    return const AsyncValue.loading();
  }
  if (auth.status == AuthStatus.bootstrapFailure) {
    return AsyncValue.error(
      auth.lastFailure ?? StateError('Auth bootstrap failed'),
      StackTrace.current,
    );
  }
  return AsyncValue.data(mapAuthStateToBootstrap(auth));
});

/// FutureProvider mirror of [appGateStateProvider] for callers awaiting cold
/// start completion via `.future`.
final applicationBootstrapProvider = FutureProvider<BootstrapState>((
  ref,
) async {
  await ref.watch(coldStartBootstrapProvider.future);
  final auth = ref.watch(authControllerProvider);
  if (auth.status == AuthStatus.bootstrapFailure) {
    throw auth.lastFailure ?? StateError('Auth bootstrap failed');
  }
  return mapAuthStateToBootstrap(auth);
});
