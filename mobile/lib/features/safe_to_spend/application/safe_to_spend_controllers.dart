import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../../wallets/domain/wallet_models.dart';
import '../domain/safe_to_spend_models.dart';

/// Computes the exact duration from [nowUtc] until the next `Asia/Jakarta`
/// (UTC+7) calendar midnight (`00:00:00 WIB`).
///
/// Independent of the host device timezone and safe across month/year/leap-day
/// boundaries.
Duration durationUntilNextJakartaMidnight(DateTime nowUtc) {
  final utc = nowUtc.toUtc();
  final jakartaAsUtc = utc.add(kJakartaUtcOffset);
  final nextMidnightJakartaAsUtc = DateTime.utc(
    jakartaAsUtc.year,
    jakartaAsUtc.month,
    jakartaAsUtc.day + 1,
  );
  final nextMidnightUtc = nextMidnightJakartaAsUtc.subtract(kJakartaUtcOffset);
  final remaining = nextMidnightUtc.difference(utc);
  if (remaining.isNegative || remaining == Duration.zero) {
    return const Duration(seconds: 1);
  }
  return remaining;
}

/// Signature for scheduling a one-shot Jakarta midnight timer (overridable in
/// deterministic tests when needed).
typedef MidnightTimerFactory = Timer Function(
  Duration delay,
  void Function() callback,
);

final jakartaMidnightTimerFactoryProvider = Provider<MidnightTimerFactory>(
  (ref) => Timer.new,
);

/// Reactive `Asia/Jakarta` calendar date (`todayJakarta`) shared by Beranda
/// (`SafeToSpendCard`) and `/safe-to-spend`.
///
/// Automatically schedules a one-shot timer for the next Jakarta midnight,
/// exposes [refresh] for `AppLifecycleListener.onResume`, resets cleanly when
/// the active owner or clock changes, and cancels pending timers on dispose.
final jakartaTodayProvider =
    NotifierProvider<JakartaTodayController, JakartaDate>(
      JakartaTodayController.new,
    );

class JakartaTodayController extends Notifier<JakartaDate> {
  Timer? _midnightTimer;

  @override
  JakartaDate build() {
    ref.watch(activeOwnerIdentityProvider);
    final clock = ref.watch(cashFlowClockProvider);
    final timerFactory = ref.watch(jakartaMidnightTimerFactoryProvider);

    ref.onDispose(_cancelTimer);

    final today = clock.todayJakarta();
    _scheduleNextMidnight(clock.nowUtc(), timerFactory);
    return today;
  }

  /// Re-evaluates the current `Asia/Jakarta` date from [cashFlowClockProvider].
  ///
  /// Invoked when the scheduled Jakarta midnight timer fires or when the app
  /// resumes from background (`AppLifecycleState.resumed`).
  void refresh() {
    final clock = ref.read(cashFlowClockProvider);
    final timerFactory = ref.read(jakartaMidnightTimerFactoryProvider);
    final latest = clock.todayJakarta();
    if (latest != state) {
      state = latest;
    }
    _scheduleNextMidnight(clock.nowUtc(), timerFactory);
  }

  void _scheduleNextMidnight(
    DateTime nowUtc,
    MidnightTimerFactory timerFactory,
  ) {
    _cancelTimer();
    final delay = durationUntilNextJakartaMidnight(nowUtc);
    _midnightTimer = timerFactory(delay, () {
      if (!ref.mounted) return;
      refresh();
    });
  }

  void _cancelTimer() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
  }
}

/// Immutable owner-scoped view model backing `/safe-to-spend` and
/// `/safe-to-spend/edit`.
///
/// Never duplicates Safe-to-Spend arithmetic; wraps the authoritative
/// [SafeToSpendCalculation] produced by [SafeToSpendRepository].
@immutable
final class SafeToSpendScreenState {
  const SafeToSpendScreenState({
    required this.calculation,
    required this.activeWallets,
    required this.walletsById,
    required this.balancesByWalletId,
  });

  final SafeToSpendCalculation calculation;
  final List<WalletWithBalance> activeWallets;
  final Map<String, WalletRecord> walletsById;
  final Map<String, int> balancesByWalletId;

  SafeToSpendConfigRecord? get config => calculation.config;
  SafeToSpendStatus get status => calculation.status;

  /// Total derived balance across all currently active wallets.
  int get totalAllActiveBalance =>
      MoneyMath.checkedSum([for (final item in activeWallets) item.balance]);

  /// Active wallets currently included in the Safe-to-Spend calculation.
  List<WalletWithBalance> get eligibleWallets {
    final idSet = calculation.eligibleWalletIds.toSet();
    return [
      for (final item in activeWallets)
        if (idSet.contains(item.wallet.id)) item,
    ];
  }

  /// Archived wallets still referenced by a `selected`-mode configuration,
  /// excluded from eligible balance per `BUSINESS_RULES.md`.
  List<WalletRecord> get excludedArchivedWallets => [
    for (final id in calculation.excludedArchivedWalletIds)
      if (walletsById[id] != null) walletsById[id]!,
  ];

  bool get isAllActiveMode =>
      config?.selectionMode == SafeToSpendSelectionModeValues.allActive;
}

/// Reactive owner-scoped Safe-to-Spend state combining live calculation from
/// [SafeToSpendRepository], wallet metadata from [WalletRepository], and
/// derived balances from [FinancialQueryService].
///
/// Emits `null` when no authenticated owner database is active. Re-evaluates
/// automatically on ledger mutations, wallet creation/archival, configuration
/// changes, Jakarta midnight rollover, and app resume.
final safeToSpendStateProvider =
    StreamProvider.autoDispose<SafeToSpendScreenState?>((ref) {
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }

      final today = ref.watch(jakartaTodayProvider);
      final stsRepo = ref.watch(safeToSpendRepositoryProvider);
      final walletRepo = ref.watch(walletRepositoryProvider);
      final queryService = ref.watch(financialQueryServiceProvider);

      return _combineSafeToSpendStreams(
        calculationStream: stsRepo.watchSafeToSpend(todayOverride: today),
        walletsStream: walletRepo.watchWallets(includeArchived: true),
        balancesStream: queryService.watchAllWalletBalances(
          includeArchived: true,
        ),
        combine: (calculation, wallets, balances) {
          final walletsById = <String, WalletRecord>{};
          final activeWallets = <WalletWithBalance>[];
          for (final wallet in wallets) {
            walletsById[wallet.id] = wallet;
            if (!wallet.isArchived) {
              activeWallets.add(
                WalletWithBalance(
                  wallet: wallet,
                  balance: balances[wallet.id] ?? wallet.initialBalance,
                ),
              );
            }
          }
          return SafeToSpendScreenState(
            calculation: calculation,
            activeWallets: activeWallets,
            walletsById: walletsById,
            balancesByWalletId: balances,
          );
        },
      );
    });

/// Re-entrancy-safe mutation controller wrapping [SafeToSpendRepository]
/// configuration saves and resets.
final safeToSpendMutationControllerProvider =
    NotifierProvider.autoDispose<SafeToSpendMutationController, bool>(
      SafeToSpendMutationController.new,
    );

class SafeToSpendMutationController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<SafeToSpendConfigRecord> saveConfiguration(
    SaveSafeToSpendConfigCommand command,
  ) => _run(() {
    final repo = ref.read(safeToSpendRepositoryProvider);
    return repo.saveConfiguration(command);
  });

  Future<void> resetConfiguration(ResetSafeToSpendConfigCommand command) =>
      _run(() {
        final repo = ref.read(safeToSpendRepositoryProvider);
        return repo.resetConfiguration(command);
      });

  Future<T> _run<T>(Future<T> Function() action) async {
    if (state) {
      throw const InvalidInputFailure('Permintaan sedang diproses.');
    }
    state = true;
    try {
      return await action();
    } finally {
      if (ref.mounted) {
        state = false;
      }
    }
  }
}

Stream<SafeToSpendScreenState> _combineSafeToSpendStreams({
  required Stream<SafeToSpendCalculation> calculationStream,
  required Stream<List<WalletRecord>> walletsStream,
  required Stream<Map<String, int>> balancesStream,
  required SafeToSpendScreenState Function(
    SafeToSpendCalculation calculation,
    List<WalletRecord> wallets,
    Map<String, int> balances,
  )
  combine,
}) {
  late StreamController<SafeToSpendScreenState> controller;
  final subs = <StreamSubscription<Object?>>[];

  SafeToSpendCalculation? calculation;
  List<WalletRecord>? wallets;
  Map<String, int>? balances;

  var hasCalculation = false;
  var hasWallets = false;
  var hasBalances = false;

  void emitIfReady() {
    if (!hasCalculation || !hasWallets || !hasBalances || controller.isClosed) {
      return;
    }
    try {
      controller.add(combine(calculation!, wallets!, balances!));
    } catch (error, stackTrace) {
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
  }

  void handleError(Object error, StackTrace stackTrace) {
    if (!controller.isClosed) {
      controller.addError(error, stackTrace);
    }
  }

  controller = StreamController<SafeToSpendScreenState>(
    onListen: () {
      subs.addAll([
        calculationStream.listen((value) {
          calculation = value;
          hasCalculation = true;
          emitIfReady();
        }, onError: handleError),
        walletsStream.listen((value) {
          wallets = value;
          hasWallets = true;
          emitIfReady();
        }, onError: handleError),
        balancesStream.listen((value) {
          balances = value;
          hasBalances = true;
          emitIfReady();
        }, onError: handleError),
      ]);
    },
    onCancel: () async {
      final pending = [for (final sub in subs) sub.cancel()];
      subs.clear();
      await Future.wait<void>(pending);
    },
  );
  return controller.stream;
}
