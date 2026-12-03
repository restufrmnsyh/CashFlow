import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppBuildMode { debug, profile, release }

enum DebugSession { signedOut, preview }

final appBuildModeProvider = Provider<AppBuildMode>(
  (ref) => kReleaseMode
      ? AppBuildMode.release
      : kProfileMode
      ? AppBuildMode.profile
      : AppBuildMode.debug,
);

// kDebugMode is a compile-time gate; even a provider override cannot enable
// fixtures in an actual release/profile artifact. These hold no account/data.
final debugPreviewEnabledProvider = Provider<bool>(
  (ref) => kDebugMode && ref.watch(appBuildModeProvider) == AppBuildMode.debug,
);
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
