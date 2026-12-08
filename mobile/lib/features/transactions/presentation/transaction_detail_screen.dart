import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/transaction_controllers.dart';
import '../domain/transaction_models.dart';

class TransactionDetailScreen extends ConsumerStatefulWidget {
  const TransactionDetailScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  ConsumerState<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState
    extends ConsumerState<TransactionDetailScreen> {
  bool _deleting = false;
  bool _awaitingConsent = false;
  String? _deleteOperationId;

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/wallets');
    }
  }

  Future<void> _confirmDelete(TransactionDetailState detail) async {
    if (_deleting) return;
    final tx = detail.transaction;
    final amountText = tx.isIncome
        ? rupiahIncome(tx.amount)
        : rupiahExpense(tx.amount);

    final database = ref.read(ownerDatabaseProvider);
    setState(() {
      _deleting = true;
      _awaitingConsent = true;
    });
    try {
      final confirmed = await showDeleteTransactionConfirmationSheet(
        context: context,
        amountFormatted: amountText,
        isIncome: tx.isIncome,
      );
      if (!mounted) return;
      setState(() => _awaitingConsent = false);
      if (!confirmed) {
        setState(() => _deleting = false);
        return;
      }
      final opId = _deleteOperationId ??= ref
          .read(idGeneratorProvider)
          .newUuid();
      final deleted = await saveWithNegativeBalanceConsent<TransactionRecord>(
        context: context,
        onAwaitingConsent: (value) => setState(() => _awaitingConsent = value),
        isOwnerActive: () =>
            database != null &&
            !database.isClosed &&
            identical(database, ref.read(ownerDatabaseProvider)),
        message: 'Menghapus pemasukan ini akan membuat saldo dompet negatif.',
        cancelLabel: 'Batal',
        confirmLabel: 'Tetap hapus',
        submit: (consent) => ref
            .read(transactionMutationControllerProvider.notifier)
            .deleteTransaction(
              operationId: opId,
              transactionId: tx.id,
              expectedLocalRevision: tx.localRevision,
              negativeBalanceConsent: consent,
            ),
      );
      if (!mounted) return;
      setState(() => _deleting = false);
      if (deleted == null) return;
      _deleteOperationId = null;
      showCashFlowFeedback(
        context,
        'Transaksi dihapus di perangkat. Saldo dompet telah diperbarui.',
      );
      _goBack();
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showCashFlowFeedback(context, userSafeFailureMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep mutation controller mounted throughout async confirmation flows.
    ref.watch(transactionMutationControllerProvider);

    final asyncDetail = ref.watch(
      transactionDetailProvider(widget.transactionId),
    );
    final c = CashFlowColors.of(context);

    return Scaffold(
      appBar: CashFlowAppBar(title: 'Detail transaksi', onBack: _goBack),
      body: asyncDetail.when(
        loading: () => const Center(
          child: CashFlowLoadingState(label: 'Memuat detail transaksi…'),
        ),
        error: (error, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () =>
                ref.invalidate(transactionDetailProvider(widget.transactionId)),
          ),
        ),
        data: (detail) {
          if (detail == null) {
            return CashFlowUnavailableView(
              title: 'Transaksi tidak ditemukan',
              message: 'Data transaksi ini tidak tersedia.',
              onBack: _goBack,
            );
          }

          final tx = detail.transaction;
          final isIncome = tx.isIncome;
          final amountCardBg = isIncome ? c.incomeTint : c.expenseTint;
          final amountCardInk = isIncome ? c.positiveInk : c.negativeInk;
          final amountText = isIncome
              ? rupiahIncome(tx.amount)
              : rupiahExpense(tx.amount);

          final walletName = detail.wallet == null
              ? 'Dompet'
              : detail.wallet!.isArchived
              ? '${detail.wallet!.name} (Diarsipkan)'
              : detail.wallet!.name;
          final categoryName = detail.category == null
              ? 'Kategori'
              : detail.category!.isArchived
              ? '${detail.category!.name} (Diarsipkan)'
              : detail.category!.name;
          final trimmedNote = tx.note.trim();
          final headingTitle = trimmedNote.isNotEmpty
              ? trimmedNote
              : (detail.category?.name ?? categoryKindLabel(tx.kind));

          return SafeArea(
            top: false,
            child: ListView(
              key: PageStorageKey('/transactions/${tx.id}'),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: amountCardBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nilai transaksi',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: amountCardInk),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        amountText,
                        style: Theme.of(context).textTheme.displayLarge
                            ?.copyWith(color: amountCardInk),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: Text(
                    headingTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 16),
                SurfaceGroup(
                  children: [
                    CashFlowDetailInfoRow(
                      label: 'Jenis',
                      value: categoryKindLabel(tx.kind),
                    ),
                    CashFlowDetailInfoRow(label: 'Dompet', value: walletName),
                    CashFlowDetailInfoRow(
                      label: 'Kategori',
                      value: categoryName,
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Tanggal & waktu',
                      value: formatIndonesianDateTime(tx.occurredAt),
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
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Edit transaksi',
                  kind: CashFlowButtonKind.secondary,
                  onPressed: _deleting
                      ? null
                      : () => context.push('/transactions/${tx.id}/edit'),
                ),
                const SizedBox(height: 12),
                CashFlowButton(
                  label: 'Hapus transaksi',
                  kind: CashFlowButtonKind.text,
                  loading: _deleting && !_awaitingConsent,
                  onPressed: () => _confirmDelete(detail),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
