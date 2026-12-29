import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/build_mode.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/sync_push_policy.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/database/owner_identity.dart';
import '../../../core/sync/sync_protocol.dart';
import '../../../core/sync/sync_pull_protocol.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_adapter.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/auth_models.dart';
import '../data/conflict_resolution_store.dart';
import '../data/outbox_store.dart';
import '../data/pull_store.dart';
import '../data/supabase_sync_push_transport.dart';

/// Exponential backoff with full jitter matching `docs/SYNC_SPECIFICATION.md`:
/// `random[0, min(300 seconds, 2 seconds * 2^attempt)]`.
final class SyncBackoffCalculator {
  static const Duration baseDelay = Duration(seconds: 2);
  static const Duration maxDelay = Duration(seconds: 300);

  SyncBackoffCalculator({double Function()? nextRandomDouble})
    : _nextRandomDouble = nextRandomDouble ?? math.Random().nextDouble;

  final double Function() _nextRandomDouble;

  /// Computes the next retry delay in milliseconds.
  ///
  /// When [retryAfter] is supplied by the server (`Retry-After` header),
  /// respects it (clamped safely to `[0, 300s]`).
  Duration computeDelay({required int attempt, Duration? retryAfter}) {
    if (retryAfter != null) {
      if (retryAfter.isNegative) return Duration.zero;
      if (retryAfter > maxDelay) return maxDelay;
      return retryAfter;
    }
    final clampedAttempt = attempt < 0 ? 0 : (attempt > 8 ? 8 : attempt);
    final capMs = math.min(
      maxDelay.inMilliseconds,
      baseDelay.inMilliseconds * (1 << clampedAttempt),
    );
    final raw = _nextRandomDouble();
    final factor = raw.isNaN || raw < 0.0 ? 0.0 : (raw > 1.0 ? 1.0 : raw);
    final jitteredMs = (capMs * factor).floor();
    return Duration(milliseconds: jitteredMs);
  }
}

/// Terminal or intermediate status of a single foreground manual push pass.
enum SyncPushPassStatus {
  /// All currently eligible operations were pushed and acknowledged.
  completed,

  /// Push pass processed eligible work; some operations remain blocked by
  /// conflicts, rejections, dependency cycles, or future backoff timers.
  completedWithBlockedWork,

  /// Paused because authentication expired or was revoked; outbox preserved.
  pausedAuthRequired,

  /// Paused because the authenticated owner is not authorized in the server's
  /// rollout allowlist (`sync_owner_not_authorized`). Local ledger and sealed
  /// outbox remain intact and recoverable after administrator authorization.
  pausedServerUnauthorized,

  /// Paused because of transient network/timeout/rate-limit failure; retry
  /// scheduled with persisted backoff.
  pausedRetriableError,

  /// Paused fail-closed because of malformed/unsupported protocol response or
  /// dependency cycle.
  pausedProtocolError,

  /// Cancelled cleanly because the owner logged out, switched accounts, or
  /// disposed the worker.
  cancelled,

  /// Blocked by fail-closed rollout policy (e.g. production/release/disabled).
  deniedByPolicy,
}

/// Detailed summary of one foreground manual push pass.
@immutable
final class SyncPushPassReport {
  const SyncPushPassReport({
    required this.status,
    this.acceptedCount = 0,
    this.conflictCount = 0,
    this.rejectedCount = 0,
    this.retriableErrorCount = 0,
    this.recoveredLeaseCount = 0,
    this.nextRetryAtMs,
    this.lastErrorMessage,
    this.blockReason,
    this.pullProgress,
  });

  final SyncPushPassStatus status;
  final int acceptedCount;
  final int conflictCount;
  final int rejectedCount;
  final int retriableErrorCount;
  final int recoveredLeaseCount;
  final int? nextRetryAtMs;
  final String? lastErrorMessage;
  final SyncPushBlockReason? blockReason;
  final SyncPullProgress? pullProgress;
}

typedef SyncPullProgress = ({int cursor, int highWater});

/// Leaf lifecycle tracker allowing [AuthController] to cancel and await any
/// active foreground push worker BEFORE closing the owner's SQLite handle on
/// logout, session revocation, or account switching (zero circular Riverpod
/// provider dependencies).
final class ActiveSyncWorkerTracker {
  final Set<SyncPushWorker> _activeWorkers = <SyncPushWorker>{};

  void register(SyncPushWorker worker) {
    _activeWorkers.add(worker);
  }

  void unregister(SyncPushWorker worker) {
    _activeWorkers.remove(worker);
  }

  bool get hasActiveWorker => _activeWorkers.isNotEmpty;

  /// Cancels every registered worker's in-flight transport socket and awaits
  /// completion of all active runs before returning.
  Future<void> cancelAndWaitActive() async {
    final snapshot = List<SyncPushWorker>.of(_activeWorkers);
    for (final worker in snapshot) {
      await worker.cancelAndWait();
    }
  }
}

/// Leaf provider tracking active foreground push workers for deterministic
/// session teardown.
final activeSyncWorkerTrackerProvider = Provider<ActiveSyncWorkerTracker>(
  (ref) => ActiveSyncWorkerTracker(),
);

/// Optional test/integration override for [SyncPushTransport].
final syncPushTransportOverrideProvider = Provider<SyncPushTransport?>(
  (ref) => null,
);

/// Optional test override for random jitter source (`[0.0, 1.0)`).
final syncJitterRandomProvider = Provider<double Function()>(
  (ref) => math.Random().nextDouble,
);

/// Optional test override for request timeout (default 30 seconds).
final syncRequestTimeoutProvider = Provider<Duration>(
  (ref) => SupabaseSyncPushTransport.defaultRequestTimeout,
);

/// Single owner-scoped serialized manual foreground push worker (M6A.5/M6A.6).
///
/// Guarantees:
/// - Never starts automatically on startup, login, reconnect, or app resume.
/// - Serializes all manual pushes per owner (at most one active pass at once).
/// - Recovers abandoned `sending` leases before claiming new work.
/// - Re-verifies `(owner, sessionGeneration)` and cancellation BEFORE every
///   local SQLite write so stale responses after logout/account switch can
///   never touch any local database.
/// - Preserves durable outbox and ledger across network/auth/timeout errors.
final class SyncPushWorker {
  static const Duration defaultLeaseDuration = Duration(seconds: 45);

  SyncPushWorker({
    required this.owner,
    required this.sessionGeneration,
    required this.store,
    required this.transport,
    required this.clock,
    required this.idGenerator,
    required this.isSessionCurrent,
    SyncBackoffCalculator? backoffCalculator,
    this.tryRefreshSession,
    this.leaseDuration = defaultLeaseDuration,
    this.maxOperationsPerPass = 200,
    this.onProgress,
    this.pullTransport,
    this.pullStore,
    this.pullPageSize = syncPullMaxEntries,
    this.verifyEmptyBootstrap,
  }) : _backoff = backoffCalculator ?? SyncBackoffCalculator();

  final OwnerIdentity owner;
  final int sessionGeneration;
  final OutboxStore store;
  final SyncPushTransport? transport;
  final SyncPullTransport? pullTransport;
  final PullStore? pullStore;
  final int pullPageSize;
  final Future<bool> Function()? verifyEmptyBootstrap;
  final CashFlowClock clock;
  final IdGenerator idGenerator;

  /// Returns `true` iff this worker's `(owner, sessionGeneration)` is still
  /// the active authenticated session and its database handle is still open.
  final bool Function(OwnerIdentity owner, int sessionGeneration)
  isSessionCurrent;

  /// Optional controlled single-shot token refresh callback on 401/403.
  final Future<bool> Function()? tryRefreshSession;

  final SyncBackoffCalculator _backoff;
  final Duration leaseDuration;
  final int maxOperationsPerPass;
  final void Function(OutboxQueueSummary summary)? onProgress;

  Future<SyncPushPassReport>? _inFlightPass;
  SyncCancelToken? _activeCancelToken;
  bool _disposed = false;

  bool get isRunning => _inFlightPass != null;
  bool get isDisposed => _disposed;

  bool _stillValid(SyncCancelToken token) =>
      !_disposed &&
      !token.isCancelled &&
      !store.db.isClosed &&
      isSessionCurrent(owner, sessionGeneration);

  /// Cancels any active HTTP transport socket immediately and awaits clean
  /// exit of the in-flight pass so no SQLite write can race with DB closure.
  Future<void> cancelAndWait() async {
    _disposed = true;
    _activeCancelToken?.cancel();
    final active = _inFlightPass;
    if (active != null) {
      try {
        await active;
      } on Object {
        // Cancellation path must always resolve cleanly.
      }
    }
  }

  /// Runs one serialized foreground manual push pass.
  ///
  /// If a pass is already running, awaits and returns that in-flight pass
  /// rather than starting a concurrent duplicate worker.
  Future<SyncPushPassReport> runManualPushPass({
    bool scheduleImmediateRetry = false,
    bool bootstrap = false,
    void Function(SyncPullProgress)? onPullProgress,
    void Function()? onPullStart,
  }) {
    if (_disposed) {
      return Future<SyncPushPassReport>.value(
        const SyncPushPassReport(status: SyncPushPassStatus.cancelled),
      );
    }
    final existing = _inFlightPass;
    if (existing != null) {
      return existing;
    }

    final token = SyncCancelToken();
    _activeCancelToken = token;
    final passFuture = _runSync(
      token: token,
      bootstrap: bootstrap,
      scheduleImmediateRetry: scheduleImmediateRetry,
      onPullProgress: onPullProgress,
      onPullStart: onPullStart,
    );
    _inFlightPass = passFuture;
    return passFuture.whenComplete(() {
      if (identical(_inFlightPass, passFuture)) {
        _inFlightPass = null;
      }
      if (identical(_activeCancelToken, token)) {
        _activeCancelToken = null;
      }
    });
  }

  Future<SyncPushPassReport> _runSync({
    required SyncCancelToken token,
    required bool bootstrap,
    required bool scheduleImmediateRetry,
    required void Function(SyncPullProgress)? onPullProgress,
    required void Function()? onPullStart,
  }) async {
    const cancelled = SyncPushPassReport(status: SyncPushPassStatus.cancelled);
    if (!_stillValid(token)) return cancelled;
    final pull = pullTransport;
    final replay = pullStore;
    if (pull == null || replay == null) {
      if (bootstrap || transport == null) {
        return const SyncPushPassReport(
          status: SyncPushPassStatus.deniedByPolicy,
        );
      }
      return _executePass(
        token: token,
        scheduleImmediateRetry: scheduleImmediateRetry,
      );
    }

    var report = const SyncPushPassReport(status: SyncPushPassStatus.completed);
    try {
      final checkpoint = await replay.readCheckpoint();
      if (!bootstrap && checkpoint?.initialized != true) {
        throw const SyncProtocolFailure(
          'Selesaikan pemulihan awal data akun terlebih dahulu.',
        );
      }
      if (!bootstrap && transport != null) {
        report = await _executePass(
          token: token,
          scheduleImmediateRetry: scheduleImmediateRetry,
        );
        if (report.status != SyncPushPassStatus.completed &&
            report.status != SyncPushPassStatus.completedWithBlockedWork) {
          return report;
        }
      }
      if (!_stillValid(token)) return cancelled;
      onPullStart?.call();
      if (checkpoint?.initialized != true) {
        await _pullThroughHighWater(
          pull,
          replay,
          token,
          bootstrap: true,
          onProgress: onPullProgress,
        );
      }
      final progress = await _pullThroughHighWater(
        pull,
        replay,
        token,
        bootstrap: false,
        onProgress: onPullProgress,
      );
      return _withPull(report, report.status, progress: progress);
    } on SyncCancelledException {
      return cancelled;
    } on SyncAuthExpiredException catch (error) {
      return _withPull(
        report,
        SyncPushPassStatus.pausedAuthRequired,
        error: error.message,
      );
    } on SyncServerAuthorizationException catch (error) {
      return _withPull(
        report,
        SyncPushPassStatus.pausedServerUnauthorized,
        error: error.message,
      );
    } on SyncProtocolFailure catch (error) {
      return _withPull(
        report,
        SyncPushPassStatus.pausedProtocolError,
        error: error.message,
      );
    } on Object {
      if (!_stillValid(token)) return cancelled;
      return _withPull(
        report,
        SyncPushPassStatus.pausedRetriableError,
        error:
            'Gagal mengambil perubahan cloud. Periksa koneksi dan coba lagi.',
      );
    }
  }

  SyncPushPassReport _withPull(
    SyncPushPassReport push,
    SyncPushPassStatus status, {
    SyncPullProgress? progress,
    String? error,
  }) => SyncPushPassReport(
    status: status,
    acceptedCount: push.acceptedCount,
    conflictCount: push.conflictCount,
    rejectedCount: push.rejectedCount,
    retriableErrorCount: push.retriableErrorCount,
    recoveredLeaseCount: push.recoveredLeaseCount,
    nextRetryAtMs: push.nextRetryAtMs,
    lastErrorMessage: error ?? push.lastErrorMessage,
    pullProgress: progress,
  );

  Future<SyncPullProgress> _pullThroughHighWater(
    SyncPullTransport transport,
    PullStore store,
    SyncCancelToken token, {
    required bool bootstrap,
    required void Function(SyncPullProgress)? onProgress,
  }) async {
    final checkpoint = await store.readCheckpoint();
    var cursor = checkpoint?.cursor ?? 0;
    var highWater = bootstrap ? checkpoint?.bootstrapHighWater : null;
    var refreshed = false;
    while (_stillValid(token)) {
      final request = SyncPullRequest(
        owner: owner,
        cursor: cursor,
        highWater: highWater,
        pageSize: pullPageSize,
      );
      final SyncPullPage page;
      try {
        page = await transport.pullPage(request: request, cancelToken: token);
      } on SyncAuthExpiredException {
        if (!refreshed &&
            _stillValid(token) &&
            await tryRefreshSession?.call() == true) {
          refreshed = true;
          continue;
        }
        rethrow;
      }
      if (!_stillValid(token)) throw const SyncCancelledException();
      if (!identical(page.request, request)) {
        throw const SyncProtocolFailure(
          'Halaman cloud berasal dari permintaan yang berbeda.',
        );
      }
      if (bootstrap && highWater == null) {
        final verify = verifyEmptyBootstrap;
        if (page.highWater == 0 && verify != null && !await verify()) {
          throw const SyncProtocolFailure(
            'Riwayat cloud kosong belum dapat dikonfirmasi. Data lokal tetap disimpan.',
          );
        }
        if (!_stillValid(token)) throw const SyncCancelledException();
        await store.captureBootstrap(
          page: page,
          now: clock.nowEpochMs(),
          isCurrent: () => _stillValid(token),
        );
      }
      await store.applyPage(
        page: page,
        bootstrap: bootstrap,
        now: clock.nowEpochMs(),
        isCurrent: () => _stillValid(token),
      );
      cursor = page.nextCursor;
      highWater = page.highWater;
      final progress = (cursor: cursor, highWater: highWater);
      if (_stillValid(token)) onProgress?.call(progress);
      if (page.complete) return progress;
    }
    throw const SyncCancelledException();
  }

  Future<SyncPushPassReport> _executePass({
    required SyncCancelToken token,
    required bool scheduleImmediateRetry,
  }) async {
    var acceptedCount = 0;
    var conflictCount = 0;
    var rejectedCount = 0;
    var retriableErrorCount = 0;
    var recoveredLeaseCount = 0;
    var refreshedSessionOnce = false;
    int? nextRetryAtMs;
    String? lastErrorMessage;

    if (!_stillValid(token)) {
      return const SyncPushPassReport(status: SyncPushPassStatus.cancelled);
    }

    try {
      recoveredLeaseCount = await store.recoverAbandonedLeases(
        nowMs: clock.nowEpochMs(),
        recoverAllInFlight: true,
      );
      if (scheduleImmediateRetry && _stillValid(token)) {
        await store.scheduleImmediateManualRetry();
      }
    } on Object {
      if (!_stillValid(token)) {
        return const SyncPushPassReport(status: SyncPushPassStatus.cancelled);
      }
      return const SyncPushPassReport(
        status: SyncPushPassStatus.pausedProtocolError,
        lastErrorMessage:
            'Gagal menyiapkan antrean outbox lokal sebelum mengunggah.',
      );
    }

    for (var step = 0; step < maxOperationsPerPass; step++) {
      if (!_stillValid(token)) {
        return SyncPushPassReport(
          status: SyncPushPassStatus.cancelled,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
        );
      }

      final OutboxClaimResult claimResult;
      try {
        claimResult = await store.claimNextEligibleOperation(
          nowMs: clock.nowEpochMs(),
          leaseDuration: leaseDuration,
        );
      } on SyncProtocolFailure catch (error) {
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedProtocolError,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          lastErrorMessage: error.message,
        );
      } on Object {
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedProtocolError,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          lastErrorMessage: 'Gagal mengklaim operasi outbox lokal.',
        );
      }

      if (claimResult is OutboxNoEligibleOperation) {
        if (claimResult.hasDependencyCycle) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.pausedProtocolError,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
            nextRetryAtMs: claimResult.nextRetryAtMs,
            lastErrorMessage: 'Siklus dependensi outbox terdeteksi; unggah dihentikan secara aman.',
          );
        }
        final hasBlocked =
            claimResult.hasBlockedWork ||
            claimResult.nextRetryAtMs != null ||
            conflictCount > 0 ||
            rejectedCount > 0;
        return SyncPushPassReport(
          status: hasBlocked
              ? SyncPushPassStatus.completedWithBlockedWork
              : SyncPushPassStatus.completed,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          nextRetryAtMs: claimResult.nextRetryAtMs,
          lastErrorMessage: lastErrorMessage,
        );
      }

      final claimed = (claimResult as OutboxClaimed).operation;
      if (!_stillValid(token)) {
        return SyncPushPassReport(
          status: SyncPushPassStatus.cancelled,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
        );
      }

      try {
        final receipt = await transport!.pushOperation(
          envelope: claimed.envelope,
          cancelToken: token,
        );

        // Critical stale-response fence: verify session & DB before writing.
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }

        final nowMs = clock.nowEpochMs();
        switch (receipt.outcome) {
          case SyncPushOutcome.accepted:
            await store.recordAcceptedReceipt(
              claimed: claimed,
              receipt: receipt,
              nowMs: nowMs,
              nextOperationId: idGenerator.newUuid,
            );
            acceptedCount++;
          case SyncPushOutcome.conflict:
            await store.recordConflictReceipt(
              claimed: claimed,
              receipt: receipt,
              nowMs: nowMs,
              conflictId: idGenerator.newUuid(),
            );
            conflictCount++;
          case SyncPushOutcome.rejected:
            if (receipt.isServerOwnerNotAuthorized) {
              await store.releaseLeaseToReady(
                claimed: claimed,
                errorCode: kSyncOwnerNotAuthorizedReason,
              );
              return SyncPushPassReport(
                status: SyncPushPassStatus.pausedServerUnauthorized,
                acceptedCount: acceptedCount,
                conflictCount: conflictCount,
                rejectedCount: rejectedCount,
                retriableErrorCount: retriableErrorCount,
                recoveredLeaseCount: recoveredLeaseCount,
                lastErrorMessage: 'Akun ini belum diotorisasi di server untuk sinkronisasi cloud. Data lokal dan antrean tetap aman di perangkat; hubungi administrator untuk otorisasi lalu coba sinkronkan kembali secara manual.',
              );
            }
            await store.recordRejectedReceipt(
              claimed: claimed,
              receipt: receipt,
              nowMs: nowMs,
            );
            rejectedCount++;
        }

        if (onProgress != null && _stillValid(token)) {
          try {
            onProgress!(await store.readSummary());
          } on Object {
            // Non-fatal UI progress notification error.
          }
        }
      } on SyncCancelledException {
        if (!store.db.isClosed && isSessionCurrent(owner, sessionGeneration)) {
          try {
            await store.releaseLeaseToReady(
              claimed: claimed,
              errorCode: 'cancelled',
            );
          } on Object {
            // DB may already be closing during logout.
          }
        }
        return SyncPushPassReport(
          status: SyncPushPassStatus.cancelled,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
        );
      } on SyncAuthExpiredException catch (error) {
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }
        await store.releaseLeaseToReady(
          claimed: claimed,
          errorCode: error.code,
        );
        if (!refreshedSessionOnce && tryRefreshSession != null) {
          refreshedSessionOnce = true;
          final refreshed = await tryRefreshSession!();
          if (refreshed && _stillValid(token)) {
            continue;
          }
        }
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedAuthRequired,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          lastErrorMessage: error.message,
        );
      } on SyncRateLimitedException catch (error) {
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }
        final nowMs = clock.nowEpochMs();
        final delay = _backoff.computeDelay(
          attempt: claimed.attemptCount,
          retryAfter: error.retryAfter,
        );
        await store.recordRetryableFailure(
          claimed: claimed,
          nowMs: nowMs,
          backoffDelay: delay,
          errorCode: error.code,
        );
        retriableErrorCount++;
        nextRetryAtMs = nowMs + delay.inMilliseconds;
        lastErrorMessage = error.message;
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedRetriableError,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          nextRetryAtMs: nextRetryAtMs,
          lastErrorMessage: lastErrorMessage,
        );
      } on SyncTimeoutException catch (error) {
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }
        final nowMs = clock.nowEpochMs();
        final delay = _backoff.computeDelay(attempt: claimed.attemptCount);
        await store.recordRetryableFailure(
          claimed: claimed,
          nowMs: nowMs,
          backoffDelay: delay,
          errorCode: error.code,
        );
        retriableErrorCount++;
        nextRetryAtMs = nowMs + delay.inMilliseconds;
        lastErrorMessage = error.message;
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedRetriableError,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          nextRetryAtMs: nextRetryAtMs,
          lastErrorMessage: lastErrorMessage,
        );
      } on SyncNetworkException catch (error) {
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }
        final nowMs = clock.nowEpochMs();
        final delay = _backoff.computeDelay(attempt: claimed.attemptCount);
        await store.recordRetryableFailure(
          claimed: claimed,
          nowMs: nowMs,
          backoffDelay: delay,
          errorCode: error.code,
        );
        retriableErrorCount++;
        nextRetryAtMs = nowMs + delay.inMilliseconds;
        lastErrorMessage = error.message;
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedRetriableError,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          nextRetryAtMs: nextRetryAtMs,
          lastErrorMessage: lastErrorMessage,
        );
      } on SyncProtocolFailure catch (error) {
        if (!_stillValid(token)) {
          return SyncPushPassReport(
            status: SyncPushPassStatus.cancelled,
            acceptedCount: acceptedCount,
            conflictCount: conflictCount,
            rejectedCount: rejectedCount,
            retriableErrorCount: retriableErrorCount,
            recoveredLeaseCount: recoveredLeaseCount,
          );
        }
        await store.releaseLeaseToReady(
          claimed: claimed,
          errorCode: error.code,
        );
        return SyncPushPassReport(
          status: SyncPushPassStatus.pausedProtocolError,
          acceptedCount: acceptedCount,
          conflictCount: conflictCount,
          rejectedCount: rejectedCount,
          retriableErrorCount: retriableErrorCount,
          recoveredLeaseCount: recoveredLeaseCount,
          lastErrorMessage: error.message,
        );
      }
    }

    return SyncPushPassReport(
      status: SyncPushPassStatus.completedWithBlockedWork,
      acceptedCount: acceptedCount,
      conflictCount: conflictCount,
      rejectedCount: rejectedCount,
      retriableErrorCount: retriableErrorCount,
      recoveredLeaseCount: recoveredLeaseCount,
      nextRetryAtMs: nextRetryAtMs,
      lastErrorMessage: lastErrorMessage,
    );
  }
}

/// Honest synchronization status derived strictly from persisted local
/// state, rollout gates (M6A/M6B/M6C), and active worker activity.
///
/// Unlocks [SyncUiStatus.synced] (`Tersinkron`) ONLY when M6A + M6B + M6C are
/// all enabled and `pending == 0 && conflicts == 0 && rejected == 0 &&
/// pullConflicts == 0 && cloudBootstrapInitialized == true`.
enum SyncUiStatus {
  /// Local-only mode (M6A push disabled by policy or debug preview).
  localOnly,

  /// Authenticated owner is offline; local ledger & outbox are safe on device.
  offline,

  /// Foreground manual push/pull is currently in flight.
  syncing,

  /// Open, pending-resolution, or structural pull conflicts require review.
  conflict,

  /// Durable server validation rejections require data correction.
  rejected,

  /// Retriable failure occurred; explicit manual Retry is available.
  retryAvailable,

  /// Pending local operations are waiting for explicit manual push.
  pendingUpload,

  /// Auth session expired/revoked during sync; reauthenticate to continue.
  authRequired,

  /// Server rollout allowlist denied sync (`sync_owner_not_authorized`).
  /// Local ledger and outbox remain intact and recoverable after admin grant.
  serverUnauthorized,

  /// All local outbox operations were acknowledged by server, while full
  /// two-way sync / cloud replay / conflict resolution is not yet unlocked.
  uploadedPendingFullSync,

  /// Full M6A + M6B + M6C clean state (`Tersinkron`): initialized cloud
  /// checkpoint with zero pending, zero active conflicts, zero rejections, and
  /// zero `.pull-conflicts` structural blockers.
  synced,
}

@immutable
final class SyncCenterState {
  const SyncCenterState({
    required this.uiStatus,
    required this.summary,
    required this.policyDecision,
    required this.isPushing,
    this.isOnlineAuthenticated = true,
    this.lastReport,
    this.pullEnabled = false,
    this.m6cEnabled = false,
    this.autoSyncEnabled = false,
    this.isPulling = false,
    this.pullProgress,
    this.openConflicts = const <SyncConflict>[],
    this.resolutionPendingConflictCount = 0,
    this.pullConflictEvidence = const <PullConflictEvidence>[],
    this.rejectedOperations = const <SyncOutboxData>[],
  });

  final SyncUiStatus uiStatus;
  final OutboxQueueSummary summary;
  final SyncPushAuthorizationDecision policyDecision;
  final bool isPushing;
  final bool isOnlineAuthenticated;
  final SyncPushPassReport? lastReport;
  final bool pullEnabled;
  final bool m6cEnabled;
  final bool autoSyncEnabled;
  final bool isPulling;
  final SyncPullProgress? pullProgress;
  final List<SyncConflict> openConflicts;
  final int resolutionPendingConflictCount;
  final List<PullConflictEvidence> pullConflictEvidence;
  final List<SyncOutboxData> rejectedOperations;

  /// Approved M6C `"Tersinkron"` status gate: strictly requires M6A + M6B +
  /// M6C enabled, online authenticated session, initialized cloud checkpoint,
  /// zero pending ops, zero open/pending conflicts, zero rejections, zero
  /// `.pull-conflicts` structural evidence, and no paused error.
  bool get isFullySynced =>
      policyDecision.isAuthorized &&
      pullEnabled &&
      m6cEnabled &&
      isOnlineAuthenticated &&
      !isPushing &&
      !isPulling &&
      summary.cloudBootstrapInitialized &&
      summary.totalPendingCount == 0 &&
      summary.activeConflictCount == 0 &&
      summary.conflictCount == 0 &&
      summary.rejectedCount == 0 &&
      pullConflictEvidence.isEmpty &&
      lastReport?.lastErrorMessage == null;

  bool get canManuallyPush =>
      !isPushing &&
      isOnlineAuthenticated &&
      uiStatus != SyncUiStatus.offline &&
      (policyDecision.isAuthorized ||
          (pullEnabled && summary.cloudBootstrapInitialized));
}

/// Owner-scoped reactive outbox summary stream provider.
final outboxSummaryProvider = StreamProvider.autoDispose<OutboxQueueSummary>((
  ref,
) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream<OutboxQueueSummary>.value(const OutboxQueueSummary.empty());
  }
  return OutboxStore(db).watchSummary();
});

/// Optional override for the base directory holding `<ownerDbPath>.pull-conflicts`.
final pullConflictEvidenceDirectoryProvider =
    Provider<Future<Directory> Function()>(
      (ref) => getApplicationSupportDirectory,
    );

/// In `CashFlowEnvironment.production` (Option C), all four sync policies
/// (M6A push, M6B pull, M6C conflict resolution, M6D foreground auto-sync)
/// MUST be enabled together atomically; any partial combination fails closed.
final _productionAtomicSyncReadyProvider = Provider<bool>((ref) {
  return ref.watch(syncPushPolicyProvider).enableProductionSync &&
      ref.watch(syncPullPolicyProvider).enableProductionSync &&
      ref.watch(syncConflictResolutionPolicyProvider).enableProductionSync &&
      ref.watch(syncAutoSyncPolicyProvider).enableProductionSync;
});

/// Active owner's fail-closed M6A manual push authorization decision.
final syncPushAuthorizationProvider = Provider<SyncPushAuthorizationDecision>((
  ref,
) {
  final buildMode = ref.watch(appBuildModeProvider);
  final config = ref.watch(supabaseConfigProvider);
  final auth = ref.watch(authControllerProvider);
  final policy = ref.watch(syncPushPolicyProvider);
  final transportOverride = ref.watch(syncPushTransportOverrideProvider);

  if (config.environment == CashFlowEnvironment.production &&
      !ref.watch(_productionAtomicSyncReadyProvider)) {
    return const SyncPushAuthorizationDecision.denied(
      blockReason: SyncPushBlockReason.productionDisabled,
    );
  }

  return policy.evaluate(
    buildMode: buildMode,
    environment: config.environment,
    owner: auth.activeOwner,
    isDebugPreview: auth.isDebugPreview,
    isOnlineAuthenticated: auth.status == AuthStatus.authenticated,
    hasValidSupabaseConfig:
        config is SupabaseConfigReady || transportOverride != null,
  );
});

final syncPullTransportOverrideProvider = Provider<SyncPullTransport?>(
  (ref) => null,
);

final syncPullEnabledProvider = Provider<bool>((ref) {
  final auth = ref.watch(authControllerProvider);
  final config = ref.watch(supabaseConfigProvider);
  if (config.environment == CashFlowEnvironment.production &&
      !ref.watch(_productionAtomicSyncReadyProvider)) {
    return false;
  }
  return ref
      .watch(syncPullPolicyProvider)
      .evaluate(
        buildMode: ref.watch(appBuildModeProvider),
        environment: config.environment,
        owner: auth.activeOwner,
        isDebugPreview: auth.isDebugPreview,
        isOnlineAuthenticated: true,
        hasValidSupabaseConfig:
            config is SupabaseConfigReady ||
            ref.watch(syncPullTransportOverrideProvider) != null,
      )
      .isAuthorized;
});

/// Active owner's fail-closed M6C manual conflict resolution gate, derived
/// strictly from [syncConflictResolutionPolicyProvider].
final syncConflictResolutionEnabledProvider = Provider<bool>((ref) {
  final auth = ref.watch(authControllerProvider);
  final config = ref.watch(supabaseConfigProvider);
  if (config.environment == CashFlowEnvironment.production &&
      !ref.watch(_productionAtomicSyncReadyProvider)) {
    return false;
  }
  return ref
      .watch(syncConflictResolutionPolicyProvider)
      .evaluate(
        buildMode: ref.watch(appBuildModeProvider),
        environment: config.environment,
        owner: auth.activeOwner,
        isDebugPreview: auth.isDebugPreview,
        isOnlineAuthenticated: true,
        hasValidSupabaseConfig:
            config is SupabaseConfigReady ||
            ref.watch(syncPushTransportOverrideProvider) != null ||
            ref.watch(syncPullTransportOverrideProvider) != null,
      )
      .isAuthorized;
});

/// Active owner's fail-closed M6D foreground automatic synchronization gate.
///
/// Strictly requires M6A push, M6B pull, M6C conflict resolution, AND M6D
/// auto-sync policy to all be authorized for this owner and build mode.
/// Unconditionally `false` in `CashFlowEnvironment.production` and
/// `release + local`; allowed on `staging` (including closed release
/// candidates) only with explicit flags and exact staging-owner allowlist.
final syncAutoSyncEnabledProvider = Provider<bool>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  final auth = ref.watch(authControllerProvider);
  final config = ref.watch(supabaseConfigProvider);
  final hasValidConfig =
      config is SupabaseConfigReady ||
      ref.watch(syncPushTransportOverrideProvider) != null ||
      ref.watch(syncPullTransportOverrideProvider) != null;

  final m6aPolicyOk = ref
      .watch(syncPushPolicyProvider)
      .evaluate(
        buildMode: buildMode,
        environment: config.environment,
        owner: auth.activeOwner,
        isDebugPreview: auth.isDebugPreview,
        isOnlineAuthenticated: true,
        hasValidSupabaseConfig: hasValidConfig,
      )
      .isAuthorized;
  if (!m6aPolicyOk) return false;

  final m6bOk = ref.watch(syncPullEnabledProvider);
  if (!m6bOk) return false;

  final m6cOk = ref.watch(syncConflictResolutionEnabledProvider);
  if (!m6cOk) return false;

  return ref
      .watch(syncAutoSyncPolicyProvider)
      .evaluate(
        buildMode: buildMode,
        environment: config.environment,
        owner: auth.activeOwner,
        isDebugPreview: auth.isDebugPreview,
        isOnlineAuthenticated: true,
        hasValidSupabaseConfig: hasValidConfig,
      )
      .isAuthorized;
});

/// Dedicated Riverpod 3 lifecycle scope binding a [SyncPushWorker] strictly to
/// `(owner, db, isOnlineAuthenticated)` — decoupled from reactive
/// [outboxSummaryProvider] rebuilds so in-flight outbox status transitions
/// never trigger `ref.onDispose` cancellation mid-push.
final class _SyncPushWorkerScope {
  _SyncPushWorkerScope({
    required this.owner,
    required this.db,
    required this.generation,
    required this.tracker,
  });

  final OwnerIdentity owner;
  final AppDatabase db;
  final int generation;
  final ActiveSyncWorkerTracker tracker;

  SyncPushWorker? worker;
  Future<SyncPushPassReport>? inFlightPushNow;
  AuthFailure? revokedFailurePending;
  bool isDisposed = false;

  void attachWorker(SyncPushWorker created) {
    final old = worker;
    if (old != null && !identical(old, created)) {
      unawaited(
        old.cancelAndWait().whenComplete(() => tracker.unregister(old)),
      );
    }
    worker = created;
    tracker.register(created);
  }

  void dispose() {
    if (isDisposed) return;
    isDisposed = true;
    inFlightPushNow = null;
    final active = worker;
    worker = null;
    if (active != null) {
      unawaited(
        active.cancelAndWait().whenComplete(() => tracker.unregister(active)),
      );
    }
  }
}

int _nextSyncWorkerScopeGeneration = 0;

final _syncPushWorkerScopeProvider = Provider<_SyncPushWorkerScope?>((ref) {
  final owner = ref.watch(activeOwnerIdentityProvider);
  final db = ref.watch(ownerDatabaseProvider);
  final isOnlineAuthenticated = ref.watch(
    authControllerProvider.select((s) => s.status == AuthStatus.authenticated),
  );
  final tracker = ref.read(activeSyncWorkerTrackerProvider);

  if (!isOnlineAuthenticated || owner == null || db == null || db.isClosed) {
    return null;
  }

  final scope = _SyncPushWorkerScope(
    owner: owner,
    db: db,
    generation: ++_nextSyncWorkerScopeGeneration,
    tracker: tracker,
  );
  ref.onDispose(scope.dispose);
  return scope;
});

/// Controller driving manual foreground M6A/M6B/M6C sync and honest Sync Center UI.
///
/// Strictly manual: never triggers network calls in `build()`.
final syncCenterControllerProvider =
    NotifierProvider<SyncCenterController, SyncCenterState>(
      SyncCenterController.new,
    );

final class SyncCenterController extends Notifier<SyncCenterState> {
  _SyncPushWorkerScope? _boundScope;
  AppDatabase? _boundDb;
  int _diagnosticsGeneration = 0;
  bool _isPushing = false;
  SyncPushPassReport? _lastReport;
  SyncPullProgress? _pullProgress;
  bool _isPulling = false;
  List<SyncConflict> _openConflicts = const <SyncConflict>[];
  List<PullConflictEvidence> _pullConflictEvidence =
      const <PullConflictEvidence>[];
  List<SyncOutboxData> _rejectedOperations = const <SyncOutboxData>[];

  @override
  SyncCenterState build() {
    final auth = ref.watch(authControllerProvider);
    final db = ref.watch(ownerDatabaseProvider);
    final scope = ref.watch(_syncPushWorkerScopeProvider);
    final summary =
        ref.watch(outboxSummaryProvider).asData?.value ??
        const OutboxQueueSummary.empty();
    final decision = ref.watch(syncPushAuthorizationProvider);
    final pullEnabled = ref.watch(syncPullEnabledProvider);
    final m6cEnabled = ref.watch(syncConflictResolutionEnabledProvider);
    final autoSyncEnabled = ref.watch(syncAutoSyncEnabledProvider);

    if (!identical(scope, _boundScope)) {
      _boundScope = scope;
      _isPushing = false;
      _lastReport = null;
      _pullProgress = null;
      _isPulling = false;
    }

    if (!identical(db, _boundDb)) {
      _boundDb = db;
      _diagnosticsGeneration++;
      _openConflicts = const <SyncConflict>[];
      _pullConflictEvidence = const <PullConflictEvidence>[];
      _rejectedOperations = const <SyncOutboxData>[];
    }

    if (db != null && !db.isClosed) {
      unawaited(_refreshIssueDetails(db, _diagnosticsGeneration));
    } else {
      _openConflicts = const <SyncConflict>[];
      _pullConflictEvidence = const <PullConflictEvidence>[];
      _rejectedOperations = const <SyncOutboxData>[];
    }

    return SyncCenterState(
      uiStatus: _deriveUiStatus(
        auth: auth,
        summary: summary,
        decision: decision,
        pullEnabled: pullEnabled,
        m6cEnabled: m6cEnabled,
        isPushing: _isPushing,
        lastReport: _lastReport,
        pullConflictEvidence: _pullConflictEvidence,
      ),
      summary: summary,
      policyDecision: decision,
      isPushing: _isPushing,
      isOnlineAuthenticated: auth.status == AuthStatus.authenticated,
      lastReport: _lastReport,
      pullEnabled: pullEnabled,
      m6cEnabled: m6cEnabled,
      autoSyncEnabled: autoSyncEnabled,
      isPulling: _isPulling,
      pullProgress: _pullProgress,
      openConflicts: _openConflicts,
      resolutionPendingConflictCount: summary.resolutionPendingConflictCount,
      pullConflictEvidence: _pullConflictEvidence,
      rejectedOperations: _rejectedOperations,
    );
  }

  /// Refreshes owner-scoped active conflicts, rejected operations, and
  /// `.pull-conflicts/` structural evidence without starting a network call.
  Future<void> refreshDiagnostics() async {
    final db = _boundDb;
    if (db == null || db.isClosed) return;
    await _refreshIssueDetails(db, _diagnosticsGeneration);
  }

  Future<void> _refreshIssueDetails(AppDatabase db, int generation) async {
    if (db.isClosed) return;
    try {
      final conflictStore = ConflictResolutionStore(db);
      final outboxStore = OutboxStore(db);
      final evidenceStore = PullConflictEvidenceStore(
        db,
        evidenceDirectory: ref.read(pullConflictEvidenceDirectoryProvider),
      );
      final conflicts = await conflictStore.listActiveConflicts();
      final rejected = await outboxStore.listRejectedOperations();
      List<PullConflictEvidence> evidence = const <PullConflictEvidence>[];
      try {
        evidence = await evidenceStore.listEvidence();
      } on Object {
        // Ignore unavailable path_provider in headless widget tests.
      }
      if (db.isClosed ||
          !identical(_boundDb, db) ||
          generation != _diagnosticsGeneration) {
        return;
      }
      _openConflicts = conflicts;
      _rejectedOperations = rejected;
      _pullConflictEvidence = evidence;
      if (ref.mounted) {
        _emitCurrent();
      }
    } on Object {
      // Ignore transient teardown reads.
    }
  }

  /// Explicitly triggered foreground manual push/pull pass.
  ///
  /// Serialized per active session scope so duplicate taps (even during async
  /// transport resolution) never spawn concurrent workers.
  Future<SyncPushPassReport> pushNow({bool scheduleImmediateRetry = false}) =>
      _startSync(scheduleImmediateRetry: scheduleImmediateRetry);

  Future<SyncPushPassReport> bootstrapCloud() => _startSync(bootstrap: true);

  Future<SyncPushPassReport> _startSync({
    bool scheduleImmediateRetry = false,
    bool bootstrap = false,
  }) {
    final decision = ref.read(syncPushAuthorizationProvider);
    final pullEnabled = ref.read(syncPullEnabledProvider);
    if (bootstrap ? !pullEnabled : !decision.isAuthorized && !pullEnabled) {
      final denied = SyncPushPassReport(
        status: SyncPushPassStatus.deniedByPolicy,
        blockReason: decision.blockReason,
      );
      _lastReport = denied;
      _emitCurrent();
      return Future<SyncPushPassReport>.value(denied);
    }

    final scope = ref.read(_syncPushWorkerScopeProvider);
    if (scope == null || scope.isDisposed || scope.db.isClosed) {
      return Future<SyncPushPassReport>.value(
        const SyncPushPassReport(status: SyncPushPassStatus.pausedAuthRequired),
      );
    }

    final existing = scope.inFlightPushNow;
    if (existing != null) {
      return existing;
    }

    final future = _runPushNow(
      scope: scope,
      scheduleImmediateRetry: scheduleImmediateRetry,
      bootstrap: bootstrap,
    );
    scope.inFlightPushNow = future;
    return future.whenComplete(() {
      if (identical(scope.inFlightPushNow, future)) {
        scope.inFlightPushNow = null;
      }
    });
  }

  Future<SyncPushPassReport> _runPushNow({
    required _SyncPushWorkerScope scope,
    required bool scheduleImmediateRetry,
    required bool bootstrap,
  }) async {
    final pullEnabled = ref.read(syncPullEnabledProvider);
    final pushEnabled = ref.read(syncPushAuthorizationProvider).isAuthorized;
    final override = pullEnabled
        ? ref.read(syncPullTransportOverrideProvider)
        : null;
    final transport = await _resolveTransport();
    if (!ref.mounted || scope.isDisposed) {
      return const SyncPushPassReport(status: SyncPushPassStatus.cancelled);
    }
    final pull = pullEnabled
        ? override ??
              (transport is SyncPullTransport
                  ? transport as SyncPullTransport
                  : null)
        : null;
    if ((pullEnabled && pull == null) || (!pullEnabled && transport == null)) {
      return const SyncPushPassReport(
        status: SyncPushPassStatus.deniedByPolicy,
        blockReason: SyncPushBlockReason.unconfiguredSupabase,
      );
    }

    // Re-verify scope, DB handle, and auth status after awaiting transport
    // resolution so logout/switch/re-login cannot launch stale work.
    if (!ref.mounted ||
        scope.isDisposed ||
        !identical(ref.read(_syncPushWorkerScopeProvider), scope) ||
        scope.db.isClosed) {
      return const SyncPushPassReport(status: SyncPushPassStatus.cancelled);
    }

    final needsFreshWorker =
        scope.worker == null ||
        scope.worker!.isDisposed ||
        scope.worker!.owner != scope.owner ||
        !identical(scope.worker!.store.db, scope.db) ||
        (scope.worker!.pullTransport != null) != (pull != null) ||
        (scope.worker!.transport != null) != (pushEnabled && transport != null);
    if (needsFreshWorker) {
      final created = SyncPushWorker(
        owner: scope.owner,
        sessionGeneration: scope.generation,
        store: OutboxStore(scope.db),
        transport: pushEnabled ? transport : null,
        pullTransport: pull,
        verifyEmptyBootstrap: () async {
          final adapter = await ref.read(authAdapterProvider.future);
          if (scope.isDisposed) return false;
          final result = await adapter.probeRemoteCloudFootprint(
            expectedOwner: scope.owner,
          );
          return result is CloudFootprintEmpty;
        },
        pullStore: pull == null
            ? null
            : PullStore(
                scope.db,
                nextConflictId: ref.read(idGeneratorProvider).newUuid,
                evidenceDirectory: ref.read(
                  pullConflictEvidenceDirectoryProvider,
                ),
              ),
        clock: ref.read(cashFlowClockProvider),
        idGenerator: ref.read(idGeneratorProvider),
        backoffCalculator: SyncBackoffCalculator(
          nextRandomDouble: ref.read(syncJitterRandomProvider),
        ),
        isSessionCurrent: (o, gen) =>
            !scope.isDisposed &&
            scope.generation == gen &&
            scope.owner == o &&
            !scope.db.isClosed &&
            ref.mounted &&
            identical(ref.read(_syncPushWorkerScopeProvider), scope),
        tryRefreshSession: () async {
          // Refresh at the adapter boundary. The controller's teardown awaits
          // this worker after a revoked session, so revocation is recorded here
          // and escalated immediately after runManualPushPass exits.
          final adapter = await ref.read(authAdapterProvider.future);
          if (scope.isDisposed) return false;
          final result = await adapter.refreshSession();
          if (result is AuthRefreshRevoked) {
            scope.revokedFailurePending = result.failure;
            return false;
          }
          return result is AuthRefreshSucceeded &&
              !scope.isDisposed &&
              ref.mounted &&
              identical(ref.read(_syncPushWorkerScopeProvider), scope);
        },
      );
      scope.attachWorker(created);
    }

    scope.revokedFailurePending = null;
    _isPushing = true;
    _pullProgress = null;
    _emitCurrent();
    try {
      final report = await scope.worker!.runManualPushPass(
        scheduleImmediateRetry: scheduleImmediateRetry,
        bootstrap: bootstrap,
        onPullStart: () {
          if (ref.mounted &&
              !scope.isDisposed &&
              identical(_boundScope, scope)) {
            _isPulling = true;
            _emitCurrent();
          }
        },
        onPullProgress: (progress) {
          if (ref.mounted &&
              !scope.isDisposed &&
              identical(_boundScope, scope)) {
            _pullProgress = progress;
            _emitCurrent();
          }
        },
      );
      if (ref.mounted && !scope.isDisposed && identical(_boundScope, scope)) {
        _lastReport = report;
        if (!scope.db.isClosed) {
          final conflictStore = ConflictResolutionStore(scope.db);
          final outboxStore = OutboxStore(scope.db);
          final evidenceStore = PullConflictEvidenceStore(
            scope.db,
            evidenceDirectory: ref.read(pullConflictEvidenceDirectoryProvider),
          );
          _openConflicts = await conflictStore.listActiveConflicts();
          _rejectedOperations = await outboxStore.listRejectedOperations();
          try {
            _pullConflictEvidence = await evidenceStore.listEvidence();
          } on Object {
            // Keep safe empty list when path_provider is unavailable.
          }
        }
      }
      return report;
    } finally {
      final revokedFailure = scope.revokedFailurePending;
      scope.revokedFailurePending = null;
      if (ref.mounted && !scope.isDisposed && identical(_boundScope, scope)) {
        _isPushing = false;
        _isPulling = false;
        _emitCurrent();
      }
      if (revokedFailure != null && ref.mounted && !scope.isDisposed) {
        unawaited(
          ref
              .read(authControllerProvider.notifier)
              .handleObservedSessionRevocation(
                expectedOwner: scope.owner,
                failure: revokedFailure,
              ),
        );
      }
    }
  }

  Future<SyncPushTransport?> _resolveTransport() async {
    final override = ref.read(syncPushTransportOverrideProvider);
    if (override != null) return override;
    final configRes = ref.read(supabaseConfigProvider);
    if (configRes is! SupabaseConfigReady) return null;
    final adapter = await ref.read(authAdapterProvider.future);
    if (adapter is! SyncAccessTokenSource) return null;
    final tokenSource = adapter as SyncAccessTokenSource;
    return SupabaseSyncPushTransport(
      config: configRes.config,
      readAccessToken: tokenSource.readActiveAccessTokenForOwner,
      requestTimeout: ref.read(syncRequestTimeoutProvider),
    );
  }

  void _emitCurrent() {
    if (!ref.mounted) return;
    final auth = ref.read(authControllerProvider);
    final summary =
        ref.read(outboxSummaryProvider).asData?.value ?? state.summary;
    final decision = ref.read(syncPushAuthorizationProvider);
    final pullEnabled = ref.read(syncPullEnabledProvider);
    final m6cEnabled = ref.read(syncConflictResolutionEnabledProvider);
    final autoSyncEnabled = ref.read(syncAutoSyncEnabledProvider);
    state = SyncCenterState(
      uiStatus: _deriveUiStatus(
        auth: auth,
        summary: summary,
        decision: decision,
        pullEnabled: pullEnabled,
        m6cEnabled: m6cEnabled,
        isPushing: _isPushing,
        lastReport: _lastReport,
        pullConflictEvidence: _pullConflictEvidence,
      ),
      summary: summary,
      policyDecision: decision,
      isPushing: _isPushing,
      isOnlineAuthenticated: auth.status == AuthStatus.authenticated,
      lastReport: _lastReport,
      pullEnabled: pullEnabled,
      m6cEnabled: m6cEnabled,
      autoSyncEnabled: autoSyncEnabled,
      isPulling: _isPulling,
      pullProgress: _pullProgress,
      openConflicts: _openConflicts,
      resolutionPendingConflictCount: summary.resolutionPendingConflictCount,
      pullConflictEvidence: _pullConflictEvidence,
      rejectedOperations: _rejectedOperations,
    );
  }

  static SyncUiStatus _deriveUiStatus({
    required AppAuthState auth,
    required OutboxQueueSummary summary,
    required SyncPushAuthorizationDecision decision,
    required bool pullEnabled,
    required bool m6cEnabled,
    required bool isPushing,
    required SyncPushPassReport? lastReport,
    required List<PullConflictEvidence> pullConflictEvidence,
  }) {
    if (isPushing || summary.sendingCount > 0) {
      return SyncUiStatus.syncing;
    }
    if (auth.status == AuthStatus.offlineReturningOwner) {
      return SyncUiStatus.offline;
    }
    if (lastReport?.status == SyncPushPassStatus.pausedAuthRequired) {
      return SyncUiStatus.authRequired;
    }
    if (lastReport?.status == SyncPushPassStatus.pausedServerUnauthorized ||
        (summary.hasServerAuthorizationDenial &&
            summary.totalPendingCount > 0)) {
      return SyncUiStatus.serverUnauthorized;
    }
    if (summary.activeConflictCount > 0 ||
        summary.conflictCount > 0 ||
        pullConflictEvidence.isNotEmpty) {
      return SyncUiStatus.conflict;
    }
    if (summary.rejectedCount > 0) {
      return SyncUiStatus.rejected;
    }
    if (!decision.isAuthorized) {
      return SyncUiStatus.localOnly;
    }
    if (summary.retryCount > 0 ||
        lastReport?.status == SyncPushPassStatus.pausedRetriableError) {
      return SyncUiStatus.retryAvailable;
    }
    if (summary.totalPendingCount > 0) {
      return SyncUiStatus.pendingUpload;
    }
    if (pullEnabled &&
        m6cEnabled &&
        summary.cloudBootstrapInitialized &&
        pullConflictEvidence.isEmpty &&
        lastReport?.lastErrorMessage == null) {
      return SyncUiStatus.synced;
    }
    if (summary.acknowledgedCount > 0 || summary.lastPushAtMs != null) {
      return SyncUiStatus.uploadedPendingFullSync;
    }
    return SyncUiStatus.localOnly;
  }
}
