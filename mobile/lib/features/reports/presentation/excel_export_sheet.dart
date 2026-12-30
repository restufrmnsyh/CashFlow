import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/overlays.dart';
import '../application/excel_export_service.dart';
import '../data/file_export_channel.dart';
import '../domain/excel_recap_aggregator.dart';

/// Presents the calm, offline-first CashFlow Excel (`.xlsx`) recap export
/// bottom sheet.
Future<void> showExcelExportSheet(BuildContext context, WidgetRef ref) async {
  ref.invalidate(excelExportDatasetProvider);
  final outcome = await showCashFlowSheet<FileExportOutcome>(
    context: context,
    eyebrow: 'EKSPOR REKAP',
    title: 'Rekap Excel (.xlsx)',
    builder: (sheetContext) => const _ExcelExportSheetBody(),
  );
  if (!context.mounted || outcome == null) return;
  if (outcome == FileExportOutcome.saved) {
    showCashFlowFeedback(context, 'Rekap Excel berhasil disimpan.');
  }
}

class _ExcelExportSheetBody extends ConsumerStatefulWidget {
  const _ExcelExportSheetBody();

  @override
  ConsumerState<_ExcelExportSheetBody> createState() =>
      _ExcelExportSheetBodyState();
}

class _ExcelExportSheetBodyState extends ConsumerState<_ExcelExportSheetBody> {
  ExcelRecapScope? _selectedScope;
  bool _exporting = false;
  String? _errorMessage;

  Future<void> _runExport({
    required ExcelExportDataset dataset,
    required ExcelRecapScope scope,
    required bool share,
  }) async {
    if (_exporting) return;
    setState(() {
      _exporting = true;
      _errorMessage = null;
    });
    try {
      final service = ref.read(excelExportServiceProvider);
      final outcome = share
          ? await service.exportShare(dataset: dataset, scope: scope)
          : await service.exportSave(dataset: dataset, scope: scope);
      if (!mounted) return;
      if (outcome == FileExportOutcome.saved ||
          outcome == FileExportOutcome.shared) {
        Navigator.of(context).pop(outcome);
        return;
      }
      setState(() => _exporting = false);
    } on FileExportException catch (e) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _errorMessage = 'Gagal membuat berkas Excel. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncDataset = ref.watch(excelExportDatasetProvider);
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return asyncDataset.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: CashFlowSpace.xl),
        child: Center(child: CashFlowLoadingState(label: 'Menyiapkan rekap…')),
      ),
      error: (_, _) => CashFlowErrorState(
        message: 'Data keuangan belum dapat dibaca untuk ekspor.',
        onRetry: () => ref.invalidate(excelExportDatasetProvider),
      ),
      data: (dataset) {
        final currentMonth = dataset.today.toMonthPeriod();
        final prevMonth = previousMonthPeriod(currentMonth);
        final scope = _selectedScope ?? ExcelRecapScope.month(currentMonth);
        final report = ref
            .read(excelExportServiceProvider)
            .buildReport(dataset: dataset, scope: scope);

        final visiblePeriods = dataset.availablePeriods.take(6).toList();

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pilih periode',
              style: textTheme.labelMedium?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: CashFlowSpace.sm),
            Wrap(
              spacing: CashFlowSpace.sm,
              runSpacing: CashFlowSpace.sm,
              children: [
                for (final period in visiblePeriods)
                  CashFlowFilterChip(
                    label: period == currentMonth
                        ? 'Bulan ini (${formatIndonesianShortMonthYear(period)})'
                        : period == prevMonth
                        ? 'Bulan lalu (${formatIndonesianShortMonthYear(period)})'
                        : formatIndonesianShortMonthYear(period),
                    selected: scope.period == period,
                    onPressed: _exporting
                        ? () {}
                        : () => setState(() {
                            _selectedScope = ExcelRecapScope.month(period);
                            _errorMessage = null;
                          }),
                  ),
                CashFlowFilterChip(
                  label: 'Semua riwayat',
                  selected: scope.isAll,
                  onPressed: _exporting
                      ? () {}
                      : () => setState(() {
                          _selectedScope = const ExcelRecapScope.all();
                          _errorMessage = null;
                        }),
                ),
              ],
            ),
            const SizedBox(height: CashFlowSpace.lg),
            Container(
              padding: const EdgeInsets.all(CashFlowSpace.md),
              decoration: BoxDecoration(
                color: c.canvas,
                borderRadius: BorderRadius.circular(CashFlowRadius.field),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(report.scope.displayLabel, style: textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    report.totalRecordCount == 0
                        ? 'Belum ada catatan transaksi di periode ini (saldo dompet tetap disertakan).'
                        : '${report.transactionCount} transaksi · ${report.transferCount} transfer',
                    style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
                  ),
                  const SizedBox(height: CashFlowSpace.sm),
                  Divider(color: c.border, height: 1),
                  const SizedBox(height: CashFlowSpace.sm),
                  _PreviewMetricRow(
                    label: 'Pemasukan',
                    value: rupiahIncome(report.totalIncome),
                    color: c.positiveInk,
                  ),
                  const SizedBox(height: 4),
                  _PreviewMetricRow(
                    label: 'Pengeluaran',
                    value: rupiahExpense(report.totalExpense),
                    color: c.negativeInk,
                  ),
                  const SizedBox(height: 4),
                  _PreviewMetricRow(
                    label: 'Selisih bersih',
                    value: rupiahSigned(report.netCashFlow),
                    color: c.ink,
                  ),
                ],
              ),
            ),
            const SizedBox(height: CashFlowSpace.sm),
            Text(
              'Berisi 2 sheet (Ringkasan & Riwayat Transaksi) dalam format Rupiah bulat siap dihitung di Excel atau Google Sheets.',
              style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CashFlowSpace.md),
              Container(
                padding: const EdgeInsets.all(CashFlowSpace.md),
                decoration: BoxDecoration(
                  color: c.expenseTint,
                  borderRadius: BorderRadius.circular(CashFlowRadius.field),
                ),
                child: Text(
                  _errorMessage!,
                  style: textTheme.bodySmall?.copyWith(color: c.negativeInk),
                ),
              ),
            ],
            const SizedBox(height: CashFlowSpace.lg),
            CashFlowButton(
              label: 'Simpan file Excel (.xlsx)',
              loading: _exporting,
              onPressed: () =>
                  _runExport(dataset: dataset, scope: scope, share: false),
            ),
            const SizedBox(height: CashFlowSpace.sm),
            CashFlowButton(
              label: 'Bagikan (.xlsx)',
              kind: CashFlowButtonKind.secondary,
              onPressed: _exporting
                  ? null
                  : () =>
                        _runExport(dataset: dataset, scope: scope, share: true),
            ),
          ],
        );
      },
    );
  }
}

class _PreviewMetricRow extends StatelessWidget {
  const _PreviewMetricRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: textTheme.bodySmall?.copyWith(
              color: CashFlowColors.of(context).mutedInk,
            ),
          ),
        ),
        Text(
          value,
          style: textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
