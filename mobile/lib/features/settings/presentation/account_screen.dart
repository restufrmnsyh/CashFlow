import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_shared_widgets.dart';
import '../../reports/presentation/excel_export_sheet.dart';
import '../../synchronization/application/sync_push_worker.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../application/appearance.dart';
import '../application/profile_controllers.dart';
import 'about_screen.dart';
import 'appearance_selector.dart';
import 'settings_widgets.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final previewData = ref.watch(financialFixtureProvider);
    if (!auth.hasActiveOwnerSession && previewData == null) {
      return const SizedBox.shrink();
    }
    final liveProfile = ref.watch(currentProfileProvider);
    final profileName = liveProfile.asData?.value?.displayName;
    final displayName = auth.isDebugPreview
        ? (profileName ?? previewData?.profileName ?? 'Pengguna CashFlow')
        : (profileName ??
              (liveProfile.isLoading
                  ? 'Memuat profil…'
                  : 'Profil belum diatur'));
    final displayEmail = auth.isDebugPreview
        ? (previewData?.email ?? auth.user?.email ?? '')
        : (auth.user?.email ?? '');
    final walletCount = ref.watch(activeWalletCountProvider);
    final pendingSyncCount =
        ref.watch(pendingSyncCountProvider).asData?.value ?? 0;
    final isOffline = auth.isDebugPreview
        ? ref.watch(previewScenarioProvider) == PreviewScenario.offline
        : auth.status == AuthStatus.offlineReturningOwner;
    final syncUiStatus = auth.isDebugPreview
        ? null
        : ref.watch(
            syncCenterControllerProvider.select((state) => state.uiStatus),
          );
    return MainScreenBody(
      storageKey: '/account',
      children: [
        const ScreenHeading(eyebrow: 'AKUN PRIBADI', title: 'Pengaturan'),
        const SizedBox(height: 16),
        ProfileHeader(
          name: displayName,
          email: displayEmail,
          onPressed: () => context.push('/account/profile'),
        ),
        const SizedBox(height: 24),
        const SectionHeading(title: 'Keuangan'),
        const SizedBox(height: 12),
        SurfaceGroup(
          children: [
            SettingsListItem(
              label: 'Dompet',
              icon: CashFlowGlyph.wallet,
              detail: walletCount == null ? null : '$walletCount dompet',
              onPressed: () => context.push('/wallets'),
            ),
            SettingsListItem(
              label: 'Kategori',
              leading: Icon(
                Icons.grid_view_outlined,
                color: CashFlowColors.of(context).brand,
                size: 20,
              ),
              icon: CashFlowGlyph.settings,
              onPressed: () => context.push('/categories'),
            ),
            SettingsListItem(
              label: 'Ekspor rekap Excel',
              leading: Icon(
                Icons.table_chart_outlined,
                color: CashFlowColors.of(context).brand,
                size: 20,
              ),
              icon: CashFlowGlyph.activity,
              detail: '.xlsx',
              divider: false,
              onPressed: () => showExcelExportSheet(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const SectionHeading(title: 'Preferensi'),
        const SizedBox(height: 12),
        SurfaceGroup(
          children: [
            SettingsListItem(
              label: 'Sinkronisasi',
              icon: CashFlowGlyph.cloud,
              trailing: SynchronizationStatusIndicator(
                offline: isOffline,
                pendingCount: pendingSyncCount,
                syncStatus: syncUiStatus,
              ),
              onPressed: () => context.push('/account/sync'),
            ),
            SettingsListItem(
              label: 'Tampilan',
              leading: Icon(
                Icons.dark_mode_outlined,
                color: CashFlowColors.of(context).brand,
                size: 20,
              ),
              icon: CashFlowGlyph.settings,
              detail:
                  ref.watch(appearancePreferenceProvider).asData?.value.label ??
                  'Ikuti sistem',
              onPressed: () => chooseAppearance(context, ref),
            ),
            SettingsListItem(
              label: 'Keamanan dan privasi',
              leading: Icon(
                Icons.verified_user_outlined,
                color: CashFlowColors.of(context).brand,
                size: 20,
              ),
              icon: CashFlowGlyph.check,
              onPressed: () => context.push('/account/security'),
            ),
            SettingsListItem(
              label: 'Tentang aplikasi',
              icon: CashFlowGlyph.info,
              detail: CashFlowAppInfo.version,
              divider: false,
              onPressed: () => context.push('/account/about'),
            ),
          ],
        ),
        const SizedBox(height: 40),
        Material(
          color: CashFlowColors.of(context).surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: CashFlowColors.of(context).border),
          ),
          child: TextButton(
            onPressed: () => _logout(context, ref, pendingSyncCount),
            child: Row(
              children: [
                Icon(
                  Icons.logout,
                  size: 20,
                  color: CashFlowColors.of(context).negativeInk,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Keluar dari akun',
                    style: TextStyle(
                      color: CashFlowColors.of(context).negativeInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _logout(
    BuildContext context,
    WidgetRef ref,
    int pendingSyncCount,
  ) async {
    final auth = ref.read(authControllerProvider);
    final confirmed = await showCashFlowLogoutConfirmation(
      context: context,
      pendingSyncCount: pendingSyncCount,
      isDebugPreview: auth.isDebugPreview,
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(authControllerProvider.notifier).signOut();
    if (context.mounted && !auth.isDebugPreview) {
      context.go('/auth/login');
    }
  }
}
