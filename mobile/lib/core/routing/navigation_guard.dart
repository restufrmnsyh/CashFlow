import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/bootstrap.dart';

String? navigationRedirect(AsyncValue<BootstrapState> bootstrap, String path) {
  if (bootstrap.isLoading || bootstrap.hasError) {
    return path == '/boot' ? null : '/boot';
  }
  switch (bootstrap.requireValue) {
    case BootstrapState.signedOut:
      return path == '/auth/welcome' ? null : '/auth/welcome';
    case BootstrapState.onboardingRequired:
      return path == '/onboarding' ? null : '/onboarding';
    case BootstrapState.previewReady:
      return const ['/boot', '/auth/welcome', '/onboarding'].contains(path)
          ? '/home'
          : null;
  }
}
