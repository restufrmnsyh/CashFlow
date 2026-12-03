import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';
import 'cashflow_icon.dart';

class CashFlowBottomNavigation extends StatelessWidget {
  const CashFlowBottomNavigation({
    super.key,
    required this.branchIndex,
    required this.onBranchSelected,
    required this.onAdd,
  });
  final int branchIndex;
  final ValueChanged<int> onBranchSelected;
  final VoidCallback onAdd;
  static const labels = ['Beranda', 'Anggaran', 'Tambah', 'Aktivitas', 'Akun'];
  static const visualToBranch = <int?>[0, 1, null, 2, 3];
  static const _icons = [
    CashFlowGlyph.home,
    CashFlowGlyph.budget,
    CashFlowGlyph.plus,
    CashFlowGlyph.activity,
    CashFlowGlyph.settings,
  ];

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Material(
      color: c.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(5, (i) {
              final selected = visualToBranch[i] == branchIndex;
              final add = i == 2;
              return Expanded(
                child: Semantics(
                  label: labels[i],
                  button: true,
                  onTap: add
                      ? onAdd
                      : () => onBranchSelected(visualToBranch[i]!),
                  selected: add ? null : selected,
                  excludeSemantics: true,
                  child: InkWell(
                    key: ValueKey('nav-$i'),
                    onTap: add
                        ? onAdd
                        : () => onBranchSelected(visualToBranch[i]!),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: CashFlowSize.navigation,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 2,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 44,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: add
                                    ? c.action
                                    : selected
                                    ? c.brandTint
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: CashFlowIcon(
                                _icons[i],
                                size: 24,
                                color: add
                                    ? c.onAction
                                    : selected
                                    ? c.brand
                                    : c.mutedInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              labels[i],
                              textAlign: TextAlign.center,
                              style: CashFlowTypography.micro.copyWith(
                                color: selected || add ? c.brand : c.mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
