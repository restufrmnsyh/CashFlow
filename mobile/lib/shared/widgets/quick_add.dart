import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import 'overlays.dart';
import 'cashflow_icon.dart';

enum QuickAddOrigin {
  home('/home'),
  budget('/budget'),
  activity('/activity'),
  account('/account');

  const QuickAddOrigin(this.path);
  final String path;
}

enum QuickAddAction {
  expense('Pengeluaran', 'Catat uang keluar', Icons.north_east),
  income('Pemasukan', 'Catat uang masuk', Icons.south_west),
  transfer('Transfer', 'Pindahkan saldo antardompet', Icons.swap_horiz);

  const QuickAddAction(this.label, this.description, this.icon);
  final String label;
  final String description;
  final IconData icon;
}

Future<QuickAddAction?> showQuickAdd(BuildContext context) =>
    showCashFlowSheet<QuickAddAction>(
      context: context,
      title: 'Tambah cepat',
      eyebrow: 'TRANSAKSI',
      builder: (context) {
        final c = CashFlowColors.of(context);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in QuickAddAction.values) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 8,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: switch (action) {
                      QuickAddAction.expense => c.expenseTint,
                      QuickAddAction.income => c.incomeTint,
                      _ => c.brandTint,
                    },
                  ),
                  child: CashFlowIcon(
                    switch (action) {
                      QuickAddAction.expense => CashFlowGlyph.expense,
                      QuickAddAction.income => CashFlowGlyph.income,
                      QuickAddAction.transfer => CashFlowGlyph.transfer,
                    },
                    color: switch (action) {
                      QuickAddAction.expense => c.negativeInk,
                      QuickAddAction.income => c.positiveInk,
                      _ => c.brand,
                    },
                  ),
                ),
                title: Text(
                  action.label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                subtitle: Text(
                  action.description,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.mutedInk),
                ),
                trailing: CashFlowIcon(
                  CashFlowGlyph.chevron,
                  color: c.mutedInk,
                  size: 16,
                ),
                onTap: () => Navigator.of(context).pop(action),
              ),
              if (action != QuickAddAction.transfer)
                Padding(
                  padding: const EdgeInsets.only(left: 52, right: 12),
                  child: Divider(color: c.border),
                ),
            ],
          ],
        );
      },
    );
