import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/wallet_controllers.dart';

class WalletDetailScreen extends ConsumerStatefulWidget {
  const WalletDetailScreen({super.key, required this.walletId});

  final String walletId;

  @override
  ConsumerState<WalletDetailScreen> createState() => _WalletDetailScreenState();
}

class _WalletDetailScreenState extends ConsumerState<WalletDetailScreen> {
  bool _archiving = false;
  bool _restoring = false;
  String? _archiveOperationId;
  String? _unarchiveOperationId;

  bool get _mutating => _archiving || _restoring;

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/wallets');
    }
  }

  Future<void> _confirmArchive(WalletDetailState detail) async {
    if (_mutating || detail.wallet.isArchived) return;
    final c = CashFlowColors.of(context);
    final confirmed = await showArchiveConfirmationSheet(
      context: context,
      title: 'Arsipkan dompet ini?',
      message: 'Dompet akan disembunyikan dari pilihan transaksi baru. Semua transaksi lama tetap menyimpan nama dompet asal dan saldonya tetap masuk dalam total saldo.',
      confirmLabel: 'Arsipkan dompet',
      preview: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: c.hero,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Saldo saat ini',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: c.heroSoft),
            ),
            const SizedBox(height: 8),
            Text(
              rupiah(detail.currentBalance),
              style: Theme.of(context).textTheme.displayLarge
                  ?.copyWith(color: c.onHero),
            ),
          ],
        ),
      ),
    );
    if (!confirmed || !mounted) return;

    final opId = _archiveOperationId ??= ref
        .read(idGeneratorProvider)
        .newUuid();
    setState(() => _archiving = true);
    try {
      await ref
          .read(walletMutationControllerProvider.notifier)
          .archiveWallet(
            operationId: opId,
            walletId: detail.wallet.id,
            expectedLocalRevision: detail.wallet.localRevision,
          );
      if (!mounted) return;
      _archiveOperationId = null;
      setState(() => _archiving = false);
      showCashFlowFeedback(
        context,
        'Dompet diarsipkan di perangkat. Riwayat transaksi tetap tersimpan.',
      );
      _goBack();
    } catch (error) {
      if (!mounted) return;
      setState(() => _archiving = false);
      showCashFlowFeedback(context, userSafeFailureMessage(error));
    }
  }

  Future<void> _confirmUnarchive(WalletDetailState detail) async {
    if (_mutating || !detail.wallet.isArchived) return;
    final confirmed = await showCashFlowConfirmation(
      context: context,
      title: 'Aktifkan kembali dompet?',
      message: 'Dompet akan kembali muncul di daftar dompet aktif dan dapat dipilih kembali untuk transaksi baru.',
      confirmLabel: 'Aktifkan kembali',
      cancelLabel: 'Batal',
    );
    if (!confirmed || !mounted) return;

    final opId = _unarchiveOperationId ??= ref
        .read(idGeneratorProvider)
        .newUuid();
    setState(() => _restoring = true);
    try {
      await ref
          .read(walletMutationControllerProvider.notifier)
          .unarchiveWallet(
            operationId: opId,
            walletId: detail.wallet.id,
            expectedLocalRevision: detail.wallet.localRevision,
          );
      if (!mounted) return;
      _unarchiveOperationId = null;
      setState(() => _restoring = false);
      showCashFlowFeedback(context, 'Dompet diaktifkan kembali.');
      _goBack();
    } catch (error) {
      if (!mounted) return;
      setState(() => _restoring = false);
      showCashFlowFeedback(context, userSafeFailureMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(walletMutationControllerProvider);
    final asyncDetail = ref.watch(walletDetailProvider(widget.walletId));
    final c = CashFlowColors.of(context);

    return Scaffold(
      appBar: CashFlowAppBar(title: 'Detail dompet', onBack: _goBack),
      body: asyncDetail.when(
        loading: () => const Center(
          child: CashFlowLoadingState(label: 'Memuat detail dompet…'),
        ),
        error: (error, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () =>
                ref.invalidate(walletDetailProvider(widget.walletId)),
          ),
        ),
        data: (detail) {
          if (detail == null) {
            return CashFlowUnavailableView(
              title: 'Dompet tidak ditemukan',
              message: 'Data dompet ini tidak tersedia.',
              onBack: _goBack,
            );
          }

          final wallet = detail.wallet;
          return SafeArea(
            top: false,
            child: ListView(
              key: PageStorageKey('/wallets/${wallet.id}'),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                        'Saldo saat ini',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: c.heroSoft),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        rupiah(detail.currentBalance),
                        style: Theme.of(context).textTheme.displayLarge
                            ?.copyWith(color: c.onHero),
                      ),
                      if (wallet.isArchived) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: c.heroLine,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Diarsipkan',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: c.onHero),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          wallet.name,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    CashFlowBadgeIcon(
                      glyph: walletIconGlyph(wallet.iconKey),
                      colorKey: wallet.colorKey,
                      size: 44,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SurfaceGroup(
                  children: [
                    CashFlowDetailInfoRow(
                      label: 'Jenis dompet',
                      value: walletTypeLabel(wallet.type),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Saldo awal',
                      value: rupiah(wallet.initialBalance),
                    ),
                    CashFlowDetailInfoRow(
                      label: 'Tanggal buka',
                      value: formatIndonesianShortDate(wallet.openedOn),
                      divider: wallet.isArchived,
                    ),
                    if (wallet.isArchived)
                      const CashFlowDetailInfoRow(
                        label: 'Status',
                        value: 'Diarsipkan',
                        divider: false,
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                const SectionHeading(title: 'Riwayat transaksi'),
                const SizedBox(height: 12),
                if (detail.history.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Belum ada riwayat transaksi',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Transaksi dan transfer pada dompet ini akan tampil di sini secara otomatis.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.mutedInk),
                        ),
                      ],
                    ),
                  )
                else
                  SurfaceGroup(
                    children: [
                      for (var i = 0; i < detail.history.length; i++)
                        _WalletActivityRow(
                          event: detail.history[i],
                          walletId: wallet.id,
                          detail: detail,
                          divider: i != detail.history.length - 1,
                        ),
                    ],
                  ),
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Edit dompet',
                  kind: CashFlowButtonKind.secondary,
                  onPressed: _mutating
                      ? null
                      : () => context.push('/wallets/${wallet.id}/edit'),
                ),
                const SizedBox(height: 12),
                if (!wallet.isArchived)
                  CashFlowButton(
                    label: 'Arsipkan dompet',
                    kind: CashFlowButtonKind.text,
                    loading: _archiving,
                    onPressed: _mutating ? null : () => _confirmArchive(detail),
                  )
                else ...[
                  CashFlowButton(
                    label: 'Aktifkan kembali dompet',
                    kind: CashFlowButtonKind.primary,
                    loading: _restoring,
                    onPressed: _mutating
                        ? null
                        : () => _confirmUnarchive(detail),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Dompet ini sudah diarsipkan. Riwayat transaksi dan saldo historis tetap tersimpan.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.mutedInk),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WalletActivityRow extends StatelessWidget {
  const _WalletActivityRow({
    required this.event,
    required this.walletId,
    required this.detail,
    required this.divider,
  });

  final ActivityEvent event;
  final String walletId;
  final WalletDetailState detail;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final dateText = formatIndonesianShortDate(
      JakartaDate.parse(event.occurredOn),
    );

    final bool isTransfer = event.eventKind == 'transfer';
    final bool isIncome = event.eventKind == TransactionKindValues.income;
    final bool isIncomingTransfer =
        isTransfer && event.destinationWalletId == walletId;

    final String title;
    final String subtitle;
    final String amountText;
    final Color amountColor;
    final CashFlowGlyph glyph;
    final String colorKey;

    if (isTransfer) {
      final srcName = detail.walletsById[event.walletId]?.name ?? 'Dompet';
      final dstName =
          detail.walletsById[event.destinationWalletId]?.name ?? 'Dompet';
      final trimmedNote = event.note.trim();
      title = trimmedNote.isNotEmpty ? trimmedNote : 'Transfer';
      final feeNote = event.feeAmount > 0 && !isIncomingTransfer
          ? ' · Biaya ${rupiah(event.feeAmount)}'
          : '';
      subtitle = '$srcName → $dstName$feeNote · $dateText';
      amountText = isIncomingTransfer
          ? rupiahIncome(event.amount)
          : rupiahExpense(event.amount + event.feeAmount);
      amountColor = isIncomingTransfer ? c.positiveInk : c.brand;
      glyph = CashFlowGlyph.transfer;
      colorKey = ColorKeyValues.indigo;
    } else {
      final category = event.categoryId == null
          ? null
          : detail.categoriesById[event.categoryId!];
      final categoryName = category?.name ?? 'Kategori';
      final walletName = detail.walletsById[event.walletId]?.name ?? 'Dompet';
      final trimmedNote = event.note.trim();
      title = trimmedNote.isNotEmpty ? trimmedNote : categoryName;
      subtitle = '$walletName · $categoryName · $dateText';
      amountText = isIncome
          ? rupiahIncome(event.amount)
          : rupiahExpense(event.amount);
      amountColor = isIncome ? c.positiveInk : c.negativeInk;
      glyph = category != null
          ? categoryIconGlyph(category.iconKey)
          : (isIncome ? CashFlowGlyph.income : CashFlowGlyph.expense);
      colorKey =
          category?.colorKey ??
          (isIncome ? ColorKeyValues.green : ColorKeyValues.red);
    }

    final money = Text(
      amountText,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: amountColor),
    );

    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: divider ? Border(bottom: BorderSide(color: c.border)) : null,
        ),
        child: Row(
          children: [
            CashFlowBadgeIcon(glyph: glyph, colorKey: colorKey),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.mutedInk),
                  ),
                  if (large) ...[const SizedBox(height: 6), money],
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 8), money],
            const SizedBox(width: 8),
            CashFlowIcon(CashFlowGlyph.chevron, color: c.mutedInk, size: 16),
          ],
        ),
      ),
    );

    return InkWell(
      onTap: () => context.push(
        isTransfer
            ? '/transfers/${event.sourceId}'
            : '/transactions/${event.sourceId}',
      ),
      child: rowContent,
    );
  }
}
