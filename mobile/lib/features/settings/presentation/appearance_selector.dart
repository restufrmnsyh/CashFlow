import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/overlays.dart';
import '../application/appearance.dart';

Future<void> chooseAppearance(BuildContext context, WidgetRef ref) async {
  final selected = ref.read(appearancePreferenceProvider).asData?.value;
  final value = await showCashFlowSheet<AppearancePreference>(
    context: context,
    title: 'Tampilan',
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final preference in AppearancePreference.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: CashFlowColors.of(context).canvas,
              borderRadius: BorderRadius.circular(12),
              child: Semantics(
                selected: selected == preference,
                child: ListTile(
                  leading: Icon(switch (preference) {
                    AppearancePreference.system =>
                      Icons.brightness_auto_outlined,
                    AppearancePreference.light => Icons.light_mode_outlined,
                    AppearancePreference.dark => Icons.dark_mode_outlined,
                  }, color: CashFlowColors.of(context).brand),
                  title: Text(
                    preference.label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  trailing: selected == preference
                      ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                      : null,
                  onTap: () => Navigator.of(context).pop(preference),
                ),
              ),
            ),
          ),
      ],
    ),
  );
  if (value == null || !context.mounted) return;
  try {
    await ref.read(appearancePreferenceProvider.notifier).setPreference(value);
  } catch (_) {
    if (context.mounted) {
      showCashFlowSnackbar(
        context,
        'Pilihan tampilan belum tersimpan. Coba lagi.',
      );
    }
  }
}
