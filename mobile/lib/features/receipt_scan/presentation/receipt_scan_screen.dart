import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/quick_add.dart';
import '../application/receipt_scan_controller.dart';
import '../domain/receipt_scan_models.dart';

/// On-device receipt & QRIS payment proof scanner screen.
///
/// Parses scanned text locally (integer IDR, date, merchant, fee, and
/// history-aware category suggestion) and pre-fills the standard CashFlow
/// transaction or transfer form so every financial commit stays atomic and
/// user-confirmed.
class ReceiptScanScreen extends ConsumerStatefulWidget {
  const ReceiptScanScreen({
    super.key,
    this.origin,
    this.initialOcrResult,
    this.autoLaunchCamera = false,
  });

  final QuickAddOrigin? origin;
  final ReceiptOcrResult? initialOcrResult;
  final bool autoLaunchCamera;

  @override
  ConsumerState<ReceiptScanScreen> createState() => _ReceiptScanScreenState();
}

class _ReceiptScanScreenState extends ConsumerState<ReceiptScanScreen> {
  bool _awaitingAutoLaunch = false;

  @override
  void initState() {
    super.initState();
    _awaitingAutoLaunch =
        widget.autoLaunchCamera && widget.initialOcrResult == null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final incoming =
          widget.initialOcrResult ??
          ref.read(pendingSharedReceiptProvider.notifier).takePending();
      if (incoming != null) {
        if (_awaitingAutoLaunch) {
          setState(() => _awaitingAutoLaunch = false);
        }
        await ref
            .read(receiptScanControllerProvider.notifier)
            .processOcrResult(incoming);
        return;
      }
      if (widget.autoLaunchCamera) {
        final cancelled = await ref
            .read(receiptScanControllerProvider.notifier)
            .scanFromCamera();
        if (!mounted) return;
        if (cancelled) {
          _exitScreen();
        } else if (_awaitingAutoLaunch) {
          setState(() => _awaitingAutoLaunch = false);
        }
      }
    });
  }

  void _exitScreen() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(widget.origin?.path ?? '/home');
    }
  }

  void _openPrefilledForm() {
    final controller = ref.read(receiptScanControllerProvider.notifier);
    final draft = ref.read(receiptScanControllerProvider).draft;
    if (draft == null) return;

    if (draft.kind == ReceiptDetectedKind.transfer) {
      final prefill = controller.buildTransferPrefill(widget.origin);
      context.pushReplacement('/transfers/new', extra: prefill);
      return;
    }

    final prefill = controller.buildTransactionPrefill(widget.origin);
    context.pushReplacement(
      '/transactions/new?kind=${draft.kind.wireValue}',
      extra: prefill,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receiptScanControllerProvider);
    final c = CashFlowColors.of(context);

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: CashFlowAppBar(title: 'Pindai bukti bayar', onBack: _exitScreen),
      body: SafeArea(
        child: switch (state.status) {
          ReceiptScanStatus.idle when _awaitingAutoLaunch =>
            const _ScanningBody(),
          ReceiptScanStatus.idle => _CapturePickerBody(
            onCamera: ref
                .read(receiptScanControllerProvider.notifier)
                .scanFromCamera,
            onGallery: ref
                .read(receiptScanControllerProvider.notifier)
                .scanFromGallery,
          ),
          ReceiptScanStatus.scanning => const _ScanningBody(),
          ReceiptScanStatus.empty || ReceiptScanStatus.error => _ErrorBody(
            message: state.errorMessage ?? 'Bukti bayar belum terbaca. Coba pindai ulang dengan gambar yang lebih jelas.',
            onCamera: ref
                .read(receiptScanControllerProvider.notifier)
                .scanFromCamera,
            onGallery: ref
                .read(receiptScanControllerProvider.notifier)
                .scanFromGallery,
            onManual: () => context.pushReplacement(
              '/transactions/new?kind=expense',
              extra: widget.origin,
            ),
          ),
          ReceiptScanStatus.ready => _ReviewResultBody(
            draft: state.draft!,
            showRawText: state.showRawText,
            onSelectKind: ref
                .read(receiptScanControllerProvider.notifier)
                .overrideKind,
            onToggleRawText: ref
                .read(receiptScanControllerProvider.notifier)
                .toggleRawText,
            onContinue: _openPrefilledForm,
            onRescan: () => ref
                .read(receiptScanControllerProvider.notifier)
                .scanFromCamera(),
          ),
        },
      ),
    );
  }
}

class _CapturePickerBody extends StatelessWidget {
  const _CapturePickerBody({required this.onCamera, required this.onGallery});

  final VoidCallback onCamera;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        CashFlowSpace.inset,
        CashFlowSpace.lg,
        CashFlowSpace.inset,
        CashFlowSpace.xxl,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(CashFlowSpace.lg),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(CashFlowRadius.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Isi transaksi otomatis dari struk',
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: CashFlowSpace.xs),
              Text(
                'Foto struk belanja atau pilih screenshot QRIS/m-Banking. CashFlow akan membaca nominal, tanggal, catatan, serta menebak kategori otomatis sebelum Anda simpan.',
                style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
              ),
            ],
          ),
        ),
        const SizedBox(height: CashFlowSpace.lg),
        _CaptureSourceTile(
          icon: Icons.photo_camera_outlined,
          title: 'Ambil foto struk',
          subtitle: 'Gunakan kamera untuk memindai struk kertas',
          tint: c.brandTint,
          iconColor: c.brand,
          onTap: onCamera,
        ),
        const SizedBox(height: CashFlowSpace.md),
        _CaptureSourceTile(
          icon: Icons.photo_library_outlined,
          title: 'Pilih dari galeri / screenshot',
          subtitle: 'Pindai bukti bayar QRIS, e-wallet, atau transfer',
          tint: c.incomeTint,
          iconColor: c.positiveInk,
          onTap: onGallery,
        ),
        const SizedBox(height: CashFlowSpace.xl),
        Container(
          padding: const EdgeInsets.all(CashFlowSpace.md),
          decoration: BoxDecoration(
            color: c.brandTint,
            borderRadius: BorderRadius.circular(CashFlowRadius.field),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CashFlowIcon(CashFlowGlyph.info, color: c.brand, size: 18),
              const SizedBox(width: CashFlowSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Diproses langsung di perangkat',
                      style: textTheme.labelMedium?.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Gambar tidak dikirim ke server dan foto sementara langsung dihapus. Anda juga bisa langsung memilih "Bagikan" dari bukti bayar e-wallet/m-Banking ke CashFlow.',
                      style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CaptureSourceTile extends StatelessWidget {
  const _CaptureSourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tint,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color tint;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(CashFlowRadius.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CashFlowRadius.card),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(CashFlowSpace.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CashFlowRadius.card),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(CashFlowRadius.field),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: CashFlowSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: CashFlowSpace.sm),
              CashFlowIcon(CashFlowGlyph.chevron, color: c.mutedInk, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanningBody extends StatelessWidget {
  const _ScanningBody();

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(CashFlowSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (CashFlowMotion.reduced(context))
              Icon(Icons.hourglass_empty, color: c.brand, size: 28)
            else
              SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(c.brand),
                ),
              ),
            const SizedBox(height: CashFlowSpace.md),
            Text('Membaca bukti bayar…', style: textTheme.titleSmall),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              'Mengekstrak nominal, tanggal, dan kategori secara lokal.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({
    required this.message,
    required this.onCamera,
    required this.onGallery,
    required this.onManual,
  });

  final String message;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        CashFlowSpace.inset,
        CashFlowSpace.lg,
        CashFlowSpace.inset,
        CashFlowSpace.xxl,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(CashFlowSpace.lg),
          decoration: BoxDecoration(
            color: c.warningTint,
            borderRadius: BorderRadius.circular(CashFlowRadius.card),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CashFlowIcon(
                CashFlowGlyph.warning,
                color: c.warningInk,
                size: 20,
              ),
              const SizedBox(width: CashFlowSpace.sm),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(color: c.warningInk),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: CashFlowSpace.lg),
        CashFlowButton(label: 'Ambil foto lagi', onPressed: onCamera),
        const SizedBox(height: CashFlowSpace.sm),
        CashFlowButton(
          label: 'Pilih gambar lain',
          kind: CashFlowButtonKind.secondary,
          onPressed: onGallery,
        ),
        const SizedBox(height: CashFlowSpace.sm),
        CashFlowButton(
          label: 'Isi transaksi manual',
          kind: CashFlowButtonKind.text,
          onPressed: onManual,
        ),
      ],
    );
  }
}

class _ReviewResultBody extends StatelessWidget {
  const _ReviewResultBody({
    required this.draft,
    required this.showRawText,
    required this.onSelectKind,
    required this.onToggleRawText,
    required this.onContinue,
    required this.onRescan,
  });

  final ReceiptParsedDraft draft;
  final bool showRawText;
  final ValueChanged<ReceiptDetectedKind> onSelectKind;
  final VoidCallback onToggleRawText;
  final VoidCallback onContinue;
  final VoidCallback onRescan;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    final confidenceBg = switch (draft.confidence) {
      ReceiptConfidence.high => c.incomeTint,
      ReceiptConfidence.medium => c.brandTint,
      ReceiptConfidence.low => c.warningTint,
    };
    final confidenceFg = switch (draft.confidence) {
      ReceiptConfidence.high => c.positiveInk,
      ReceiptConfidence.medium => c.brand,
      ReceiptConfidence.low => c.warningInk,
    };

    final dateLabel = draft.occurredOn == null
        ? 'Hari ini (default)'
        : (draft.hour != null && draft.minute != null)
        ? '${formatIndonesianShortDate(draft.occurredOn!)} · ${draft.hour!.toString().padLeft(2, '0')}:${draft.minute!.toString().padLeft(2, '0')} WIB'
        : formatIndonesianShortDate(draft.occurredOn!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        CashFlowSpace.inset,
        CashFlowSpace.lg,
        CashFlowSpace.inset,
        CashFlowSpace.xxl,
      ),
      children: [
        Wrap(
          spacing: CashFlowSpace.sm,
          runSpacing: CashFlowSpace.xs,
          children: [
            _StatusChip(
              label: 'Keyakinan: ${draft.confidence.label}',
              background: confidenceBg,
              foreground: confidenceFg,
            ),
            _StatusChip(
              label: draft.source.label,
              background: c.surface,
              foreground: c.mutedInk,
              borderColor: c.border,
            ),
          ],
        ),
        const SizedBox(height: CashFlowSpace.md),
        Text(
          'Jenis transaksi',
          style: textTheme.labelMedium?.copyWith(color: c.mutedInk),
        ),
        const SizedBox(height: CashFlowSpace.xs),
        Wrap(
          spacing: CashFlowSpace.sm,
          runSpacing: CashFlowSpace.sm,
          children: [
            for (final kind in ReceiptDetectedKind.values)
              _KindChipButton(
                label: kind.label,
                selected: draft.kind == kind,
                onTap: () => onSelectKind(kind),
              ),
          ],
        ),
        const SizedBox(height: CashFlowSpace.lg),
        Container(
          padding: const EdgeInsets.all(CashFlowSpace.lg),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(CashFlowRadius.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                draft.kind == ReceiptDetectedKind.transfer
                    ? 'Nominal pokok transfer'
                    : 'Nominal terdeteksi',
                style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
              ),
              const SizedBox(height: 4),
              Text(
                draft.amount != null ? rupiah(draft.amount!) : 'Belum terbaca',
                style: textTheme.headlineSmall?.copyWith(
                  color: draft.amount != null ? c.ink : c.warningInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (draft.kind == ReceiptDetectedKind.transfer &&
                  draft.fee != null &&
                  draft.fee! > 0) ...[
                const SizedBox(height: CashFlowSpace.xs),
                Text(
                  'Biaya admin: ${rupiah(draft.fee!)} (dihitung sekali sebagai pengeluaran)',
                  style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
                ),
              ],
              const SizedBox(height: CashFlowSpace.md),
              Divider(color: c.border, height: 1),
              const SizedBox(height: CashFlowSpace.md),
              _DetailRow(label: 'Catatan', value: draft.suggestedNote),
              const SizedBox(height: CashFlowSpace.sm),
              _DetailRow(label: 'Tanggal', value: dateLabel),
              if (draft.kind != ReceiptDetectedKind.transfer) ...[
                const SizedBox(height: CashFlowSpace.sm),
                _DetailRow(
                  label: 'Kategori otomatis',
                  value:
                      draft.categoryMatch?.categoryName ?? 'Pilih di formulir',
                  helper: draft.categoryMatch?.reason,
                ),
              ],
              if (draft.suggestedWalletName != null ||
                  draft.detectedPaymentMethod != null) ...[
                const SizedBox(height: CashFlowSpace.sm),
                _DetailRow(
                  label: draft.kind == ReceiptDetectedKind.transfer
                      ? 'Dompet asal'
                      : 'Dompet',
                  value:
                      draft.suggestedWalletName ??
                      '${draft.detectedPaymentMethod} (pilih di formulir)',
                ),
              ],
              if (draft.kind == ReceiptDetectedKind.transfer &&
                  draft.suggestedDestinationWalletName != null) ...[
                const SizedBox(height: CashFlowSpace.sm),
                _DetailRow(
                  label: 'Dompet tujuan',
                  value: draft.suggestedDestinationWalletName!,
                ),
              ],
            ],
          ),
        ),
        if (draft.warnings.isNotEmpty) ...[
          const SizedBox(height: CashFlowSpace.md),
          Container(
            padding: const EdgeInsets.all(CashFlowSpace.md),
            decoration: BoxDecoration(
              color: c.warningTint,
              borderRadius: BorderRadius.circular(CashFlowRadius.field),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in draft.warnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $w',
                      style: textTheme.bodySmall?.copyWith(color: c.warningInk),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: CashFlowSpace.md),
        InkWell(
          onTap: onToggleRawText,
          borderRadius: BorderRadius.circular(CashFlowRadius.field),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: CashFlowSize.touchTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: CashFlowSpace.sm),
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    showRawText
                        ? 'Sembunyikan teks hasil pindaian'
                        : 'Lihat teks hasil pindaian',
                    style: textTheme.labelMedium?.copyWith(color: c.brand),
                  ),
                ),
                Icon(
                  showRawText
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: c.brand,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
        if (showRawText) ...[
          const SizedBox(height: CashFlowSpace.xs),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(CashFlowSpace.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(CashFlowRadius.field),
              border: Border.all(color: c.border),
            ),
            child: SelectableText(
              draft.rawText,
              style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
            ),
          ),
        ],
        const SizedBox(height: CashFlowSpace.xl),
        CashFlowButton(label: 'Lanjut ke formulir', onPressed: onContinue),
        const SizedBox(height: CashFlowSpace.sm),
        CashFlowButton(
          label: 'Pindai bukti lain',
          kind: CashFlowButtonKind.text,
          onPressed: onRescan,
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.background,
    required this.foreground,
    this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(CashFlowRadius.sm),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: foreground),
      ),
    );
  }
}

class _KindChipButton extends StatelessWidget {
  const _KindChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Material(
      color: selected ? c.action : c.surface,
      borderRadius: BorderRadius.circular(CashFlowRadius.field),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CashFlowRadius.field),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: CashFlowSize.touchTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: CashFlowSpace.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CashFlowRadius.field),
            border: Border.all(color: selected ? c.action : c.border),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: selected ? c.onAction : c.ink),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, this.helper});

  final String label;
  final String value;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
          ),
        ),
        const SizedBox(width: CashFlowSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (helper != null) ...[
                const SizedBox(height: 2),
                Text(
                  helper!,
                  style: textTheme.bodySmall?.copyWith(color: c.brand),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
