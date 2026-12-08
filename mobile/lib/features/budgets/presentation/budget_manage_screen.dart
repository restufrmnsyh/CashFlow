import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../categories/domain/category_models.dart';
import '../application/budget_controllers.dart';
import '../domain/budget_models.dart';
import 'budget_pickers.dart';
import 'budget_progress.dart';

/// Manage monthly budgets (`/budget/manage`) matching `2156-kelola-anggaran.png`.
class BudgetManageScreen extends ConsumerStatefulWidget {
  const BudgetManageScreen({super.key});

  @override
  ConsumerState<BudgetManageScreen> createState() => _BudgetManageScreenState();
}

class _BudgetManageScreenState extends ConsumerState<BudgetManageScreen> {
  bool _deleting = false;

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
      ref.read(budgetSelectedPeriodProvider.notifier).selectPeriod(picked);
    }
  }

  Future<void> _confirmDelete({
    required BudgetRecord budget,
    required String categoryLabel,
  }) async {
    if (_deleting) return;
    final confirmed = await showDeleteBudgetConfirmationSheet(
      context: context,
      budget: budget,
      categoryLabel: categoryLabel,
    );
    if (!confirmed || !mounted) return;

    setState(() => _deleting = true);
    try {
      final operationId = ref.read(idGeneratorProvider).newUuid();
      await ref
          .read(budgetMutationControllerProvider.notifier)
          .deleteBudget(
            DeleteBudgetCommand(
              operationId: operationId,
              budgetId: budget.id,
              expectedLocalRevision: budget.localRevision,
            ),
          );
      if (!mounted) return;
      showCashFlowFeedback(context, 'Anggaran dihapus di perangkat.');
    } catch (error) {
      if (!mounted) return;
      showCashFlowFeedback(context, userSafeFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final selectedPeriod = ref.watch(budgetSelectedPeriodProvider);
    final budgetAsync = ref.watch(monthlyBudgetOverviewProvider);
    final isMutating = ref.watch(budgetMutationControllerProvider);
    final today = ref.watch(cashFlowClockProvider).todayJakarta();

    final fallbackPeriods = <MonthPeriod>{
      today.toMonthPeriod(),
      previousMonthPeriod(today.toMonthPeriod()),
      nextMonthPeriod(today.toMonthPeriod()),
      selectedPeriod,
    }.toList()..sort((a, b) => b.compareTo(a));
    final availablePeriods =
        budgetAsync.asData?.value?.availablePeriods ?? fallbackPeriods;

    final busy = _deleting || isMutating;

    return Scaffold(
      appBar: CashFlowAppBar(
        title: 'Kelola anggaran',
        onBack: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/budget');
          }
        },
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: CashFlowFilterChip(
              label: formatIndonesianShortMonthYear(selectedPeriod),
              dropdown: true,
              compact: true,
              onPressed: () => _selectPeriod(selectedPeriod, availablePeriods),
            ),
          ),
        ],
      ),
      body: budgetAsync.when(
        loading: () => const Center(
          child: CashFlowLoadingState(label: 'Memuat anggaran…'),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(monthlyBudgetOverviewProvider),
          ),
        ),
        data: (data) {
          if (data == null) return const SizedBox.shrink();
          final overview = data.overview;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (data.isEmpty) ...[
                  CashFlowEmptyState(
                    title: 'Belum ada anggaran',
                    message:
                        'Belum ada batas bulanan untuk ${formatIndonesianMonthYear(selectedPeriod)}.',
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: c.hero,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Anggaran ${formatIndonesianMonthYear(selectedPeriod)}',
                          style: TextStyle(color: c.heroSoft),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          rupiah(overview.totalLimit),
                          style: Theme.of(context).textTheme.displaySmall
                              ?.copyWith(color: c.onHero),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Sisa ${rupiah(overview.totalRemaining)} · Terpakai ${rupiah(overview.totalBudgetedSpent)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.heroSoft),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionHeading(
                    title: 'Anggaran kategori',
                    caption: '${overview.budgets.length} kategori',
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < overview.budgets.length; i++) ...[
                    _ManageBudgetCard(
                      progress: overview.budgets[i],
                      category:
                          data.categoriesById[overview
                              .budgets[i]
                              .budget
                              .categoryId],
                      busy: busy,
                      onDetail: () => context.push(
                        '/budget/${overview.budgets[i].budget.id}',
                      ),
                      onEdit: () => context.push(
                        '/budget/${overview.budgets[i].budget.id}/edit',
                      ),
                      onDelete: () => _confirmDelete(
                        budget: overview.budgets[i].budget,
                        categoryLabel: formatHistoricalCategoryName(
                          data.categoriesById[overview
                              .budgets[i]
                              .budget
                              .categoryId],
                        ),
                      ),
                    ),
                    if (i < overview.budgets.length - 1)
                      const SizedBox(height: 12),
                  ],
                ],
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Tambah anggaran',
                  onPressed: busy ? null : () => context.push('/budget/new'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ManageBudgetCard extends StatelessWidget {
  const _ManageBudgetCard({
    required this.progress,
    required this.category,
    required this.busy,
    required this.onDetail,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetProgressRecord progress;
  final CategoryRecord? category;
  final bool busy;
  final VoidCallback onDetail;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final label = formatHistoricalCategoryName(category);
    return SurfaceGroup(
      children: [
        CategoryBudgetRow(
          progress: progress,
          category: category,
          onPressed: onDetail,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Divider(color: c.border, height: 1),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            children: [
              TextButton(
                onPressed: busy ? null : onEdit,
                child: Semantics(
                  label: 'Ubah anggaran $label',
                  excludeSemantics: true,
                  child: const Text('Ubah'),
                ),
              ),
              TextButton(
                onPressed: busy ? null : onDelete,
                style: ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(c.negativeInk),
                ),
                child: Semantics(
                  label: 'Hapus anggaran $label',
                  excludeSemantics: true,
                  child: const Text('Hapus'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
