import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/build_mode.dart';
import '../../../core/config/onboarding_bootstrap_policy.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/database/owner_identity.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_adapter.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/auth_models.dart';
import '../../settings/application/appearance.dart';
import '../../settings/domain/profile_models.dart';
import '../../synchronization/application/sync_push_worker.dart';
import '../domain/onboarding_models.dart';

/// Transient in-memory onboarding draft scoped to [activeOwnerIdentityProvider].
///
/// Automatically resets whenever the authenticated owner changes or signs out
/// so drafts from Owner A can never leak into Owner B.
final onboardingDraftProvider =
    NotifierProvider<OnboardingDraftController, OnboardingDraft>(
      OnboardingDraftController.new,
    );

final class OnboardingDraftController extends Notifier<OnboardingDraft> {
  @override
  OnboardingDraft build() {
    ref.watch(activeOwnerIdentityProvider);
    return const OnboardingDraft();
  }

  void setDisplayName(String value) {
    if (value == state.displayName) return;
    state = state.copyWith(
      displayName: value,
      profileOperationId: null,
      walletOperationId: null,
    );
  }

  void setWalletType(String value) {
    if (value == state.walletType) return;
    state = state.copyWith(
      walletType: value,
      profileOperationId: null,
      walletOperationId: null,
    );
  }

  void setWalletName(String value) {
    if (value == state.walletName) return;
    state = state.copyWith(
      walletName: value,
      profileOperationId: null,
      walletOperationId: null,
    );
  }

  void setInitialBalanceInput(String value) {
    if (value == state.initialBalanceInput) return;
    state = state.copyWith(
      initialBalanceInput: value,
      profileOperationId: null,
      walletOperationId: null,
    );
  }

  /// Ensures stable UUIDs & operation IDs are allocated once per unchanged
  /// draft so retries after transient failure remain idempotent.
  OnboardingDraft ensureStableCommandIds() {
    final idGen = ref.read(idGeneratorProvider);
    final next = state.copyWith(
      profileOperationId: state.profileOperationId ?? idGen.newUuid(),
      walletOperationId: state.walletOperationId ?? idGen.newUuid(),
      profileId: state.profileId ?? idGen.newUuid(),
      walletId: state.walletId ?? idGen.newUuid(),
    );
    state = next;
    return next;
  }

  void reset() {
    state = const OnboardingDraft();
  }
}

/// Authoritative M5C.1 ownership & bootstrap coordinator.
///
/// Enforces fail-closed onboarding ownership:
/// 1. Inspects the active owner's isolated SQLite database for completed local
///    onboarding (`profiles.onboarding_completed_at != null` + active wallet)
///    and `sync_checkpoints.initialized` (always `false` until M6B).
/// 2. If not already locally initialized, evaluates
///    [LocalOnboardingAuthorizationPolicy] (unconditionally denied in
///    production/release; opt-in only for local/staging fixtures) and runs the
///    owner-scoped 11-table read-only remote cloud footprint probe.
/// 3. Guards every async boundary with a monotonic [_evaluationGeneration] so
///    stale responses from a prior owner or after logout are discarded.
final ownerBootstrapControllerProvider =
    NotifierProvider<OwnerBootstrapController, OwnerBootstrapState>(
      OwnerBootstrapController.new,
    );

final class OwnerBootstrapController extends Notifier<OwnerBootstrapState> {
  int _evaluationGeneration = 0;
  bool _submittingOnboarding = false;
  bool _disposed = false;
  LocalOnboardingAuthorizationPolicy? _lastPolicy;
  CashFlowEnvironment? _lastEnvironment;
  AppBuildMode? _lastBuildMode;
  AppDatabase? _lastPullDb;
  bool _lastPullEnabled = false;

  @override
  OwnerBootstrapState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      ++_evaluationGeneration;
    });

    final watched = ref.watch(
      authControllerProvider.select(
        (s) => (
          owner: s.activeOwner,
          isDebugPreview: s.isDebugPreview,
          hasJustRegistered: s.hasJustRegistered,
          isOffline: s.status == AuthStatus.offlineReturningOwner,
          isOnline: s.status == AuthStatus.authenticated,
          localStoreInitialized: s.localStoreInitialized,
          returningOwnerInitialized:
              s.returningOwner != null &&
              s.returningOwner!.owner == s.activeOwner &&
              s.returningOwner!.localStoreInitialized,
        ),
      ),
    );
    final policy = ref.watch(localOnboardingAuthorizationPolicyProvider);
    final environment = ref.watch(supabaseConfigProvider).environment;
    final buildMode = ref.watch(appBuildModeProvider);
    final pullEnabled = ref.watch(syncPullEnabledProvider);
    final pullDb = pullEnabled ? ref.watch(ownerDatabaseProvider) : null;
    final policyContextChanged =
        pullEnabled != _lastPullEnabled ||
        !identical(pullDb, _lastPullDb) ||
        policy != _lastPolicy ||
        environment != _lastEnvironment ||
        buildMode != _lastBuildMode;
    _lastPolicy = policy;
    _lastEnvironment = environment;
    _lastBuildMode = buildMode;
    _lastPullDb = pullDb;
    _lastPullEnabled = pullEnabled;

    final owner = watched.owner;
    if (owner == null || watched.isDebugPreview || watched.hasJustRegistered) {
      ++_evaluationGeneration;
      return const OwnerBootstrapState.idle();
    }

    // Preserve already-resolved terminal states for the exact same owner when
    // only offline/online status or returning-owner sync flags flip.
    final prev = _previousStateOrNull();
    if (prev != null && prev.owner == owner && !policyContextChanged) {
      if (prev.status == OwnerBootstrapStatus.ready) {
        return prev.copyWith(isOfflineReturningOwner: watched.isOffline);
      }
      if (prev.status == OwnerBootstrapStatus.onboardingJustCompleted) {
        return prev.copyWith(isOfflineReturningOwner: watched.isOffline);
      }
      if (prev.status == OwnerBootstrapStatus.authorizedOnboarding &&
          !watched.isOffline) {
        return prev;
      }
      // If an M5B test helper explicitly marked the owner initialized, unlock
      // immediately without re-probing remote tables.
      if (!pullEnabled &&
          watched.localStoreInitialized &&
          prev.status == OwnerBootstrapStatus.bootstrapBlocked) {
        return OwnerBootstrapState(
          status: OwnerBootstrapStatus.ready,
          owner: owner,
          localOnboardingComplete: true,
          cloudBootstrapComplete: prev.cloudBootstrapComplete,
          isOfflineReturningOwner: watched.isOffline,
        );
      }
    }

    final generation = ++_evaluationGeneration;
    if (pullEnabled && !watched.isOffline && !watched.isOnline) {
      return OwnerBootstrapState(
        status: OwnerBootstrapStatus.loading,
        owner: owner,
      );
    }
    unawaited(
      _evaluateOwner(
        owner: owner,
        generation: generation,
        isOffline: watched.isOffline,
        authMarkedInitialized: watched.localStoreInitialized,
        returningOwnerInitialized: watched.returningOwnerInitialized,
      ),
    );
    return OwnerBootstrapState(
      status: OwnerBootstrapStatus.loading,
      owner: owner,
      isOfflineReturningOwner: watched.isOffline,
    );
  }

  OwnerBootstrapState? _previousStateOrNull() {
    try {
      return state;
    } on Object {
      return null;
    }
  }

  void _emitIfCurrent(
    int generation,
    OwnerIdentity owner,
    OwnerBootstrapState next,
  ) {
    if (_disposed || generation != _evaluationGeneration) return;
    if (ref.read(activeOwnerIdentityProvider) != owner) return;
    state = next;
  }

  /// Re-runs ownership & remote cloud footprint verification for the active
  /// owner (e.g., after tapping "Periksa ulang" on a failed remote check).
  Future<void> retryEvaluation() async {
    final auth = ref.read(authControllerProvider);
    final owner = auth.activeOwner;
    if (owner == null || auth.isDebugPreview || auth.hasJustRegistered) return;
    final generation = ++_evaluationGeneration;
    final isOffline = auth.status == AuthStatus.offlineReturningOwner;
    state = OwnerBootstrapState(
      status: OwnerBootstrapStatus.loading,
      owner: owner,
      isOfflineReturningOwner: isOffline,
    );
    await _evaluateOwner(
      owner: owner,
      generation: generation,
      isOffline: isOffline,
      authMarkedInitialized: auth.localStoreInitialized,
      returningOwnerInitialized:
          auth.returningOwner != null &&
          auth.returningOwner!.owner == owner &&
          auth.returningOwner!.localStoreInitialized,
    );
  }

  Future<void> _evaluateOwner({
    required OwnerIdentity owner,
    required int generation,
    required bool isOffline,
    required bool authMarkedInitialized,
    required bool returningOwnerInitialized,
  }) async {
    final timer = kDebugMode ? (Stopwatch()..start()) : null;
    try {
      final db = ref.read(ownerDatabaseProvider);
      if (db == null || db.owner != owner || db.isClosed) {
        return;
      }

      if (ref.read(syncPullEnabledProvider)) {
        await _evaluateCloudOwner(db, owner, generation, isOffline);
        return;
      }

      // 1. Inspect local SQLite state for this exact owner.
      final profileRepo = ref.read(profileRepositoryProvider);
      final profile = await profileRepo.getProfile();
      if (_disposed || generation != _evaluationGeneration) return;

      final activeWallets =
          await (db.select(db.wallets)
                ..where(
                  (t) =>
                      t.userId.equals(owner.userId) &
                      t.deletedAt.isNull() &
                      t.archivedAt.isNull(),
                )
                ..limit(1))
              .get();
      if (_disposed || generation != _evaluationGeneration) return;

      final checkpoint =
          await (db.select(db.syncCheckpoints)..where(
                (t) =>
                    t.userId.equals(owner.userId) &
                    t.stream.equals(SyncStreamValues.domain),
              ))
              .getSingleOrNull();
      if (_disposed || generation != _evaluationGeneration) return;

      final cloudBootstrapComplete = checkpoint?.initialized ?? false;
      final hasCommittedLocalOnboarding =
          profile != null &&
          profile.isOnboardingCompleted &&
          activeWallets.isNotEmpty;

      // 2. Returning owner with already-committed local onboarding (or an
      // explicit M5B test-initialized owner) enters the financial shell
      // without repeating onboarding — NEVER bypassing production/release
      // M6B cloud-bootstrap requirements when `cloudBootstrapComplete` is false.
      if (hasCommittedLocalOnboarding || authMarkedInitialized) {
        final buildMode = ref.read(appBuildModeProvider);
        final environment = ref.read(supabaseConfigProvider).environment;
        if (!cloudBootstrapComplete &&
            (buildMode == AppBuildMode.release ||
                environment == CashFlowEnvironment.production)) {
          _emitIfCurrent(
            generation,
            owner,
            OwnerBootstrapState(
              status: OwnerBootstrapStatus.bootstrapBlocked,
              owner: owner,
              localOnboardingComplete: hasCommittedLocalOnboarding,
              cloudBootstrapComplete: false,
              isOfflineReturningOwner: isOffline,
              blockReason: BootstrapBlockReason.productionNoBypass,
            ),
          );
          return;
        }
        if (isOffline && !returningOwnerInitialized && !authMarkedInitialized) {
          _emitIfCurrent(
            generation,
            owner,
            OwnerBootstrapState(
              status: OwnerBootstrapStatus.bootstrapBlocked,
              owner: owner,
              localOnboardingComplete: hasCommittedLocalOnboarding,
              cloudBootstrapComplete: cloudBootstrapComplete,
              isOfflineReturningOwner: true,
              blockReason: BootstrapBlockReason.offlineUninitialized,
            ),
          );
          return;
        }

        if (hasCommittedLocalOnboarding &&
            !authMarkedInitialized &&
            !isOffline) {
          // Best-effort reconcile ReturningOwnerRecord so subsequent offline
          // launches recognize this owner (e.g., after Owner B used the device).
          await ref
              .read(authControllerProvider.notifier)
              .syncReturningOwnerInitialized(owner);
        }

        _emitIfCurrent(
          generation,
          owner,
          OwnerBootstrapState(
            status: OwnerBootstrapStatus.ready,
            owner: owner,
            localOnboardingComplete: true,
            cloudBootstrapComplete: cloudBootstrapComplete,
            isOfflineReturningOwner: isOffline,
          ),
        );
        if (timer != null) {
          debugPrint(
            'CashFlow owner bootstrap ready in ${timer.elapsedMilliseconds}ms (cloudInitialized=$cloudBootstrapComplete).',
          );
        }
        return;
      }

      // 3. Uninitialized owner offline: ALWAYS fail closed.
      if (isOffline) {
        _emitIfCurrent(
          generation,
          owner,
          OwnerBootstrapState(
            status: OwnerBootstrapStatus.bootstrapBlocked,
            owner: owner,
            localOnboardingComplete: false,
            cloudBootstrapComplete: cloudBootstrapComplete,
            isOfflineReturningOwner: true,
            blockReason: BootstrapBlockReason.offlineUninitialized,
          ),
        );
        return;
      }

      // 4. Evaluate fail-closed local-only onboarding authorization policy.
      final buildMode = ref.read(appBuildModeProvider);
      final configResolution = ref.read(supabaseConfigProvider);
      final environment = configResolution.environment;
      final policy = ref.read(localOnboardingAuthorizationPolicyProvider);
      final decision = policy.evaluate(
        buildMode: buildMode,
        environment: environment,
        owner: owner,
      );

      if (!decision.isAuthorized) {
        _emitIfCurrent(
          generation,
          owner,
          OwnerBootstrapState(
            status: OwnerBootstrapStatus.bootstrapBlocked,
            owner: owner,
            localOnboardingComplete: false,
            cloudBootstrapComplete: cloudBootstrapComplete,
            blockReason: decision.blockReason,
          ),
        );
        return;
      }

      // 5. Authorized local/staging fixture MUST pass read-only 11-table
      // remote cloud footprint probe (including tombstones & sync metadata).
      final adapter = await ref.read(authAdapterProvider.future);
      if (_disposed || generation != _evaluationGeneration) return;
      final probe = await adapter.probeRemoteCloudFootprint(
        expectedOwner: owner,
      );
      if (_disposed || generation != _evaluationGeneration) return;

      switch (probe) {
        case CloudFootprintEmpty():
          _emitIfCurrent(
            generation,
            owner,
            OwnerBootstrapState(
              status: OwnerBootstrapStatus.authorizedOnboarding,
              owner: owner,
              localOnboardingComplete: false,
              cloudBootstrapComplete: false,
              authorizationNote: decision.reasonLabel,
              existingIncompleteProfile: profile,
            ),
          );
        case CloudFootprintHasRemoteHistory(:final detectedTables):
          _emitIfCurrent(
            generation,
            owner,
            OwnerBootstrapState(
              status: OwnerBootstrapStatus.bootstrapBlocked,
              owner: owner,
              localOnboardingComplete: false,
              cloudBootstrapComplete: false,
              blockReason: BootstrapBlockReason.remoteHistoryRequiresReplay,
              detectedRemoteTables: detectedTables,
            ),
          );
        case CloudFootprintCheckFailed(:final failure):
          _emitIfCurrent(
            generation,
            owner,
            OwnerBootstrapState(
              status: OwnerBootstrapStatus.bootstrapBlocked,
              owner: owner,
              localOnboardingComplete: false,
              cloudBootstrapComplete: false,
              blockReason: BootstrapBlockReason.remoteCheckFailed,
              authFailure: failure,
            ),
          );
      }

      if (timer != null) {
        debugPrint(
          'CashFlow owner bootstrap evaluated in ${timer.elapsedMilliseconds}ms (${state.status.name}).',
        );
      }
    } on CashFlowFailure catch (failure) {
      _emitIfCurrent(
        generation,
        owner,
        OwnerBootstrapState(
          status: OwnerBootstrapStatus.storageFailure,
          owner: owner,
          storageFailure: failure,
        ),
      );
    } on Object catch (error) {
      _emitIfCurrent(
        generation,
        owner,
        OwnerBootstrapState(
          status: OwnerBootstrapStatus.storageFailure,
          owner: owner,
          storageFailure: DatabaseLifecycleFailure(
            'Gagal memeriksa database lokal akun. Coba lagi.',
            error,
          ),
        ),
      );
    }
  }

  Future<void> _evaluateCloudOwner(
    AppDatabase db,
    OwnerIdentity owner,
    int generation,
    bool offline,
  ) async {
    bool current() =>
        !_disposed && generation == _evaluationGeneration && !db.isClosed;
    Future<SyncCheckpoint?> checkpoint() =>
        (db.select(db.syncCheckpoints)..where(
              (t) =>
                  t.userId.equals(owner.userId) &
                  t.stream.equals(SyncStreamValues.domain),
            ))
            .getSingleOrNull();
    void blocked(BootstrapBlockReason reason, [String? message]) {
      _emitIfCurrent(
        generation,
        owner,
        OwnerBootstrapState(
          status: OwnerBootstrapStatus.bootstrapBlocked,
          owner: owner,
          isOfflineReturningOwner: offline,
          blockReason: reason,
          authFailure: message == null ? null : AuthUnknownFailure(message),
        ),
      );
    }

    var progress = await checkpoint();
    if (!current()) return;
    if (progress?.initialized != true) {
      if (offline) {
        blocked(BootstrapBlockReason.offlineUninitialized);
        return;
      }
      final result = await ref
          .read(syncCenterControllerProvider.notifier)
          .bootstrapCloud();
      if (!current()) return;
      if (result.status == SyncPushPassStatus.pausedServerUnauthorized) {
        blocked(BootstrapBlockReason.syncOwnerNotAuthorized);
        return;
      }
      if (result.status != SyncPushPassStatus.completed) {
        blocked(
          BootstrapBlockReason.remoteCheckFailed,
          result.lastErrorMessage ??
              'Pemulihan awal dari cloud belum selesai. Coba periksa ulang.',
        );
        return;
      }
      progress = await checkpoint();
      if (!current()) return;
      if (progress?.initialized != true) {
        blocked(BootstrapBlockReason.remoteCheckFailed);
        return;
      }
    }
    final profile = await ref.read(profileRepositoryProvider).getProfile();
    if (!current()) return;
    final wallet =
        await (db.select(db.wallets)
              ..where(
                (t) => t.userId.equals(owner.userId) & t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (!current()) return;
    if (profile?.isOnboardingCompleted == true && wallet != null) {
      if (!offline && !ref.read(authControllerProvider).localStoreInitialized) {
        await ref
            .read(authControllerProvider.notifier)
            .syncReturningOwnerInitialized(owner);
      }
      _emitIfCurrent(
        generation,
        owner,
        OwnerBootstrapState(
          status: OwnerBootstrapStatus.ready,
          owner: owner,
          localOnboardingComplete: true,
          cloudBootstrapComplete: true,
          isOfflineReturningOwner: offline,
        ),
      );
      return;
    }
    if (offline) {
      blocked(BootstrapBlockReason.offlineUninitialized);
      return;
    }
    final localChanges =
        await (db.select(db.syncOutbox)
              ..where((t) => t.userId.equals(owner.userId))
              ..limit(1))
            .getSingleOrNull();
    if (!current()) return;
    if (progress!.cursor != 0 ||
        profile != null ||
        wallet != null ||
        localChanges != null) {
      blocked(
        BootstrapBlockReason.remoteCheckFailed,
        'Riwayat akun belum membentuk profil dan dompet yang siap. Data lokal tetap disimpan.',
      );
      return;
    }
    _emitIfCurrent(
      generation,
      owner,
      OwnerBootstrapState(
        status: OwnerBootstrapStatus.authorizedOnboarding,
        owner: owner,
        cloudBootstrapComplete: true,
        authorizationNote:
            'Pemulihan awal selesai. Akun belum memiliki riwayat cloud.',
      ),
    );
  }

  /// Atomically commits profile + first wallet + outbox operations & dependency
  /// edge in a single SQLite transaction.
  ///
  /// Protects against duplicate submits, mid-flight owner switching, and
  /// metadata-write failures after SQLite commit. Never sets
  /// `sync_checkpoints.initialized = true`.
  Future<({OnboardingCompletionSummary? summary, CashFlowFailure? failure})>
  completeOnboarding({
    required OnboardingDraft draft,
    required int initialBalance,
  }) async {
    if (_submittingOnboarding) {
      return (summary: null, failure: null);
    }
    final expectedOwner = ref.read(activeOwnerIdentityProvider);
    final currentStatus = state.status;
    if (expectedOwner == null ||
        state.owner != expectedOwner ||
        currentStatus != OwnerBootstrapStatus.authorizedOnboarding) {
      return (
        summary: null,
        failure: const OwnerMismatchFailure(
          'Sesi penyiapan tidak lagi aktif untuk pemilik akun ini.',
        ),
      );
    }

    final generation = _evaluationGeneration;
    final cloudBootstrapComplete = state.cloudBootstrapComplete;
    _submittingOnboarding = true;
    try {
      final stableDraft = ref
          .read(onboardingDraftProvider.notifier)
          .ensureStableCommandIds();
      final appearancePref =
          ref.read(appearancePreferenceProvider).asData?.value ??
          AppearancePreference.system;
      final profileAppearance = appearancePref == AppearancePreference.dark
          ? ProfileAppearanceValues.dark
          : ProfileAppearanceValues.light;

      final profileRepo = ref.read(profileRepositoryProvider);
      final committed = await profileRepo.completeInitialOnboarding(
        CompleteInitialOnboardingCommand(
          profileOperationId: stableDraft.profileOperationId!,
          walletOperationId: stableDraft.walletOperationId!,
          profileId: stableDraft.profileId,
          walletId: stableDraft.walletId,
          displayName: draft.displayName,
          appearance: profileAppearance,
          walletName: draft.walletName,
          walletType: draft.walletType,
          initialBalance: initialBalance,
          iconKey: defaultIconKeyForWalletType(draft.walletType),
          colorKey: defaultColorKeyForWalletType(draft.walletType),
        ),
      );

      // Guard against logout or account switch completing while SQLite write
      // was in flight.
      if (_disposed ||
          generation != _evaluationGeneration ||
          ref.read(activeOwnerIdentityProvider) != expectedOwner) {
        return (
          summary: null,
          failure: const OwnerMismatchFailure(
            'Sesi berubah saat penyiapan berlangsung.',
          ),
        );
      }

      final summary = OnboardingCompletionSummary(
        displayName: committed.profile.displayName,
        walletId: committed.wallet.id,
        walletName: committed.wallet.name,
        walletType: committed.wallet.type,
        initialBalance: committed.wallet.initialBalance,
      );

      ref.read(onboardingDraftProvider.notifier).reset();
      state = OwnerBootstrapState(
        status: OwnerBootstrapStatus.onboardingJustCompleted,
        owner: expectedOwner,
        localOnboardingComplete: true,
        cloudBootstrapComplete: cloudBootstrapComplete,
        completedSummary: summary,
      );

      // Best-effort ReturningOwnerRecord update AFTER setting
      // `onboardingJustCompleted`: if encrypted metadata write fails AFTER
      // SQLite already committed, SQLite remains authoritative and restart
      // will reconcile cleanly without creating duplicates.
      await ref
          .read(authControllerProvider.notifier)
          .syncReturningOwnerInitialized(expectedOwner);

      return (summary: summary, failure: null);
    } on CashFlowFailure catch (failure) {
      return (summary: null, failure: failure);
    } on Object catch (error) {
      return (
        summary: null,
        failure: DatabaseWriteFailure(
          'Gagal menyimpan penyiapan awal ke perangkat. Coba lagi.',
          error,
        ),
      );
    } finally {
      _submittingOnboarding = false;
    }
  }

  /// Called when the user taps "Buka beranda" on `#1430` (`/onboarding/complete`).
  void acknowledgeOnboardingComplete() {
    if (state.status != OwnerBootstrapStatus.onboardingJustCompleted) return;
    state = state.copyWith(
      status: OwnerBootstrapStatus.ready,
      completedSummary: null,
    );
  }
}
