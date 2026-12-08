import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../categories/domain/category_models.dart';
import '../../safe_to_spend/application/safe_to_spend_controllers.dart';
import '../../safe_to_spend/domain/safe_to_spend_models.dart';
import '../../settings/domain/profile_models.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../../wallets/domain/wallet_models.dart';

/// Selected monthly accounting period for Beranda's monthly income/expense
/// summary. Resets automatically when the active owner changes.
final dashboardSelectedPeriodProvider =
    NotifierProvider.autoDispose<
      DashboardSelectedPeriodController,
      MonthPeriod
    >(DashboardSelectedPeriodController.new);

class DashboardSelectedPeriodController extends Notifier<MonthPeriod> {
  @override
  MonthPeriod build() {
    ref.watch(activeOwnerIdentityProvider);
    return ref.watch(cashFlowClockProvider).todayJakarta().toMonthPeriod();
  }

  void selectPeriod(MonthPeriod period) {
    state = period;
  }

  void resetToCurrentMonth() {
    state = ref.read(cashFlowClockProvider).todayJakarta().toMonthPeriod();
  }
}

/// Session-scoped balance visibility toggle for Beranda.
///
/// Survives branch tab switching and resets automatically on owner change or
/// logout.
final dashboardBalanceVisibleProvider =
    NotifierProvider<DashboardBalanceVisibleController, bool>(
      DashboardBalanceVisibleController.new,
    );

class DashboardBalanceVisibleController extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(activeOwnerIdentityProvider);
    return true;
  }

  void toggle() => state = !state;
  void setVisible(bool value) => state = value;
}

/// Immutable owner-scoped view model backing the live Beranda screen.
@immutable
final class DashboardState {
  const DashboardState({
    required this.today,
    required this.selectedPeriod,
    required this.availablePeriods,
    required this.profile,
    required this.totalBalance,
    required this.activeWallets,
    required this.archivedWalletCount,
    required this.monthlyIncome,
    required this.monthlyExpense,
    required this.monthlyTransferFeeExpense,
    required this.safeToSpend,
    required this.recentActivities,
    required this.walletsById,
    required this.categoriesById,
  });

  final JakartaDate today;
  final MonthPeriod selectedPeriod;
  final List<MonthPeriod> availablePeriods;
  final ProfileRecord? profile;
  final int totalBalance;
  final List<WalletWithBalance> activeWallets;
  final int archivedWalletCount;
  final int monthlyIncome;
  final int monthlyExpense;
  final int monthlyTransferFeeExpense;
  final SafeToSpendCalculation safeToSpend;
  final List<ActivityEvent> recentActivities;
  final Map<String, WalletRecord> walletsById;
  final Map<String, CategoryRecord> categoriesById;

  int get activeWalletCount => activeWallets.length;
  bool get hasArchivedWallets => archivedWalletCount > 0;
  bool get isEmptyLedger =>
      activeWallets.isEmpty &&
      archivedWalletCount == 0 &&
      recentActivities.isEmpty;
}

/// Reactive owner-scoped dashboard state backed exclusively by live Drift
/// repositories and [FinancialQueryService].
///
/// Emits `null` when no authenticated owner database is active. Never falls
/// back to preview fixtures or synthetic zero values on error.
final dashboardStateProvider = StreamProvider.autoDispose<DashboardState?>((
  ref,
) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream.value(null);
  }

  final period = ref.watch(dashboardSelectedPeriodProvider);
  final today = ref.watch(jakartaTodayProvider);
  final walletRepo = ref.watch(walletRepositoryProvider);
  final categoryRepo = ref.watch(categoryRepositoryProvider);
  final queryService = ref.watch(financialQueryServiceProvider);
  final safeToSpendRepo = ref.watch(safeToSpendRepositoryProvider);
  final profileRepo = ref.watch(profileRepositoryProvider);

  return _combineDashboardStreams(
    walletsStream: walletRepo.watchWallets(includeArchived: true),
    balancesStream: queryService.watchAllWalletBalances(includeArchived: true),
    monthlyIncomeStream: queryService.watchMonthlyIncome(period),
    monthlyExpenseStream: queryService.watchMonthlyExpense(period),
    monthlyTransferFeeStream: queryService.watchMonthlyTransferFeeExpense(
      period,
    ),
    activityStream: queryService.watchActivityHistory(),
    categoriesStream: categoryRepo.watchCategories(includeArchived: true),
    safeToSpendStream: safeToSpendRepo.watchSafeToSpend(todayOverride: today),
    profileStream: profileRepo.watchProfile(),
    combine:
        (
          wallets,
          balances,
          monthlyIncome,
          monthlyExpense,
          monthlyTransferFee,
          activities,
          categories,
          safeToSpend,
          profile,
        ) {
          final active = <WalletWithBalance>[];
          final walletsById = <String, WalletRecord>{};
          var archivedCount = 0;

          for (final wallet in wallets) {
            walletsById[wallet.id] = wallet;
            if (wallet.isArchived) {
              archivedCount++;
            } else {
              active.add(
                WalletWithBalance(
                  wallet: wallet,
                  balance: balances[wallet.id] ?? wallet.initialBalance,
                ),
              );
            }
          }

          // Total balance includes ALL non-deleted wallets (including archived)
          // per BUSINESS_RULES.md.
          final totalBalance = MoneyMath.checkedSum(balances.values);

          final categoriesById = <String, CategoryRecord>{
            for (final category in categories) category.id: category,
          };

          final currentMonth = today.toMonthPeriod();
          final periods = <MonthPeriod>{
            currentMonth,
            previousMonthPeriod(currentMonth),
            period,
          };
          for (final event in activities) {
            periods.add(JakartaDate.parse(event.occurredOn).toMonthPeriod());
          }
          final sortedPeriods = periods.toList()
            ..sort((a, b) => b.compareTo(a));

          return DashboardState(
            today: today,
            selectedPeriod: period,
            availablePeriods: sortedPeriods,
            profile: profile,
            totalBalance: totalBalance,
            activeWallets: active,
            archivedWalletCount: archivedCount,
            monthlyIncome: monthlyIncome,
            monthlyExpense: monthlyExpense,
            monthlyTransferFeeExpense: monthlyTransferFee,
            safeToSpend: safeToSpend,
            recentActivities: activities.take(3).toList(growable: false),
            walletsById: walletsById,
            categoriesById: categoriesById,
          );
        },
  );
});

Stream<DashboardState> _combineDashboardStreams({
  required Stream<List<WalletRecord>> walletsStream,
  required Stream<Map<String, int>> balancesStream,
  required Stream<int> monthlyIncomeStream,
  required Stream<int> monthlyExpenseStream,
  required Stream<int> monthlyTransferFeeStream,
  required Stream<List<ActivityEvent>> activityStream,
  required Stream<List<CategoryRecord>> categoriesStream,
  required Stream<SafeToSpendCalculation> safeToSpendStream,
  required Stream<ProfileRecord?> profileStream,
  required DashboardState Function(
    List<WalletRecord> wallets,
    Map<String, int> balances,
    int monthlyIncome,
    int monthlyExpense,
    int monthlyTransferFee,
    List<ActivityEvent> activities,
    List<CategoryRecord> categories,
    SafeToSpendCalculation safeToSpend,
    ProfileRecord? profile,
  )
  combine,
}) {
  late StreamController<DashboardState> controller;
  final subs = <StreamSubscription<Object?>>[];

  List<WalletRecord>? wallets;
  Map<String, int>? balances;
  int? monthlyIncome;
  int? monthlyExpense;
  int? monthlyTransferFee;
  List<ActivityEvent>? activities;
  List<CategoryRecord>? categories;
  SafeToSpendCalculation? safeToSpend;
  ProfileRecord? profile;

  var hasWallets = false;
  var hasBalances = false;
  var hasIncome = false;
  var hasExpense = false;
  var hasTransferFee = false;
  var hasActivities = false;
  var hasCategories = false;
  var hasSafeToSpend = false;
  var hasProfile = false;

  void emitIfReady() {
    if (!hasWallets ||
        !hasBalances ||
        !hasIncome ||
        !hasExpense ||
        !hasTransferFee ||
        !hasActivities ||
        !hasCategories ||
        !hasSafeToSpend ||
        !hasProfile ||
        controller.isClosed) {
      return;
    }
    try {
      controller.add(
        combine(
          wallets!,
          balances!,
          monthlyIncome!,
          monthlyExpense!,
          monthlyTransferFee!,
          activities!,
          categories!,
          safeToSpend!,
          profile,
        ),
      );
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

  controller = StreamController<DashboardState>(
    onListen: () {
      subs.addAll([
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
        monthlyIncomeStream.listen((value) {
          monthlyIncome = value;
          hasIncome = true;
          emitIfReady();
        }, onError: handleError),
        monthlyExpenseStream.listen((value) {
          monthlyExpense = value;
          hasExpense = true;
          emitIfReady();
        }, onError: handleError),
        monthlyTransferFeeStream.listen((value) {
          monthlyTransferFee = value;
          hasTransferFee = true;
          emitIfReady();
        }, onError: handleError),
        activityStream.listen((value) {
          activities = value;
          hasActivities = true;
          emitIfReady();
        }, onError: handleError),
        categoriesStream.listen((value) {
          categories = value;
          hasCategories = true;
          emitIfReady();
        }, onError: handleError),
        safeToSpendStream.listen((value) {
          safeToSpend = value;
          hasSafeToSpend = true;
          emitIfReady();
        }, onError: handleError),
        profileStream.listen((value) {
          profile = value;
          hasProfile = true;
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
