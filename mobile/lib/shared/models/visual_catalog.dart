import 'package:material_ui/material_ui.dart';

import '../../core/constants/cashflow_constants.dart';
import '../../core/theme/cashflow_colors.dart';
import '../widgets/cashflow_icon.dart';

@immutable
final class VisualOption<T> {
  const VisualOption({required this.value, required this.label, this.glyph});

  final T value;
  final String label;
  final CashFlowGlyph? glyph;
}

/// Canonical Indonesian labels for `wallets.type`.
const List<VisualOption<String>> kWalletTypeOptions = [
  VisualOption(
    value: WalletTypeValues.cash,
    label: 'Tunai',
    glyph: CashFlowGlyph.cash,
  ),
  VisualOption(
    value: WalletTypeValues.bank,
    label: 'Rekening bank',
    glyph: CashFlowGlyph.bank,
  ),
  VisualOption(
    value: WalletTypeValues.ewallet,
    label: 'E-wallet',
    glyph: CashFlowGlyph.wallet,
  ),
];

/// Canonical wallet icon choices (`wallets.icon_key`), separate from categories.
const List<VisualOption<String>> kWalletIconOptions = [
  VisualOption(
    value: WalletIconKeyValues.wallet,
    label: 'Dompet',
    glyph: CashFlowGlyph.wallet,
  ),
  VisualOption(
    value: WalletIconKeyValues.bank,
    label: 'Kartu',
    glyph: CashFlowGlyph.bank,
  ),
  VisualOption(
    value: WalletIconKeyValues.cash,
    label: 'Tunai',
    glyph: CashFlowGlyph.cash,
  ),
];

/// Canonical Indonesian labels for `categories.kind`.
const List<VisualOption<String>> kCategoryKindOptions = [
  VisualOption(
    value: CategoryKindValues.expense,
    label: 'Pengeluaran',
    glyph: CashFlowGlyph.expense,
  ),
  VisualOption(
    value: CategoryKindValues.income,
    label: 'Pemasukan',
    glyph: CashFlowGlyph.income,
  ),
];

/// Canonical category icon choices (`categories.icon_key`), separate from wallets.
const List<VisualOption<String>> kCategoryIconOptions = [
  VisualOption(
    value: CategoryIconKeyValues.food,
    label: 'Peralatan makan',
    glyph: CashFlowGlyph.food,
  ),
  VisualOption(
    value: CategoryIconKeyValues.shopping,
    label: 'Tas belanja',
    glyph: CashFlowGlyph.shopping,
  ),
  VisualOption(
    value: CategoryIconKeyValues.transport,
    label: 'Transportasi',
    glyph: CashFlowGlyph.transport,
  ),
  VisualOption(
    value: CategoryIconKeyValues.briefcase,
    label: 'Gaji',
    glyph: CashFlowGlyph.briefcase,
  ),
  VisualOption(
    value: CategoryIconKeyValues.income,
    label: 'Pemasukan',
    glyph: CashFlowGlyph.income,
  ),
  VisualOption(
    value: CategoryIconKeyValues.expense,
    label: 'Pengeluaran',
    glyph: CashFlowGlyph.expense,
  ),
  VisualOption(
    value: CategoryIconKeyValues.transfer,
    label: 'Transfer',
    glyph: CashFlowGlyph.transfer,
  ),
];

/// Canonical semantic color choices (`wallets.color_key` and `categories.color_key`).
const List<VisualOption<String>> kColorKeyOptions = [
  VisualOption(value: ColorKeyValues.indigo, label: 'Indigo'),
  VisualOption(value: ColorKeyValues.green, label: 'Hijau'),
  VisualOption(value: ColorKeyValues.red, label: 'Merah'),
  VisualOption(value: ColorKeyValues.amber, label: 'Kuning'),
];

String walletTypeLabel(String type) => switch (type) {
  WalletTypeValues.cash => 'Tunai',
  WalletTypeValues.bank => 'Rekening bank',
  WalletTypeValues.ewallet => 'E-wallet',
  _ => 'Dompet',
};

String defaultWalletIconKeyForType(String type) => switch (type) {
  WalletTypeValues.cash => WalletIconKeyValues.cash,
  WalletTypeValues.bank => WalletIconKeyValues.bank,
  WalletTypeValues.ewallet => WalletIconKeyValues.wallet,
  _ => WalletIconKeyValues.wallet,
};

String walletIconLabel(String iconKey) => switch (iconKey) {
  WalletIconKeyValues.wallet => 'Dompet',
  WalletIconKeyValues.bank => 'Kartu',
  WalletIconKeyValues.cash => 'Tunai',
  _ => 'Dompet',
};

CashFlowGlyph walletIconGlyph(String iconKey) => switch (iconKey) {
  WalletIconKeyValues.wallet => CashFlowGlyph.wallet,
  WalletIconKeyValues.bank => CashFlowGlyph.bank,
  WalletIconKeyValues.cash => CashFlowGlyph.cash,
  _ => CashFlowGlyph.wallet,
};

String categoryKindLabel(String kind) => switch (kind) {
  CategoryKindValues.income => 'Pemasukan',
  CategoryKindValues.expense => 'Pengeluaran',
  _ => 'Pengeluaran',
};

String categoryIconLabel(String iconKey) => switch (iconKey) {
  CategoryIconKeyValues.food => 'Peralatan makan',
  CategoryIconKeyValues.shopping => 'Tas belanja',
  CategoryIconKeyValues.transport => 'Transportasi',
  CategoryIconKeyValues.briefcase => 'Gaji',
  CategoryIconKeyValues.income => 'Pemasukan',
  CategoryIconKeyValues.expense => 'Pengeluaran',
  CategoryIconKeyValues.transfer => 'Transfer',
  _ => 'Peralatan makan',
};

CashFlowGlyph categoryIconGlyph(String iconKey) => switch (iconKey) {
  CategoryIconKeyValues.food => CashFlowGlyph.food,
  CategoryIconKeyValues.shopping => CashFlowGlyph.shopping,
  CategoryIconKeyValues.transport => CashFlowGlyph.transport,
  CategoryIconKeyValues.briefcase => CashFlowGlyph.briefcase,
  CategoryIconKeyValues.income => CashFlowGlyph.income,
  CategoryIconKeyValues.expense => CashFlowGlyph.expense,
  CategoryIconKeyValues.transfer => CashFlowGlyph.transfer,
  _ => CashFlowGlyph.food,
};

String colorKeyLabel(String colorKey) => switch (colorKey) {
  ColorKeyValues.indigo => 'Indigo',
  ColorKeyValues.green => 'Hijau',
  ColorKeyValues.red => 'Merah',
  ColorKeyValues.amber => 'Kuning',
  _ => 'Indigo',
};

/// Resolves a canonical `color_key` into `(ink, tint)` from [CashFlowColors].
(Color ink, Color tint) resolveSemanticColorPair(
  CashFlowColors colors,
  String colorKey,
) => switch (colorKey) {
  ColorKeyValues.green => (colors.positiveInk, colors.incomeTint),
  ColorKeyValues.red => (colors.negativeInk, colors.expenseTint),
  ColorKeyValues.amber => (colors.warningInk, colors.warningTint),
  ColorKeyValues.indigo || _ => (colors.brand, colors.brandTint),
};

/// Reusable rounded icon container matching frozen wallet & category exports.
class CashFlowBadgeIcon extends StatelessWidget {
  const CashFlowBadgeIcon({
    super.key,
    required this.glyph,
    required this.colorKey,
    this.size = 40,
    this.iconSize = 22,
  });

  final CashFlowGlyph glyph;
  final String colorKey;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final (ink, tint) = resolveSemanticColorPair(c, colorKey);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: CashFlowIcon(glyph, color: ink, size: iconSize),
    );
  }
}
