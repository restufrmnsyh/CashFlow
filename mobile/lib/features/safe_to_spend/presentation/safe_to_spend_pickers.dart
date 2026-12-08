import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/money_math.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../wallets/application/wallet_controllers.dart';

sealed class SafeToSpendWalletSelectionResult {
  const SafeToSpendWalletSelectionResult();
}

final class SafeToSpendSelectAllActive
    extends SafeToSpendWalletSelectionResult {
  const SafeToSpendSelectAllActive();
}

final class SafeToSpendSelectSpecific extends SafeToSpendWalletSelectionResult {
  const SafeToSpendSelectSpecific(this.walletIds);
  final List<String> walletIds;
}

final class SafeToSpendAddNewWallet extends SafeToSpendWalletSelectionResult {
  const SafeToSpendAddNewWallet();
}

/// Modal wallet-selection sheet matching `2420-saldo-dompet-terpilih.png` while
/// supporting both `all_active` and explicit multi-wallet `selected` modes.
///
/// Archived wallets are never offered as new selections. When zero active
/// wallets exist, displays an empty state with CTA to create a wallet without
/// discarding the Safe-to-Spend form draft.
Future<SafeToSpendWalletSelectionResult?> showSafeToSpendWalletPicker({
  required BuildContext context,
  required List<WalletWithBalance> activeWallets,
  required String currentMode,
  required List<String> currentSelectedWalletIds,
}) => showCashFlowSheet<SafeToSpendWalletSelectionResult>(
  context: context,
  title: 'Masukkan saldo dompet',
  builder: (sheetContext) {
    final c = CashFlowColors.of(sheetContext);
    if (activeWallets.isEmpty) {
      return CashFlowEmptyState(
        title: 'Belum ada dompet aktif',
        message: 'Tambahkan dompet terlebih dahulu untuk mengatur batas harian. Isian formulir tetap disimpan.',
        actionLabel: 'Tambah dompet',
        onAction: () =>
            Navigator.of(sheetContext).pop(const SafeToSpendAddNewWallet()),
      );
    }

    final totalAllActive = MoneyMath.checkedSum([
      for (final item in activeWallets) item.balance,
    ]);
    final activeIdSet = {for (final item in activeWallets) item.wallet.id};
    var mode = currentMode;
    final selectedIds = <String>{
      for (final id in currentSelectedWalletIds)
        if (activeIdSet.contains(id)) id,
    };

    return StatefulBuilder(
      builder: (context, setModalState) {
        final isAllActive = mode == SafeToSpendSelectionModeValues.allActive;
        final canApply = isAllActive || selectedIds.isNotEmpty;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SurfaceGroup(
              children: [
                _AllActiveWalletRow(
                  totalBalance: totalAllActive,
                  walletCount: activeWallets.length,
                  selected: isAllActive,
                  colors: c,
                  onTap: () {
                    setModalState(() {
                      mode = SafeToSpendSelectionModeValues.allActive;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Atau pilih dompet tertentu',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 8),
            SurfaceGroup(
              children: [
                for (var i = 0; i < activeWallets.length; i++)
                  _SpecificWalletCheckRow(
                    item: activeWallets[i],
                    checked:
                        !isAllActive &&
                        selectedIds.contains(activeWallets[i].wallet.id),
                    divider: i < activeWallets.length - 1,
                    colors: c,
                    onTap: () {
                      setModalState(() {
                        final id = activeWallets[i].wallet.id;
                        if (isAllActive) {
                          mode = SafeToSpendSelectionModeValues.selected;
                          selectedIds
                            ..clear()
                            ..add(id);
                        } else if (selectedIds.contains(id)) {
                          selectedIds.remove(id);
                        } else {
                          selectedIds.add(id);
                        }
                      });
                    },
                  ),
              ],
            ),
            if (!canApply) ...[
              const SizedBox(height: 8),
              Text(
                'Pilih minimal satu dompet aktif.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.negativeInk),
              ),
            ],
            const SizedBox(height: 20),
            CashFlowButton(
              label: 'Terapkan',
              onPressed: canApply
                  ? () {
                      if (isAllActive) {
                        Navigator.of(sheetContext)
                            .pop(const SafeToSpendSelectAllActive());
                      } else {
                        final sorted = selectedIds.toList()..sort();
                        Navigator.of(sheetContext)
                            .pop(SafeToSpendSelectSpecific(sorted));
                      }
                    }
                  : null,
            ),
          ],
        );
      },
    );
  },
);

class _AllActiveWalletRow extends StatelessWidget {
  const _AllActiveWalletRow({
    required this.totalBalance,
    required this.walletCount,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  final int totalBalance;
  final int walletCount;
  final bool selected;
  final CashFlowColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: 'Semua dompet, $walletCount dompet aktif, ${rupiah(totalBalance)}',
    child: InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        constraints: const BoxConstraints(minHeight: CashFlowSize.touchTarget),
        child: Row(
          children: [
            CashFlowBadgeIcon(
              glyph: CashFlowGlyph.wallet,
              colorKey: ColorKeyValues.indigo,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Semua dompet',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: selected ? colors.brand : null),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    rupiah(totalBalance),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.mutedInk),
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

class _SpecificWalletCheckRow extends StatelessWidget {
  const _SpecificWalletCheckRow({
    required this.item,
    required this.checked,
    required this.divider,
    required this.colors,
    required this.onTap,
  });

  final WalletWithBalance item;
  final bool checked;
  final bool divider;
  final CashFlowColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final wallet = item.wallet;
    return Semantics(
      checked: checked,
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
                          ?.copyWith(color: checked ? colors.brand : null),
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
              Icon(
                checked
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                color: checked ? colors.brand : colors.mutedInk,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
