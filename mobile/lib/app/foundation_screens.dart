import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/foundations.dart';
import '../features/settings/application/appearance.dart';
import '../shared/widgets/app_bar.dart';
import '../shared/widgets/buttons.dart';
import '../shared/widgets/feedback.dart';
import '../shared/widgets/inputs.dart';
import '../shared/widgets/overlays.dart';
import 'bootstrap.dart';

class BranchPlaceholderScreen extends ConsumerWidget {
  const BranchPlaceholderScreen({
    super.key,
    required this.title,
    required this.path,
  });
  final String title;
  final String path;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: CashFlowAppBar(title: title),
    body: SafeArea(
      top: false,
      bottom: false,
      child: ListView(
        key: PageStorageKey(path),
        padding: const EdgeInsets.all(CashFlowSpace.inset),
        children: [
          const CashFlowEmptyState(
            title: 'Pratinjau CashFlow',
            message: 'Tampilan ini sedang disiapkan. Belum ada data keuangan atau akun yang digunakan.',
          ),
          if (path == '/budget')
            CashFlowButton(
              label: 'Kelola anggaran',
              kind: CashFlowButtonKind.secondary,
              onPressed: () => context.push('/budget/manage'),
            ),
          if (path == '/account') ...[
            CashFlowSelectionField(
              label: 'Tampilan',
              value:
                  ref.watch(appearancePreferenceProvider).asData?.value.label ??
                  'Ikuti sistem',
              onPressed: () => _chooseAppearance(context, ref),
            ),
            const SizedBox(height: 24),
            CashFlowButton(
              label: 'Tentang CashFlow',
              kind: CashFlowButtonKind.text,
              onPressed: () => context.push('/account/about'),
            ),
          ],
        ],
      ),
    ),
  );

  Future<void> _chooseAppearance(BuildContext context, WidgetRef ref) async {
    final selected = ref.read(appearancePreferenceProvider).asData?.value;
    final value = await showCashFlowSheet<AppearancePreference>(
      context: context,
      title: 'Tampilan',
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final preference in AppearancePreference.values)
            Semantics(
              selected: selected == preference,
              child: ListTile(
                title: Text(preference.label),
                trailing: selected == preference
                    ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                    : null,
                onTap: () => Navigator.of(context).pop(preference),
              ),
            ),
        ],
      ),
    );
    if (value == null || !context.mounted) return;
    try {
      await ref
          .read(appearancePreferenceProvider.notifier)
          .setPreference(value);
    } catch (_) {
      if (context.mounted) {
        showCashFlowSnackbar(
          context,
          'Pilihan tampilan belum tersimpan. Coba lagi.',
        );
      }
    }
  }
}

class DetailPlaceholderScreen extends StatelessWidget {
  const DetailPlaceholderScreen({super.key, required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: CashFlowAppBar(title: title, onBack: () => context.pop()),
    body: const SafeArea(
      top: false,
      bottom: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: CashFlowEmptyState(
          title: 'Halaman sedang disiapkan',
          message: 'Anda dapat kembali tanpa mengubah data apa pun.',
        ),
      ),
    ),
  );
}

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
