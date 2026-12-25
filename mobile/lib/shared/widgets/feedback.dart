import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/database/owner_identity.dart';
import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';
import 'buttons.dart';

void showCashFlowFeedback(BuildContext context, String message) {
  final host = context.findAncestorStateOfType<_CashFlowFeedbackHostState>();
  assert(host != null, 'CashFlowFeedbackHost is required above the navigator.');
  host?._show(message);
}

void dismissCashFlowFeedback(BuildContext context) {
  context.findAncestorStateOfType<_CashFlowFeedbackHostState>()?._dismiss();
}

/// Keeps one accessible floating SnackBar message across route transitions
/// without shifting page layout or blocking navigation/CTA controls.
class CashFlowFeedbackHost extends StatefulWidget {
  const CashFlowFeedbackHost({
    super.key,
    required this.owner,
    required this.child,
  });

  final OwnerIdentity? owner;
  final Widget child;

  @override
  State<CashFlowFeedbackHost> createState() => _CashFlowFeedbackHostState();
}

class _CashFlowFeedbackHostState extends State<CashFlowFeedbackHost> {
  static const Duration _autoDismissDuration = Duration(seconds: 3);

  String? _message;
  int _generation = 0;
  Timer? _dismissTimer;

  @override
  void didUpdateWidget(CashFlowFeedbackHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.owner != widget.owner) {
      _dismissTimer?.cancel();
      _dismissTimer = null;
      _message = null;
    }
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    super.dispose();
  }

  void _show(String message) {
    _dismissTimer?.cancel();
    setState(() {
      _generation++;
      _message = message;
    });
    _dismissTimer = Timer(_autoDismissDuration, _dismiss);
  }

  void _dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    if (!mounted || _message == null) return;
    setState(() => _message = null);
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    final colors = CashFlowColors.of(context);
    final theme = Theme.of(context);
    final snackTheme = theme.snackBarTheme;
    final isDark = theme.brightness == Brightness.dark;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final padding = MediaQuery.paddingOf(context);
    final keyboardOpen = viewInsetsBottom > 0;

    final backgroundColor =
        snackTheme.backgroundColor ??
        (isDark ? const Color(0xFF252A3F) : colors.surface);
    final contentStyle =
        snackTheme.contentTextStyle ??
        CashFlowTypography.body.copyWith(color: colors.ink);
    final actionColor = snackTheme.actionTextColor ?? colors.brand;
    final shape =
        snackTheme.shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.border),
        );
    final elevation = snackTheme.elevation ?? (isDark ? 4.0 : 3.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        // A pushed route's modal barrier must only block route semantics.
        Semantics(
          key: const ValueKey('feedback-route-content'),
          container: true,
          explicitChildNodes: true,
          child: widget.child,
        ),
        if (message != null)
          Positioned(
            left: CashFlowSpace.lg,
            right: CashFlowSpace.lg,
            top: keyboardOpen ? padding.top + kToolbarHeight + 8 : null,
            bottom: keyboardOpen ? null : padding.bottom + 88,
            child: Dismissible(
              key: ValueKey('cashflow-floating-snackbar-$_generation'),
              direction: DismissDirection.horizontal,
              onDismissed: (_) => _dismiss(),
              child: Material(
                color: backgroundColor,
                elevation: elevation,
                shadowColor: Colors.black.withValues(
                  alpha: isDark ? 0.45 : 0.16,
                ),
                shape: shape,
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    CashFlowSpace.lg,
                    CashFlowSpace.xs,
                    CashFlowSpace.sm,
                    CashFlowSpace.xs,
                  ),
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    onDismiss: _dismiss,
                    child: Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(message, style: contentStyle),
                          ),
                        ),
                        const SizedBox(width: CashFlowSpace.sm),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: actionColor,
                            padding: const EdgeInsets.symmetric(
                              horizontal: CashFlowSpace.md,
                            ),
                            minimumSize: const Size(
                              CashFlowSize.touchTarget,
                              CashFlowSize.touchTarget,
                            ),
                          ),
                          onPressed: _dismiss,
                          child: const Text('Tutup'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class CashFlowEmptyState extends StatelessWidget {
  const CashFlowEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: CashFlowSpace.xxl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          message,
          style: TextStyle(color: CashFlowColors.of(context).mutedInk),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 20),
          CashFlowButton(
            label: actionLabel!,
            onPressed: onAction,
            kind: CashFlowButtonKind.secondary,
          ),
        ],
      ],
    ),
  );
}

class CashFlowLoadingState extends StatelessWidget {
  const CashFlowLoadingState({super.key, this.label = 'Memuat…'});
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: label,
    child: ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (CashFlowMotion.reduced(context))
              const Icon(Icons.hourglass_empty)
            else
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            const SizedBox(height: 16),
            Text(label),
          ],
        ),
      ),
    ),
  );
}

class CashFlowErrorState extends StatelessWidget {
  const CashFlowErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: CashFlowEmptyState(
      title: 'Belum dapat memuat',
      message: message,
      actionLabel: 'Coba lagi',
      onAction: onRetry,
    ),
  );
}

class CashFlowOfflineBanner extends StatelessWidget {
  const CashFlowOfflineBanner({
    super.key,
    this.message = 'Tidak ada koneksi internet.',
  });
  final String message;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.warningTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.wifi_off_outlined, color: c.warningInk, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: c.warningInk)),
            ),
          ],
        ),
      ),
    );
  }
}

class CashFlowValidationBanner extends StatelessWidget {
  const CashFlowValidationBanner({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.expenseTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: c.negativeInk, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: c.negativeInk)),
            ),
          ],
        ),
      ),
    );
  }
}
