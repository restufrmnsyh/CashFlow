import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import 'overlays.dart';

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
      builder: (context) {
        final c = CashFlowColors.of(context);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in QuickAddAction.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 12,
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
                  child: Icon(
                    action.icon,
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
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop(action),
              ),
          ],
        );
      },
    );
