import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/settings/application/appearance.dart';
import 'debug_preview.dart';

/// Future identity/storage adapters resolve these gates before exposing routes.
/// This milestone has no authenticated owner or database.
enum BootstrapState { signedOut, onboardingRequired, previewReady }

final applicationBootstrapProvider = FutureProvider<BootstrapState>((
  ref,
) async {
  final preview = ref.watch(debugPreviewEnabledProvider);
  final session = ref.watch(debugSessionProvider);
  final onboarded = ref.watch(debugOnboardingProvider);
  // Read once: changing appearance must never reset branch stacks via /boot.
  await ref.read(appearancePreferenceProvider.future);
  if (!preview || session != DebugSession.preview) {
    return BootstrapState.signedOut;
  }
  return onboarded
      ? BootstrapState.previewReady
      : BootstrapState.onboardingRequired;
});
