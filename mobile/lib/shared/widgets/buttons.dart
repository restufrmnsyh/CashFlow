import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';

enum CashFlowButtonKind { primary, secondary, text }

class CashFlowButton extends StatelessWidget {
  const CashFlowButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = CashFlowButtonKind.primary,
    this.loading = false,
    this.expand = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final CashFlowButtonKind kind;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final child = loading
        ? Semantics(
            liveRegion: true,
            label: '$label, sedang diproses',
            child: ExcludeSemantics(
              child: SizedBox.square(
                dimension: 20,
                child: CashFlowMotion.reduced(context)
                    ? const Icon(Icons.hourglass_empty, size: 20)
                    : const CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        : Text(label, textAlign: TextAlign.center);
    final action = loading ? null : onPressed;
    final button = switch (kind) {
      CashFlowButtonKind.primary => FilledButton(
        onPressed: action,
        child: child,
      ),
      CashFlowButtonKind.secondary => FilledButton(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(c.brandTint),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? c.mutedInk : c.brand,
          ),
        ),
        onPressed: action,
        child: child,
      ),
      CashFlowButtonKind.text => TextButton(onPressed: action, child: child),
    };
    return SizedBox(width: expand ? double.infinity : null, child: button);
  }
}
