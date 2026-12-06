import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/failure_message.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../application/transfer_controllers.dart';

class TransferReviewScreen extends ConsumerStatefulWidget {
  const TransferReviewScreen({super.key, this.draft});

  final TransferDraft? draft;

  @override
  ConsumerState<TransferReviewScreen> createState() =>
      _TransferReviewScreenState();
}

class _TransferReviewScreenState extends ConsumerState<TransferReviewScreen> {
  bool _submitting = false;
  String? _submitError;

  void _goBack() {
    if (_submitting) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _confirmTransfer({
    required TransferDraft draft,
    required WalletWithBalance? sourceWallet,
  }) async {
    if (_submitting) return;
    await _executeCreate(
      draft: draft,
      sourceWallet: sourceWallet,
      negativeBalanceConfirmed: false,
    );
  }

  Future<void> _executeCreate({
    required TransferDraft draft,
    required WalletWithBalance? sourceWallet,
    required bool negativeBalanceConfirmed,
  }) async {
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final created = await ref
          .read(transferMutationControllerProvider.notifier)
          .createTransfer(
            operationId: draft.operationId,
            feeCategoryProvisionOperationId:
                draft.feeCategoryProvisionOperationId,
            sourceWalletId: draft.sourceWalletId,
            destinationWalletId: draft.destinationWalletId,
            amount: draft.amount,
            feeAmount: draft.feeAmount,
            occurredAt: draft.occurredAt,
            occurredOn: draft.occurredOn,
            note: draft.note,
            negativeBalanceConfirmed: negativeBalanceConfirmed,
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      if (context.canPop()) {
        context.pop(created);
      } else {
        context.go('/transfers/${created.id}', extra: true);
      }
    } on NegativeBalanceConfirmationRequiredFailure catch (failure) {
      if (!mounted) return;
      setState(() => _submitting = false);
      if (negativeBalanceConfirmed) {
        setState(() => _submitError = userSafeFailureMessage(failure));
        return;
      }

      final sourceName = sourceWallet?.wallet.name ?? 'dompet asal';
      final confirmed = await showNegativeBalanceConfirmationSheet(
        context: context,
        walletName: sourceWallet?.wallet.name,
        message: draft.feeAmount > 0
            ? 'Nominal transfer dan biaya administrasi melebihi saldo tersedia pada $sourceName.'
            : 'Nominal transfer melebihi saldo tersedia pada $sourceName.',
        projectedBalanceFormatted: rupiah(failure.projectedBalance),
        currentBalanceFormatted: sourceWallet == null
            ? null
            : rupiah(sourceWallet.balance),
        transactionAmountFormatted: rupiah(draft.totalOutflow),
      );
      if (!confirmed || !mounted) return;

      await _executeCreate(
        draft: draft,
        sourceWallet: sourceWallet,
        negativeBalanceConfirmed: true,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = userSafeFailureMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep mutation controller alive across async negative-balance dialogs.
    ref.watch(transferMutationControllerProvider);

    final draft = widget.draft;
    if (draft == null) {
      return Scaffold(
        appBar: CashFlowAppBar(title: 'Konfirmasi transfer', onBack: _goBack),
        body: CashFlowUnavailableView(
          title: 'Ringkasan transfer tidak tersedia',
          message: 'Lengkapi formulir transfer terlebih dahulu sebelum meninjau ringkasan.',
          onBack: _goBack,
        ),
      );
    }

    final c = CashFlowColors.of(context);
    final walletState =
        ref.watch(walletListProvider).asData?.value ??
        const WalletListState.empty();
    final allWallets = [
      ...walletState.activeWallets,
      ...walletState.archivedWallets,
    ];
    final sourceWallet = allWallets
        .where((w) => w.wallet.id == draft.sourceWalletId)
        .firstOrNull;
    final destWallet = allWallets
        .where((w) => w.wallet.id == draft.destinationWalletId)
        .firstOrNull;

    final int totalOutflow = draft.totalOutflow;
    int? projectedSourceAfter;
    if (sourceWallet != null) {
      try {
        projectedSourceAfter = MoneyMath.checkedSubtract(
          sourceWallet.balance,
          totalOutflow,
        );
      } on ArithmeticOverflowFailure {
        projectedSourceAfter = null;
      }
    }

    final trimmedNote = draft.note.trim();

    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        appBar: CashFlowAppBar(title: 'Konfirmasi transfer', onBack: _goBack),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('transfer-review-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                        rupiah(draft.amount),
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
                      value: sourceWallet?.wallet.name ?? 'Dompet asal',
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Dompet tujuan',
                      value: destWallet?.wallet.name ?? 'Dompet tujuan',
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Nominal transfer',
                      value: rupiah(draft.amount),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Biaya administrasi',
                      value: rupiah(draft.feeAmount),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Total dana keluar',
                      value: rupiah(totalOutflow),
                    ),
                    if (projectedSourceAfter != null)
                      CashFlowDetailInfoRow(
                        label: 'Saldo asal sesudah',
                        value: rupiah(projectedSourceAfter),
                      ),
                    CashFlowDetailInfoRow(
                      label: 'Tanggal & waktu',
                      value: formatIndonesianDateTime(draft.occurredAt),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Catatan',
                      value: trimmedNote.isEmpty
                          ? 'Tidak ada catatan'
                          : trimmedNote,
                      divider: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Dana dipindahkan antardompet. Transfer tidak masuk dalam pemasukan atau pengeluaran; biaya administrasi dicatat sekali sebagai pengeluaran.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.mutedInk),
                ),
                if (_submitError != null) ...[
                  const SizedBox(height: 16),
                  CashFlowInlineNotice(message: _submitError!, isError: true),
                ],
                const SizedBox(height: 28),
                CashFlowButton(
                  label: 'Konfirmasi transfer',
                  loading: _submitting,
                  onPressed: () => _confirmTransfer(
                    draft: draft,
                    sourceWallet: sourceWallet,
                  ),
                ),
                const SizedBox(height: 8),
                CashFlowButton(
                  label: 'Kembali ubah',
                  kind: CashFlowButtonKind.text,
                  onPressed: _submitting ? null : _goBack,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
