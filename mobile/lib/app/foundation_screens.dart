import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/settings/application/appearance.dart';

import '../shared/widgets/app_bar.dart';
import '../shared/widgets/feedback.dart';
import 'bootstrap.dart';

class BootstrapScreen extends ConsumerWidget {
  const BootstrapScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ref.watch(applicationBootstrapProvider).hasError
              ? CashFlowErrorState(
                  message: 'Pengaturan perangkat belum dapat dibaca.',
                  onRetry: () {
                    ref.invalidate(appearancePreferenceProvider);
                    ref.invalidate(applicationBootstrapProvider);
                  },
                )
              : const CashFlowLoadingState(label: 'Menyiapkan CashFlow…'),
        ),
      ),
    ),
  );
}

class AccessPlaceholderScreen extends StatelessWidget {
  const AccessPlaceholderScreen({super.key, this.onboarding = false});
  final bool onboarding;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const CashFlowAppBar(title: 'CashFlow'),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: CashFlowEmptyState(
          title: onboarding
              ? 'Penyiapan akun belum tersedia'
              : 'Masuk belum tersedia',
          message: 'CashFlow masih dalam pengembangan. Akun dan data keuangan belum dapat digunakan.',
        ),
      ),
    ),
  );
}

class UnavailableRouteScreen extends StatelessWidget {
  const UnavailableRouteScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const CashFlowAppBar(title: 'Halaman tidak tersedia'),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: CashFlowEmptyState(
          title: 'Halaman tidak ditemukan',
          message: 'Kembali untuk melanjutkan.',
          actionLabel: 'Kembali',
          onAction: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
      ),
    ),
  );
}
