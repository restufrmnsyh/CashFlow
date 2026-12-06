import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/wallet_controllers.dart';

class WalletListScreen extends ConsumerWidget {
  const WalletListScreen({super.key});

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(walletListProvider);
    final c = CashFlowColors.of(context);

    return Scaffold(
      appBar: CashFlowAppBar(
        title: 'Dompet saya',
        onBack: () => _goBack(context),
      ),
      body: asyncState.when(
        loading: () =>
            const Center(child: CashFlowLoadingState(label: 'Memuat dompet…')),
        error: (error, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(walletListProvider),
          ),
        ),
        data: (state) {
          final subtitle = state.archivedWallets.isEmpty
              ? '${state.activeWallets.length} dompet aktif'
              : '${state.activeWallets.length} dompet aktif · '
                    '${state.archivedWallets.length} diarsipkan';

          return Column(
            children: [
              Expanded(
                child: ListView(
                  key: const PageStorageKey('/wallets'),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  children: [
                    _TotalWalletBalanceCard(
                      totalBalance: state.totalBalance,
                      subtitle: subtitle,
                    ),
                    const SizedBox(height: 24),
                    if (state.isEmpty)
                      CashFlowEmptyState(
                        title: 'Belum ada dompet',
                        message: 'Tambahkan dompet pertama untuk mulai mencatat saldo dan transaksi di perangkat.',
                        actionLabel: 'Tambah dompet',
                        onAction: () => context.push('/wallets/new'),
                      )
                    else ...[
                      const SectionHeading(title: 'Dompet aktif'),
                      const SizedBox(height: 12),
                      if (state.activeWallets.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: c.border),
                          ),
                          child: Text(
                            'Belum ada dompet aktif. Tambahkan dompet baru untuk mencatat transaksi berikutnya.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: c.mutedInk),
                          ),
                        )
                      else
                        for (final item in state.activeWallets) ...[
                          WalletListItemCard(
                            item: item,
                            onPressed: () =>
                                context.push('/wallets/${item.wallet.id}'),
                          ),
                          const SizedBox(height: 12),
                        ],
                      if (state.archivedWallets.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const SectionHeading(title: 'Dompet diarsipkan'),
                        const SizedBox(height: 4),
                        Text(
                          'Saldo dompet diarsipkan tetap masuk dalam total saldo dan riwayat tetap tersimpan.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.mutedInk),
                        ),
                        const SizedBox(height: 12),
                        for (final item in state.archivedWallets) ...[
                          WalletListItemCard(
                            item: item,
                            onPressed: () =>
                                context.push('/wallets/${item.wallet.id}'),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ],
                  ],
                ),
              ),
              if (!state.isEmpty)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: CashFlowButton(
                      label: 'Tambah dompet',
                      onPressed: () => context.push('/wallets/new'),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TotalWalletBalanceCard extends StatelessWidget {
  const _TotalWalletBalanceCard({
    required this.totalBalance,
    required this.subtitle,
  });

  final int totalBalance;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.hero,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Saldo semua dompet',
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: c.heroSoft),
          ),
          const SizedBox(height: 8),
          Text(
            rupiah(totalBalance),
            style: Theme.of(context).textTheme.displayLarge
                ?.copyWith(color: c.onHero),
          ),
          const SizedBox(height: 12),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.heroSoft),
          ),
        ],
      ),
    );
  }
}

class WalletListItemCard extends StatelessWidget {
  const WalletListItemCard({
    super.key,
    required this.item,
    required this.onPressed,
  });

  final WalletWithBalance item;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final wallet = item.wallet;
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final typeText = wallet.isArchived
        ? '${walletTypeLabel(wallet.type)} · Diarsipkan'
        : walletTypeLabel(wallet.type);
    final amountWidget = Text(
      rupiah(item.balance),
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: item.balance < 0 ? c.negativeInk : c.ink),
    );

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              CashFlowBadgeIcon(
                glyph: walletIconGlyph(wallet.iconKey),
                colorKey: wallet.colorKey,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      typeText,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    if (large) ...[const SizedBox(height: 8), amountWidget],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 12), amountWidget],
              const SizedBox(width: 8),
              CashFlowIcon(CashFlowGlyph.chevron, color: c.mutedInk, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}
