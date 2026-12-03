import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/app_bar.dart';
import '../../shared/widgets/buttons.dart';
import '../../shared/widgets/feedback.dart';
import 'financial_fixture.dart';

class DevelopmentDestination extends ConsumerWidget {
  const DevelopmentDestination({
    super.key,
    required this.title,
    this.previewControls = false,
  });
  final String title;
  final bool previewControls;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: CashFlowAppBar(
      title: title,
      onBack: () => context.canPop() ? context.pop() : context.go('/home'),
    ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const CashFlowEmptyState(
            title: 'Pratinjau pengembangan',
            message: 'Halaman ini akan tersedia pada tahap berikutnya. Data yang ditampilkan di aplikasi adalah contoh, bukan catatan keuangan Anda.',
          ),
          if (previewControls &&
              ref.watch(financialFixtureProvider) != null) ...[
            Text(
              'Contoh kondisi tampilan',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (final item in const {
              PreviewScenario.standard: 'Data contoh',
              PreviewScenario.empty: 'Kosong',
              PreviewScenario.loading: 'Memuat',
              PreviewScenario.error: 'Gagal memuat',
              PreviewScenario.offline: 'Luring',
              PreviewScenario.budgetReached: 'Batas anggaran 100%',
              PreviewScenario.budgetExceeded: 'Anggaran terlampaui 130%',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: CashFlowButton(
                  label: item.value,
                  kind: CashFlowButtonKind.secondary,
                  onPressed: () {
                    ref.read(previewScenarioProvider.notifier).select(item.key);
                    context.go(
                      item.key == PreviewScenario.budgetReached ||
                              item.key == PreviewScenario.budgetExceeded
                          ? '/budget'
                          : '/home',
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    ),
  );
}
