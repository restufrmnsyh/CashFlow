import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart'
    show PreviewScenario, previewScenarioProvider;
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/budget_controllers.dart';
import '../domain/budget_models.dart';
import 'budget_pickers.dart';
import 'budget_progress.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key, this.initialMonthParam});

  final String? initialMonthParam;

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  String? _lastSyncedMonthParam;
  bool _invalidMonthParam = false;

  @override
  void initState() {
    super.initState();
    _syncMonthParamIfNeeded(widget.initialMonthParam);
  }

  @override
  void didUpdateWidget(covariant BudgetScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMonthParam != widget.initialMonthParam) {
      _syncMonthParamIfNeeded(widget.initialMonthParam);
    }
  }

  void _syncMonthParamIfNeeded(String? rawMonth) {
    if (rawMonth == null || rawMonth == _lastSyncedMonthParam) return;
    _lastSyncedMonthParam = rawMonth;
    final parsed = tryParseMonthQuery(rawMonth);
    if (parsed == null) {
      if (mounted) {
        setState(() => _invalidMonthParam = true);
      } else {
        _invalidMonthParam = true;
      }
      return;
    }
    _invalidMonthParam = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(budgetSelectedPeriodProvider.notifier).selectPeriod(parsed);
    });
  }

  Future<void> _selectPeriod(
    MonthPeriod selected,
    List<MonthPeriod> availablePeriods,
  ) async {
    final picked = await showBudgetPeriodPicker(
      context: context,
      periods: availablePeriods,
      selectedPeriod: selected,
      title: 'Pilih periode',
    );
    if (picked != null && mounted) {
      if (_invalidMonthParam) {
        setState(() => _invalidMonthParam = false);
      }
      ref.read(budgetSelectedPeriodProvider.notifier).selectPeriod(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final selectedPeriod = ref.watch(budgetSelectedPeriodProvider);
    final budgetAsync = ref.watch(monthlyBudgetOverviewProvider);
    final scenario = ref.watch(previewScenarioProvider);
    final today = ref.watch(cashFlowClockProvider).todayJakarta();

    final fallbackPeriods = <MonthPeriod>{
      today.toMonthPeriod(),
      previousMonthPeriod(today.toMonthPeriod()),
      nextMonthPeriod(today.toMonthPeriod()),
      selectedPeriod,
    }.toList()..sort((a, b) => b.compareTo(a));

    final availablePeriods =
        budgetAsync.asData?.value?.availablePeriods ?? fallbackPeriods;

    return MainScreenBody(
      storageKey: '/budget',
      children: [
        ScreenHeading(
          eyebrow: 'RENCANA BULANAN',
          title: 'Anggaran',
          trailing: CashFlowFilterChip(
            label: formatIndonesianShortMonthYear(selectedPeriod),
            dropdown: true,
            compact: false,
            onPressed: () => _selectPeriod(selectedPeriod, availablePeriods),
          ),
        ),
        const SizedBox(height: 16),
        if (_invalidMonthParam) ...[
          const CashFlowInlineNotice(
            message: 'Format periode tidak valid. Menampilkan bulan berjalan.',
          ),
          const SizedBox(height: 16),
        ],
        if (scenario == PreviewScenario.offline) ...[
          const CashFlowOfflineBanner(),
          const SizedBox(height: 16),
        ],
        budgetAsync.when(
          loading: () => const Center(
            child: CashFlowLoadingState(label: 'Memuat anggaran…'),
          ),
          error: (error, _) => CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(monthlyBudgetOverviewProvider),
          ),
          data: (data) {
            if (data == null) {
              return const SizedBox.shrink();
            }
            if (data.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.hasUnbudgetedExpense) ...[
                    _UnbudgetedExpenseCard(
                      totalMonthlyExpense: data.overview.totalMonthlyExpense,
                      unbudgetedExpense: data.unbudgetedExpense,
                    ),
                    const SizedBox(height: 16),
                  ],
                  const CashFlowEmptyState(
                    title: 'Belum ada anggaran',
                    message: 'Tentukan batas bulanan untuk satu kategori.',
                  ),
                  const SizedBox(height: 8),
                  CashFlowButton(
                    label: 'Tambah anggaran',
                    onPressed: () => context.push('/budget/new'),
                  ),
                  const SizedBox(height: 12),
                  CashFlowButton(
                    label: 'Kelola anggaran',
                    kind: CashFlowButtonKind.secondary,
                    onPressed: () => context.push('/budget/manage'),
                  ),
                ],
              );
            }

            final overview = data.overview;
            final alerts = data.alertBudgets;
            final tenths = overview.overviewTenthsPercent;
            final overviewPercentText = tenths == null
                ? '0,0%'
                : MoneyMath.formatIndonesianTenthsPercent(tenths);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BudgetOverviewHeroCard(
                  overview: overview,
                  overviewPercentText: overviewPercentText,
                ),
                if (data.hasUnbudgetedExpense) ...[
                  const SizedBox(height: 16),
                  _UnbudgetedExpenseCard(
                    totalMonthlyExpense: overview.totalMonthlyExpense,
                    unbudgetedExpense: data.unbudgetedExpense,
                  ),
                ],
                const SizedBox(height: 24),
                SectionHeading(
                  title: 'Anggaran kategori',
                  caption: '${overview.budgets.length} kategori',
                ),
                const SizedBox(height: 12),
                SurfaceGroup(
                  children: [
                    for (var i = 0; i < overview.budgets.length; i++) ...[
                      CategoryBudgetRow(
                        progress: overview.budgets[i],
                        category:
                            data.categoriesById[overview
                                .budgets[i]
                                .budget
                                .categoryId],
                        onPressed: () => context.push(
                          '/budget/${overview.budgets[i].budget.id}',
                        ),
                      ),
                      if (i < overview.budgets.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 64, right: 16),
                          child: Divider(color: c.border),
                        ),
                    ],
                  ],
                ),
                if (alerts.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _BudgetAlertBanner(
                    alert: alerts.first,
                    additionalAlertCount: alerts.length - 1,
                    categoryLabel: formatHistoricalCategoryName(
                      data.categoriesById[alerts.first.budget.categoryId],
                    ),
                    onPressed: () =>
                        context.push('/budget/${alerts.first.budget.id}'),
                  ),
                ],
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Kelola anggaran',
                  onPressed: () => context.push('/budget/manage'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _BudgetOverviewHeroCard extends StatelessWidget {
  const _BudgetOverviewHeroCard({
    required this.overview,
    required this.overviewPercentText,
  });

  final MonthlyBudgetOverview overview;
  final String overviewPercentText;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final exceeded = overview.totalRemaining < 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.hero,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sisa anggaran', style: TextStyle(color: c.heroSoft)),
          const SizedBox(height: 4),
          Text(
            rupiah(overview.totalRemaining),
            style: Theme.of(context).textTheme.displaySmall
                ?.copyWith(color: c.onHero),
          ),
          const SizedBox(height: 4),
          Text(
            'dari ${rupiah(overview.totalLimit)}',
            style: TextStyle(color: c.heroSoft),
          ),
          const SizedBox(height: 20),
          LinearProgressIndicator(
            value: budgetVisualProgress(
              spent: overview.totalBudgetedSpent,
              limit: overview.totalLimit,
            ),
            minHeight: 8,
            backgroundColor: c.heroLine,
            color: exceeded
                ? CashFlowColors.dark.negativeInk
                : CashFlowColors.dark.brand,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 24,
              runSpacing: 8,
              children: [
                Text(
                  'Terpakai ${rupiah(overview.totalBudgetedSpent)}',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: c.onHero),
                ),
                Text(
                  overviewPercentText,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: c.heroSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UnbudgetedExpenseCard extends StatelessWidget {
  const _UnbudgetedExpenseCard({
    required this.totalMonthlyExpense,
    required this.unbudgetedExpense,
  });

  final int totalMonthlyExpense;
  final int unbudgetedExpense;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pengeluaran belum dianggarkan',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                rupiah(unbudgetedExpense),
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: c.negativeInk),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Total pengeluaran bulan ini ${rupiah(totalMonthlyExpense)}, termasuk kategori tanpa anggaran.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.mutedInk),
          ),
        ],
      ),
    );
  }
}

class _BudgetAlertBanner extends StatelessWidget {
  const _BudgetAlertBanner({
    required this.alert,
    required this.additionalAlertCount,
    required this.categoryLabel,
    required this.onPressed,
  });

  final BudgetProgressRecord alert;
  final int additionalAlertCount;
  final String categoryLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final isCritical =
        alert.status == BudgetThresholdStatus.reached ||
        alert.status == BudgetThresholdStatus.exceeded;
    final bg = isCritical ? c.expenseTint : c.warningTint;
    final fg = isCritical ? c.negativeInk : c.warningInk;

    final lowered = categoryLabel.toLowerCase();
    final title = switch (alert.status) {
      BudgetThresholdStatus.exceeded => 'Anggaran $lowered melebihi batas',
      BudgetThresholdStatus.reached => 'Batas anggaran $lowered tercapai',
      BudgetThresholdStatus.warning => 'Anggaran $lowered hampir habis',
      BudgetThresholdStatus.normal => 'Status anggaran $lowered',
    };
    final detail = additionalAlertCount > 0
        ? '${budgetRemainingMessage(alert)} (+$additionalAlertCount kategori lainnya)'
        : budgetRemainingMessage(alert);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CashFlowIcon(CashFlowGlyph.warning, color: fg),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: fg),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: fg),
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
