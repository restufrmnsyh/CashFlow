import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/feedback.dart';
import 'financial_fixture.dart';

Widget? previewStatePanel(
  WidgetRef ref, {
  required String emptyTitle,
  required String emptyMessage,
}) => switch (ref.watch(previewScenarioProvider)) {
  PreviewScenario.loading => const Center(child: CashFlowLoadingState()),
  PreviewScenario.error => CashFlowErrorState(
    message: 'Coba kembali setelah beberapa saat.',
    onRetry: () => ref
        .read(previewScenarioProvider.notifier)
        .select(PreviewScenario.standard),
  ),
  PreviewScenario.empty => CashFlowEmptyState(
    title: emptyTitle,
    message: emptyMessage,
  ),
  _ => null,
};
