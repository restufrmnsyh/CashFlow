import 'package:material_ui/material_ui.dart';

import '../../core/constants/cashflow_constants.dart';
import '../../core/database/app_database.dart';
import '../../core/theme/cashflow_colors.dart';
import '../../core/utils/rupiah.dart';
import '../../features/categories/domain/category_models.dart';
import '../../features/wallets/domain/wallet_models.dart';
import '../models/finance_view_data.dart';
import '../models/visual_catalog.dart';
import 'cashflow_icon.dart';

class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.category, {super.key});
  final FinanceCategory category;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final (glyph, ink, tint) = switch (category) {
      FinanceCategory.food => (CashFlowGlyph.food, c.warningInk, c.warningTint),
      FinanceCategory.shopping => (
        CashFlowGlyph.shopping,
        c.negativeInk,
        c.expenseTint,
      ),
      FinanceCategory.salary => (
        CashFlowGlyph.income,
        c.positiveInk,
        c.incomeTint,
      ),
      FinanceCategory.transport => (
        CashFlowGlyph.transport,
        c.brand,
        c.brandTint,
      ),
      FinanceCategory.transfer => (
        CashFlowGlyph.transfer,
        c.brand,
        c.brandTint,
      ),
    };
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: CashFlowIcon(glyph, color: ink),
    );
  }
}

class TransactionRow extends StatelessWidget {
  const TransactionRow({
    super.key,
    required this.entry,
    required this.walletLabel,
    required this.onPressed,
    this.divider = false,
  });
  final PreviewEntry entry;
  final String walletLabel;
  final VoidCallback onPressed;
  final bool divider;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final color = switch (entry.kind) {
      EntryKind.expense => c.negativeInk,
      EntryKind.income => c.positiveInk,
      EntryKind.transfer => c.brand,
    };
    final amount =
        '${switch (entry.kind) {
          EntryKind.expense => '−',
          EntryKind.income => '+',
          _ => '',
        }}${rupiah(entry.amount)}';
    final money = Text(
      amount,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color),
    );
    return InkWell(
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: divider
                ? Border(bottom: BorderSide(color: c.border))
                : null,
          ),
          child: Row(
            children: [
              CategoryIcon(entry.category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      walletLabel,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    if (large) ...[const SizedBox(height: 8), money],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 8), money],
            ],
          ),
        ),
      ),
    );
  }
}

/// Formats a wallet display label while preserving archived status for history.
String formatHistoricalWalletName(
  WalletRecord? wallet, {
  String fallback = 'Dompet',
}) {
  if (wallet == null) return fallback;
  return wallet.isArchived ? '${wallet.name} (Diarsipkan)' : wallet.name;
}

/// Formats a category display label while preserving archived status for history.
String formatHistoricalCategoryName(
  CategoryRecord? category, {
  String fallback = 'Kategori',
}) {
  if (category == null) return fallback;
  return category.isArchived ? '${category.name} (Diarsipkan)' : category.name;
}

/// Reusable canonical activity row backed directly by Drift `activity_events`.
///
/// Renders income (`+`), expense (`−`), and single canonical transfer rows
/// (neutral amount with explicit fee suffix when `feeAmount > 0`), preserving
/// historical names of archived wallets and categories.
class CanonicalActivityRow extends StatelessWidget {
  const CanonicalActivityRow({
    super.key,
    required this.event,
    required this.walletsById,
    required this.categoriesById,
    required this.onPressed,
    this.divider = false,
    this.showFeeAsAmount = false,
  });

  final ActivityEvent event;
  final Map<String, WalletRecord> walletsById;
  final Map<String, CategoryRecord> categoriesById;
  final VoidCallback onPressed;
  final bool divider;
  final bool showFeeAsAmount;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;

    final isTransfer = event.eventKind == 'transfer';
    final isIncome = event.eventKind == TransactionKindValues.income;
    final trimmedNote = event.note.trim();

    final String title;
    final String subtitle;
    final String amountText;
    final Color amountColor;
    final CashFlowGlyph glyph;
    final String colorKey;

    if (isTransfer) {
      final srcName = formatHistoricalWalletName(
        walletsById[event.walletId],
        fallback: 'Dompet asal',
      );
      final dstName = formatHistoricalWalletName(
        walletsById[event.destinationWalletId],
        fallback: 'Dompet tujuan',
      );
      title = trimmedNote.isNotEmpty ? trimmedNote : 'Transfer';
      if (showFeeAsAmount && event.feeAmount > 0) {
        subtitle = '$srcName → $dstName · Transfer ${rupiah(event.amount)}';
        amountText = rupiahExpense(event.feeAmount);
        amountColor = c.negativeInk;
      } else {
        final feeSuffix = event.feeAmount > 0
            ? ' · Biaya ${rupiah(event.feeAmount)}'
            : '';
        subtitle = '$srcName → $dstName$feeSuffix';
        amountText = rupiah(event.amount);
        amountColor = c.brand;
      }
      glyph = CashFlowGlyph.transfer;
      colorKey = ColorKeyValues.indigo;
    } else {
      final walletName = formatHistoricalWalletName(
        walletsById[event.walletId],
      );
      final category = event.categoryId == null
          ? null
          : categoriesById[event.categoryId!];
      final categoryLabel = formatHistoricalCategoryName(
        category,
        fallback: isIncome ? 'Pemasukan' : 'Pengeluaran',
      );
      title = trimmedNote.isNotEmpty
          ? trimmedNote
          : (category?.name ?? categoryLabel);
      subtitle = '$walletName · $categoryLabel';
      amountText = isIncome
          ? rupiahIncome(event.amount)
          : rupiahExpense(event.amount);
      amountColor = isIncome ? c.positiveInk : c.negativeInk;
      glyph = category != null
          ? categoryIconGlyph(category.iconKey)
          : (isIncome ? CashFlowGlyph.income : CashFlowGlyph.expense);
      colorKey =
          category?.colorKey ??
          (isIncome ? ColorKeyValues.green : ColorKeyValues.red);
    }

    final money = Text(
      amountText,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: amountColor),
    );

    return InkWell(
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: divider
                ? Border(bottom: BorderSide(color: c.border))
                : null,
          ),
          child: Row(
            children: [
              CashFlowBadgeIcon(glyph: glyph, colorKey: colorKey),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    if (large) ...[const SizedBox(height: 8), money],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 8), money],
            ],
          ),
        ),
      ),
    );
  }
}

class CashFlowFilterChip extends StatelessWidget {
  const CashFlowFilterChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.dropdown = false,
    this.compact = true,
  });
  final String label;
  final VoidCallback onPressed;
  final bool selected;
  final bool dropdown;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Semantics(
      selected: selected,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: selected ? c.brandTint : c.surface,
          foregroundColor: selected ? c.brand : c.ink,
          textStyle: Theme.of(context).textTheme.labelMedium,
          minimumSize: Size(48, compact ? 32 : 48),
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: compact ? 4 : 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 24 : 12),
            side: BorderSide(color: selected ? c.brand : c.border),
          ),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            if (dropdown) ...[
              const SizedBox(width: 8),
              CashFlowIcon(CashFlowGlyph.dropdown, size: 20, color: c.mutedInk),
            ],
          ],
        ),
      ),
    );
  }
}
