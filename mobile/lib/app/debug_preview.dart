import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/supabase_config.dart';
import 'build_mode.dart';

export 'build_mode.dart';

enum DebugSession { signedOut, preview }

// kDebugMode is a compile-time gate; even a provider override cannot enable
// fixtures in an actual release/profile artifact. These hold no account/data.
final debugPreviewRequestedProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('CASHFLOW_DEBUG_PREVIEW'),
);

final debugPreviewEnabledProvider = Provider<bool>((ref) {
  if (!kDebugMode ||
      ref.watch(appBuildModeProvider) != AppBuildMode.debug ||
      !ref.watch(debugPreviewRequestedProvider)) {
    return false;
  }
  final config = ref.watch(supabaseConfigProvider);
  return config is SupabaseConfigMissing &&
      config.environment == CashFlowEnvironment.local &&
      !config.hasAuthInput;
});
final debugSessionProvider =
    NotifierProvider<DebugSessionController, DebugSession>(
      DebugSessionController.new,
    );
final debugOnboardingProvider =
    NotifierProvider<DebugOnboardingController, bool>(
      DebugOnboardingController.new,
    );

class DebugSessionController extends Notifier<DebugSession> {
  @override
  DebugSession build() => ref.watch(debugPreviewEnabledProvider)
      ? DebugSession.preview
      : DebugSession.signedOut;
  void setSession(DebugSession value) {
    if (ref.read(debugPreviewEnabledProvider)) state = value;
  }
}

class DebugOnboardingController extends Notifier<bool> {
  @override
  bool build() => ref.watch(debugPreviewEnabledProvider);
  void setCompleted(bool value) {
    if (ref.read(debugPreviewEnabledProvider)) state = value;
  }
}
