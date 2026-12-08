import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/database/owner_identity.dart';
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
  SafeToSpendSelectSpecific(Iterable<String> ids)
    : walletIds = List.unmodifiable(ids.toSet().toList()..sort());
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
  required OwnerIdentity owner,
  required List<WalletWithBalance> activeWallets,
  required String currentMode,
  required List<String> currentSelectedWalletIds,
}) => showCashFlowSheet<SafeToSpendWalletSelectionResult>(
  context: context,
  title: 'Masukkan saldo dompet',
  builder: (context) => _WalletSelection(
    owner: owner,
    wallets: activeWallets
        .where((item) => item.wallet.userId == owner.userId)
        .toList(growable: false),
    initialMode: currentMode,
    initialSelectedIds: currentSelectedWalletIds,
  ),
);

class _WalletSelection extends ConsumerStatefulWidget {
  const _WalletSelection({
    required this.owner,
    required this.wallets,
    required this.initialMode,
    required this.initialSelectedIds,
  });

  final OwnerIdentity owner;
  final List<WalletWithBalance> wallets;
  final String initialMode;
  final List<String> initialSelectedIds;

  @override
  ConsumerState<_WalletSelection> createState() => _WalletSelectionState();
}

class _WalletSelectionState extends ConsumerState<_WalletSelection> {
  late String _mode;
  late final Set<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final activeIds = {for (final item in widget.wallets) item.wallet.id};
    _selectedIds = widget.initialSelectedIds.where(activeIds.contains).toSet();
  }

  bool get _allActive => _mode == SafeToSpendSelectionModeValues.allActive;

  void _toggleWallet(String id) {
    setState(() {
      if (_allActive) {
        _mode = SafeToSpendSelectionModeValues.selected;
        _selectedIds.clear();
      }
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _apply() {
    final result = _allActive
        ? const SafeToSpendSelectAllActive()
        : SafeToSpendSelectSpecific(_selectedIds);
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(activeOwnerIdentityProvider) != widget.owner) {
      // Dismiss the old owner's sheet without invoking Apply on another route.
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && route != null && route.isActive) {
          route.navigator?.removeRoute(route);
        }
      });
      return const SizedBox.shrink();
    }

    final wallets = widget.wallets;
    if (wallets.isEmpty) {
      return CashFlowEmptyState(
        title: 'Belum ada dompet aktif',
        message: 'Tambahkan dompet terlebih dahulu untuk mengatur batas harian. Isian formulir tetap disimpan.',
        actionLabel: 'Tambah dompet',
        onAction: () =>
            Navigator.of(context).pop(const SafeToSpendAddNewWallet()),
      );
    }

    final c = CashFlowColors.of(context);
    final canApply = _allActive || _selectedIds.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceGroup(
          children: [
            _AllActiveWalletRow(
              totalBalance: MoneyMath.checkedSum(
                wallets.map((item) => item.balance),
              ),
              walletCount: wallets.length,
              selected: _allActive,
              colors: c,
              onTap: () => setState(() {
                _mode = SafeToSpendSelectionModeValues.allActive;
                _selectedIds.clear();
              }),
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
            for (var i = 0; i < wallets.length; i++)
              _SpecificWalletCheckRow(
                item: wallets[i],
                checked:
                    !_allActive && _selectedIds.contains(wallets[i].wallet.id),
                divider: i < wallets.length - 1,
                colors: c,
                onTap: () => _toggleWallet(wallets[i].wallet.id),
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
        CashFlowButton(label: 'Terapkan', onPressed: canApply ? _apply : null),
      ],
    );
  }
}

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
