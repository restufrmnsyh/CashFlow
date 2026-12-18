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

/// Boot and saved-session splash matching frozen exports #1252 and #4626.
///
/// Displays retry guidance if bootstrap or local storage fails; never silently
/// falls back to an empty financial database.
class SplashBootScreen extends ConsumerWidget {
  const SplashBootScreen({super.key});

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
    final statusLabel = pulling
        ? (progress == null
              ? 'Mengambil data akun dari cloud…'
              : 'Memulihkan catatan akun: ' +
                    progress.cursor.toString() +
                    ' dari ' +
                    progress.highWater.toString())
        : auth.returningOwner != null
        ? 'Memeriksa sesi tersimpan…'
        : 'Keuangan pribadi';

    return Scaffold(
      backgroundColor: c.hero,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(CashFlowSpace.xl),
            child: Semantics(
              liveRegion: true,
              label: 'CashFlow, $statusLabel',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CashFlow',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      color: c.onHero,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: CashFlowSpace.sm),
                  Text(
                    statusLabel,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: c.heroSoft),
                  ),
                  const SizedBox(height: CashFlowSpace.xl),
                  if (CashFlowMotion.reduced(context))
                    Icon(Icons.hourglass_empty, color: c.heroSoft, size: 20)
                  else
                    SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(c.heroSoft),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
