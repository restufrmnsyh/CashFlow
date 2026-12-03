import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';

class MainScreenBody extends StatelessWidget {
  const MainScreenBody({
    super.key,
    required this.storageKey,
    required this.children,
  });
  final String storageKey;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: ListView(
      key: PageStorageKey(storageKey),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: children,
    ),
  );
}

class ScreenHeading extends StatelessWidget {
  const ScreenHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    this.trailing,
  });
  final String eyebrow;
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: CashFlowColors.of(context).brand),
              ),
              const SizedBox(height: 4),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.caption,
  });
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? caption;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
      if (actionLabel != null)
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 8),
            textStyle: Theme.of(context).textTheme.labelMedium,
          ),
          onPressed: onAction,
          child: Text(actionLabel!),
        ),
      if (caption != null)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Text(
            caption!,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: CashFlowColors.of(context).brand),
          ),
        ),
    ],
  );
}

class SurfaceGroup extends StatelessWidget {
  const SurfaceGroup({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Material(
    color: CashFlowColors.of(context).surface,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}
