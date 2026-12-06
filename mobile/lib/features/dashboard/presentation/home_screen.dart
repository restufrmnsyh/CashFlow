import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart';
import '../../../app/preview/preview_states.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/screen_layout.dart';
import 'dashboard_cards.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _balanceVisible = true;
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(financialFixtureProvider);
    if (data == null) return const SizedBox.shrink();
    final c = CashFlowColors.of(context);
    final state = previewStatePanel(
      ref,
      emptyTitle: 'Belum ada dompet',
      emptyMessage: 'Tambahkan dompet untuk mulai mencatat.',
    );
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final walletWidth = large ? 200.0 : 112.0;
    final walletHeight = data.wallets
        .map(
          (wallet) => WalletCard.requiredHeight(
            context,
            walletWidth,
            wallet.name,
            _balanceVisible ? rupiah(wallet.balance) : '••••••',
          ),
        )
        .reduce((left, right) => left > right ? left : right);
    return MainScreenBody(
      storageKey: '/home',
      children: [
        ScreenHeading(
          eyebrow: 'SELASA, 24 NOVEMBER',
          title: 'Halo, Nadira',
          trailing: IconButton(
            tooltip: 'Profil Nadira — data contoh',
            onPressed: () => context.push('/account/profile'),
            style: IconButton.styleFrom(backgroundColor: c.brandTint),
            icon: Text(
              'NP',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: c.brand),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (state != null)
          state
        else ...[
          if (ref.watch(previewScenarioProvider) ==
              PreviewScenario.offline) ...[
            const CashFlowOfflineBanner(
              message: 'Mode luring · pratinjau data contoh.',
            ),
            const SizedBox(height: 16),
          ],
          BalanceCard(
            balance: data.totalBalance,
            income: data.income,
            expense: data.expense,
            visible: _balanceVisible,
            onToggle: () => setState(() => _balanceVisible = !_balanceVisible),
          ),
          const SizedBox(height: 8),
          SectionHeading(
            title: 'Dompet saya',
            actionLabel: 'Lihat dompet',
            onAction: () => context.push('/wallets'),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: walletHeight,
            child: ListView.separated(
              key: const PageStorageKey('wallet-rail'),
              scrollDirection: Axis.horizontal,
              itemCount: data.wallets.length,
              separatorBuilder: (_, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final wallet = data.wallets[index];
                return SizedBox(
                  width: walletWidth,
                  child: WalletCard(
                    name: wallet.name,
                    amount: wallet.balance,
                    cash: index == 2,
                    visible: _balanceVisible,
                    glyph: [
                      CashFlowGlyph.bank,
                      CashFlowGlyph.wallet,
                      CashFlowGlyph.cash,
                    ][index],
                    onPressed: () => context.push('/wallets'),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          SafeToSpendCard(
            dailyAmount: data.safeDaily,
            onPressed: () => context.push('/safe-to-spend'),
          ),
          const SizedBox(height: 4),
          SectionHeading(
            title: 'Transaksi terbaru',
            actionLabel: 'Lihat semua',
            onAction: () => context.go('/activity'),
          ),
          SurfaceGroup(
            children: [
              for (final entry in data.visibleEntries.take(3))
                TransactionRow(
                  entry: entry,
                  divider: entry.id != 'shopping',
                  walletLabel: entry.kind == EntryKind.transfer
                      ? '${data.walletName(entry.walletId)} → ${data.walletName(entry.destinationId!)}'
                      : '${data.walletName(entry.walletId)} · ${categoryName(entry.category)}',
                  onPressed: () {
                    if (entry.kind == EntryKind.transfer) {
                      context.push('/transfers/${entry.id}');
                    } else {
                      showCashFlowSnackbar(
                        context,
                        'Data contoh pratinjau — catat transaksi nyata melalui tombol Tambah.',
                      );
                    }
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
