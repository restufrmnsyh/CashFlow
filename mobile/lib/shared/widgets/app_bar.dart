import 'package:material_ui/material_ui.dart';

class CashFlowAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CashFlowAppBar({
    super.key,
    required this.title,
    this.onBack,
    this.actions,
  });
  final String title;
  final VoidCallback? onBack;
  final List<Widget>? actions;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) => AppBar(
    title: Text(title),
    automaticallyImplyLeading: false,
    leading: onBack == null
        ? null
        : IconButton(
            tooltip: 'Kembali',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
    actions: actions,
  );
}
