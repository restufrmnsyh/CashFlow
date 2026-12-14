import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/application/auth_controllers.dart';
import '../features/auth/domain/auth_models.dart';
import '../features/onboarding/application/onboarding_controllers.dart';
import '../features/onboarding/domain/onboarding_models.dart';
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

  /// Authenticated owner whose local SQLite DB / remote cloud footprint check
  /// is currently resolving (stays on `/boot` so no wrong shell flashes).
  ownerStoreLoading,

  /// Authenticated owner blocked from onboarding/shell (e.g. M6 initial cloud
  /// replay required, remote history detected, remote probe failed,
  /// unauthorized staging/production account, or debug onboarding preview).
  onboardingRequired,

  /// Authenticated owner explicitly authorized for M5C local-only onboarding
  /// with verified empty remote cloud footprint (cloud sync still inactive).
  authorizedOnboarding,

  /// Atomic local onboarding just committed; displaying `#1430` completion
  /// screen until user taps "Buka beranda".
  onboardingComplete,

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

BootstrapState mapOwnerBootstrapToState(
  AppAuthState auth,
  OwnerBootstrapState ownerBootstrap,
) {
  if (auth.isDebugPreview ||
      !auth.hasActiveOwnerSession ||
      auth.hasJustRegistered) {
    return mapAuthStateToBootstrap(auth);
  }
  switch (ownerBootstrap.status) {
    case OwnerBootstrapStatus.idle:
    case OwnerBootstrapStatus.loading:
      return BootstrapState.ownerStoreLoading;
    case OwnerBootstrapStatus.bootstrapBlocked:
      return BootstrapState.onboardingRequired;
    case OwnerBootstrapStatus.authorizedOnboarding:
      return BootstrapState.authorizedOnboarding;
    case OwnerBootstrapStatus.onboardingJustCompleted:
      return BootstrapState.onboardingComplete;
    case OwnerBootstrapStatus.ready:
      return BootstrapState.previewReady;
    case OwnerBootstrapStatus.storageFailure:
      return BootstrapState.bootstrapFailure;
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

/// Synchronous router gate derived from [coldStartBootstrapProvider],
/// [authControllerProvider], and [ownerBootstrapControllerProvider].
/// Prevents spurious `/boot` redirects during in-flight login/register/OTP/logout
/// transitions while enforcing fail-closed M5C ownership resolution.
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
  if (!auth.isDebugPreview &&
      auth.hasActiveOwnerSession &&
      !auth.hasJustRegistered) {
    final ownerBootstrap = ref.watch(ownerBootstrapControllerProvider);
    if (ownerBootstrap.status == OwnerBootstrapStatus.storageFailure) {
      return AsyncValue.error(
        ownerBootstrap.storageFailure ??
            StateError('Owner database inspection failed'),
        StackTrace.current,
      );
    }
    return AsyncValue.data(mapOwnerBootstrapToState(auth, ownerBootstrap));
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
  if (!auth.isDebugPreview &&
      auth.hasActiveOwnerSession &&
      !auth.hasJustRegistered) {
    final ownerBootstrap = ref.watch(ownerBootstrapControllerProvider);
    if (ownerBootstrap.status == OwnerBootstrapStatus.storageFailure) {
      throw ownerBootstrap.storageFailure ??
          StateError('Owner database inspection failed');
    }
    return mapOwnerBootstrapToState(auth, ownerBootstrap);
  }
  return mapAuthStateToBootstrap(auth);
});
