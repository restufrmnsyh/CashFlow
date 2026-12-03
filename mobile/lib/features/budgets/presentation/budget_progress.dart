import 'package:material_ui/material_ui.dart';

import '../../../shared/models/finance_view_data.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/finance_widgets.dart';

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
    // Division is solely for drawing a bounded bar; money/thresholds stay integer.
    final progress = budget.spent >= budget.limit
        ? 1.0
        : budget.spent / budget.limit;
    return Semantics(
      label:
          '${categoryName(budget.category)}, ${budget.percent} persen, ${budget.reached
              ? 'batas tercapai'
              : budget.warning
              ? 'hampir habis'
              : 'dalam anggaran'}',
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: color),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${rupiah(budget.spent)} / ${rupiah(budget.limit)}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      color: color,
                      backgroundColor: c.border,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
