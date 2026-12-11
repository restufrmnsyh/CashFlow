import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../domain/auth_validators.dart';

/// Shared scrollable scaffold for authentication screens matching the frozen
/// FigCraft authentication frames across 360/390 widths, 200% text scale,
/// keyboard insets, and light/dark themes.
class AuthScreenScaffold extends StatelessWidget {
  const AuthScreenScaffold({
    super.key,
    required this.child,
    this.onBack,
    this.bottomFooter,
  });

  final Widget child;
  final VoidCallback? onBack;
  final Widget? bottomFooter;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              CashFlowSpace.xl,
              CashFlowSpace.md,
              CashFlowSpace.xl,
              CashFlowSpace.xxl,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 36).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (onBack != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: CashFlowSize.touchTarget,
                            height: CashFlowSize.touchTarget,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                              tooltip: 'Kembali',
                              onPressed: onBack,
                              icon: const Icon(Icons.chevron_left, size: 28),
                            ),
                          ),
                        ),
                      if (onBack != null)
                        const SizedBox(height: CashFlowSpace.lg),
                      child,
                    ],
                  ),
                  if (bottomFooter != null) ...[
                    const SizedBox(height: CashFlowSpace.xxl),
                    bottomFooter!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline semantic error banner for auth forms. Uses liveRegion semantics and
/// never exposes raw SDK tokens or foreign identifiers.
class AuthInlineBanner extends StatelessWidget {
  const AuthInlineBanner({
    super.key,
    required this.message,
    this.isWarning = false,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final bool isWarning;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final bg = isWarning ? c.warningTint : c.expenseTint;
    final fg = isWarning ? c.warningInk : c.negativeInk;
    final icon = isWarning ? Icons.info_outline : Icons.error_outline;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(CashFlowSpace.md),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(CashFlowRadius.field),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: fg, size: 20),
                const SizedBox(width: CashFlowSpace.sm),
                Expanded(
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: fg),
                  ),
                ),
              ],
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: CashFlowSpace.sm),
              CashFlowButton(
                label: actionLabel!,
                kind: CashFlowButtonKind.text,
                expand: false,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Success confirmation header matching #1350, #1358, and #1366 frozen frames.
class AuthSuccessBadge extends StatelessWidget {
  const AuthSuccessBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: c.incomeTint,
          borderRadius: BorderRadius.circular(CashFlowRadius.field),
        ),
        child: Icon(Icons.check, color: c.positiveInk, size: 28),
      ),
    );
  }
}

/// Accessible 6-digit numeric OTP input supporting keyboard entry and pasting
/// formatted codes like `123 456` or `123-456`.
class AuthOtpInput extends StatelessWidget {
  const AuthOtpInput({
    super.key,
    required this.label,
    required this.controller,
    this.focusNode,
    this.validator,
    this.errorText,
    this.onChanged,
    this.enabled = true,
    this.textInputAction = TextInputAction.done,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) => CashFlowTextInput(
    label: label,
    hint: '6 digit',
    controller: controller,
    focusNode: focusNode,
    validator: validator ?? AuthValidators.validateOtp,
    errorText: errorText,
    onChanged: onChanged,
    enabled: enabled,
    sensitive: true,
    keyboardType: TextInputType.number,
    textInputAction: textInputAction,
    autofillHints: const [AutofillHints.oneTimeCode],
    inputFormatters: const [_SixDigitOtpFormatter()],
  );
}

final class _SixDigitOtpFormatter extends TextInputFormatter {
  const _SixDigitOtpFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > AuthValidators.otpLength
        ? digits.substring(0, AuthValidators.otpLength)
        : digits;
    return TextEditingValue(
      text: clipped,
      selection: TextSelection.collapsed(offset: clipped.length),
    );
  }
}

/// Modal logout confirmation sheet aligned with frozen frame #2392
/// (`Konfirmasi keluar`).
///
/// Clearly communicates pending local changes and guarantees that signing out
/// preserves the owner's local SQLite ledger and outbox intact on the device.
Future<bool> showCashFlowLogoutConfirmation({
  required BuildContext context,
  required int pendingSyncCount,
  required bool isDebugPreview,
}) async {
  final result = await showCashFlowSheet<bool>(
    context: context,
    title: 'Keluar dari CashFlow?',
    eyebrow: 'KONFIRMASI KELUAR',
    builder: (sheetContext) {
      final c = CashFlowColors.of(sheetContext);
      final textTheme = Theme.of(sheetContext).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isDebugPreview)
            Text(
              'Ini adalah sesi pratinjau lokal. Tidak ada akun cloud yang diubah.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            )
          else if (pendingSyncCount > 0) ...[
            Text(
              'Ada $pendingSyncCount perubahan yang tersimpan di perangkat dan belum tersinkron ke cloud.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: CashFlowSpace.md),
            Container(
              padding: const EdgeInsets.all(CashFlowSpace.md),
              decoration: BoxDecoration(
                color: c.warningTint,
                borderRadius: BorderRadius.circular(CashFlowRadius.field),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: c.warningInk, size: 20),
                  const SizedBox(width: CashFlowSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sinkronisasi belum selesai',
                          style: textTheme.labelMedium?.copyWith(
                            color: c.warningInk,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Data lokal dan antrean perubahan tetap tersimpan aman untuk akun ini dan dapat diakses kembali setelah Anda masuk ulang.',
                          style: textTheme.bodySmall?.copyWith(
                            color: c.warningInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else
            Text(
              'Sesi Anda akan ditutup di perangkat ini. Data keuangan lokal tetap tersimpan terisolasi untuk akun Anda.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
          const SizedBox(height: CashFlowSpace.xl),
          CashFlowButton(
            label: pendingSyncCount > 0 ? 'Tetap keluar' : 'Keluar',
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
          const SizedBox(height: CashFlowSpace.sm),
          CashFlowButton(
            label: 'Batal',
            kind: CashFlowButtonKind.text,
            onPressed: () => Navigator.of(sheetContext).pop(false),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
