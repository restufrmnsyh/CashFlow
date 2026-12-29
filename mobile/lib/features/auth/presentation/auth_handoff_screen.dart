import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/onboarding_bootstrap_policy.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../onboarding/application/onboarding_controllers.dart';
import '../../onboarding/domain/onboarding_models.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_models.dart';
import 'auth_shared_widgets.dart';

/// Honest authenticated holding / handoff boundary at `/onboarding`.
///
/// Displayed whenever an authenticated owner cannot safely enter onboarding or
/// the financial shell yet (fail-closed M5C.1 ownership/bootstrap guard):
/// - Existing remote cloud history/tombstones requiring M6B initial cloud replay,
/// - Failed read-only remote cloud footprint check,
/// - Uninitialized owner offline,
/// - Production/release build or non-allowlisted staging/local account without
///   M6B cloud bootstrap, or
/// - Legacy debug onboarding preview (`debugOnboardingProvider == false`).
class AuthHandoffScreen extends ConsumerStatefulWidget {
  const AuthHandoffScreen({super.key});

  @override
  ConsumerState<AuthHandoffScreen> createState() => _AuthHandoffScreenState();
}

class _AuthHandoffScreenState extends ConsumerState<AuthHandoffScreen> {
  bool _loggingOut = false;
  bool _refreshing = false;
  bool _retryingBootstrap = false;

  Future<void> _handleRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await ref.read(authControllerProvider.notifier).refreshSession();
      if (mounted) {
        await ref
            .read(ownerBootstrapControllerProvider.notifier)
            .retryEvaluation();
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _handleRetryBootstrap() async {
    if (_retryingBootstrap) return;
    setState(() => _retryingBootstrap = true);
    try {
      await ref
          .read(ownerBootstrapControllerProvider.notifier)
          .retryEvaluation();
    } finally {
      if (mounted) {
        setState(() => _retryingBootstrap = false);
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

  String _blockReasonMessage(OwnerBootstrapState bootstrap) {
    switch (bootstrap.blockReason) {
      case BootstrapBlockReason.remoteHistoryRequiresReplay:
        return 'Akun ini sudah memiliki riwayat data cloud. Pemulihan awal data cloud wajib selesai sebelum membuka beranda atau penyiapan awal, sehingga CashFlow tidak akan menimpa akun dengan dompet kosong.';
      case BootstrapBlockReason.remoteCheckFailed:
        return bootstrap.authFailure?.userMessage ??
            'Tidak dapat memeriksa status data cloud akun saat ini. Coba periksa ulang saat koneksi stabil.';
      case BootstrapBlockReason.offlineUninitialized:
        return 'Perangkat belum memiliki data lokal yang selesai disiapkan untuk akun ini. Hubungkan ke internet untuk memverifikasi akun.';
      case BootstrapBlockReason.syncOwnerNotAuthorized:
        return 'Akun Anda berhasil masuk, tetapi akses sinkronisasi cloud belum diotorisasi untuk akun ini. Hubungi pengelola aplikasi untuk aktivasi, lalu ketuk Periksa ulang.';
      case BootstrapBlockReason.productionNoBypass:
        return 'Pemulihan awal data cloud belum aktif pada build ini. CashFlow tidak menganggap database lokal yang kosong sebagai akun cloud baru.';
      case BootstrapBlockReason.stagingOwnerNotAuthorized:
      case BootstrapBlockReason.localFixtureNotAuthorized:
      case null:
        return 'Penyiapan akun memerlukan pemulihan awal data cloud atau otorisasi khusus. CashFlow tidak menganggap database lokal yang kosong sebagai akun cloud kosong.';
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
    final bootstrap = ref.watch(ownerBootstrapControllerProvider);
    final isOffline = auth.status == AuthStatus.offlineReturningOwner;
    final isRefreshingSession =
        _refreshing || auth.status == AuthStatus.sessionRefreshPending;
    final canRetryRemoteCheck =
        bootstrap.blockReason == BootstrapBlockReason.remoteCheckFailed ||
        bootstrap.blockReason == BootstrapBlockReason.syncOwnerNotAuthorized ||
        bootstrap.status == OwnerBootstrapStatus.storageFailure;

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
              if (bootstrap.blockReason ==
                  BootstrapBlockReason.remoteCheckFailed) ...[
                CashFlowValidationBanner(
                  message: _blockReasonMessage(bootstrap),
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
                      _blockReasonMessage(bootstrap),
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
              if (!isOffline && canRetryRemoteCheck) ...[
                CashFlowButton(
                  label: 'Periksa ulang',
                  kind: CashFlowButtonKind.secondary,
                  loading: _retryingBootstrap,
                  onPressed: _loggingOut ? null : _handleRetryBootstrap,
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
