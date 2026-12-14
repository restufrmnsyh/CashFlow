import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart'
    show PreviewScenario, previewScenarioProvider;
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_models.dart';
import '../application/dashboard_controllers.dart';
import 'dashboard_cards.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _greetingTitle(String? displayName) {
    final trimmed = displayName?.trim() ?? '';
    if (trimmed.isEmpty) return 'Halo';
    final first = trimmed.split(RegExp(r'\s+')).first;
    return 'Halo, $first';
  }

  String? _initials(String? displayName) {
    final trimmed = displayName?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? null : letters;
  }

  Future<void> _selectPeriod(
    BuildContext context,
    WidgetRef ref,
    DashboardState state,
  ) async {
    final chosen = await showCashFlowSheet<MonthPeriod>(
      context: context,
      title: 'Pilih periode',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final period in state.availablePeriods)
            ListTile(
              title: Text(formatIndonesianMonthYear(period)),
              selected: period == state.selectedPeriod,
              trailing: period == state.selectedPeriod
                  ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(period),
            ),
        ],
      ),
    );
    if (chosen != null) {
      ref.read(dashboardSelectedPeriodProvider.notifier).selectPeriod(chosen);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDashboard = ref.watch(dashboardStateProvider);
    final balanceVisible = ref.watch(dashboardBalanceVisibleProvider);
    final today = ref.watch(cashFlowClockProvider).todayJakarta();
    final c = CashFlowColors.of(context);
    final auth = ref.watch(authControllerProvider);
    final offline = auth.isDebugPreview
        ? ref.watch(previewScenarioProvider) == PreviewScenario.offline
        : auth.status == AuthStatus.offlineReturningOwner;

    return asyncDashboard.when(
      loading: () => MainScreenBody(
        storageKey: '/home',
        children: [
          ScreenHeading(
            eyebrow: formatIndonesianWeekdayAndDateUpper(today),
            title: 'Halo',
            trailing: IconButton(
              tooltip: 'Profil pengguna',
              onPressed: () => context.push('/account/profile'),
              style: IconButton.styleFrom(backgroundColor: c.brandTint),
              icon: Icon(Icons.person_outline, color: c.brand, size: 20),
            ),
          ),
          const SizedBox(height: 24),
          const Center(child: CashFlowLoadingState(label: 'Memuat ringkasan…')),
        ],
      ),
      error: (error, _) => MainScreenBody(
        storageKey: '/home',
        children: [
          ScreenHeading(
            eyebrow: formatIndonesianWeekdayAndDateUpper(today),
            title: 'Halo',
            trailing: IconButton(
              tooltip: 'Profil pengguna',
              onPressed: () => context.push('/account/profile'),
              style: IconButton.styleFrom(backgroundColor: c.brandTint),
              icon: Icon(Icons.person_outline, color: c.brand, size: 20),
            ),
          ),
          const SizedBox(height: 24),
          CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(dashboardStateProvider),
          ),
        ],
      ),
      data: (state) {
        if (state == null) return const SizedBox.shrink();

        final initials = _initials(state.profile?.displayName);
        final large = MediaQuery.textScalerOf(context).scale(14) > 20;
        final walletWidth = large ? 210.0 : 124.0;
        final double walletHeight = state.activeWallets.isEmpty
            ? 0
            : state.activeWallets
                  .map(
                    (item) => WalletCard.requiredHeight(
                      context,
                      walletWidth,
                      item.wallet.name,
                      balanceVisible ? rupiah(item.balance) : '••••••',
                      typeLabel: walletTypeLabel(item.wallet.type),
                    ),
                  )
                  .reduce((left, right) => left > right ? left : right);

        return MainScreenBody(
          storageKey: '/home',
          children: [
            ScreenHeading(
              eyebrow: formatIndonesianWeekdayAndDateUpper(state.today),
              title: _greetingTitle(state.profile?.displayName),
              trailing: IconButton(
                tooltip: 'Profil pengguna',
                onPressed: () => context.push('/account/profile'),
                style: IconButton.styleFrom(backgroundColor: c.brandTint),
                icon: initials != null
                    ? Text(
                        initials,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: c.brand),
                      )
                    : Icon(Icons.person_outline, color: c.brand, size: 20),
              ),
            ),
            const SizedBox(height: 16),
            if (offline) ...[
              const CashFlowOfflineBanner(),
              const SizedBox(height: 16),
            ],
            BalanceCard(
              balance: state.totalBalance,
              income: state.monthlyIncome,
              expense: state.monthlyExpense,
              visible: balanceVisible,
              periodLabel: formatIndonesianShortMonthYear(state.selectedPeriod),
              onSelectPeriod: () => _selectPeriod(context, ref, state),
              archivedNote: state.hasArchivedWallets
                  ? 'Termasuk saldo dompet diarsipkan'
                  : null,
              onToggle: () =>
                  ref.read(dashboardBalanceVisibleProvider.notifier).toggle(),
            ),
            const SizedBox(height: 8),
            SectionHeading(
              title: 'Dompet saya',
              actionLabel: 'Lihat dompet',
              onAction: () => context.push('/wallets'),
            ),
            const SizedBox(height: 4),
            if (state.activeWallets.isEmpty)
              SurfaceGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Belum ada dompet',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tambahkan dompet untuk mulai mencatat keuangan.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.mutedInk),
                        ),
                        const SizedBox(height: 12),
                        CashFlowButton(
                          label: 'Tambah dompet',
                          kind: CashFlowButtonKind.secondary,
                          onPressed: () => context.push('/wallets/new'),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                height: walletHeight,
                child: ListView.separated(
                  key: const PageStorageKey('wallet-rail'),
                  scrollDirection: Axis.horizontal,
                  itemCount: state.activeWallets.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final item = state.activeWallets[index];
                    return SizedBox(
                      width: walletWidth,
                      child: WalletCard(
                        name: item.wallet.name,
                        amount: item.balance,
                        visible: balanceVisible,
                        glyph: walletIconGlyph(item.wallet.iconKey),
                        colorKey: item.wallet.colorKey,
                        typeLabel: walletTypeLabel(item.wallet.type),
                        onPressed: () =>
                            context.push('/wallets/${item.wallet.id}'),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 20),
            SafeToSpendCard(
              calculation: state.safeToSpend,
              visible: balanceVisible,
              onPressed: () => context.push('/safe-to-spend'),
            ),
            const SizedBox(height: 4),
            SectionHeading(
              title: 'Transaksi terbaru',
              actionLabel: 'Lihat semua',
              onAction: () => context.go('/activity'),
            ),
            if (state.recentActivities.isEmpty)
              SurfaceGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Belum ada transaksi',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Catat pemasukan, pengeluaran, atau transfer melalui tombol Tambah.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.mutedInk),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            else
              SurfaceGroup(
                children: [
                  for (var i = 0; i < state.recentActivities.length; i++)
                    CanonicalActivityRow(
                      event: state.recentActivities[i],
                      walletsById: state.walletsById,
                      categoriesById: state.categoriesById,
                      divider: i < state.recentActivities.length - 1,
                      onPressed: () {
                        final event = state.recentActivities[i];
                        context.push(
                          event.eventKind == 'transfer'
                              ? '/transfers/${event.sourceId}'
                              : '/transactions/${event.sourceId}',
                        );
                      },
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
