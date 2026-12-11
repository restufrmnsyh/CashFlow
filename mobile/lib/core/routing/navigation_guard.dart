import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/bootstrap.dart';

const Set<String> unauthenticatedAuthPaths = {
  '/auth/welcome',
  '/auth/login',
  '/auth/register',
  '/auth/forgot',
  '/auth/reset',
  '/auth/verify',
};

/// Pure GoRouter guard enforcing `docs/NAVIGATION.md` redirect priority:
/// 1. Bootstrap loading or error -> `/boot`
/// 2. Recovery verified -> locked on `/auth/reset` (never shell!)
/// 3. Recovery pending -> `/auth/forgot` or `/auth/reset`
/// 4. Pending email verification -> `/auth/verify` (or `/auth/register`, `/auth/login`)
/// 5. Session revoked -> `/auth/login` (or auth screens, never shell!)
/// 6. Unauthenticated -> `/auth/welcome` (or other `/auth/*` routes)
/// 7. Authenticated without initialized local store / M5C onboarding -> `/onboarding`
/// 8. Authenticated & ready -> requested authorized route or `/home`
String? navigationRedirect(AsyncValue<BootstrapState> bootstrap, String path) {
  if (bootstrap.isLoading || bootstrap.hasError) {
    return path == '/boot' ? null : '/boot';
  }
  switch (bootstrap.requireValue) {
    case BootstrapState.bootstrapFailure:
      return path == '/boot' ? null : '/boot';
    case BootstrapState.signedOut:
      return unauthenticatedAuthPaths.contains(path) ? null : '/auth/welcome';
    case BootstrapState.sessionRevoked:
      return unauthenticatedAuthPaths.contains(path) ? null : '/auth/login';
    case BootstrapState.pendingEmailVerification:
      if (path == '/auth/verify' ||
          path == '/auth/register' ||
          path == '/auth/login') {
        return null;
      }
      return '/auth/verify';
    case BootstrapState.passwordRecoveryPending:
      if (path == '/auth/forgot' ||
          path == '/auth/reset' ||
          path == '/auth/login') {
        return null;
      }
      return '/auth/reset';
    case BootstrapState.passwordRecoveryVerified:
      // Fail-closed: recovery session can ONLY stay on `/auth/reset` until
      // password update completes or recovery is explicitly cancelled.
      return path == '/auth/reset' ? null : '/auth/reset';
    case BootstrapState.onboardingRequired:
      return path == '/onboarding' ? null : '/onboarding';
    case BootstrapState.previewReady:
      if (path == '/boot' ||
          path == '/onboarding' ||
          unauthenticatedAuthPaths.contains(path)) {
        return '/home';
      }
      return null;
  }
}
