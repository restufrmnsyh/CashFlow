import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/build_mode.dart';
import '../database/owner_identity.dart';
import 'supabase_config.dart';

/// Explicit fail-closed reason explaining why an authenticated owner cannot
/// enter onboarding or the financial shell without M6 initial cloud replay.
enum BootstrapBlockReason {
  /// Production or release builds never allow local-only onboarding bypass.
  productionNoBypass,

  /// Staging owner UUID is not explicitly allowlisted for isolated local QA.
  stagingOwnerNotAuthorized,

  /// Local environment does not have explicit disposable-fixture authorization.
  localFixtureNotAuthorized,

  /// Uninitialized owner is offline and cannot verify remote cloud history.
  offlineUninitialized,

  /// Remote read-only check detected existing cloud domain rows, tombstones,
  /// or sync journal/counter history requiring M6B initial cloud replay.
  remoteHistoryRequiresReplay,

  /// Remote read-only cloud footprint check failed (network/auth/server error).
  remoteCheckFailed,

  /// Authenticated owner is not yet authorized in server-side
  /// `cashflow_sync.sync_authorized_owners` under Option C production rollout.
  syncOwnerNotAuthorized,
}

/// Outcome of evaluating [LocalOnboardingAuthorizationPolicy] for an owner.
@immutable
final class LocalOnboardingAuthorizationDecision {
  const LocalOnboardingAuthorizationDecision.authorized({
    required this.reasonLabel,
  }) : isAuthorized = true,
       blockReason = null;

  const LocalOnboardingAuthorizationDecision.denied({required this.blockReason})
    : isAuthorized = false,
      reasonLabel = null;

  final bool isAuthorized;
  final BootstrapBlockReason? blockReason;
  final String? reasonLabel;
}

/// Fail-closed authorization policy gating M5C local-only onboarding before M6B
/// initial cloud replay exists.
///
/// Guarantees:
/// - **Production & release builds are unconditionally denied.** No `--dart-define`
///   or environment flag can bypass M6B cloud bootstrap in production/release.
/// - **Staging accounts are denied by default.** Only explicitly allowlisted
///   canonical owner UUIDs (supplied via
///   `CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS`) may proceed to the read-only
///   11-table remote footprint probe before onboarding.
/// - **Local builds are denied by default.** Disposable local integration tests
///   must explicitly opt in via `CASHFLOW_M5C_ALLOW_LOCAL_FIXTURES=true` or an
///   explicit owner UUID allowlist (and still must pass the remote probe).
@immutable
final class LocalOnboardingAuthorizationPolicy {
  const LocalOnboardingAuthorizationPolicy({
    this.allowDisposableLocalFixtures = false,
    this.authorizedOwnerIds = const <String>{},
  });

  static const bool _allowLocalFixturesDefine = bool.fromEnvironment(
    'CASHFLOW_M5C_ALLOW_LOCAL_FIXTURES',
  );
  static const String _authorizedOwnerIdsDefine = String.fromEnvironment(
    'CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS',
  );

  final bool allowDisposableLocalFixtures;
  final Set<String> authorizedOwnerIds;

  /// Parses build-time `--dart-define` flags safely; invalid UUID tokens are
  /// ignored so malformed inputs remain fail-closed.
  factory LocalOnboardingAuthorizationPolicy.fromEnvironment({
    required AppBuildMode buildMode,
  }) {
    if (buildMode == AppBuildMode.release) {
      return const LocalOnboardingAuthorizationPolicy();
    }
    return LocalOnboardingAuthorizationPolicy(
      allowDisposableLocalFixtures: _allowLocalFixturesDefine,
      authorizedOwnerIds: parseAuthorizedOwnerIds(_authorizedOwnerIdsDefine),
    );
  }

  static Set<String> parseAuthorizedOwnerIds(String raw) {
    if (raw.trim().isEmpty) return const <String>{};
    final result = <String>{};
    for (final token in raw.split(',')) {
      final candidate = token.trim().toLowerCase();
      if (candidate.isEmpty) continue;
      try {
        result.add(OwnerIdentity.parse(candidate).userId);
      } on Object {
        // Ignore invalid UUID entries; never widen authorization.
      }
    }
    return Set<String>.unmodifiable(result);
  }

  /// Evaluates whether [owner] is authorized to undergo the read-only remote
  /// cloud footprint check and M5C local-only onboarding.
  LocalOnboardingAuthorizationDecision evaluate({
    required AppBuildMode buildMode,
    required CashFlowEnvironment? environment,
    required OwnerIdentity owner,
  }) {
    // Hard invariant: NEVER allow bypass in production or release builds.
    if (buildMode == AppBuildMode.release ||
        environment == CashFlowEnvironment.production ||
        environment == null) {
      return const LocalOnboardingAuthorizationDecision.denied(
        blockReason: BootstrapBlockReason.productionNoBypass,
      );
    }

    final ownerAllowlisted = authorizedOwnerIds.contains(owner.userId);
    switch (environment) {
      case CashFlowEnvironment.local:
        if (allowDisposableLocalFixtures || ownerAllowlisted) {
          return const LocalOnboardingAuthorizationDecision.authorized(
            reasonLabel:
                'Fixture lokal terotorisasi (sinkronisasi cloud belum aktif)',
          );
        }
        return const LocalOnboardingAuthorizationDecision.denied(
          blockReason: BootstrapBlockReason.localFixtureNotAuthorized,
        );
      case CashFlowEnvironment.staging:
        if (ownerAllowlisted) {
          return const LocalOnboardingAuthorizationDecision.authorized(
            reasonLabel: 'Akun QA staging terotorisasi (mode lokal, sinkronisasi cloud belum aktif)',
          );
        }
        return const LocalOnboardingAuthorizationDecision.denied(
          blockReason: BootstrapBlockReason.stagingOwnerNotAuthorized,
        );
      case CashFlowEnvironment.production:
        return const LocalOnboardingAuthorizationDecision.denied(
          blockReason: BootstrapBlockReason.productionNoBypass,
        );
    }
  }
}

/// Active build-time fail-closed onboarding authorization policy.
final localOnboardingAuthorizationPolicyProvider =
    Provider<LocalOnboardingAuthorizationPolicy>((ref) {
      final buildMode = ref.watch(appBuildModeProvider);
      return LocalOnboardingAuthorizationPolicy.fromEnvironment(
        buildMode: buildMode,
      );
    });
