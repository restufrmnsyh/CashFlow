import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/transfer_controllers.dart';

class TransferDetailScreen extends ConsumerWidget {
  const TransferDetailScreen({
    super.key,
    required this.transferId,
    this.justSaved = false,
  });

  final String transferId;
  final bool justSaved;

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/wallets');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDetail = ref.watch(transferDetailProvider(transferId));
    final c = CashFlowColors.of(context);

    return Scaffold(
      appBar: CashFlowAppBar(
        title: 'Detail transfer',
        onBack: () => _goBack(context),
      ),
      body: asyncDetail.when(
        loading: () => const Center(
          child: CashFlowLoadingState(label: 'Memuat detail transfer…'),
        ),
        error: (error, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(transferDetailProvider(transferId)),
          ),
        ),
        data: (detail) {
          if (detail == null) {
            return CashFlowUnavailableView(
              title: 'Transfer tidak ditemukan',
              message: 'Data transfer ini tidak tersedia.',
              onBack: () => _goBack(context),
            );
          }

          final transfer = detail.transfer;
          final sourceName = detail.sourceWallet == null
              ? 'Dompet asal'
              : detail.sourceWallet!.isArchived
              ? '${detail.sourceWallet!.name} (Diarsipkan)'
              : detail.sourceWallet!.name;
          final destName = detail.destinationWallet == null
              ? 'Dompet tujuan'
              : detail.destinationWallet!.isArchived
              ? '${detail.destinationWallet!.name} (Diarsipkan)'
              : detail.destinationWallet!.name;
          final trimmedNote = transfer.note.trim();

          return SafeArea(
            top: false,
            child: ListView(
              key: PageStorageKey('/transfers/${transfer.id}'),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                if (justSaved) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.incomeTint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        CashFlowIcon(
                          CashFlowGlyph.check,
                          color: c.positiveInk,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Transfer tersimpan',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(color: c.positiveInk),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Perpindahan saldo telah dicatat di perangkat.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.positiveInk),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: c.hero,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Transfer antardompet',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: c.heroSoft),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        rupiah(transfer.amount),
                        style: Theme.of(context).textTheme.displayLarge
                            ?.copyWith(color: c.onHero),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SurfaceGroup(
                  children: [
                    CashFlowDetailInfoRow(
                      label: 'Dompet asal',
                      value: sourceName,
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Dompet tujuan',
                      value: destName,
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Nominal transfer',
                      value: rupiah(transfer.amount),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Biaya administrasi',
                      value: rupiah(transfer.feeAmount),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Total dana keluar',
                      value: rupiah(detail.totalOutflow),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Tanggal & waktu',
                      value: formatIndonesianDateTime(transfer.occurredAt),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Catatan',
                      value: trimmedNote.isEmpty
                          ? 'Tidak ada catatan'
                          : trimmedNote,
                    ),
                    const CashFlowDetailInfoRow(
                      label: 'Penyimpanan',
                      value: 'Tersimpan di perangkat',
                      divider: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Transfer tidak masuk dalam pemasukan atau pengeluaran. Hanya biaya administrasi yang dihitung sebagai pengeluaran.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.mutedInk),
                ),
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Kembali',
                  kind: CashFlowButtonKind.secondary,
                  onPressed: () => _goBack(context),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
