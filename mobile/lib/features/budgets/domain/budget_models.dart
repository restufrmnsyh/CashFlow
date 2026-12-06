import 'package:flutter/foundation.dart';

import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';

/// Immutable domain representation of a monthly category budget limit with its
/// current local revision. Spending is always derived, never stored.
@immutable
final class BudgetRecord {
  const BudgetRecord({
    required this.id,
    required this.userId,
    required this.categoryId,
    required this.period,
    required this.limitAmount,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.version,
    required this.localRevision,
  });

  final String id;
  final String userId;
  final String categoryId;
  final MonthPeriod period;
  final int limitAmount;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get isDeleted => deletedAt != null;
}

/// Budget limit paired with derived spending, remaining amount, exact integer
/// threshold status, and half-up display percentage.
@immutable
final class BudgetProgressRecord {
  const BudgetProgressRecord({
    required this.budget,
    required this.spentAmount,
    required this.remainingAmount,
    required this.status,
    required this.displayPercent,
  });

  final BudgetRecord budget;
  final int spentAmount;
  final int remainingAmount;
  final BudgetThresholdStatus status;
  final int displayPercent;
}

/// Aggregate monthly budget overview clearly distinguishing assigned budget
/// spending from total monthly expenses (which may include unbudgeted spending
/// or unbudgeted transfer fees).
@immutable
final class MonthlyBudgetOverview {
  const MonthlyBudgetOverview({
    required this.period,
    required this.budgets,
    required this.totalLimit,
    required this.totalBudgetedSpent,
    required this.totalMonthlyExpense,
    required this.totalRemaining,
    required this.overviewTenthsPercent,
  });

  final MonthPeriod period;
  final List<BudgetProgressRecord> budgets;
  final int totalLimit;
  final int totalBudgetedSpent;
  final int totalMonthlyExpense;
  final int totalRemaining;

  /// Tenths of a percent (e.g. `584` -> `"58,4%"`), or `null` when no budgets
  /// are configured for [period].
  final int? overviewTenthsPercent;

  bool get hasUnbudgetedExpenses => totalMonthlyExpense != totalBudgetedSpent;
}

@immutable
final class CreateBudgetCommand {
  const CreateBudgetCommand({
    required this.operationId,
    this.budgetId,
    required this.categoryId,
    required this.period,
    required this.limitAmount,
  });

  final String operationId;
  final String? budgetId;
  final String categoryId;
  final MonthPeriod period;
  final int limitAmount;
}

@immutable
final class UpdateBudgetCommand {
  const UpdateBudgetCommand({
    required this.operationId,
    required this.budgetId,
    required this.expectedLocalRevision,
    required this.limitAmount,
  });

  final String operationId;
  final String budgetId;
  final int expectedLocalRevision;
  final int limitAmount;
}

@immutable
final class DeleteBudgetCommand {
  const DeleteBudgetCommand({
    required this.operationId,
    required this.budgetId,
    required this.expectedLocalRevision,
  });

  final String operationId;
  final String budgetId;
  final int expectedLocalRevision;
}
