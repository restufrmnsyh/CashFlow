import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/safe_to_spend_controllers.dart';
import '../domain/safe_to_spend_models.dart';

/// Safe-to-Spend Detail screen (`/safe-to-spend`) matching frozen references
/// `2221-aman-dibelanjakan.png`, `2237-dana-tidak-mencukupi.png`,
/// `2245-batas-belum-diatur.png`, and `2253-tanggal-pemasukan-tiba.png`.
class SafeToSpendDetailScreen extends ConsumerWidget {
  const SafeToSpendDetailScreen({super.key});

  void _navigateBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = CashFlowColors.of(context);
    final stsAsync = ref.watch(safeToSpendStateProvider);

    return Scaffold(
      appBar: CashFlowAppBar(
        title: 'Aman dibelanjakan',
        onBack: () => _navigateBack(context),
      ),
      body: stsAsync.when(
        loading: () => const Center(
          child: CashFlowLoadingState(label: 'Memuat batas harian…'),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(safeToSpendStateProvider),
          ),
        ),
        data: (state) {
          if (state == null) {
            return const SizedBox.shrink();
          }

          final calc = state.calculation;
          final archivedNames = state.excludedArchivedWallets
              .map((w) => w.name)
              .join(', ');

          if (calc.status == SafeToSpendStatus.unconfigured) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.brandTint,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.verified_user_outlined,
                        color: c.brand,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Batas harian belum diatur',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Pilih dompet, sisihkan kewajiban dan dana darurat, lalu tentukan tanggal pemasukan.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: c.mutedInk),
                  ),
                  if (calc.hasArchivedSelectionWarning) ...[
                    const SizedBox(height: 20),
                    CashFlowInlineNotice(
                      message:
                          'Semua dompet terpilih telah diarsipkan'
                          '${archivedNames.isNotEmpty ? ' ($archivedNames)' : ''}. '
                          'Konfigurasi historis tetap tersimpan, tetapi Anda perlu memilih dompet aktif lain.',
                    ),
                  ] else if (calc.config != null &&
                      state.activeWallets.isEmpty) ...[
                    const SizedBox(height: 20),
                    const CashFlowInlineNotice(
                      message: 'Belum ada dompet aktif yang dapat dihitung. Tambahkan dompet aktif terlebih dahulu.',
                    ),
                  ],
                  const SizedBox(height: 32),
                  CashFlowButton(
                    label: 'Atur batas harian',
                    onPressed: () => context.push('/safe-to-spend/edit'),
                  ),
                ],
              ),
            );
          }

          final config = calc.config!;
          final isOk = calc.status == SafeToSpendStatus.ok;
          final isDeficit = calc.status == SafeToSpendStatus.deficit;
          final isExpired = calc.status == SafeToSpendStatus.expiredDate;

          final (heroBg, heroInk, heroCaption) = switch (calc.status) {
            SafeToSpendStatus.ok => (
              c.incomeTint,
              c.positiveInk,
              'Per hari hingga pemasukan berikutnya.',
            ),
            SafeToSpendStatus.deficit => (
              c.expenseTint,
              c.negativeInk,
              'Dana tersedia kurang dari Rp0.',
            ),
            SafeToSpendStatus.expiredDate => (
              c.warningTint,
              c.warningInk,
              calc.remainingDays == 0
                  ? 'Hari menuju pemasukan: 0.'
                  : 'Tanggal pemasukan sudah terlewati (${-calc.remainingDays} hari lalu).',
            ),
            SafeToSpendStatus.unconfigured => (c.brandTint, c.brand, ''),
          };

          final walletsSummary = state.isAllActiveMode
              ? 'Semua dompet aktif (${state.eligibleWallets.length})'
              : state.eligibleWallets.map((w) => w.wallet.name).join(', ');

          final remainingDaysLabel = calc.remainingDays > 0
              ? '${calc.remainingDays} hari'
              : '0 hari';

          final explanationText = switch (calc.status) {
            SafeToSpendStatus.ok => 'Batas harian = dana tersedia dibagi sisa hari (dibulatkan ke bawah).',
            SafeToSpendStatus.deficit =>
              'Dana tersedia negatif. Batas harian tetap Rp0.',
            SafeToSpendStatus.expiredDate =>
              'Batas harian Rp0 sampai tanggal pemasukan diperbarui.',
            SafeToSpendStatus.unconfigured => '',
          };

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: heroBg,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Batas belanja hari ini',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: heroInk),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        rupiah(calc.dailyAllowance),
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(color: heroInk),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        heroCaption,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: heroInk),
                      ),
                      if (isOk && calc.remainder > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Sisa pembulatan ${rupiah(calc.remainder)} belum dialokasikan.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: heroInk),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isExpired && calc.availableFunds < 0) ...[
                  const SizedBox(height: 16),
                  CashFlowInlineNotice(
                    isError: true,
                    message:
                        'Dana tersedia juga defisit (${rupiah(calc.availableFunds)}). Perbarui tanggal pemasukan dan tinjau kembali alokasi dana.',
                  ),
                ],
                if (calc.hasArchivedSelectionWarning) ...[
                  const SizedBox(height: 16),
                  CashFlowInlineNotice(
                    message:
                        'Dompet terarsip${archivedNames.isNotEmpty ? ' ($archivedNames)' : ''} dikecualikan dari saldo terpilih. Perbarui pilihan dompet bila diperlukan.',
                  ),
                ],
                const SizedBox(height: 24),
                const SectionHeading(title: 'Rincian perhitungan'),
                const SizedBox(height: 12),
                SurfaceGroup(
                  children: [
                    CashFlowDetailInfoRow(
                      label: 'Saldo dompet terpilih',
                      value: rupiah(calc.eligibleBalance),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Kewajiban terencana',
                      value: rupiah(calc.plannedObligations),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Dana darurat',
                      value: rupiah(calc.emergencyReserve),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Dana tersedia',
                      value: rupiah(calc.availableFunds),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Pemasukan berikutnya',
                      value: formatIndonesianDate(config.nextIncomeOn),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Sisa hari',
                      value: remainingDaysLabel,
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Dompet diperhitungkan',
                      value: walletsSummary,
                      divider: false,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  explanationText,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: isDeficit ? c.negativeInk : c.mutedInk),
                ),
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Atur perhitungan',
                  onPressed: () => context.push('/safe-to-spend/edit'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
