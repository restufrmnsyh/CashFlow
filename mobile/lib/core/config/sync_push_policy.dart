import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/build_mode.dart';
import '../database/owner_identity.dart';
import 'supabase_config.dart';

/// Explicit fail-closed reason explaining why manual M6A push sync is blocked.
enum SyncPushBlockReason {
  /// Production environment permanently disables incomplete M6A push sync.
  productionDisabled,

  /// Release builds permanently disable incomplete M6A push sync.
  releaseBuildDisabled,

  /// Explicit M6A local/test push rollout flag is not enabled.
  featureFlagDisabled,

  /// M1–M4 debug preview session does not have a real Supabase owner session.
  debugPreviewDisabled,

  /// Active owner is signed in offline (no verified online session).
  offlineSession,

  /// No active non-recovery owner session is present.
  unauthenticated,

  /// Supabase client configuration is missing or invalid.
  unconfiguredSupabase,
}

/// Result of evaluating [SyncPushPolicy] for a manual foreground push request.
@immutable
final class SyncPushAuthorizationDecision {
  const SyncPushAuthorizationDecision.authorized({required this.reasonLabel})
    : isAuthorized = true,
      blockReason = null;

  const SyncPushAuthorizationDecision.denied({required this.blockReason})
    : isAuthorized = false,
      reasonLabel = null;

  final bool isAuthorized;
  final SyncPushBlockReason? blockReason;
  final String? reasonLabel;
}

/// Explicit read-only contract separating M6A manual push from M6B initial
/// cloud replay (`sync_checkpoints.initialized`).
///
/// In M6A, [cloudBootstrapInitialized] MUST remain `false` because initial
/// cloud replay and incremental pull are not yet implemented.
@immutable
final class CloudBootstrapReadiness {
  const CloudBootstrapReadiness({
    required this.cloudBootstrapInitialized,
    required this.lastPullCursor,
    required this.lastPushAtMs,
  });

  final bool cloudBootstrapInitialized;
  final int lastPullCursor;
  final int? lastPushAtMs;

  bool get isFullCloudSyncReady => cloudBootstrapInitialized;
}

/// Fail-closed rollout gate controlling M6A manual push synchronization.
///
/// Hard invariants:
/// - **Production & release builds are unconditionally denied.** No `--dart-define`
///   flag can enable incomplete M6A push sync in `CashFlowEnvironment.production`
///   or `AppBuildMode.release`.
/// - **Disabled by default in local and staging.** Explicit opt-in via
///   `--dart-define=CASHFLOW_M6A_ENABLE_LOCAL_PUSH=true` (local disposable stack)
///   is required; staging remains denied by default unless explicitly authorized
///   via owner allowlist + opt-in in a non-release build.
/// - **Never enables automatic background or startup synchronization.**
@immutable
final class SyncPushPolicy {
  const SyncPushPolicy({
    this.enableLocalPush = false,
    this.enableStagingPush = false,
    this.authorizedStagingOwnerIds = const <String>{},
  });

  static const bool _enableLocalPushDefine = bool.fromEnvironment(
    'CASHFLOW_M6A_ENABLE_LOCAL_PUSH',
  );
  static const bool _enableStagingPushDefine = bool.fromEnvironment(
    'CASHFLOW_M6A_ENABLE_STAGING_PUSH',
  );
  static const String _authorizedStagingOwnersDefine = String.fromEnvironment(
    'CASHFLOW_M6A_AUTHORIZED_STAGING_OWNER_IDS',
  );

  final bool enableLocalPush;
  final bool enableStagingPush;
  final Set<String> authorizedStagingOwnerIds;

  factory SyncPushPolicy.fromEnvironment({required AppBuildMode buildMode}) {
    if (buildMode == AppBuildMode.release) {
      return const SyncPushPolicy();
    }
    return SyncPushPolicy(
      enableLocalPush: _enableLocalPushDefine,
      enableStagingPush: _enableStagingPushDefine,
      authorizedStagingOwnerIds: _parseOwnerIds(_authorizedStagingOwnersDefine),
    );
  }

  static Set<String> _parseOwnerIds(String raw) {
    if (raw.trim().isEmpty) return const <String>{};
    final result = <String>{};
    for (final token in raw.split(',')) {
      final candidate = token.trim().toLowerCase();
      if (candidate.isEmpty) continue;
      try {
        result.add(OwnerIdentity.parse(candidate).userId);
      } on Object {
        // Ignore invalid UUID tokens; remain fail-closed.
      }
    }
    return Set<String>.unmodifiable(result);
  }

  SyncPushAuthorizationDecision evaluate({
    required AppBuildMode buildMode,
    required CashFlowEnvironment? environment,
    required OwnerIdentity? owner,
    required bool isDebugPreview,
    required bool isOnlineAuthenticated,
    required bool hasValidSupabaseConfig,
  }) {
    if (buildMode == AppBuildMode.release) {
      return const SyncPushAuthorizationDecision.denied(
        blockReason: SyncPushBlockReason.releaseBuildDisabled,
      );
    }
    if (environment == CashFlowEnvironment.production) {
      return const SyncPushAuthorizationDecision.denied(
        blockReason: SyncPushBlockReason.productionDisabled,
      );
    }
    if (isDebugPreview) {
      return const SyncPushAuthorizationDecision.denied(
        blockReason: SyncPushBlockReason.debugPreviewDisabled,
      );
    }
    if (!hasValidSupabaseConfig || environment == null) {
      return const SyncPushAuthorizationDecision.denied(
        blockReason: SyncPushBlockReason.unconfiguredSupabase,
      );
    }
    if (owner == null) {
      return const SyncPushAuthorizationDecision.denied(
        blockReason: SyncPushBlockReason.unauthenticated,
      );
    }
    if (!isOnlineAuthenticated) {
      return const SyncPushAuthorizationDecision.denied(
        blockReason: SyncPushBlockReason.offlineSession,
      );
    }

    switch (environment) {
      case CashFlowEnvironment.local:
        if (enableLocalPush) {
          return const SyncPushAuthorizationDecision.authorized(
            reasonLabel: 'Unggah manual M6A aktif pada lingkungan lokal (pull/bootstrap M6B belum tersedia)',
          );
        }
        return const SyncPushAuthorizationDecision.denied(
          blockReason: SyncPushBlockReason.featureFlagDisabled,
        );
      case CashFlowEnvironment.staging:
        if (enableStagingPush &&
            authorizedStagingOwnerIds.contains(owner.userId)) {
          return const SyncPushAuthorizationDecision.authorized(
            reasonLabel: 'Unggah manual M6A terotorisasi untuk akun QA staging (pull/bootstrap M6B belum tersedia)',
          );
        }
        return const SyncPushAuthorizationDecision.denied(
          blockReason: SyncPushBlockReason.featureFlagDisabled,
        );
      case CashFlowEnvironment.production:
        return const SyncPushAuthorizationDecision.denied(
          blockReason: SyncPushBlockReason.productionDisabled,
        );
    }
  }
}

/// Active build-time fail-closed M6A push rollout policy provider.
final syncPushPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  return SyncPushPolicy.fromEnvironment(buildMode: buildMode);
});

/// Separate opt-in for M6B. The same hard production/release guards and
/// exact staging-owner checks apply independently of the M6A push flags.
final syncPullPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  if (buildMode == AppBuildMode.release) {
    return const SyncPushPolicy();
  }
  return SyncPushPolicy(
    enableLocalPush: const bool.fromEnvironment(
      'CASHFLOW_M6B_ENABLE_LOCAL_PULL',
    ),
    enableStagingPush: const bool.fromEnvironment(
      'CASHFLOW_M6B_ENABLE_STAGING_PULL',
    ),
    authorizedStagingOwnerIds: SyncPushPolicy._parseOwnerIds(
      const String.fromEnvironment('CASHFLOW_M6B_AUTHORIZED_STAGING_OWNER_IDS'),
    ),
  );
});

/// Separate fail-closed opt-in for M6C manual conflict resolution &
/// `accept_remote`. Unconditionally disabled in `production` and
/// `AppBuildMode.release`, independent of M6A push and M6B pull flags.
final syncConflictResolutionPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  if (buildMode == AppBuildMode.release) {
    return const SyncPushPolicy();
  }
  return SyncPushPolicy(
    enableLocalPush: const bool.fromEnvironment(
      'CASHFLOW_M6C_ENABLE_LOCAL_CONFLICT_RESOLUTION',
    ),
    enableStagingPush: const bool.fromEnvironment(
      'CASHFLOW_M6C_ENABLE_STAGING_CONFLICT_RESOLUTION',
    ),
    authorizedStagingOwnerIds: SyncPushPolicy._parseOwnerIds(
      const String.fromEnvironment('CASHFLOW_M6C_AUTHORIZED_STAGING_OWNER_IDS'),
    ),
  );
});

/// Separate fail-closed opt-in for M6D foreground automatic synchronization
/// orchestration (debounced post-mutation push, app-resume pull/push with
/// cooldown, reconnect sync, and foreground persisted-backoff retry timer).
///
/// Unconditionally disabled in `CashFlowEnvironment.production` and
/// `AppBuildMode.release`. Also requires M6A + M6B + M6C to be active via
/// `syncAutoSyncEnabledProvider` before firing any automatic pass.
final syncAutoSyncPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  if (buildMode == AppBuildMode.release) {
    return const SyncPushPolicy();
  }
  return SyncPushPolicy(
    enableLocalPush: const bool.fromEnvironment(
      'CASHFLOW_M6D_ENABLE_LOCAL_AUTO_SYNC',
    ),
    enableStagingPush: const bool.fromEnvironment(
      'CASHFLOW_M6D_ENABLE_STAGING_AUTO_SYNC',
    ),
    authorizedStagingOwnerIds: SyncPushPolicy._parseOwnerIds(
      const String.fromEnvironment('CASHFLOW_M6D_AUTHORIZED_STAGING_OWNER_IDS'),
    ),
  );
});
