import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../application/auth_controllers.dart';
import 'auth_shared_widgets.dart';

/// Welcome screen matching frozen export #1254 (`Selamat datang`).
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final config = ref.watch(supabaseConfigProvider);
    final hasAdapterOverride = ref.watch(authAdapterOverrideProvider) != null;
    final configError = !hasAdapterOverride
        ? switch (config) {
            SupabaseConfigReady() => null,
            SupabaseConfigMissing(:final message) => message,
            SupabaseConfigInvalid(:final message) => message,
          }
        : null;

    return AuthScreenScaffold(
      bottomFooter: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CashFlowButton(
            label: 'Buat akun',
            onPressed: () {
              ref.read(authControllerProvider.notifier).clearLastFailure();
              context.go('/auth/register');
            },
          ),
          const SizedBox(height: CashFlowSpace.md),
          CashFlowButton(
            label: 'Masuk ke akun',
            kind: CashFlowButtonKind.secondary,
            onPressed: () {
              ref.read(authControllerProvider.notifier).clearLastFailure();
              context.go('/auth/login');
            },
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: CashFlowSpace.sm),
          Text(
            'CashFlow',
            style: textTheme.titleLarge?.copyWith(
              color: c.brand,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: CashFlowSpace.xxl),
          Semantics(
            label: 'Contoh ringkasan saldo dompet CashFlow',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.all(CashFlowSpace.xl),
                decoration: BoxDecoration(
                  color: c.hero,
                  borderRadius: BorderRadius.circular(CashFlowRadius.card),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Contoh ringkasan',
                      style: textTheme.labelMedium?.copyWith(color: c.heroSoft),
                    ),
                    const SizedBox(height: CashFlowSpace.md),
                    Text(
                      'Total saldo',
                      style: textTheme.bodyMedium?.copyWith(color: c.heroSoft),
                    ),
                    const SizedBox(height: CashFlowSpace.xs),
                    Text(
                      'Rp5.245.000',
                      style: textTheme.displayMedium?.copyWith(
                        color: c.onHero,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: CashFlowSpace.lg),
                    Divider(color: c.heroLine, height: 1),
                    const SizedBox(height: CashFlowSpace.md),
                    Row(
                      children: [
                        CashFlowIcon(
                          CashFlowGlyph.wallet,
                          color: c.heroSoft,
                          size: 18,
                        ),
                        const SizedBox(width: CashFlowSpace.sm),
                        Expanded(
                          child: Text(
                            'BCA, DANA, dan tunai',
                            style: textTheme.bodyMedium?.copyWith(
                              color: c.heroSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: CashFlowSpace.xxl),
          Semantics(
            header: true,
            child: Text(
              'Keuangan dalam satu catatan',
              style: textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: CashFlowSpace.sm),
          Text(
            'Pantau saldo dompet, pengeluaran, dan sisa anggaran harian.',
            style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
          ),
          if (configError != null) ...[
            const SizedBox(height: CashFlowSpace.lg),
            AuthInlineBanner(message: configError, isWarning: true),
          ],
        ],
      ),
    );
  }
}
