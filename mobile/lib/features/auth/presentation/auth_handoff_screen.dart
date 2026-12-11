import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_models.dart';
import 'auth_shared_widgets.dart';

/// Honest authenticated holding / handoff boundary at `/onboarding`.
///
/// For debug onboarding preview mode, preserves the prior placeholder message.
/// For real Supabase authenticated accounts in M5B, displays verified identity,
/// owner-isolated local store readiness, honest M5C onboarding / M6 cloud
/// bootstrap boundary notice (never assuming an empty local DB proves an empty
/// cloud account), and real logout confirmation & session teardown.
class AuthHandoffScreen extends ConsumerStatefulWidget {
  const AuthHandoffScreen({super.key});

  @override
  ConsumerState<AuthHandoffScreen> createState() => _AuthHandoffScreenState();
}

class _AuthHandoffScreenState extends ConsumerState<AuthHandoffScreen> {
  bool _loggingOut = false;
  bool _refreshing = false;

  Future<void> _handleRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await ref.read(authControllerProvider.notifier).refreshSession();
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _handleLogout() async {
    if (_loggingOut) return;
    final auth = ref.read(authControllerProvider);
    final pendingCount = ref.read(pendingSyncCountProvider).asData?.value ?? 0;
    final confirmed = await showCashFlowLogoutConfirmation(
      context: context,
      pendingSyncCount: pendingCount,
      isDebugPreview: auth.isDebugPreview,
    );
    if (!confirmed || !mounted) return;

    setState(() => _loggingOut = true);
    try {
      await ref.read(authControllerProvider.notifier).signOut();
      if (mounted) {
        context.go('/auth/login');
      }
    } finally {
      if (mounted) {
        setState(() => _loggingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    // Debug onboarding gate keeps the legacy M1A/M4 placeholder copy intact.
    if (auth.isDebugPreview) {
      return Scaffold(
        appBar: const CashFlowAppBar(title: 'CashFlow'),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(CashFlowSpace.xl),
            child: const CashFlowEmptyState(
              title: 'Penyiapan akun belum tersedia',
              message: 'CashFlow masih dalam pengembangan. Akun dan data keuangan belum dapat digunakan.',
            ),
          ),
        ),
      );
    }

    final user = auth.user;
    final isOffline = auth.status == AuthStatus.offlineReturningOwner;
    final isRefreshingSession =
        _refreshing || auth.status == AuthStatus.sessionRefreshPending;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: const CashFlowAppBar(title: 'Akun terverifikasi'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(CashFlowSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthSuccessBadge(),
              const SizedBox(height: CashFlowSpace.xl),
              Semantics(
                header: true,
                child: Text('Sesi akun aktif', style: textTheme.headlineMedium),
              ),
              const SizedBox(height: CashFlowSpace.xs),
              Text(
                'Anda masuk dengan akun berikut. Penyimpanan lokal perangkat sudah diisolasi khusus untuk pemilik akun ini.',
                style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
              ),
              const SizedBox(height: CashFlowSpace.lg),
              if (isOffline) ...[
                const CashFlowOfflineBanner(
                  message: 'Tidak dapat menyegarkan sesi ke server saat ini. Coba lagi saat koneksi tersedia.',
                ),
                const SizedBox(height: CashFlowSpace.md),
              ],
              Container(
                padding: const EdgeInsets.all(CashFlowSpace.lg),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(CashFlowRadius.field),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Email akun',
                      style: textTheme.labelMedium?.copyWith(color: c.mutedInk),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user?.email ?? '-',
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: CashFlowSpace.md),
                    Text(
                      'Status penyiapan & sinkronisasi',
                      style: textTheme.labelMedium?.copyWith(color: c.mutedInk),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Penyiapan akun produksi (M5C) dan pemulihan awal data cloud (M6) belum diaktifkan pada tahap ini. CashFlow tidak menganggap database lokal yang kosong sebagai akun cloud kosong.',
                      style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: CashFlowSpace.xl),
              if (isOffline) ...[
                CashFlowButton(
                  label: 'Periksa sesi lagi',
                  kind: CashFlowButtonKind.secondary,
                  loading: isRefreshingSession,
                  onPressed: _loggingOut ? null : _handleRefresh,
                ),
                const SizedBox(height: CashFlowSpace.md),
              ],
              CashFlowButton(
                label: 'Keluar dari akun',
                kind: CashFlowButtonKind.secondary,
                loading: _loggingOut,
                onPressed: _handleLogout,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
