import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart';
import '../../../app/preview/preview_states.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import 'budget_progress.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});
  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  int _month = 11;
  static const _months = {10: 'Okt 2026', 11: 'Nov 2026', 12: 'Des 2026'};
  Future<void> _period() async {
    final month = await showCashFlowSheet<int>(
      context: context,
      title: 'Pilih periode',
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in _months.entries)
            ListTile(
              title: Text(entry.value),
              selected: entry.key == _month,
              trailing: entry.key == _month
                  ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                  : null,
              onTap: () => Navigator.of(context).pop(entry.key),
            ),
        ],
      ),
    );
    if (month != null && mounted) setState(() => _month = month);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(financialFixtureProvider);
    if (data == null) return const SizedBox.shrink();
    final c = CashFlowColors.of(context);
    final scenario = ref.watch(previewScenarioProvider);
    final budgets = data.budgets(scenario);
    final total = budgets.fold(0, (sum, item) => sum + item.limit);
    final spent = budgets.fold(0, (sum, item) => sum + item.spent);
    final tenths = (spent * 1000 + total ~/ 2) ~/ total;
    final state = previewStatePanel(
      ref,
      emptyTitle: 'Belum ada anggaran',
      emptyMessage: 'Tentukan batas bulanan untuk satu kategori.',
    );
    final empty = _month != 11 || scenario == PreviewScenario.empty;
    return MainScreenBody(
      storageKey: '/budget',
      children: [
        ScreenHeading(
          eyebrow: 'PRATINJAU · RENCANA BULANAN',
          title: 'Anggaran',
          trailing: CashFlowFilterChip(
            label: _months[_month]!,
            dropdown: true,
            compact: false,
            onPressed: _period,
          ),
        ),
        const SizedBox(height: 16),
        if (empty)
          const CashFlowEmptyState(
            title: 'Belum ada anggaran',
            message: 'Tentukan batas bulanan untuk satu kategori.',
          )
        else if (state != null)
          state
        else ...[
          if (scenario == PreviewScenario.offline) ...[
            const CashFlowOfflineBanner(),
            const SizedBox(height: 16),
          ],
          Container(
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
                  rupiah(total - spent),
                  style: Theme.of(context).textTheme.displaySmall
                      ?.copyWith(color: c.onHero),
                ),
                const SizedBox(height: 4),
                Text(
                  'dari ${rupiah(total)}',
                  style: TextStyle(color: c.heroSoft),
                ),
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: spent >= total ? 1 : spent / total,
                  minHeight: 8,
                  backgroundColor: c.heroLine,
                  color: CashFlowColors.dark.brand,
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
                        'Terpakai ${rupiah(spent)}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: c.onHero),
                      ),
                      Text(
                        '${tenths ~/ 10},${tenths % 10}%',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: c.heroSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeading(
            title: 'Anggaran kategori',
            caption: '3 kategori',
          ),
          const SizedBox(height: 12),
          SurfaceGroup(
            children: [
              for (var i = 0; i < budgets.length; i++) ...[
                BudgetProgressIndicator(
                  budget: budgets[i],
                  onPressed: () =>
                      context.push('/budget/${budgets[i].category.name}'),
                ),
                if (i < budgets.length - 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 64, right: 16),
                    child: Divider(color: c.border),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: budgets.first.reached ? c.expenseTint : c.warningTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                CashFlowIcon(
                  CashFlowGlyph.warning,
                  color: budgets.first.reached ? c.negativeInk : c.warningInk,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        budgets.first.reached
                            ? 'Batas anggaran makanan tercapai'
                            : 'Anggaran makanan hampir habis',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: budgets.first.reached
                              ? c.negativeInk
                              : c.warningInk,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        budgets.first.remaining < 0
                            ? 'Melebihi batas ${rupiah(-budgets.first.remaining)}.'
                            : 'Sisa ${rupiah(budgets.first.remaining)} untuk bulan ini.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: budgets.first.reached
                              ? c.negativeInk
                              : c.warningInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        CashFlowButton(
          label: empty ? 'Tambah anggaran' : 'Kelola anggaran',
          onPressed: () => context.push('/budget/manage'),
        ),
      ],
    );
  }
}
