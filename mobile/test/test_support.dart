import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryAppearanceStore implements AppearanceStore {
  AppearancePreference value = AppearancePreference.system;
  bool failRead = false;
  bool failWrite = false;
  @override
  Future<AppearancePreference> read() async {
    if (failRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<void> write(AppearancePreference preference) async {
    if (failWrite) throw StateError('write failed');
    value = preference;
  }
}

Future<ProviderContainer> pumpCashFlow(
  WidgetTester tester, {
  MemoryAppearanceStore? store,
  AppBuildMode mode = AppBuildMode.debug,
}) async {
  final container = ProviderContainer(
    overrides: [
      appearanceStoreProvider.overrideWithValue(
        store ?? MemoryAppearanceStore(),
      ),
      appBuildModeProvider.overrideWithValue(mode),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CashFlowApp()),
  );
  await tester.pumpAndSettle();
  return container;
}
