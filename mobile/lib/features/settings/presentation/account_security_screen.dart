import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_models.dart';

/// Frozen design `#2384` — Keamanan akun (`/account/security`).
///
/// Displays the authenticated sign-in method (`Email dan kata sandi`) and
/// provides the provider-backed password change route
/// (`/account/security/password`, `#2376`). Email change, Google Sign-In,
/// MFA, and account deletion remain deferred out of MVP scope with zero dead
/// controls.
class AccountSecurityScreen extends ConsumerWidget {
  const AccountSecurityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authControllerProvider);
    final isOffline = auth.status == AuthStatus.offlineReturningOwner;
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: const CashFlowAppBar(title: 'Keamanan akun'),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              CashFlowSpace.xl,
              CashFlowSpace.md,
              CashFlowSpace.xl,
              CashFlowSpace.xl,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - CashFlowSpace.xl,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: c.brandTint,
                          borderRadius: BorderRadius.circular(
                            CashFlowRadius.field,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.verified_user_outlined,
                          color: c.brand,
                          size: 24,
                        ),
                      ),
                      const SizedBox(height: CashFlowSpace.xl),
                      Semantics(
                        header: true,
                        child: Text(
                          'Akses akun',
                          style: textTheme.headlineMedium,
                        ),
                      ),
                      const SizedBox(height: CashFlowSpace.xs),
                      Text(
                        'Kelola kata sandi dan cara masuk ke akun CashFlow.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: c.mutedInk,
                        ),
                      ),
                      const SizedBox(height: CashFlowSpace.xl),
                      if (isOffline) ...[
                        const CashFlowOfflineBanner(
                          message: 'Mengubah kata sandi memerlukan koneksi internet dan sesi online aktif.',
                        ),
                        const SizedBox(height: CashFlowSpace.md),
                      ],
                      Container(
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(
                            CashFlowRadius.card,
                          ),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: CashFlowSpace.lg,
                                vertical: CashFlowSpace.lg,
                              ),
                              child: large
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Metode masuk',
                                          style: textTheme.titleSmall,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Email dan kata sandi',
                                          style: textTheme.bodyMedium?.copyWith(
                                            color: c.mutedInk,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Metode masuk',
                                          style: textTheme.titleSmall,
                                        ),
                                        const SizedBox(width: CashFlowSpace.md),
                                        Flexible(
                                          child: Text(
                                            'Email dan kata sandi',
                                            textAlign: TextAlign.end,
                                            style: textTheme.bodyMedium
                                                ?.copyWith(color: c.mutedInk),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: CashFlowSpace.lg,
                              ),
                              child: Divider(
                                height: 1,
                                thickness: 1,
                                color: c.border,
                              ),
                            ),
                            InkWell(
                              onTap: () =>
                                  context.push('/account/security/password'),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(CashFlowRadius.card),
                              ),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 56,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: CashFlowSpace.lg,
                                  vertical: CashFlowSpace.md,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      color: c.brand,
                                      size: 20,
                                    ),
                                    const SizedBox(width: CashFlowSpace.md),
                                    Expanded(
                                      child: Text(
                                        'Kata sandi',
                                        style: textTheme.titleSmall,
                                      ),
                                    ),
                                    Text(
                                      'Ubah',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: c.mutedInk,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    CashFlowIcon(
                                      CashFlowGlyph.chevron,
                                      color: c.mutedInk,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: CashFlowSpace.xxl),
                    child: CashFlowButton(
                      label: 'Kembali ke akun',
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/account');
                        }
                      },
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
