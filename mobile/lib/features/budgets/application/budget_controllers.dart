import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../categories/domain/category_models.dart';
import '../../wallets/domain/wallet_models.dart';
import '../domain/budget_models.dart';

/// Safely parses a `YYYY-MM` query parameter into a validated [MonthPeriod],
/// returning `null` for null, empty, malformed, or out-of-range inputs.
MonthPeriod? tryParseMonthQuery(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    return MonthPeriod.parseYearMonth(raw);
  } on InvalidDateFailure {
    return null;
  }
}

/// Selected monthly accounting period shared across `/budget`, `/budget/manage`,
/// and `/budget/new`. Resets automatically when the active owner changes.
final budgetSelectedPeriodProvider =
    NotifierProvider<BudgetSelectedPeriodController, MonthPeriod>(
      BudgetSelectedPeriodController.new,
    );

class BudgetSelectedPeriodController extends Notifier<MonthPeriod> {
  @override
  MonthPeriod build() {
    ref.watch(activeOwnerIdentityProvider);
    return ref.watch(cashFlowClockProvider).todayJakarta().toMonthPeriod();
  }

  void selectPeriod(MonthPeriod period) {
    if (state != period) {
      state = period;
    }
  }

  void resetToCurrentMonth() {
    state = ref.read(cashFlowClockProvider).todayJakarta().toMonthPeriod();
  }
}

/// Immutable live view model for `/budget` and `/budget/manage`.
@immutable
final class MonthlyBudgetScreenState {
  const MonthlyBudgetScreenState({
    required this.today,
    required this.selectedPeriod,
    required this.overview,
    required this.unbudgetedExpense,
    required this.categoriesById,
    required this.availablePeriods,
  });

  final JakartaDate today;
  final MonthPeriod selectedPeriod;
  final MonthlyBudgetOverview overview;
  final int unbudgetedExpense;
  final Map<String, CategoryRecord> categoriesById;
  final List<MonthPeriod> availablePeriods;

  bool get isEmpty => overview.budgets.isEmpty;
  bool get hasUnbudgetedExpense => unbudgetedExpense > 0;

  /// Returns budgets in `exceeded`, `reached`, or `warning` state sorted by
  /// severity first, then highest spent-to-limit ratio.
  List<BudgetProgressRecord> get alertBudgets {
    final alerts = overview.budgets
        .where((b) => b.status != BudgetThresholdStatus.normal)
        .toList();
    alerts.sort((a, b) {
      final rankCmp = _statusRank(b.status).compareTo(_statusRank(a.status));
      if (rankCmp != 0) return rankCmp;
      // Exact rational ratio comparison: a.spent / a.limit vs b.spent / b.limit
      final lhs =
          BigInt.from(b.spentAmount) * BigInt.from(a.budget.limitAmount);
      final rhs =
          BigInt.from(a.spentAmount) * BigInt.from(b.budget.limitAmount);
      final ratioCmp = lhs.compareTo(rhs);
      if (ratioCmp != 0) return ratioCmp;
      return a.budget.id.compareTo(b.budget.id);
    });
    return alerts;
  }

  static int _statusRank(BudgetThresholdStatus status) => switch (status) {
    BudgetThresholdStatus.exceeded => 3,
    BudgetThresholdStatus.reached => 2,
    BudgetThresholdStatus.warning => 1,
    BudgetThresholdStatus.normal => 0,
  };
}

/// Reactive owner-scoped monthly budget overview backed exclusively by
/// [BudgetRepository], [CategoryRepository], and Drift `budgets` /
/// `expense_events`.
///
/// Emits `null` when no authenticated owner database is open. Never falls back
/// to preview fixtures or synthetic zero values on error.
final monthlyBudgetOverviewProvider =
    StreamProvider.autoDispose<MonthlyBudgetScreenState?>((ref) {
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }

      final period = ref.watch(budgetSelectedPeriodProvider);
      final today = ref.watch(cashFlowClockProvider).todayJakarta();
      final budgetRepo = ref.watch(budgetRepositoryProvider);
      final categoryRepo = ref.watch(categoryRepositoryProvider);

      return _combineBudgetOverviewStreams(
        overviewStream: budgetRepo.watchMonthlyBudgetOverview(period),
        categoriesStream: categoryRepo.watchCategories(includeArchived: true),
        periodsStream: _watchAvailableBudgetPeriods(db),
        combine: (overview, categories, recordedPeriods) {
          final categoriesById = <String, CategoryRecord>{
            for (final c in categories) c.id: c,
          };

          final currentMonth = today.toMonthPeriod();
          final periodSet = <MonthPeriod>{
            currentMonth,
            previousMonthPeriod(currentMonth),
            nextMonthPeriod(currentMonth),
            period,
            ...recordedPeriods,
          };
          final sortedPeriods = periodSet.toList()
            ..sort((a, b) => b.compareTo(a));

          final unbudgeted = MoneyMath.checkedSubtract(
            overview.totalMonthlyExpense,
            overview.totalBudgetedSpent,
          );

          return MonthlyBudgetScreenState(
            today: today,
            selectedPeriod: period,
            overview: overview,
            unbudgetedExpense: unbudgeted,
            categoriesById: categoriesById,
            availablePeriods: sortedPeriods,
          );
        },
      );
    });

/// Options for `/budget/new` for a specific [MonthPeriod].
@immutable
final class BudgetFormOptions {
  const BudgetFormOptions({
    required this.selectableCategories,
    required this.existingBudgetsByCategoryId,
  });

  /// Active expense categories (including `transfer_fee` when present, never
  /// income or archived categories).
  final List<CategoryRecord> selectableCategories;

  /// Non-deleted budgets already defined in the selected period, keyed by
  /// `categoryId`.
  final Map<String, BudgetProgressRecord> existingBudgetsByCategoryId;

  bool hasBudgetForCategory(String categoryId) =>
      existingBudgetsByCategoryId.containsKey(categoryId);
}

final budgetFormOptionsProvider = StreamProvider.autoDispose
    .family<BudgetFormOptions?, MonthPeriod>((ref, period) {
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }

      final categoryRepo = ref.watch(categoryRepositoryProvider);
      final budgetRepo = ref.watch(budgetRepositoryProvider);

      return _combineTwoStreams(
        firstStream: categoryRepo.watchCategories(
          kind: CategoryKindValues.expense,
          includeArchived: false,
        ),
        secondStream: budgetRepo.watchMonthlyBudgets(period),
        combine: (activeExpenseCategories, monthlyBudgets) => BudgetFormOptions(
          selectableCategories: activeExpenseCategories,
          existingBudgetsByCategoryId: {
            for (final item in monthlyBudgets) item.budget.categoryId: item,
          },
        ),
      );
    });

/// Immutable live state for `/budget/:id` and `/budget/:id/edit`.
@immutable
final class BudgetDetailState {
  const BudgetDetailState({
    required this.progress,
    required this.category,
    required this.relatedActivities,
    required this.walletsById,
    required this.categoriesById,
  });

  final BudgetProgressRecord progress;
  final CategoryRecord? category;
  final List<ActivityEvent> relatedActivities;
  final Map<String, WalletRecord> walletsById;
  final Map<String, CategoryRecord> categoriesById;

  BudgetRecord get budget => progress.budget;
  bool get isTransferFeeBudget =>
      category?.systemKey == CategorySystemKeyValues.transferFee;
}

/// Reactive owner-scoped budget detail state.
///
/// Emits `null` for malformed non-UUID IDs, missing records, tombstoned
/// budgets, or records owned by another user.
final budgetDetailProvider = StreamProvider.autoDispose
    .family<BudgetDetailState?, String>((ref, budgetId) {
      if (!isValidCanonicalUuid(budgetId)) {
        return Stream.value(null);
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }

      final budgetRepo = ref.watch(budgetRepositoryProvider);
      final queryService = ref.watch(financialQueryServiceProvider);
      final walletRepo = ref.watch(walletRepositoryProvider);
      final categoryRepo = ref.watch(categoryRepositoryProvider);

      // Unique SQL alias avoids Drift StreamQueryStore key collisions with
      // other customSelect triggers watching overlapping tables.
      final triggerStream = db
          .customSelect(
            'SELECT 1 AS budget_detail_trigger',
            readsFrom: {db.budgets, db.transactions, db.transfers},
          )
          .watch()
          .asyncMap((_) async {
            if (db.isClosed) {
              throw const DatabaseLifecycleFailure();
            }
            final budget = await budgetRepo.getBudget(budgetId);
            if (budget == null) return null;

            final spent = await queryService.getCategoryMonthlySpending(
              categoryId: budget.categoryId,
              period: budget.period,
            );
            final remaining = MoneyMath.checkedSubtract(
              budget.limitAmount,
              spent,
            );
            final status = MoneyMath.evaluateBudgetStatus(
              spent: spent,
              limit: budget.limitAmount,
            );
            final displayPercent = MoneyMath.budgetWholePercent(
              spent: spent,
              limit: budget.limitAmount,
            );
            final progress = BudgetProgressRecord(
              budget: budget,
              spentAmount: spent,
              remainingAmount: remaining,
              status: status,
              displayPercent: displayPercent,
            );

            final activities =
                await (db.select(db.activityEvents)
                      ..where(
                        (t) =>
                            t.userId.equals(db.owner.userId) &
                            t.occurredOn.isBiggerOrEqualValue(
                              budget.period.periodStartIso,
                            ) &
                            t.occurredOn.isSmallerThanValue(
                              budget.period.nextMonthStartIso,
                            ) &
                            (t.categoryId.equals(budget.categoryId) |
                                t.feeCategoryId.equals(budget.categoryId)),
                      )
                      ..orderBy([
                        (t) => OrderingTerm.desc(t.occurredOn),
                        (t) => OrderingTerm.desc(t.occurredAt),
                        (t) => OrderingTerm.asc(t.sourceId),
                      ]))
                    .get();

            return (progress: progress, activities: activities);
          });

      return _combineBudgetDetailStreams(
        snapshotStream: triggerStream,
        walletsStream: walletRepo.watchWallets(includeArchived: true),
        categoriesStream: categoryRepo.watchCategories(includeArchived: true),
        combine: (snapshot, wallets, categories) {
          if (snapshot == null) return null;
          final walletsById = <String, WalletRecord>{
            for (final w in wallets) w.id: w,
          };
          final categoriesById = <String, CategoryRecord>{
            for (final c in categories) c.id: c,
          };
          return BudgetDetailState(
            progress: snapshot.progress,
            category: categoriesById[snapshot.progress.budget.categoryId],
            relatedActivities: snapshot.activities,
            walletsById: walletsById,
            categoriesById: categoriesById,
          );
        },
      );
    });

/// Re-entrancy-safe mutation controller wrapping [BudgetRepository] writes.
final budgetMutationControllerProvider =
    NotifierProvider.autoDispose<BudgetMutationController, bool>(
      BudgetMutationController.new,
    );

class BudgetMutationController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<BudgetRecord> createBudget(CreateBudgetCommand command) => _run(() {
    final repo = ref.read(budgetRepositoryProvider);
    return repo.createBudget(command);
  });

  Future<BudgetRecord> updateBudget(UpdateBudgetCommand command) => _run(() {
    final repo = ref.read(budgetRepositoryProvider);
    return repo.updateBudget(command);
  });

  Future<BudgetRecord> deleteBudget(DeleteBudgetCommand command) => _run(() {
    final repo = ref.read(budgetRepositoryProvider);
    return repo.deleteBudget(command);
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

/// Watches distinct months that have non-deleted budgets or recorded expenses
/// for the active owner. Uses a unique SQL alias to prevent Drift
/// `StreamQueryStore` key collisions.
Stream<Set<MonthPeriod>> _watchAvailableBudgetPeriods(AppDatabase db) {
  final trigger = db.customSelect(
    'SELECT 1 AS budget_available_months_trigger',
    readsFrom: {db.budgets, db.transactions, db.transfers},
  );
  return trigger.watch().asyncMap((_) async {
    if (db.isClosed) {
      throw const DatabaseLifecycleFailure();
    }
    final ownerId = db.owner.userId;
    final budgetRows = await db
        .customSelect(
          'SELECT DISTINCT period_start FROM budgets '
          'WHERE user_id = ? AND deleted_at IS NULL',
          variables: [Variable.withString(ownerId)],
          readsFrom: {db.budgets},
        )
        .get();
    final expenseRows = await db
        .customSelect(
          'SELECT DISTINCT substr(occurred_on, 1, 7) AS ym '
          'FROM expense_events WHERE user_id = ?',
          variables: [Variable.withString(ownerId)],
          readsFrom: {db.transactions, db.transfers},
        )
        .get();

    final periods = <MonthPeriod>{};
    for (final row in budgetRows) {
      final raw = row.read<String>('period_start');
      periods.add(MonthPeriod.fromPeriodStart(raw));
    }
    for (final row in expenseRows) {
      final raw = row.readNullable<String>('ym');
      final parsed = tryParseMonthQuery(raw);
      if (parsed != null) periods.add(parsed);
    }
    return periods;
  });
}

Stream<MonthlyBudgetScreenState> _combineBudgetOverviewStreams({
  required Stream<MonthlyBudgetOverview> overviewStream,
  required Stream<List<CategoryRecord>> categoriesStream,
  required Stream<Set<MonthPeriod>> periodsStream,
  required MonthlyBudgetScreenState Function(
    MonthlyBudgetOverview overview,
    List<CategoryRecord> categories,
    Set<MonthPeriod> periods,
  )
  combine,
}) {
  late StreamController<MonthlyBudgetScreenState> controller;
  final subs = <StreamSubscription<Object?>>[];

  MonthlyBudgetOverview? overview;
  List<CategoryRecord>? categories;
  Set<MonthPeriod>? periods;

  var hasOverview = false;
  var hasCategories = false;
  var hasPeriods = false;

  void emitIfReady() {
    if (!hasOverview || !hasCategories || !hasPeriods || controller.isClosed) {
      return;
    }
    try {
      controller.add(combine(overview!, categories!, periods!));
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

  controller = StreamController<MonthlyBudgetScreenState>(
    onListen: () {
      subs.addAll([
        overviewStream.listen((value) {
          overview = value;
          hasOverview = true;
          emitIfReady();
        }, onError: handleError),
        categoriesStream.listen((value) {
          categories = value;
          hasCategories = true;
          emitIfReady();
        }, onError: handleError),
        periodsStream.listen((value) {
          periods = value;
          hasPeriods = true;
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

Stream<T> _combineTwoStreams<A, B, T>({
  required Stream<A> firstStream,
  required Stream<B> secondStream,
  required T Function(A first, B second) combine,
}) {
  late StreamController<T> controller;
  final subs = <StreamSubscription<Object?>>[];

  A? first;
  B? second;
  var hasFirst = false;
  var hasSecond = false;

  void emitIfReady() {
    if (!hasFirst || !hasSecond || controller.isClosed) return;
    try {
      controller.add(combine(first as A, second as B));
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

  controller = StreamController<T>(
    onListen: () {
      subs.addAll([
        firstStream.listen((value) {
          first = value;
          hasFirst = true;
          emitIfReady();
        }, onError: handleError),
        secondStream.listen((value) {
          second = value;
          hasSecond = true;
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

Stream<BudgetDetailState?> _combineBudgetDetailStreams({
  required Stream<
    ({BudgetProgressRecord progress, List<ActivityEvent> activities})?
  >
  snapshotStream,
  required Stream<List<WalletRecord>> walletsStream,
  required Stream<List<CategoryRecord>> categoriesStream,
  required BudgetDetailState? Function(
    ({BudgetProgressRecord progress, List<ActivityEvent> activities})? snapshot,
    List<WalletRecord> wallets,
    List<CategoryRecord> categories,
  )
  combine,
}) {
  late StreamController<BudgetDetailState?> controller;
  final subs = <StreamSubscription<Object?>>[];

  ({BudgetProgressRecord progress, List<ActivityEvent> activities})? snapshot;
  List<WalletRecord>? wallets;
  List<CategoryRecord>? categories;

  var hasSnapshot = false;
  var hasWallets = false;
  var hasCategories = false;

  void emitIfReady() {
    if (!hasSnapshot || !hasWallets || !hasCategories || controller.isClosed) {
      return;
    }
    try {
      controller.add(combine(snapshot, wallets!, categories!));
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

  controller = StreamController<BudgetDetailState?>(
    onListen: () {
      subs.addAll([
        snapshotStream.listen((value) {
          snapshot = value;
          hasSnapshot = true;
          emitIfReady();
        }, onError: handleError),
        walletsStream.listen((value) {
          wallets = value;
          hasWallets = true;
          emitIfReady();
        }, onError: handleError),
        categoriesStream.listen((value) {
          categories = value;
          hasCategories = true;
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
