import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/foundations.dart';
import '../shared/widgets/bottom_navigation.dart';
import '../shared/widgets/quick_add.dart';

class CashFlowNavigationShell extends StatefulWidget {
  const CashFlowNavigationShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;
  @override
  State<CashFlowNavigationShell> createState() =>
      _CashFlowNavigationShellState();
}

class _CashFlowNavigationShellState extends State<CashFlowNavigationShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: CashFlowMotion.tab,
    value: 1,
  );
  late int _index = widget.navigationShell.currentIndex;
  bool _sheetOpen = false;
  @override
  void didUpdateWidget(covariant CashFlowNavigationShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index != widget.navigationShell.currentIndex) {
      _index = widget.navigationShell.currentIndex;
      if (CashFlowMotion.reduced(context)) {
        _fade.value = 1;
      } else {
        _fade.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    final origin = QuickAddOrigin.values[widget.navigationShell.currentIndex];
    try {
      final action = await showQuickAdd(context);
      if (mounted && action != null) {
        await Future<void>.delayed(
          CashFlowMotion.resolve(context, CashFlowMotion.sheetClose),
        );
        if (!mounted) return;
        context.push(switch (action) {
          QuickAddAction.transfer => '/transfers/new',
          QuickAddAction.scanReceipt => '/receipt-scan',
          QuickAddAction.expense => '/transactions/new?kind=expense',
          QuickAddAction.income => '/transactions/new?kind=income',
        }, extra: origin);
      }
    } finally {
      _sheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FadeTransition(
      opacity: _fade.drive(CurveTween(curve: Curves.easeOut)),
      child: widget.navigationShell,
    ),
    bottomNavigationBar: CashFlowBottomNavigation(
      branchIndex: widget.navigationShell.currentIndex,
      onBranchSelected: (index) => widget.navigationShell.goBranch(
        index,
        initialLocation: index == widget.navigationShell.currentIndex,
      ),
      onAdd: _add,
    ),
  );
}
