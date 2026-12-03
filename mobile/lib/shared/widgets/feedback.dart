import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';
import 'buttons.dart';

void showCashFlowSnackbar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: 'Tutup',
          onPressed: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
        ),
      ),
    );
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
