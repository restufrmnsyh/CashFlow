import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/budget_controllers.dart';
import '../domain/budget_models.dart';
import 'budget_pickers.dart';
import 'budget_progress.dart';

/// Budget detail screen (`/budget/:id`) matching
/// `2180-detail-anggaran-kategori.png` and `2204-batas-anggaran-tercapai.png`.
class BudgetDetailScreen extends ConsumerStatefulWidget {
  const BudgetDetailScreen({super.key, required this.budgetId});

  final String budgetId;

  @override
  ConsumerState<BudgetDetailScreen> createState() => _BudgetDetailScreenState();
}

class _BudgetDetailScreenState extends ConsumerState<BudgetDetailScreen> {
  bool _deleting = false;
  String? _deleteOperationId;
  String? _deleteError;

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/budget');
    }
  }

  Future<void> _confirmDelete(BudgetDetailState detail) async {
    if (_deleting) return;
    final categoryLabel = formatHistoricalCategoryName(detail.category);
    final confirmed = await showDeleteBudgetConfirmationSheet(
      context: context,
      budget: detail.budget,
      categoryLabel: categoryLabel,
    );
    if (!confirmed || !mounted) return;

    final operationId =
        _deleteOperationId ?? ref.read(idGeneratorProvider).newUuid();
    _deleteOperationId = operationId;

    setState(() {
      _deleting = true;
      _deleteError = null;
    });

    try {
      await ref
          .read(budgetMutationControllerProvider.notifier)
          .deleteBudget(
            DeleteBudgetCommand(
              operationId: operationId,
              budgetId: detail.budget.id,
              expectedLocalRevision: detail.budget.localRevision,
            ),
          );
      if (!mounted) return;
      showCashFlowSnackbar(context, 'Anggaran dihapus di perangkat.');
      _navigateBack();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _deleteError = userSafeFailureMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final isMutating = ref.watch(budgetMutationControllerProvider);

    if (!isValidCanonicalUuid(widget.budgetId)) {
      return Scaffold(
        appBar: CashFlowAppBar(title: 'Detail anggaran', onBack: _navigateBack),
        body: CashFlowUnavailableView(
          title: 'Anggaran tidak ditemukan',
          message: 'Anggaran ini tidak tersedia atau telah dihapus.',
          onBack: _navigateBack,
        ),
      );
    }

    final detailAsync = ref.watch(budgetDetailProvider(widget.budgetId));
    final busy = _deleting || isMutating;

    return Scaffold(
      appBar: CashFlowAppBar(title: 'Detail anggaran', onBack: _navigateBack),
      body: detailAsync.when(
        loading: () => const Center(
          child: CashFlowLoadingState(label: 'Memuat detail anggaran…'),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () =>
                ref.invalidate(budgetDetailProvider(widget.budgetId)),
          ),
        ),
        data: (detail) {
          if (detail == null) {
            return CashFlowUnavailableView(
              title: 'Anggaran tidak ditemukan',
              message: 'Anggaran ini tidak tersedia atau telah dihapus.',
              onBack: _navigateBack,
            );
          }

          final progress = detail.progress;
          final budget = progress.budget;
          final categoryLabel = formatHistoricalCategoryName(detail.category);
          final accent = budgetStatusColor(c, progress.status);
          final isCritical =
              progress.status == BudgetThresholdStatus.reached ||
              progress.status == BudgetThresholdStatus.exceeded;
          final cardBg = isCritical ? c.expenseTint : c.surface;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  categoryLabel,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  formatIndonesianMonthYear(budget.period),
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: c.mutedInk),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: isCritical ? null : Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rupiah(progress.spentAmount),
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: isCritical ? c.negativeInk : null,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              budgetStatusLabel(progress.status),
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: isCritical
                                        ? c.negativeInk
                                        : c.mutedInk,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${progress.displayPercent}%',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(color: accent),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: budgetVisualProgress(
                          spent: progress.spentAmount,
                          limit: budget.limitAmount,
                        ),
                        minHeight: 8,
                        backgroundColor: isCritical
                            ? c.negativeInk.withValues(alpha: 0.16)
                            : c.border,
                        color: accent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        progress.remainingAmount < 0
                            ? 'Pengeluaran bulan ini · ${budgetRemainingMessage(progress)}'
                            : 'Pengeluaran bulan ini',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: isCritical ? c.negativeInk : c.mutedInk,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SurfaceGroup(
                  children: [
                    CashFlowDetailInfoRow(
                      label: 'Batas bulanan',
                      value: rupiah(budget.limitAmount),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Sisa anggaran',
                      value: rupiah(progress.remainingAmount),
                      divider: false,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SectionHeading(
                  title: 'Transaksi terkait',
                  caption: '${detail.relatedActivities.length} catatan',
                ),
                const SizedBox(height: 12),
                if (detail.relatedActivities.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      'Belum ada pengeluaran untuk kategori ini pada ${formatIndonesianMonthYear(budget.period)}.',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                  )
                else
                  SurfaceGroup(
                    children: [
                      for (var i = 0; i < detail.relatedActivities.length; i++)
                        CanonicalActivityRow(
                          event: detail.relatedActivities[i],
                          walletsById: detail.walletsById,
                          categoriesById: detail.categoriesById,
                          showFeeAsAmount: detail.isTransferFeeBudget,
                          divider: i < detail.relatedActivities.length - 1,
                          onPressed: () {
                            final event = detail.relatedActivities[i];
                            if (event.eventKind == 'transfer') {
                              context.push('/transfers/${event.sourceId}');
                            } else {
                              context.push('/transactions/${event.sourceId}');
                            }
                          },
                        ),
                    ],
                  ),
                if (_deleteError != null) ...[
                  const SizedBox(height: 16),
                  CashFlowInlineNotice(isError: true, message: _deleteError!),
                ],
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Edit anggaran',
                  kind: CashFlowButtonKind.secondary,
                  onPressed: busy
                      ? null
                      : () => context.push('/budget/${budget.id}/edit'),
                ),
                const SizedBox(height: 12),
                CashFlowButton(
                  label: 'Hapus anggaran',
                  kind: CashFlowButtonKind.text,
                  loading: _deleting,
                  onPressed: busy ? null : () => _confirmDelete(detail),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
