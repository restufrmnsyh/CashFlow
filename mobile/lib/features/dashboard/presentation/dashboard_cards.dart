import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../safe_to_spend/domain/safe_to_spend_models.dart';

class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.balance,
    required this.income,
    required this.expense,
    required this.visible,
    required this.onToggle,
    this.periodLabel,
    this.onSelectPeriod,
    this.archivedNote,
  });

  final int balance;
  final int income;
  final int expense;
  final bool visible;
  final VoidCallback onToggle;
  final String? periodLabel;
  final VoidCallback? onSelectPeriod;
  final String? archivedNote;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.hero,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total saldo', style: TextStyle(color: c.heroSoft)),
                    const SizedBox(height: 4),
                    Text(
                      visible ? rupiah(balance) : '••••••',
                      semanticsLabel: visible
                          ? 'Total saldo ${rupiah(balance)}'
                          : 'Saldo disembunyikan',
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(color: c.onHero),
                    ),
                    if (archivedNote != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        archivedNote!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.heroSoft),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  tooltip: visible ? 'Sembunyikan saldo' : 'Tampilkan saldo',
                  onPressed: onToggle,
                  icon: visible
                      ? CashFlowIcon(CashFlowGlyph.eye, color: c.heroSoft)
                      : Icon(
                          Icons.visibility_off_outlined,
                          color: c.heroSoft,
                          size: 20,
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: c.heroLine),
          if (periodLabel != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ringkasan bulan',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.heroSoft),
                  ),
                ),
                if (onSelectPeriod != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: c.onHero,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: onSelectPeriod,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          periodLabel!,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: c.onHero),
                        ),
                        const SizedBox(width: 4),
                        CashFlowIcon(
                          CashFlowGlyph.dropdown,
                          color: c.heroSoft,
                          size: 16,
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    periodLabel!,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: c.heroSoft),
                  ),
              ],
            ),
            const SizedBox(height: 4),
          ] else
            const SizedBox(height: 12),
          IncomeExpenseSummary(
            income: income,
            expense: expense,
            visible: visible,
          ),
        ],
      ),
    );
  }
}

class IncomeExpenseSummary extends StatelessWidget {
  const IncomeExpenseSummary({
    super.key,
    required this.income,
    required this.expense,
    this.visible = true,
  });
  final int income;
  final int expense;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    Widget item(
      String label,
      int amount,
      CashFlowGlyph glyph,
      Color color,
      String hiddenSemantics,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CashFlowIcon(glyph, color: color, size: 20),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.heroSoft),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          visible ? rupiah(amount) : '••••••',
          semanticsLabel: visible
              ? '$label ${rupiah(amount)}'
              : hiddenSemantics,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: c.onHero),
        ),
      ],
    );
    final left = item(
      'Pemasukan',
      income,
      CashFlowGlyph.income,
      CashFlowColors.dark.positiveInk,
      'Pemasukan disembunyikan',
    );
    final right = item(
      'Pengeluaran',
      expense,
      CashFlowGlyph.expense,
      CashFlowColors.dark.negativeInk,
      'Pengeluaran disembunyikan',
    );
    if (MediaQuery.textScalerOf(context).scale(14) > 20) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [left, const SizedBox(height: 16), right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        Container(
          height: 44,
          width: 1,
          color: c.heroLine,
          margin: const EdgeInsets.symmetric(horizontal: 12),
        ),
        Expanded(child: right),
      ],
    );
  }
}

class WalletCard extends StatelessWidget {
  static double requiredHeight(
    BuildContext context,
    double width,
    String name,
    String amount, {
    String? typeLabel,
  }) {
    double measure(String text, TextStyle style, double available) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: available);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final nameHeight = measure(
      name,
      Theme.of(context).textTheme.labelMedium!,
      width - 50,
    );
    final typeHeight = typeLabel == null
        ? 0.0
        : 2 +
              measure(
                typeLabel,
                Theme.of(context).textTheme.bodySmall!,
                width - 20,
              );
    final amountHeight = measure(
      amount,
      Theme.of(context).textTheme.titleSmall!,
      width - 20,
    );
    final height =
        20 +
        (nameHeight > 24 ? nameHeight : 24) +
        typeHeight +
        12 +
        amountHeight;
    return height < 80 ? 80 : height;
  }

  const WalletCard({
    super.key,
    required this.name,
    required this.amount,
    required this.glyph,
    required this.onPressed,
    this.cash = false,
    this.visible = true,
    this.colorKey,
    this.typeLabel,
  });

  final String name;
  final int amount;
  final CashFlowGlyph glyph;
  final VoidCallback onPressed;
  final bool cash;
  final bool visible;
  final String? colorKey;
  final String? typeLabel;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final (ink, tint) = colorKey != null
        ? resolveSemanticColorPair(c, colorKey!)
        : (cash ? c.positiveInk : c.brand, cash ? c.incomeTint : c.brandTint);

    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: CashFlowIcon(glyph, color: ink, size: 16),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: c.mutedInk),
                    ),
                  ),
                ],
              ),
              if (typeLabel != null) ...[
                const SizedBox(height: 2),
                Text(
                  typeLabel!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.mutedInk),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                visible ? rupiah(amount) : '••••••',
                semanticsLabel: visible
                    ? 'Saldo $name ${rupiah(amount)}'
                    : 'Saldo $name disembunyikan',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SafeToSpendCard extends StatelessWidget {
  const SafeToSpendCard({
    super.key,
    required this.onPressed,
    this.dailyAmount,
    this.calculation,
    this.visible = true,
  });

  final int? dailyAmount;
  final SafeToSpendCalculation? calculation;
  final bool visible;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;

    final Color bg;
    final Color accent;
    final String subtitle;
    final String trailingText;
    final String? trailingSemantics;
    final IconData icon;

    final calc = calculation;
    if (calc != null) {
      final archivedSuffix = calc.hasArchivedSelectionWarning
          ? ' · Dompet terarsip dikecualikan'
          : '';
      switch (calc.status) {
        case SafeToSpendStatus.unconfigured:
          bg = c.brandTint;
          accent = c.brand;
          subtitle = 'Belum diatur · Lihat penjelasan$archivedSuffix';
          trailingText = 'Belum diatur';
          trailingSemantics = 'Aman dibelanjakan belum diatur';
          icon = Icons.verified_user_outlined;
        case SafeToSpendStatus.expiredDate:
          bg = c.warningTint;
          accent = c.warningInk;
          subtitle = 'Tanggal pemasukan tiba$archivedSuffix';
          trailingText = visible ? rupiah(0) : '••••••';
          trailingSemantics = visible
              ? 'Batas harian ${rupiah(0)}'
              : 'Batas harian disembunyikan';
          icon = Icons.schedule_outlined;
        case SafeToSpendStatus.deficit:
          bg = c.expenseTint;
          accent = c.negativeInk;
          subtitle = 'Dana tersedia minus$archivedSuffix';
          trailingText = visible ? rupiah(0) : '••••••';
          trailingSemantics = visible
              ? 'Batas harian ${rupiah(0)}'
              : 'Batas harian disembunyikan';
          icon = Icons.warning_amber_rounded;
        case SafeToSpendStatus.ok:
          bg = c.incomeTint;
          accent = c.positiveInk;
          subtitle =
              'Sisa ${calc.remainingDays} hari · Lihat batas harian$archivedSuffix';
          trailingText = visible ? rupiah(calc.dailyAllowance) : '••••••';
          trailingSemantics = visible
              ? 'Batas harian ${rupiah(calc.dailyAllowance)}'
              : 'Batas harian disembunyikan';
          icon = Icons.verified_user_outlined;
      }
    } else if (dailyAmount != null) {
      bg = c.incomeTint;
      accent = c.positiveInk;
      subtitle = 'Lihat batas harian';
      trailingText = visible ? rupiah(dailyAmount!) : '••••••';
      trailingSemantics = visible
          ? 'Batas harian ${rupiah(dailyAmount!)}'
          : 'Batas harian disembunyikan';
      icon = Icons.verified_user_outlined;
    } else {
      bg = c.brandTint;
      accent = c.brand;
      subtitle = 'Belum diatur · Lihat penjelasan';
      trailingText = 'Belum diatur';
      trailingSemantics = 'Aman dibelanjakan belum diatur';
      icon = Icons.verified_user_outlined;
    }

    final amountWidget = Text(
      trailingText,
      semanticsLabel: trailingSemantics,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: accent),
    );

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aman dibelanjakan',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    if (large) ...[const SizedBox(height: 8), amountWidget],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 8), amountWidget],
              const SizedBox(width: 8),
              CashFlowIcon(CashFlowGlyph.chevron, color: accent, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}
