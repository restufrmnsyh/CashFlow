import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../categories/domain/category_models.dart';
import '../../wallets/application/wallet_controllers.dart';

sealed class EntityPickerResult {
  const EntityPickerResult();
}

final class EntityPickerSelected extends EntityPickerResult {
  const EntityPickerSelected(this.id);
  final String id;
}

final class EntityPickerAddNew extends EntityPickerResult {
  const EntityPickerAddNew();
}

/// Modal sheet matching `2409-pilih-dompet.png` for selecting an active wallet.
///
/// Archived wallets are never offered for new transaction selections. When no
/// active wallet exists, presents an empty state with CTA to create one
/// without discarding the caller's form draft.
Future<EntityPickerResult?> showTransactionWalletPicker({
  required BuildContext context,
  required List<WalletWithBalance> activeWallets,
  String? selectedWalletId,
}) => showCashFlowSheet<EntityPickerResult>(
  context: context,
  title: 'Pilih dompet',
  builder: (sheetContext) {
    final c = CashFlowColors.of(sheetContext);
    if (activeWallets.isEmpty) {
      return CashFlowEmptyState(
        title: 'Belum ada dompet aktif',
        message: 'Tambahkan dompet terlebih dahulu untuk mencatat transaksi. Isian formulir tetap disimpan.',
        actionLabel: 'Tambah dompet',
        onAction: () =>
            Navigator.of(sheetContext).pop(const EntityPickerAddNew()),
      );
    }
    return SurfaceGroup(
      children: [
        for (var i = 0; i < activeWallets.length; i++)
          _WalletPickerRow(
            item: activeWallets[i],
            selected: activeWallets[i].wallet.id == selectedWalletId,
            divider: i != activeWallets.length - 1,
            colors: c,
            onTap: () =>
                Navigator.of(sheetContext)
                    .pop(EntityPickerSelected(activeWallets[i].wallet.id)),
          ),
      ],
    );
  },
);

/// Modal sheet matching `2410-kategori-pengeluaran.png` and
/// `2411-kategori-pemasukan.png` for selecting an active non-system category.
Future<EntityPickerResult?> showTransactionCategoryPicker({
  required BuildContext context,
  required String kind,
  required List<CategoryRecord> activeCategories,
  String? selectedCategoryId,
}) {
  final isIncome = kind == TransactionKindValues.income;
  return showCashFlowSheet<EntityPickerResult>(
    context: context,
    title: isIncome ? 'Kategori pemasukan' : 'Kategori pengeluaran',
    builder: (sheetContext) {
      final c = CashFlowColors.of(sheetContext);
      if (activeCategories.isEmpty) {
        return CashFlowEmptyState(
          title: isIncome
              ? 'Belum ada kategori pemasukan aktif'
              : 'Belum ada kategori pengeluaran aktif',
          message: 'Tambahkan kategori terlebih dahulu untuk melanjutkan. Isian formulir tetap disimpan.',
          actionLabel: 'Tambah kategori',
          onAction: () =>
              Navigator.of(sheetContext).pop(const EntityPickerAddNew()),
        );
      }
      return SurfaceGroup(
        children: [
          for (var i = 0; i < activeCategories.length; i++)
            _CategoryPickerRow(
              category: activeCategories[i],
              selected: activeCategories[i].id == selectedCategoryId,
              divider: i != activeCategories.length - 1,
              colors: c,
              onTap: () =>
                  Navigator.of(sheetContext)
                      .pop(EntityPickerSelected(activeCategories[i].id)),
            ),
        ],
      );
    },
  );
}

class _WalletPickerRow extends StatelessWidget {
  const _WalletPickerRow({
    required this.item,
    required this.selected,
    required this.divider,
    required this.colors,
    required this.onTap,
  });

  final WalletWithBalance item;
  final bool selected;
  final bool divider;
  final CashFlowColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final wallet = item.wallet;
    return Semantics(
      selected: selected,
      button: true,
      label: '${wallet.name}, ${rupiah(item.balance)}',
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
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
              CashFlowBadgeIcon(
                glyph: walletIconGlyph(wallet.iconKey),
                colorKey: wallet.colorKey,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.name,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: selected ? colors.brand : null),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rupiah(item.balance),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: item.balance < 0
                            ? colors.negativeInk
                            : colors.mutedInk,
                      ),
                    ),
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
}

class _CategoryPickerRow extends StatelessWidget {
  const _CategoryPickerRow({
    required this.category,
    required this.selected,
    required this.divider,
    required this.colors,
    required this.onTap,
  });

  final CategoryRecord category;
  final bool selected;
  final bool divider;
  final CashFlowColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: category.name,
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
              child: Text(
                category.name,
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
