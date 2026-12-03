import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppearancePreference {
  system('Ikuti sistem', ThemeMode.system),
  light('Terang', ThemeMode.light),
  dark('Gelap', ThemeMode.dark);

  const AppearancePreference(this.label, this.themeMode);
  final String label;
  final ThemeMode themeMode;
}

/// Device preference only: no credentials, financial data or cloud profile writes.
abstract interface class AppearanceStore {
  Future<AppearancePreference> read();
  Future<void> write(AppearancePreference value);
}

class DeviceAppearanceStore implements AppearanceStore {
  DeviceAppearanceStore(this.preferences);
  final SharedPreferencesAsync preferences;
  static const key = 'cashflow.appearance';

  @override
  Future<AppearancePreference> read() async {
    final stored = await preferences.getString(key);
    return AppearancePreference.values.firstWhere(
      (value) => value.name == stored,
      orElse: () => AppearancePreference.system,
    );
  }

  @override
  Future<void> write(AppearancePreference value) =>
      preferences.setString(key, value.name);
}

final appearanceStoreProvider = Provider<AppearanceStore>(
  (ref) => DeviceAppearanceStore(SharedPreferencesAsync()),
);
final appearancePreferenceProvider =
    AsyncNotifierProvider<AppearanceController, AppearancePreference>(
      AppearanceController.new,
    );
final themeModeProvider = Provider<ThemeMode>(
  (ref) =>
      ref.watch(appearancePreferenceProvider).asData?.value.themeMode ??
      ThemeMode.system,
);

class AppearanceController extends AsyncNotifier<AppearancePreference> {
  Future<void> _writes = Future.value();
  @override
  Future<AppearancePreference> build() =>
      ref.watch(appearanceStoreProvider).read();

  /// Serialize fast changes so an older disk write cannot win after a newer one.
  Future<void> setPreference(AppearancePreference preference) async {
    final store = ref.read(appearanceStoreProvider);
    final write = _writes.then((_) async {
      await store.write(preference);
      if (ref.mounted) state = AsyncData(preference);
    });
    _writes = write.catchError((Object error) {});
    await write;
  }
}
