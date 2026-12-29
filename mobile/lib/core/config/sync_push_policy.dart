import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/build_mode.dart';
import '../database/owner_identity.dart';
import 'supabase_config.dart';

/// Explicit fail-closed reason explaining why cloud synchronization is blocked.
enum SyncPushBlockReason {
  /// Production environment permanently disables staging/unreleased cloud sync.
  productionDisabled,

  /// Release builds permanently disable local-environment cloud sync.
  releaseBuildDisabled,

  /// Explicit sync rollout flag or staging owner allowlist is not satisfied.
  featureFlagDisabled,

  /// Debug preview session does not have a real Supabase owner session.
  debugPreviewDisabled,

  /// Active owner is signed in offline (no verified online session).
  offlineSession,

  /// No active non-recovery owner session is present.
  unauthenticated,

  /// Supabase client configuration is missing or invalid.
  unconfiguredSupabase,
}

/// Result of evaluating [SyncPushPolicy] for a synchronization request.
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

/// Explicit read-only contract separating push state from initial cloud replay
/// (`sync_checkpoints.initialized`).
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

/// Fail-closed rollout gate controlling cloud synchronization capabilities
/// (M6A push, M6B pull, M6C conflict resolution, and M6D foreground auto-sync).
///
/// Hard invariants:
/// - **Production environment is denied by default (Option C).** Production
///   cloud synchronization requires explicit compile-time opt-in via
///   `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` (enabling the complete M6A–M6D
///   suite atomically; never partial sync) AND server-side owner authorization
///   enforced by PostgreSQL `cashflow_sync.sync_authorized_owners`.
/// - **Local environment is disabled in release builds.** Local sync requires a
///   non-release build plus explicit `--dart-define` opt-in.
/// - **Staging environment is denied by default.** Allowed in both non-release
///   and `AppBuildMode.release` closed release candidates ONLY when the matching
///   `CASHFLOW_M6*_ENABLE_STAGING_*=true` flag is explicitly set AND the
///   authenticated owner UUID matches `AUTHORIZED_STAGING_OWNER_IDS`.
@immutable
final class SyncPushPolicy {
  const SyncPushPolicy({
    this.enableLocalPush = false,
    this.enableStagingPush = false,
    this.authorizedStagingOwnerIds = const <String>{},
    this.enableProductionSync = false,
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
  static const bool _enableProductionSyncDefine = bool.fromEnvironment(
    'CASHFLOW_ENABLE_PRODUCTION_SYNC',
  );

  final bool enableLocalPush;
  final bool enableStagingPush;
  final Set<String> authorizedStagingOwnerIds;
  final bool enableProductionSync;

  factory SyncPushPolicy.fromEnvironment({required AppBuildMode buildMode}) {
    return SyncPushPolicy(
      enableLocalPush: buildMode == AppBuildMode.release
          ? false
          : _enableLocalPushDefine,
      enableStagingPush: _enableStagingPushDefine,
      authorizedStagingOwnerIds: _parseOwnerIds(_authorizedStagingOwnersDefine),
      enableProductionSync: _enableProductionSyncDefine,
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
        if (buildMode == AppBuildMode.release) {
          return const SyncPushAuthorizationDecision.denied(
            blockReason: SyncPushBlockReason.releaseBuildDisabled,
          );
        }
        if (enableLocalPush) {
          return const SyncPushAuthorizationDecision.authorized(
            reasonLabel: 'Sinkronisasi cloud aktif pada lingkungan lokal.',
          );
        }
        return const SyncPushAuthorizationDecision.denied(
          blockReason: SyncPushBlockReason.featureFlagDisabled,
        );
      case CashFlowEnvironment.staging:
        if (enableStagingPush &&
            authorizedStagingOwnerIds.contains(owner.userId)) {
          return const SyncPushAuthorizationDecision.authorized(
            reasonLabel: 'Sinkronisasi cloud terotorisasi untuk akun staging.',
          );
        }
        return const SyncPushAuthorizationDecision.denied(
          blockReason: SyncPushBlockReason.featureFlagDisabled,
        );
      case CashFlowEnvironment.production:
        if (enableProductionSync) {
          return const SyncPushAuthorizationDecision.authorized(
            reasonLabel: 'Sinkronisasi cloud production aktif (otorisasi ditegakkan oleh server).',
          );
        }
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

/// Separate fail-closed opt-in for M6B pull synchronization. Unconditionally
/// disabled in `CashFlowEnvironment.production` and `release + local`; allowed
/// on `staging` (including closed release candidates) only with explicit flag
/// and exact staging-owner allowlist.
final syncPullPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  return SyncPushPolicy(
    enableLocalPush: buildMode == AppBuildMode.release
        ? false
        : const bool.fromEnvironment('CASHFLOW_M6B_ENABLE_LOCAL_PULL'),
    enableStagingPush: const bool.fromEnvironment(
      'CASHFLOW_M6B_ENABLE_STAGING_PULL',
    ),
    authorizedStagingOwnerIds: SyncPushPolicy._parseOwnerIds(
      const String.fromEnvironment('CASHFLOW_M6B_AUTHORIZED_STAGING_OWNER_IDS'),
    ),
    enableProductionSync: SyncPushPolicy._enableProductionSyncDefine,
  );
});

/// Separate fail-closed opt-in for M6C manual conflict resolution &
/// `accept_remote`. In `production` (Option C), governed atomically by
/// `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` (never partial sync); in `staging`,
/// requires explicit flag and exact staging-owner allowlist.
final syncConflictResolutionPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  return SyncPushPolicy(
    enableLocalPush: buildMode == AppBuildMode.release
        ? false
        : const bool.fromEnvironment(
            'CASHFLOW_M6C_ENABLE_LOCAL_CONFLICT_RESOLUTION',
          ),
    enableStagingPush: const bool.fromEnvironment(
      'CASHFLOW_M6C_ENABLE_STAGING_CONFLICT_RESOLUTION',
    ),
    authorizedStagingOwnerIds: SyncPushPolicy._parseOwnerIds(
      const String.fromEnvironment('CASHFLOW_M6C_AUTHORIZED_STAGING_OWNER_IDS'),
    ),
    enableProductionSync: SyncPushPolicy._enableProductionSyncDefine,
  );
});

/// Separate fail-closed opt-in for M6D foreground automatic synchronization
/// orchestration (debounced post-mutation push, app-resume pull/push with
/// cooldown, reconnect sync, and foreground persisted-backoff retry timer).
///
/// In `production` (Option C), governed atomically by
/// `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` alongside M6A + M6B + M6C; in
/// `staging`, requires explicit flag, exact staging-owner allowlist, and
/// M6A + M6B + M6C all active via `syncAutoSyncEnabledProvider`.
final syncAutoSyncPolicyProvider = Provider<SyncPushPolicy>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  return SyncPushPolicy(
    enableLocalPush: buildMode == AppBuildMode.release
        ? false
        : const bool.fromEnvironment('CASHFLOW_M6D_ENABLE_LOCAL_AUTO_SYNC'),
    enableStagingPush: const bool.fromEnvironment(
      'CASHFLOW_M6D_ENABLE_STAGING_AUTO_SYNC',
    ),
    authorizedStagingOwnerIds: SyncPushPolicy._parseOwnerIds(
      const String.fromEnvironment('CASHFLOW_M6D_AUTHORIZED_STAGING_OWNER_IDS'),
    ),
    enableProductionSync: SyncPushPolicy._enableProductionSyncDefine,
  );
});
