import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../categories/domain/category_models.dart';
import '../../transactions/presentation/transaction_pickers.dart';
import '../domain/budget_models.dart';

/// Modal sheet matching `2418-kategori-anggaran.png` for selecting an active
/// expense category (including system `transfer_fee` when available).
///
/// Archived and income categories are never listed. When no active expense
/// categories exist, renders an empty state with CTA to create one without
/// discarding the budget form draft.
Future<EntityPickerResult?> showBudgetCategoryPicker({
  required BuildContext context,
  required List<CategoryRecord> selectableCategories,
  required Set<String> alreadyBudgetedCategoryIds,
  String? selectedCategoryId,
}) => showCashFlowSheet<EntityPickerResult>(
  context: context,
  title: 'Kategori anggaran',
  builder: (sheetContext) {
    final c = CashFlowColors.of(sheetContext);
    if (selectableCategories.isEmpty) {
      return CashFlowEmptyState(
        title: 'Belum ada kategori pengeluaran aktif',
        message: 'Tambahkan kategori pengeluaran terlebih dahulu untuk membuat anggaran. Isian formulir tetap disimpan.',
        actionLabel: 'Tambah kategori',
        onAction: () =>
            Navigator.of(sheetContext).pop(const EntityPickerAddNew()),
      );
    }
    return SurfaceGroup(
      children: [
        for (var i = 0; i < selectableCategories.length; i++)
          _BudgetCategoryTile(
            category: selectableCategories[i],
            selected: selectableCategories[i].id == selectedCategoryId,
            alreadyBudgeted: alreadyBudgetedCategoryIds.contains(
              selectableCategories[i].id,
            ),
            divider: i != selectableCategories.length - 1,
            colors: c,
            onTap: () =>
                Navigator.of(sheetContext)
                    .pop(EntityPickerSelected(selectableCategories[i].id)),
          ),
      ],
    );
  },
);

/// Modal sheet matching `2419-periode-anggaran.png` and
/// `4589-pilih-periode-anggaran.png` for selecting a monthly [MonthPeriod].
Future<MonthPeriod?> showBudgetPeriodPicker({
  required BuildContext context,
  required List<MonthPeriod> periods,
  required MonthPeriod selectedPeriod,
  String title = 'Pilih periode',
}) => showCashFlowSheet<MonthPeriod>(
  context: context,
  title: title,
  builder: (sheetContext) {
    final c = CashFlowColors.of(sheetContext);
    return SurfaceGroup(
      children: [
        for (var i = 0; i < periods.length; i++)
          _BudgetPeriodTile(
            period: periods[i],
            selected: periods[i] == selectedPeriod,
            divider: i != periods.length - 1,
            colors: c,
            onTap: () => Navigator.of(sheetContext).pop(periods[i]),
          ),
      ],
    );
  },
);

/// Modal confirmation matching `2188-hapus-anggaran.png` before tombstoning a
/// budget limit. Explains that only the monthly limit is deleted and neither
/// transactions nor wallet balances are affected.
Future<bool> showDeleteBudgetConfirmationSheet({
  required BuildContext context,
  required BudgetRecord budget,
  required String categoryLabel,
}) async =>
    await showCashFlowSheet<bool>(
      context: context,
      eyebrow: 'Hapus anggaran',
      title: 'Hapus anggaran ini?',
      builder: (sheetContext) {
        final c = CashFlowColors.of(sheetContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.expenseTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CashFlowIcon(
                  CashFlowGlyph.warning,
                  color: c.negativeInk,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Batas kategori $categoryLabel untuk ${formatIndonesianMonthYear(budget.period)} akan dihapus. '
              'Seluruh transaksi pengeluaran dan saldo dompet tetap ada di riwayat.',
              style: Theme.of(sheetContext).textTheme.bodyMedium
                  ?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: c.expenseTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Batas bulanan',
                    style: Theme.of(sheetContext).textTheme.labelMedium
                        ?.copyWith(color: c.negativeInk),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    rupiah(budget.limitAmount),
                    style: Theme.of(sheetContext).textTheme.displaySmall
                        ?.copyWith(color: c.negativeInk),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            CashFlowButton(
              label: 'Batal',
              kind: CashFlowButtonKind.secondary,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
            const SizedBox(height: 12),
            CashFlowButton(
              label: 'Hapus anggaran',
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        );
      },
    ) ??
    false;

class _BudgetCategoryTile extends StatelessWidget {
  const _BudgetCategoryTile({
    required this.category,
    required this.selected,
    required this.alreadyBudgeted,
    required this.divider,
    required this.colors,
    required this.onTap,
  });

  final CategoryRecord category;
  final bool selected;
  final bool alreadyBudgeted;
  final bool divider;
  final CashFlowColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: alreadyBudgeted
        ? '${category.name}, sudah dianggarkan bulan ini'
        : category.name,
    child: InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        constraints: const BoxConstraints(minHeight: CashFlowSize.touchTarget),
        decoration: BoxDecoration(
          border: divider
              ? Border(bottom: BorderSide(color: colors.border))
              : null,
        ),
        child: Row(
          children: [
            CashFlowBadgeIcon(
              glyph: categoryIconGlyph(category.iconKey),
              colorKey: category.colorKey,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.name,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: selected ? colors.brand : null),
                  ),
                  if (alreadyBudgeted) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Sudah memiliki anggaran di bulan ini',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.mutedInk),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (selected)
              CashFlowIcon(CashFlowGlyph.check, color: colors.brand, size: 18)
            else
              CashFlowIcon(
                CashFlowGlyph.chevron,
                color: colors.mutedInk,
                size: 16,
              ),
          ],
        ),
      ),
    ),
  );
}

class _BudgetPeriodTile extends StatelessWidget {
  const _BudgetPeriodTile({
    required this.period,
    required this.selected,
    required this.divider,
    required this.colors,
    required this.onTap,
  });

  final MonthPeriod period;
  final bool selected;
  final bool divider;
  final CashFlowColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = formatIndonesianMonthYear(period);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          constraints: const BoxConstraints(
            minHeight: CashFlowSize.touchTarget,
          ),
          decoration: BoxDecoration(
            border: divider
                ? Border(bottom: BorderSide(color: colors.border))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                color: selected ? colors.brand : colors.mutedInk,
                size: 20,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: selected ? colors.brand : null),
                ),
              ),
              const SizedBox(width: 8),
              if (selected)
                CashFlowIcon(CashFlowGlyph.check, color: colors.brand, size: 18)
              else
                CashFlowIcon(
                  CashFlowGlyph.chevron,
                  color: colors.mutedInk,
                  size: 16,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
