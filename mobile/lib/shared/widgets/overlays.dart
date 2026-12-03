import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';
import 'buttons.dart';

Future<T?> showCashFlowSheet<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  String? eyebrow,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  isScrollControlled: true,
  barrierLabel: 'Tutup lembar',
  sheetAnimationStyle: AnimationStyle(
    duration: CashFlowMotion.resolve(context, CashFlowMotion.sheetOpen),
    reverseDuration: CashFlowMotion.resolve(context, CashFlowMotion.sheetClose),
  ),
  builder: (context) =>
      CashFlowSheet(title: title, eyebrow: eyebrow, child: builder(context)),
);

class CashFlowSheet extends StatelessWidget {
  const CashFlowSheet({
    super.key,
    required this.title,
    required this.child,
    this.eyebrow,
  });
  final String title;
  final Widget child;
  final String? eyebrow;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 4,
                decoration: BoxDecoration(
                  color: CashFlowColors.of(context).border,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (eyebrow != null) ...[
                        Text(
                          eyebrow!,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: CashFlowColors.of(context).brand,
                              ),
                        ),
                        const SizedBox(height: 4),
                      ],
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
                IconButton(
                  tooltip: 'Tutup lembar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    ),
  );
}

Future<bool> showCashFlowConfirmation({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
}) async =>
    await showGeneralDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'Batalkan konfirmasi',
      barrierColor: Colors.black54,
      transitionDuration: CashFlowMotion.resolve(
        context,
        CashFlowMotion.dialog,
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (context, animation, secondaryAnimation) =>
          CashFlowConfirmationDialog(
            title: title,
            message: message,
            confirmLabel: confirmLabel,
            cancelLabel: cancelLabel,
          ),
    ) ??
    false;

class CashFlowConfirmationDialog extends StatelessWidget {
  const CashFlowConfirmationDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Batal',
  });
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: Text(message),
    scrollable: true,
    actions: [
      CashFlowButton(
        label: cancelLabel,
        kind: CashFlowButtonKind.secondary,
        expand: false,
        onPressed: () => Navigator.of(context).pop(false),
      ),
      CashFlowButton(
        label: confirmLabel,
        expand: false,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}
