import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/money_math.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/finance_view_data.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../categories/domain/category_models.dart';
import '../domain/budget_models.dart';

/// Semantic ink/bar color for a [BudgetThresholdStatus] computed via exact
/// rational integer checks.
Color budgetStatusColor(CashFlowColors c, BudgetThresholdStatus status) =>
    switch (status) {
      BudgetThresholdStatus.normal => c.brand,
      BudgetThresholdStatus.warning => c.warningInk,
      BudgetThresholdStatus.reached ||
      BudgetThresholdStatus.exceeded => c.negativeInk,
    };

/// Indonesian status label matching the frozen budget detail and overview design.
String budgetStatusLabel(BudgetThresholdStatus status) => switch (status) {
  BudgetThresholdStatus.normal => 'Aman',
  BudgetThresholdStatus.warning => 'Mendekati batas',
  BudgetThresholdStatus.reached => 'Batas tercapai',
  BudgetThresholdStatus.exceeded => 'Melebihi batas',
};

/// Indonesian remaining/exceeded detail phrase for alerts and accessibility.
String budgetRemainingMessage(BudgetProgressRecord item) =>
    switch (item.status) {
      BudgetThresholdStatus.exceeded =>
        'Melebihi batas ${rupiah(-item.remainingAmount)}.',
      BudgetThresholdStatus.reached =>
        'Batas anggaran bulan ini telah tercapai.',
      BudgetThresholdStatus.warning || BudgetThresholdStatus.normal =>
        'Sisa ${rupiah(item.remainingAmount)} untuk bulan ini.',
    };

/// Visual-only clamped progress fraction `[0.0, 1.0]` for Flutter's
/// [LinearProgressIndicator]. Never used for threshold classification or
/// percentage text.
double budgetVisualProgress({required int spent, required int limit}) {
  if (limit <= 0 || spent <= 0) return 0;
  if (spent >= limit) return 1;
  return (spent / limit).clamp(0.0, 1.0);
}

/// Live category budget progress row backed by [BudgetProgressRecord] and
/// [CategoryRecord]. Preserves archived category names and meets 48px touch
/// target and 2.0x font-scaling requirements.
class CategoryBudgetRow extends StatelessWidget {
  const CategoryBudgetRow({
    super.key,
    required this.progress,
    required this.category,
    required this.onPressed,
    this.trailingAction,
  });

  final BudgetProgressRecord progress;
  final CategoryRecord? category;
  final VoidCallback onPressed;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final accent = budgetStatusColor(c, progress.status);
    final label = formatHistoricalCategoryName(category);
    final glyph = category != null
        ? categoryIconGlyph(category!.iconKey)
        : CashFlowGlyph.budget;
    final colorKey = category?.colorKey ?? ColorKeyValues.indigo;
    final percentText = '${progress.displayPercent}%';
    final ratioText =
        '${rupiah(progress.spentAmount)} / ${rupiah(progress.budget.limitAmount)}';

    return Semantics(
      button: true,
      label:
          '$label, $percentText, ${budgetStatusLabel(progress.status)}, '
          'terpakai ${rupiah(progress.spentAmount)} dari ${rupiah(progress.budget.limitAmount)}',
      onTap: onPressed,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CashFlowBadgeIcon(glyph: glyph, colorKey: colorKey),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  label,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                percentText,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(color: accent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ratioText,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.mutedInk),
                          ),
                        ],
                      ),
                    ),
                    if (trailingAction != null) ...[
                      const SizedBox(width: 4),
                      trailingAction!,
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: budgetVisualProgress(
                    spent: progress.spentAmount,
                    limit: progress.budget.limitAmount,
                  ),
                  minHeight: 6,
                  backgroundColor: c.border,
                  color: accent,
                  borderRadius: BorderRadius.circular(8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Legacy M1 preview progress widget retained solely for any shared visual
/// tests that reference [PreviewBudget].
class BudgetProgressIndicator extends StatelessWidget {
  const BudgetProgressIndicator({
    super.key,
    required this.budget,
    required this.onPressed,
  });
  final PreviewBudget budget;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final color = budget.reached
        ? c.negativeInk
        : budget.warning
        ? c.warningInk
        : c.brand;
    return Semantics(
      button: true,
      label:
          '${categoryName(budget.category)}, ${budget.percent} persen, ${rupiah(budget.spent)} dari ${rupiah(budget.limit)}',
      onTap: onPressed,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryIcon(budget.category),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                categoryName(budget.category),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${budget.percent}%',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(color: color),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${rupiah(budget.spent)} / ${rupiah(budget.limit)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.mutedInk),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: budget.spent >= budget.limit
                    ? 1
                    : budget.spent / budget.limit,
                minHeight: 6,
                backgroundColor: c.border,
                color: color,
                borderRadius: BorderRadius.circular(8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
