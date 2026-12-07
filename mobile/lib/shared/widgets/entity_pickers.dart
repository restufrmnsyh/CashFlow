import 'package:material_ui/material_ui.dart';

import '../../core/errors/financial_failure.dart';
import '../../core/utils/rupiah.dart';
import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';
import '../models/visual_catalog.dart';
import 'buttons.dart';
import 'cashflow_icon.dart';
import 'overlays.dart';
import 'screen_layout.dart';

/// Grouped row card matching frozen wallet/category/transaction form selectors.
class CashFlowFormOptionRow extends StatelessWidget {
  const CashFlowFormOptionRow({
    super.key,
    required this.label,
    required this.value,
    this.onPressed,
    this.divider = true,
    this.subtitle,
    this.leading,
  });

  final String label;
  final String value;
  final VoidCallback? onPressed;
  final bool divider;
  final String? subtitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final enabled = onPressed != null;
    final valueWidget = Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: enabled ? c.mutedInk : c.secondary),
    );
    return Semantics(
      label: '$label, $value',
      button: enabled,
      enabled: enabled,
      onTap: onPressed,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 14),
          constraints: const BoxConstraints(
            minHeight: CashFlowSize.touchTarget,
          ),
          decoration: BoxDecoration(
            border: divider
                ? Border(bottom: BorderSide(color: c.border))
                : null,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.bodyMedium),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.mutedInk),
                      ),
                    ],
                    if (large) ...[const SizedBox(height: 6), valueWidget],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 12), valueWidget],
              if (enabled) ...[
                const SizedBox(width: 8),
                CashFlowIcon(
                  CashFlowGlyph.chevron,
                  color: c.mutedInk,
                  size: 16,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only key-value row matching frozen detail cards (`2082`).
class CashFlowDetailInfoRow extends StatelessWidget {
  const CashFlowDetailInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.divider = true,
  });

  final String label;
  final String value;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final valueText = Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: c.mutedInk),
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: c.border)) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyMedium),
                if (large) ...[const SizedBox(height: 4), valueText],
              ],
            ),
          ),
          if (!large) ...[const SizedBox(width: 12), valueText],
        ],
      ),
    );
  }
}

/// Reusable warning or error callout banner for forms and protected rules.
class CashFlowInlineNotice extends StatelessWidget {
  const CashFlowInlineNotice({
    super.key,
    required this.message,
    this.isError = false,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final bg = isError ? c.expenseTint : c.warningTint;
    final fg = isError ? c.negativeInk : c.warningInk;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CashFlowIcon(
                  isError ? CashFlowGlyph.warning : CashFlowGlyph.info,
                  color: fg,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: fg),
                  ),
                ),
              ],
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: fg),
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Reusable neutral unavailable view for invalid, missing, or foreign-owner IDs.
class CashFlowUnavailableView extends StatelessWidget {
  const CashFlowUnavailableView({
    super.key,
    required this.title,
    required this.message,
    required this.onBack,
  });

  final String title;
  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.mutedInk),
          ),
          const SizedBox(height: 24),
          CashFlowButton(label: 'Kembali', onPressed: onBack),
        ],
      ),
    );
  }
}

/// Modal sheet for choosing wallet type (`2415-jenis-dompet.png`).
Future<String?> showWalletTypePicker({
  required BuildContext context,
  required String currentType,
}) => _showOptionPickerSheet(
  context: context,
  title: 'Jenis dompet',
  options: kWalletTypeOptions,
  selectedValue: currentType,
  leadingBuilder: (context, option) => Icon(
    Icons.grid_view_outlined,
    color: CashFlowColors.of(context).brand,
    size: 22,
  ),
);

/// Modal sheet for choosing canonical wallet icon (`2416-pilih-ikon.png`).
Future<String?> showWalletIconPicker({
  required BuildContext context,
  required String currentIconKey,
  required String colorKey,
}) => _showOptionPickerSheet(
  context: context,
  title: 'Pilih ikon',
  options: kWalletIconOptions,
  selectedValue: currentIconKey,
  leadingBuilder: (context, option) {
    final (ink, _) = resolveSemanticColorPair(
      CashFlowColors.of(context),
      colorKey,
    );
    return CashFlowIcon(option.glyph!, color: ink, size: 22);
  },
);

/// Modal sheet for choosing category kind (`2422-jenis-kategori.png`).
Future<String?> showCategoryKindPicker({
  required BuildContext context,
  required String currentKind,
}) => _showOptionPickerSheet(
  context: context,
  title: 'Jenis kategori',
  options: kCategoryKindOptions,
  selectedValue: currentKind,
  leadingBuilder: (context, option) => Icon(
    Icons.grid_view_outlined,
    color: CashFlowColors.of(context).brand,
    size: 22,
  ),
);

/// Modal sheet for choosing canonical category icon (`2416-pilih-ikon.png`).
Future<String?> showCategoryIconPicker({
  required BuildContext context,
  required String currentIconKey,
  required String colorKey,
}) => _showOptionPickerSheet(
  context: context,
  title: 'Pilih ikon',
  options: kCategoryIconOptions,
  selectedValue: currentIconKey,
  leadingBuilder: (context, option) {
    final (ink, _) = resolveSemanticColorPair(
      CashFlowColors.of(context),
      colorKey,
    );
    return CashFlowIcon(option.glyph!, color: ink, size: 22);
  },
);

/// Modal sheet for choosing canonical semantic color (`2417-pilih-warna.png`).
Future<String?> showColorKeyPicker({
  required BuildContext context,
  required String currentColorKey,
}) => _showOptionPickerSheet(
  context: context,
  title: 'Pilih warna',
  options: kColorKeyOptions,
  selectedValue: currentColorKey,
  leadingBuilder: (context, option) {
    final (ink, _) = resolveSemanticColorPair(
      CashFlowColors.of(context),
      option.value,
    );
    return Icon(Icons.grid_view_outlined, color: ink, size: 22);
  },
);

/// Modal sheet matching `2427-buang-perubahan.png` for dirty-form Back/Cancel.
Future<bool> showDiscardDraftSheet(BuildContext context) async =>
    await showCashFlowSheet<bool>(
      context: context,
      title: 'Buang perubahan?',
      builder: (sheetContext) {
        final c = CashFlowColors.of(sheetContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Perubahan pada formulir ini belum disimpan.',
              style: Theme.of(sheetContext).textTheme.bodyMedium
                  ?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 20),
            CashFlowButton(
              label: 'Lanjut mengisi',
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
            const SizedBox(height: 8),
            CashFlowButton(
              label: 'Buang perubahan',
              kind: CashFlowButtonKind.text,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        );
      },
    ) ??
    false;

/// Archive confirmation sheet matching `2098-arsipkan-dompet.png` & `2294-arsipkan-kategori.png`.
Future<bool> showArchiveConfirmationSheet({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  Widget? preview,
}) async =>
    await showCashFlowSheet<bool>(
      context: context,
      title: title,
      builder: (sheetContext) {
        final c = CashFlowColors.of(sheetContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.warningTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CashFlowIcon(
                  CashFlowGlyph.info,
                  color: c.warningInk,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: Theme.of(sheetContext).textTheme.bodyMedium
                  ?.copyWith(color: c.mutedInk),
            ),
            if (preview != null) ...[const SizedBox(height: 20), preview],
            const SizedBox(height: 24),
            CashFlowButton(
              label: 'Batal',
              kind: CashFlowButtonKind.secondary,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
            const SizedBox(height: 12),
            CashFlowButton(
              label: confirmLabel,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        );
      },
    ) ??
    false;

/// Confirmation sheet matching `2147-konfirmasi-saldo-negatif.png`.
///
/// Runs one financial command, asking again only when the repository returns
/// a new snapshot. Each attempt requires a new explicit tap and the same owner.
Future<T?> saveWithNegativeBalanceConsent<T>({
  required BuildContext context,
  required bool Function() isOwnerActive,
  required Future<T> Function(NegativeBalanceConsent?) submit,
  required ValueChanged<bool> onAwaitingConsent,
  required String message,
  String cancelLabel = 'Kembali mengedit',
  String confirmLabel = 'Setujui saldo negatif',
}) async {
  NegativeBalanceConsent? consent;
  while (context.mounted && isOwnerActive()) {
    try {
      final result = await submit(consent);
      return context.mounted && isOwnerActive() ? result : null;
    } on NegativeBalanceConfirmationRequiredFailure catch (failure) {
      if (!context.mounted || !isOwnerActive()) return null;
      onAwaitingConsent(true);
      try {
        final confirmed = await showNegativeBalanceConfirmationSheet(
          context: context,
          message: consent == null
              ? message
              : 'Kondisi saldo berubah. Periksa dan setujui proyeksi terbaru.',
          projections: failure.consent.projections,
          cancelLabel: cancelLabel,
          confirmLabel: confirmLabel,
        );
        if (!confirmed) return null;
        consent = failure.consent;
      } finally {
        if (context.mounted) onAwaitingConsent(false);
      }
    }
  }
  return null;
}

Future<bool> showNegativeBalanceConfirmationSheet({
  required BuildContext context,
  required String message,
  required List<NegativeBalanceProjection> projections,
  required String cancelLabel,
  required String confirmLabel,
}) async =>
    await showCashFlowSheet<bool>(
      context: context,
      title: 'Saldo akan menjadi negatif',
      eyebrow: 'SALDO TIDAK MENCUKUPI',
      builder: (sheetContext) {
        final c = CashFlowColors.of(sheetContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              style: Theme.of(sheetContext).textTheme.bodyMedium
                  ?.copyWith(color: c.mutedInk),
            ),
            for (final projection in projections) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: c.expenseTint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Proyeksi saldo ${projection.walletName}',
                      style: Theme.of(sheetContext).textTheme.labelMedium
                          ?.copyWith(color: c.negativeInk),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      rupiah(projection.projectedBalance),
                      style: Theme.of(sheetContext).textTheme.displayLarge
                          ?.copyWith(color: c.negativeInk),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Saldo tersedia: ${rupiah(projection.currentBalance)}',
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            CashFlowButton(
              label: cancelLabel,
              kind: CashFlowButtonKind.secondary,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
            const SizedBox(height: 12),
            CashFlowButton(
              label: confirmLabel,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        );
      },
    ) ??
    false;

/// Confirmation sheet matching `2041-hapus-transaksi.png`.
Future<bool> showDeleteTransactionConfirmationSheet({
  required BuildContext context,
  required String amountFormatted,
  required bool isIncome,
}) async =>
    await showCashFlowSheet<bool>(
      context: context,
      title: 'Hapus transaksi ini?',
      builder: (sheetContext) {
        final c = CashFlowColors.of(sheetContext);
        final cardBg = isIncome ? c.incomeTint : c.expenseTint;
        final cardInk = isIncome ? c.positiveInk : c.negativeInk;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.expenseTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CashFlowIcon(
                  CashFlowGlyph.warning,
                  color: c.negativeInk,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Transaksi akan dihapus dari riwayat. Saldo dompet dan ringkasan periode ikut disesuaikan.',
              style: Theme.of(sheetContext).textTheme.bodyMedium
                  ?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nilai transaksi',
                    style: Theme.of(sheetContext).textTheme.labelMedium
                        ?.copyWith(color: cardInk),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    amountFormatted,
                    style: Theme.of(sheetContext).textTheme.displayLarge
                        ?.copyWith(color: cardInk),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            CashFlowButton(
              label: 'Batal',
              kind: CashFlowButtonKind.secondary,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
            const SizedBox(height: 12),
            CashFlowButton(
              label: 'Hapus transaksi',
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        );
      },
    ) ??
    false;

Future<String?> _showOptionPickerSheet({
  required BuildContext context,
  required String title,
  required List<VisualOption<String>> options,
  required String selectedValue,
  required Widget Function(BuildContext context, VisualOption<String> option)
  leadingBuilder,
}) => showCashFlowSheet<String>(
  context: context,
  title: title,
  builder: (sheetContext) {
    final c = CashFlowColors.of(sheetContext);
    return SurfaceGroup(
      children: [
        for (var i = 0; i < options.length; i++)
          _OptionSheetTile(
            option: options[i],
            selected: options[i].value == selectedValue,
            divider: i != options.length - 1,
            leading: leadingBuilder(sheetContext, options[i]),
            accentColor: c.brand,
            mutedColor: c.mutedInk,
            borderColor: c.border,
            onTap: () => Navigator.of(sheetContext).pop(options[i].value),
          ),
      ],
    );
  },
);

class _OptionSheetTile extends StatelessWidget {
  const _OptionSheetTile({
    required this.option,
    required this.selected,
    required this.divider,
    required this.leading,
    required this.accentColor,
    required this.mutedColor,
    required this.borderColor,
    required this.onTap,
  });

  final VisualOption<String> option;
  final bool selected;
  final bool divider;
  final Widget leading;
  final Color accentColor;
  final Color mutedColor;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: option.label,
    child: InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        constraints: const BoxConstraints(minHeight: CashFlowSize.touchTarget),
        decoration: BoxDecoration(
          border: divider
              ? Border(bottom: BorderSide(color: borderColor))
              : null,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                option.label,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: selected ? accentColor : null),
              ),
            ),
            const SizedBox(width: 8),
            if (selected)
              CashFlowIcon(CashFlowGlyph.check, color: accentColor, size: 18)
            else
              CashFlowIcon(CashFlowGlyph.chevron, color: mutedColor, size: 16),
          ],
        ),
      ),
    ),
  );
}
