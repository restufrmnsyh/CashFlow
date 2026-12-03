import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/cashflow_icon.dart';

class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.balance,
    required this.income,
    required this.expense,
    required this.visible,
    required this.onToggle,
  });
  final int balance;
  final int income;
  final int expense;
  final bool visible;
  final VoidCallback onToggle;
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
                  ],
                ),
              ),
              SizedBox(
                width: 48,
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
    Widget item(String label, int amount, CashFlowGlyph glyph, Color color) =>
        Column(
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
    );
    final right = item(
      'Pengeluaran',
      expense,
      CashFlowGlyph.expense,
      CashFlowColors.dark.negativeInk,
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
    String amount,
  ) {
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
    final amountHeight = measure(
      amount,
      Theme.of(context).textTheme.titleSmall!,
      width - 20,
    );
    final height = 20 + (nameHeight > 24 ? nameHeight : 24) + 12 + amountHeight;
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
  });
  final String name;
  final int amount;
  final CashFlowGlyph glyph;
  final VoidCallback onPressed;
  final bool cash;
  final bool visible;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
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
                      color: cash ? c.incomeTint : c.brandTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: CashFlowIcon(
                      glyph,
                      color: cash ? c.positiveInk : c.brand,
                      size: 24,
                    ),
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
              const SizedBox(height: 12),
              Text(
                visible ? rupiah(amount) : '••••••',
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
    required this.dailyAmount,
    required this.onPressed,
  });
  final int dailyAmount;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final amount = Text(
      rupiah(dailyAmount),
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: c.positiveInk),
    );
    return Material(
      color: c.incomeTint,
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
                child: Icon(
                  Icons.verified_user_outlined,
                  color: c.positiveInk,
                  size: 20,
                ),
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
                      'Lihat batas harian',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    if (large) ...[const SizedBox(height: 8), amount],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 8), amount],
              const SizedBox(width: 8),
              CashFlowIcon(
                CashFlowGlyph.chevron,
                color: c.positiveInk,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
