import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/presentation/auth_handoff_screen.dart';
import '../../auth/presentation/auth_shared_widgets.dart';
import '../application/onboarding_controllers.dart';
import '../domain/onboarding_models.dart';

/// Entry point at `/onboarding`.
///
/// Renders [OnboardingWelcomeScreen] (`#1406`) ONLY when the fail-closed
/// ownership/bootstrap guard explicitly authorizes local-only onboarding.
/// Otherwise renders [AuthHandoffScreen] explaining why M6 cloud replay or
/// explicit fixture authorization is required.
class OnboardingEntryScreen extends ConsumerWidget {
  const OnboardingEntryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth.isDebugPreview) {
      return const AuthHandoffScreen();
    }
    final bootstrap = ref.watch(ownerBootstrapControllerProvider);
    if (bootstrap.status == OwnerBootstrapStatus.authorizedOnboarding) {
      return const OnboardingWelcomeScreen();
    }
    return const AuthHandoffScreen();
  }
}

/// Frozen design `#1406` — Onboarding Welcome ("Selamat datang di CashFlow").
class OnboardingWelcomeScreen extends ConsumerStatefulWidget {
  const OnboardingWelcomeScreen({super.key});

  @override
  ConsumerState<OnboardingWelcomeScreen> createState() =>
      _OnboardingWelcomeScreenState();
}

class _OnboardingWelcomeScreenState
    extends ConsumerState<OnboardingWelcomeScreen> {
  bool _loggingOut = false;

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
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final bootstrap = ref.watch(ownerBootstrapControllerProvider);

    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              CashFlowSpace.xl,
              CashFlowSpace.lg,
              CashFlowSpace.xl,
              CashFlowSpace.xl,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - (CashFlowSpace.xl * 2),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'CashFlow',
                            style: textTheme.titleMedium?.copyWith(
                              color: c.brand,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextButton(
                            onPressed: _loggingOut ? null : _handleLogout,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(
                                CashFlowSize.touchTarget,
                                CashFlowSize.touchTarget,
                              ),
                              foregroundColor: c.mutedInk,
                            ),
                            child: const Text('Keluar'),
                          ),
                        ],
                      ),
                      const SizedBox(height: CashFlowSpace.xxl),
                      Semantics(
                        header: true,
                        child: Text(
                          'Selamat datang di CashFlow',
                          style: textTheme.headlineMedium,
                        ),
                      ),
                      const SizedBox(height: CashFlowSpace.sm),
                      Text(
                        'Siapkan profil dan satu dompet untuk mulai mencatat keuangan Anda.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: c.mutedInk,
                        ),
                      ),
                      const SizedBox(height: CashFlowSpace.xxl),
                      Container(
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(
                            CashFlowRadius.card,
                          ),
                          border: Border.all(color: c.border),
                        ),
                        padding: const EdgeInsets.all(CashFlowSpace.lg),
                        child: Column(
                          children: [
                            _OnboardingStepRow(
                              icon: Icon(
                                Icons.person_outline,
                                color: c.brand,
                                size: 22,
                              ),
                              title: 'Profil pribadi',
                              subtitle: 'Nama yang tampil di beranda',
                            ),
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 60,
                                top: CashFlowSpace.md,
                                bottom: CashFlowSpace.md,
                              ),
                              child: Divider(
                                height: 1,
                                thickness: 1,
                                color: c.border,
                              ),
                            ),
                            _OnboardingStepRow(
                              icon: CashFlowIcon(
                                CashFlowGlyph.wallet,
                                color: c.brand,
                                size: 22,
                              ),
                              title: 'Dompet pertama',
                              subtitle: 'Jenis dompet dan saldo awal',
                            ),
                          ],
                        ),
                      ),
                      if (bootstrap.authorizationNote != null) ...[
                        const SizedBox(height: CashFlowSpace.lg),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: CashFlowSpace.md,
                            vertical: CashFlowSpace.sm,
                          ),
                          decoration: BoxDecoration(
                            color: c.brandTint,
                            borderRadius: BorderRadius.circular(
                              CashFlowRadius.field,
                            ),
                          ),
                          child: Text(
                            bootstrap.cloudBootstrapComplete
                                ? 'Data disimpan di perangkat dan siap disinkronkan ke cloud.'
                                : 'Data disimpan secara lokal di perangkat. Sinkronisasi cloud belum aktif.',
                            style: textTheme.bodySmall?.copyWith(
                              color: c.brand,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: CashFlowSpace.xxl),
                    child: CashFlowButton(
                      label: 'Atur profil',
                      onPressed: _loggingOut
                          ? null
                          : () => context.push('/onboarding/profile'),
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

class _OnboardingStepRow extends StatelessWidget {
  const _OnboardingStepRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final Widget icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: c.brandTint,
            borderRadius: BorderRadius.circular(CashFlowRadius.field),
          ),
          alignment: Alignment.center,
          child: icon,
        ),
        const SizedBox(width: CashFlowSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shared 2-step progress indicator for `#1414` and `#1422`.
class OnboardingStepProgressBar extends StatelessWidget {
  const OnboardingStepProgressBar({super.key, required this.currentStep});

  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Langkah $currentStep dari 2',
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.brand,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: currentStep >= 2 ? c.brand : c.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: CashFlowSpace.md),
        ExcludeSemantics(
          child: Text(
            'Langkah $currentStep dari 2',
            style: textTheme.labelMedium?.copyWith(color: c.brand),
          ),
        ),
      ],
    );
  }
}
