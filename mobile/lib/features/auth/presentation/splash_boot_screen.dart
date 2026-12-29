import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/bootstrap.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/feedback.dart';
import '../../onboarding/application/onboarding_controllers.dart';
import '../../onboarding/domain/onboarding_models.dart';
import '../../settings/application/appearance.dart';
import '../../synchronization/application/sync_push_worker.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_failure.dart';

/// Official CashFlow boot and saved-session splash screen.
///
/// Continues seamlessly from the native Android launch splash (#3734A8 Brand
/// Indigo + Flow Rupiah mark) without artificial delay, and displays retry
/// guidance if bootstrap or local storage fails.
class SplashBootScreen extends ConsumerWidget {
  const SplashBootScreen({super.key});

  static const _brandIndigo = Color(0xFF3734A8);
  static const _mintAccent = Color(0xFF65D6AF);
  static const _tagline = 'Kendalikan arus, tentukan arah.';
  static const _logoAssetPath = 'assets/branding/flow_rupiah_mark.png';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(appGateStateProvider);
    final auth = ref.watch(authControllerProvider);
    final ownerBootstrap = ref.watch(ownerBootstrapControllerProvider);
    final c = CashFlowColors.of(context);

    if (bootstrap.hasError) {
      final isOwnerDbFailure =
          ownerBootstrap.status == OwnerBootstrapStatus.storageFailure;
      final errorMessage = isOwnerDbFailure
          ? (ownerBootstrap.storageFailure?.message ??
                'Database lokal akun belum dapat dibuka. Coba lagi.')
          : (auth.lastFailure?.userMessage ??
                'Pengaturan perangkat atau sesi akun belum dapat dibaca.');
      return Scaffold(
        backgroundColor: c.canvas,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(CashFlowSpace.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CashFlowErrorState(
                    message: errorMessage,
                    onRetry: () {
                      if (isOwnerDbFailure) {
                        ref
                            .read(ownerBootstrapControllerProvider.notifier)
                            .retryEvaluation();
                      } else {
                        ref.invalidate(appearancePreferenceProvider);
                        ref.invalidate(coldStartBootstrapProvider);
                        ref.invalidate(applicationBootstrapProvider);
                      }
                    },
                  ),
                  if (auth.lastFailure is AuthStorageFailure ||
                      isOwnerDbFailure)
                    TextButton(
                      onPressed: ref
                          .read(authControllerProvider.notifier)
                          .signOut,
                      child: const Text('Bersihkan sesi'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final pulling =
        ownerBootstrap.status == OwnerBootstrapStatus.loading &&
        ref.watch(syncPullEnabledProvider);
    final progress = pulling
        ? ref.watch(
            syncCenterControllerProvider.select((state) => state.pullProgress),
          )
        : null;
    final String? statusDetail = pulling
        ? (progress == null
              ? 'Mengambil data akun dari cloud…'
              : 'Memulihkan catatan akun: ${progress.cursor} dari ${progress.highWater}')
        : auth.returningOwner != null
        ? 'Memeriksa sesi tersimpan…'
        : null;
    final reducedMotion = CashFlowMotion.reduced(context);

    final brandContent = Semantics(
      liveRegion: true,
      label: statusDetail == null
          ? 'CashFlow, $_tagline'
          : 'CashFlow, $_tagline $statusDetail',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            _logoAssetPath,
            width: 136,
            height: 136,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: CashFlowSpace.md),
          Text(
            'CashFlow',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displayMedium
                ?.copyWith(color: c.onHero, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: CashFlowSpace.xs),
          Text(
            _tagline,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.heroSoft),
          ),
          if (statusDetail != null) ...[
            const SizedBox(height: CashFlowSpace.sm),
            Text(
              statusDetail,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.heroSoft),
            ),
          ],
          const SizedBox(height: CashFlowSpace.xl),
          if (reducedMotion)
            Icon(Icons.hourglass_empty, color: c.heroSoft, size: 20)
          else
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(_mintAccent),
              ),
            ),
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: _brandIndigo,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: _brandIndigo,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(CashFlowSpace.xl),
              child: reducedMotion
                  ? brandContent
                  : TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0.0, end: 1.0),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      builder: (context, value, child) => Opacity(
                        opacity: 0.85 + (0.15 * value),
                        child: Transform.scale(
                          scale: 0.97 + (0.03 * value),
                          child: child,
                        ),
                      ),
                      child: brandContent,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
