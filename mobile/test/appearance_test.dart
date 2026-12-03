import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_support.dart';

void main() {
  test(
    'system default and all preferences survive provider recreation',
    () async {
      final store = MemoryAppearanceStore();
      for (final preference in AppearancePreference.values) {
        final first = ProviderContainer(
          overrides: [appearanceStoreProvider.overrideWithValue(store)],
        );
        await first.read(appearancePreferenceProvider.future);
        await first
            .read(appearancePreferenceProvider.notifier)
            .setPreference(preference);
        first.dispose();
        final restarted = ProviderContainer(
          overrides: [appearanceStoreProvider.overrideWithValue(store)],
        );
        expect(
          await restarted.read(appearancePreferenceProvider.future),
          preference,
        );
        expect(restarted.read(themeModeProvider), preference.themeMode);
        restarted.dispose();
      }
    },
  );

  test(
    'rapid preference writes are ordered; failed writes retain the saved theme',
    () async {
      final store = MemoryAppearanceStore();
      final container = ProviderContainer(
        overrides: [appearanceStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      await container.read(appearancePreferenceProvider.future);
      final controller = container.read(appearancePreferenceProvider.notifier);
      await Future.wait([
        controller.setPreference(AppearancePreference.dark),
        controller.setPreference(AppearancePreference.light),
      ]);
      expect(store.value, AppearancePreference.light);
      store.failWrite = true;
      await expectLater(
        controller.setPreference(AppearancePreference.dark),
        throwsStateError,
      );
      expect(container.read(themeModeProvider), ThemeMode.light);
      store.failWrite = false;
      await controller.setPreference(AppearancePreference.system);
      expect(container.read(themeModeProvider), ThemeMode.system);
    },
  );
}
