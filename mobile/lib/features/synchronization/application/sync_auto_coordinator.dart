import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/database/owner_identity.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_models.dart';
import '../data/outbox_store.dart';
import 'sync_push_worker.dart';

/// Signature for scheduling a one-shot foreground auto-sync timer (overridable
/// in deterministic tests, mirroring `jakartaMidnightTimerFactoryProvider`).
typedef SyncAutoTimerFactory = Timer Function(
  Duration delay,
  void Function() callback,
);

/// Default M6D foreground post-mutation debounce (`2 seconds`).
const Duration kSyncAutoDefaultMutationDebounce = Duration(seconds: 2);

/// Default M6D foreground app-resume pull cooldown when no pending outbox
/// operations exist (`30 seconds`).
const Duration kSyncAutoDefaultResumeCooldown = Duration(seconds: 30);

final syncAutoTimerFactoryProvider = Provider<SyncAutoTimerFactory>(
  (ref) => Timer.new,
);

final syncAutoMutationDebounceProvider = Provider<Duration>(
  (ref) => kSyncAutoDefaultMutationDebounce,
);

final syncAutoResumeCooldownProvider = Provider<Duration>(
  (ref) => kSyncAutoDefaultResumeCooldown,
);

/// Reason an M6D foreground automatic synchronization pass was requested.
enum AutoSyncTriggerReason {
  mutationDebounce,
  appResumePending,
  appResumeRetryDue,
  appResumePull,
  reconnect,
  backoffRetry,
}

/// Observable diagnostics for [SyncAutoCoordinator] (non-sensitive, UI & test
/// inspectable).
@immutable
final class SyncAutoCoordinatorState {
  const SyncAutoCoordinatorState({
    required this.enabled,
    required this.isInForeground,
    this.hasPendingDebounceTimer = false,
    this.hasPendingRetryTimer = false,
    this.scheduledRetryAtMs,
    this.lastTriggerReason,
    this.haltedStatus,
    this.autoDispatchCount = 0,
  });

  final bool enabled;
  final bool isInForeground;
  final bool hasPendingDebounceTimer;
  final bool hasPendingRetryTimer;
  final int? scheduledRetryAtMs;
  final AutoSyncTriggerReason? lastTriggerReason;
  final SyncPushPassStatus? haltedStatus;
  final int autoDispatchCount;
}

/// Owner-scoped foreground automatic synchronization coordinator (M6D Option A).
///
/// Orchestrates strictly foreground triggers (debounced post-mutation push,
/// app-resume pull/push with cooldown, `offlineReturningOwner -> authenticated`
/// reconnect sync, and foreground persisted-backoff retry timer) by dispatching
/// into the single serialized [SyncCenterController.pushNow] worker with
/// `scheduleImmediateRetry: false`.
///
/// Safety invariants:
/// - Fail-closed: never fires unless [syncAutoSyncEnabledProvider] is `true`
///   (requiring M6A + M6B + M6C + M6D flags and denying `production`/`release`).
/// - Never fires before M6B bootstrap completes (`cloudBootstrapInitialized`).
/// - Never auto-resolves conflicts or bypasses persisted backoff.
/// - Halts cleanly on `pausedServerUnauthorized`, `pausedAuthRequired`,
///   `pausedProtocolError`, and open/structural conflicts.
/// - Cancels every timer immediately on `onAppPaused`, logout, account switch,
///   DB teardown, or provider disposal.
final syncAutoCoordinatorProvider =
    NotifierProvider<SyncAutoCoordinator, SyncAutoCoordinatorState>(
      SyncAutoCoordinator.new,
    );

final class SyncAutoCoordinator extends Notifier<SyncAutoCoordinatorState> {
  OwnerIdentity? _boundOwner;
  AppDatabase? _boundDb;
  int _scopeGeneration = 0;
  bool _isInForeground = true;
  bool _disposed = false;

  Timer? _debounceTimer;
  String? _debouncedSignature;
  String? _lastAttemptedPendingSignature;

  Timer? _retryTimer;
  int? _scheduledRetryAtMs;
  int? _lastFiredRetryAtMs;

  int? _lastAutoSyncStartedAtMs;
  SyncPushPassStatus? _haltedStatus;
  AutoSyncTriggerReason? _lastTriggerReason;
  int _autoDispatchCount = 0;
  bool _pendingReconnectSync = false;
  OwnerIdentity? _offlineReturningOwnerPendingReconnect;

  @override
  SyncAutoCoordinatorState build() {
    final owner = ref.watch(activeOwnerIdentityProvider);
    final db = ref.watch(ownerDatabaseProvider);
    final enabled = ref.watch(syncAutoSyncEnabledProvider);

    _disposed = false;
    final scopeChanged =
        owner != _boundOwner || !identical(db, _boundDb) || !enabled;
    if (scopeChanged) {
      _scopeGeneration++;
      _boundOwner = owner;
      _boundDb = db;
      _cancelAllTimers();
      _resetScopeState();
    }

    final initialAuth = ref.read(authControllerProvider);
    if (initialAuth.status == AuthStatus.offlineReturningOwner &&
        initialAuth.activeOwner != null &&
        initialAuth.activeOwner == owner) {
      _offlineReturningOwnerPendingReconnect = initialAuth.activeOwner;
    }

    ref.onDispose(() {
      _disposed = true;
      _scopeGeneration++;
      _cancelAllTimers();
    });

    ref.listen<AppAuthState>(authControllerProvider, _handleAuthChanged);
    ref.listen<AsyncValue<OutboxQueueSummary>>(
      outboxSummaryProvider,
      _handleOutboxSummaryChanged,
    );
    ref.listen<SyncCenterState>(
      syncCenterControllerProvider,
      _handleSyncCenterChanged,
    );

    final currentSummary = ref.read(outboxSummaryProvider).asData?.value;
    if (enabled &&
        owner != null &&
        db != null &&
        !db.isClosed &&
        currentSummary != null) {
      final generation = _scopeGeneration;
      Future<void>.microtask(() {
        if (_disposed || !ref.mounted || generation != _scopeGeneration) {
          return;
        }
        _evaluateOutboxSummary(currentSummary);
      });
    }

    return _snapshot(enabled: enabled);
  }

  /// Called by `CashFlowApp` on `AppLifecycleState.paused` / `hidden`.
  ///
  /// Immediately cancels all foreground debounce and retry timers so background
  /// execution burns zero battery or network quota.
  void onAppPaused() {
    if (_disposed || !ref.mounted) return;
    _isInForeground = false;
    _cancelAllTimers();
    _emitState();
  }

  /// Called by `CashFlowApp` on `AppLifecycleState.resumed`.
  ///
  /// - If eligible pending outbox operations exist, triggers immediately.
  /// - Else if persisted retry backoff is due, triggers immediately; otherwise
  ///   re-arms the foreground one-shot retry timer.
  /// - Else (clean queue), triggers incremental pull only when at least
  ///   [syncAutoResumeCooldownProvider] (`30s`) has elapsed since the last pull
  ///   or automatic sync attempt.
  void onAppResumed() {
    if (_disposed || !ref.mounted) return;
    _isInForeground = true;
    final enabled = ref.read(syncAutoSyncEnabledProvider);
    if (!enabled) {
      _emitState();
      return;
    }

    final summary = ref.read(outboxSummaryProvider).asData?.value;
    if (summary == null) {
      _emitState();
      return;
    }
    if (_isBlocked(summary)) {
      _cancelAllTimers();
      _emitState();
      return;
    }

    final pendingOps = summary.readyCount + summary.waitingCount;
    if (pendingOps > 0) {
      _cancelDebounceTimer();
      final signature = _pendingSignature(summary);
      _dispatchAutoSync(
        reason: AutoSyncTriggerReason.appResumePending,
        pendingSignature: signature,
      );
      return;
    }

    final retryAt = summary.earliestNextRetryAtMs;
    final nowMs = ref.read(cashFlowClockProvider).nowEpochMs();
    if (summary.retryCount > 0 && retryAt != null) {
      if (nowMs >= retryAt) {
        _cancelRetryTimer();
        _dispatchAutoSync(
          reason: AutoSyncTriggerReason.appResumeRetryDue,
          retryAtMs: retryAt,
        );
      } else {
        _armRetryTimerIfNeeded(summary, nowMs: nowMs);
        _emitState();
      }
      return;
    }

    final cooldownMs = ref.read(syncAutoResumeCooldownProvider).inMilliseconds;
    final lastPullMs = summary.lastPullAtMs ?? 0;
    final lastAutoMs = _lastAutoSyncStartedAtMs ?? 0;
    final latestCheckMs = lastPullMs > lastAutoMs ? lastPullMs : lastAutoMs;
    if (latestCheckMs == 0 || (nowMs - latestCheckMs) >= cooldownMs) {
      _dispatchAutoSync(reason: AutoSyncTriggerReason.appResumePull);
    } else {
      _emitState();
    }
  }

  void _handleAuthChanged(AppAuthState? previous, AppAuthState next) {
    if (_disposed || !ref.mounted) return;

    if (next.status == AuthStatus.offlineReturningOwner &&
        next.activeOwner != null) {
      _offlineReturningOwnerPendingReconnect = next.activeOwner;
      _cancelAllTimers();
      _pendingReconnectSync = false;
      _emitState();
      return;
    }

    if (next.status == AuthStatus.sessionRefreshPending &&
        next.activeOwner != null &&
        next.activeOwner == _offlineReturningOwnerPendingReconnect) {
      // Preserve reconnect marker while refreshSession() is in flight.
      _cancelAllTimers();
      _emitState();
      return;
    }

    if (next.status != AuthStatus.authenticated) {
      _offlineReturningOwnerPendingReconnect = null;
      _cancelAllTimers();
      _pendingReconnectSync = false;
      _emitState();
      return;
    }

    final sameOwnerReconnected =
        next.activeOwner != null &&
        ((previous != null &&
                previous.status == AuthStatus.offlineReturningOwner &&
                previous.activeOwner == next.activeOwner) ||
            _offlineReturningOwnerPendingReconnect == next.activeOwner);
    _offlineReturningOwnerPendingReconnect = null;

    if (sameOwnerReconnected) {
      // Clear any previous auth halt after successful online re-verification.
      if (_haltedStatus == SyncPushPassStatus.pausedAuthRequired) {
        _haltedStatus = null;
      }
      if (_isInForeground && ref.read(syncAutoSyncEnabledProvider)) {
        _pendingReconnectSync = true;
        final generation = _scopeGeneration;
        Future<void>.microtask(() => _tryDispatchReconnect(generation));
      }
    }
  }

  void _tryDispatchReconnect(int expectedGeneration) {
    if (_disposed ||
        !ref.mounted ||
        expectedGeneration != _scopeGeneration ||
        !_pendingReconnectSync) {
      return;
    }
    if (!_isInForeground || !ref.read(syncAutoSyncEnabledProvider)) {
      _pendingReconnectSync = false;
      return;
    }
    final summary = ref.read(outboxSummaryProvider).asData?.value;
    if (summary == null) {
      // Wait for outbox summary stream to emit for this owner.
      return;
    }
    _pendingReconnectSync = false;
    if (_isBlocked(summary)) {
      _cancelAllTimers();
      _emitState();
      return;
    }
    _cancelAllTimers();
    final sig = (summary.readyCount + summary.waitingCount) > 0
        ? _pendingSignature(summary)
        : null;
    _dispatchAutoSync(
      reason: AutoSyncTriggerReason.reconnect,
      pendingSignature: sig,
      retryAtMs: summary.earliestNextRetryAtMs,
    );
  }

  void _handleOutboxSummaryChanged(
    AsyncValue<OutboxQueueSummary>? previous,
    AsyncValue<OutboxQueueSummary> next,
  ) {
    if (_disposed || !ref.mounted) return;
    final summary = next.asData?.value;
    if (summary == null) return;

    if (_pendingReconnectSync) {
      _tryDispatchReconnect(_scopeGeneration);
      return;
    }
    _evaluateOutboxSummary(summary);
  }

  void _handleSyncCenterChanged(
    SyncCenterState? previous,
    SyncCenterState next,
  ) {
    if (_disposed || !ref.mounted) return;

    final report = next.lastReport;
    final reportChanged = !identical(previous?.lastReport, report);
    if (reportChanged && report != null) {
      switch (report.status) {
        case SyncPushPassStatus.pausedServerUnauthorized:
        case SyncPushPassStatus.pausedAuthRequired:
        case SyncPushPassStatus.pausedProtocolError:
          _haltedStatus = report.status;
          _cancelAllTimers();
          _emitState();
          return;
        case SyncPushPassStatus.completed:
          _haltedStatus = null;
        case SyncPushPassStatus.completedWithBlockedWork:
        case SyncPushPassStatus.pausedRetriableError:
        case SyncPushPassStatus.cancelled:
        case SyncPushPassStatus.deniedByPolicy:
          break;
      }
    }

    if (next.openConflicts.isNotEmpty || next.pullConflictEvidence.isNotEmpty) {
      _cancelAllTimers();
      _emitState();
      return;
    }

    // If a manual or automatic sync pass just finished, re-evaluate whether
    // edits made during send or scheduled retry backoff need a foreground timer.
    if (previous != null && previous.isPushing && !next.isPushing) {
      final summary = ref.read(outboxSummaryProvider).asData?.value;
      if (summary != null) {
        _evaluateOutboxSummary(summary);
      }
    }
  }

  void _evaluateOutboxSummary(OutboxQueueSummary summary) {
    if (_disposed || !ref.mounted) return;
    if (_isBlocked(summary)) {
      _cancelAllTimers();
      _emitState();
      return;
    }

    final pendingOps = summary.readyCount + summary.waitingCount;
    if (pendingOps > 0) {
      final sig = _pendingSignature(summary);
      if (sig != _lastAttemptedPendingSignature &&
          (_debounceTimer == null || _debouncedSignature != sig)) {
        _cancelDebounceTimer();
        _debouncedSignature = sig;
        final generation = _scopeGeneration;
        final debounce = ref.read(syncAutoMutationDebounceProvider);
        final timerFactory = ref.read(syncAutoTimerFactoryProvider);
        _debounceTimer = timerFactory(debounce, () {
          _onDebounceFired(expectedGeneration: generation, signature: sig);
        });
      }
    } else {
      _cancelDebounceTimer();
      _lastAttemptedPendingSignature = null;
    }

    final nowMs = ref.read(cashFlowClockProvider).nowEpochMs();
    _armRetryTimerIfNeeded(summary, nowMs: nowMs);
    _emitState();
  }

  void _armRetryTimerIfNeeded(
    OutboxQueueSummary summary, {
    required int nowMs,
  }) {
    final retryAt = summary.earliestNextRetryAtMs;
    if (summary.retryCount <= 0 || retryAt == null) {
      _cancelRetryTimer();
      _lastFiredRetryAtMs = null;
      return;
    }
    if (retryAt == _lastFiredRetryAtMs) {
      return;
    }
    if (_retryTimer != null && _scheduledRetryAtMs == retryAt) {
      return;
    }

    _cancelRetryTimer();
    _scheduledRetryAtMs = retryAt;
    final delayMs = retryAt > nowMs ? retryAt - nowMs : 0;
    final generation = _scopeGeneration;
    final timerFactory = ref.read(syncAutoTimerFactoryProvider);
    _retryTimer = timerFactory(Duration(milliseconds: delayMs), () {
      _onRetryTimerFired(
        expectedGeneration: generation,
        targetRetryAtMs: retryAt,
      );
    });
  }

  void _onDebounceFired({
    required int expectedGeneration,
    required String signature,
  }) {
    _debounceTimer = null;
    _debouncedSignature = null;
    if (_disposed || !ref.mounted || expectedGeneration != _scopeGeneration) {
      return;
    }
    final summary = ref.read(outboxSummaryProvider).asData?.value;
    if (summary == null || _isBlocked(summary)) {
      _emitState();
      return;
    }
    if (summary.readyCount + summary.waitingCount <= 0) {
      _emitState();
      return;
    }
    _dispatchAutoSync(
      reason: AutoSyncTriggerReason.mutationDebounce,
      pendingSignature: signature,
    );
  }

  void _onRetryTimerFired({
    required int expectedGeneration,
    required int targetRetryAtMs,
  }) {
    _retryTimer = null;
    _scheduledRetryAtMs = null;
    if (_disposed || !ref.mounted || expectedGeneration != _scopeGeneration) {
      return;
    }
    final summary = ref.read(outboxSummaryProvider).asData?.value;
    if (summary == null || _isBlocked(summary)) {
      _emitState();
      return;
    }
    if (summary.retryCount <= 0) {
      _emitState();
      return;
    }
    _dispatchAutoSync(
      reason: AutoSyncTriggerReason.backoffRetry,
      retryAtMs: targetRetryAtMs,
    );
  }

  void _dispatchAutoSync({
    required AutoSyncTriggerReason reason,
    String? pendingSignature,
    int? retryAtMs,
  }) {
    if (_disposed || !ref.mounted) return;
    final syncState = ref.read(syncCenterControllerProvider);
    if (syncState.isPushing) {
      // Never start an overlapping pass while manual or prior sync is active.
      // Any remaining unattempted work is re-evaluated once isPushing ends.
      _emitState();
      return;
    }

    if (pendingSignature != null) {
      _lastAttemptedPendingSignature = pendingSignature;
    }
    if (retryAtMs != null) {
      _lastFiredRetryAtMs = retryAtMs;
    }
    _lastAutoSyncStartedAtMs = ref.read(cashFlowClockProvider).nowEpochMs();
    _lastTriggerReason = reason;
    _autoDispatchCount++;
    _emitState();

    unawaited(
      ref
          .read(syncCenterControllerProvider.notifier)
          .pushNow(scheduleImmediateRetry: false),
    );
  }

  bool _isBlocked(OutboxQueueSummary summary) {
    if (!_isInForeground) return true;
    if (!ref.read(syncAutoSyncEnabledProvider)) return true;
    final owner = _boundOwner;
    final db = _boundDb;
    if (owner == null || db == null || db.isClosed) return true;

    final auth = ref.read(authControllerProvider);
    if (auth.status != AuthStatus.authenticated || auth.activeOwner != owner) {
      return true;
    }
    if (!ref.read(syncPushAuthorizationProvider).isAuthorized) return true;
    if (!summary.cloudBootstrapInitialized) return true;
    if (summary.hasServerAuthorizationDenial) return true;
    if (_haltedStatus != null) return true;

    final syncState = ref.read(syncCenterControllerProvider);
    if (summary.activeConflictCount > 0 ||
        summary.conflictCount > 0 ||
        syncState.openConflicts.isNotEmpty ||
        syncState.pullConflictEvidence.isNotEmpty) {
      return true;
    }
    return false;
  }

  static String _pendingSignature(OutboxQueueSummary summary) =>
      '${summary.readyCount}:${summary.waitingCount}:${summary.latestPendingCreatedAtMs}';

  void _cancelDebounceTimer() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _debouncedSignature = null;
  }

  void _cancelRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _scheduledRetryAtMs = null;
  }

  void _cancelAllTimers() {
    _cancelDebounceTimer();
    _cancelRetryTimer();
  }

  void _resetScopeState() {
    _lastAttemptedPendingSignature = null;
    _lastFiredRetryAtMs = null;
    _lastAutoSyncStartedAtMs = null;
    _haltedStatus = null;
    _lastTriggerReason = null;
    _pendingReconnectSync = false;
    _offlineReturningOwnerPendingReconnect = null;
  }

  SyncAutoCoordinatorState _snapshot({required bool enabled}) =>
      SyncAutoCoordinatorState(
        enabled: enabled,
        isInForeground: _isInForeground,
        hasPendingDebounceTimer: _debounceTimer != null,
        hasPendingRetryTimer: _retryTimer != null,
        scheduledRetryAtMs: _scheduledRetryAtMs,
        lastTriggerReason: _lastTriggerReason,
        haltedStatus: _haltedStatus,
        autoDispatchCount: _autoDispatchCount,
      );

  void _emitState() {
    if (_disposed || !ref.mounted) return;
    state = _snapshot(enabled: ref.read(syncAutoSyncEnabledProvider));
  }
}
