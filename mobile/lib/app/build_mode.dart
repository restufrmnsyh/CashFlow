import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppBuildMode { debug, profile, release }

final appBuildModeProvider = Provider<AppBuildMode>(
  (ref) => kReleaseMode
      ? AppBuildMode.release
      : kProfileMode
      ? AppBuildMode.profile
      : AppBuildMode.debug,
);
