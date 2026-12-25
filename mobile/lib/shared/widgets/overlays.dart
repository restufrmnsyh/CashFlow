import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';
import 'feedback.dart';

Future<T?> showCashFlowSheet<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  String? eyebrow,
}) {
  dismissCashFlowFeedback(context);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    barrierLabel: 'Tutup lembar',
    sheetAnimationStyle: AnimationStyle(
      duration: CashFlowMotion.resolve(context, CashFlowMotion.sheetOpen),
      reverseDuration: CashFlowMotion.resolve(
        context,
        CashFlowMotion.sheetClose,
      ),
    ),
    builder: (context) =>
        CashFlowSheet(title: title, eyebrow: eyebrow, child: builder(context)),
  );
}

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
  bool isDestructive = false,
}) async {
  dismissCashFlowFeedback(context);
  return await showGeneralDialog<bool>(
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
              isDestructive: isDestructive,
            ),
      ) ??
      false;
}

class CashFlowConfirmationDialog extends StatelessWidget {
  const CashFlowConfirmationDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Batal',
    this.isDestructive = false,
  });
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    final longLabels = cancelLabel.length + confirmLabel.length > 22;

    Widget buildCancelButton({required bool fullWidth}) {
      final button = TextButton(
        style: TextButton.styleFrom(
          foregroundColor: c.mutedInk,
          minimumSize: const Size(
            CashFlowSize.touchTarget,
            CashFlowSize.touchTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(cancelLabel, textAlign: TextAlign.center, softWrap: true),
      );
      return fullWidth
          ? SizedBox(width: double.infinity, child: button)
          : button;
    }

    Widget buildConfirmButton({required bool fullWidth}) {
      final button = FilledButton(
        style: isDestructive
            ? FilledButton.styleFrom(
                backgroundColor: c.negativeInk,
                foregroundColor: c.surface,
                minimumSize: const Size(
                  CashFlowSize.touchTarget,
                  CashFlowSize.touchTarget,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              )
            : FilledButton.styleFrom(
                minimumSize: const Size(
                  CashFlowSize.touchTarget,
                  CashFlowSize.touchTarget,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(confirmLabel, textAlign: TextAlign.center, softWrap: true),
      );
      return fullWidth
          ? SizedBox(width: double.infinity, child: button)
          : button;
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final stackVertically = largeText || longLabels || screenWidth < 380;

    return AlertDialog(
      title: Text(title),
      content: Text(message),
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        if (stackVertically)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildConfirmButton(fullWidth: true),
              const SizedBox(height: 10),
              buildCancelButton(fullWidth: true),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(child: buildCancelButton(fullWidth: false)),
              const SizedBox(width: 12),
              Flexible(child: buildConfirmButton(fullWidth: false)),
            ],
          ),
      ],
    );
  }
}
