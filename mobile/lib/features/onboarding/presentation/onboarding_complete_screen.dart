import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../application/onboarding_controllers.dart';

/// Frozen design `#1430` — Onboarding Completion ("Dompet Anda sudah siap").
///
/// Only reachable AFTER the atomic SQLite onboarding transaction has committed.
/// Tapping "Buka beranda" clears the onboarding stack and opens `/home` so
/// Android Back cannot return to onboarding.
class OnboardingCompleteScreen extends ConsumerWidget {
  const OnboardingCompleteScreen({super.key});

  void _openHome(BuildContext context, WidgetRef ref) {
    ref
        .read(ownerBootstrapControllerProvider.notifier)
        .acknowledgeOnboardingComplete();
    context.go('/home');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final summary = ref
        .watch(ownerBootstrapControllerProvider)
        .completedSummary;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _openHome(context, ref);
        }
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(CashFlowSpace.xl),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - (CashFlowSpace.xl * 2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: CashFlowSpace.xl),
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: c.incomeTint,
                            borderRadius: BorderRadius.circular(
                              CashFlowRadius.field,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: CashFlowIcon(
                            CashFlowGlyph.check,
                            color: c.positiveInk,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xl),
                        Semantics(
                          header: true,
                          child: Text(
                            'Dompet Anda sudah siap',
                            style: textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xs),
                        Text(
                          'Anda bisa mulai mencatat transaksi di beranda.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: c.mutedInk,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xxl),
                        if (summary != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(CashFlowSpace.xl),
                            decoration: BoxDecoration(
                              color: c.hero,
                              borderRadius: BorderRadius.circular(
                                CashFlowRadius.large,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  summary.walletName,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: c.onHero,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  walletTypeLabel(summary.walletType),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: c.heroSoft,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: CashFlowSpace.lg,
                                  ),
                                  child: Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: c.heroLine,
                                  ),
                                ),
                                Text(
                                  'Saldo awal',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: c.heroSoft,
                                  ),
                                ),
                                const SizedBox(height: CashFlowSpace.xs),
                                Text(
                                  rupiah(summary.initialBalance),
                                  style: textTheme.displayLarge?.copyWith(
                                    color: c.onHero,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: CashFlowSpace.lg),
                        Text(
                          'Tersimpan di perangkat • Menunggu sinkronisasi cloud (M6).',
                          style: textTheme.bodySmall?.copyWith(
                            color: c.mutedInk,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: CashFlowSpace.xxl),
                      child: CashFlowButton(
                        label: 'Buka beranda',
                        onPressed: () => _openHome(context, ref),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
