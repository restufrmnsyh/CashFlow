import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

class MemoryAuthTerminationBarrier implements AuthTerminationBarrier {
  bool active = false;

  @override
  Future<bool> isActive() async => active;

  @override
  Future<void> activate() async => active = true;

  @override
  Future<void> clear() async => active = false;
}

Future<ProviderContainer> pumpCashFlow(
  WidgetTester tester, {
  MemoryAppearanceStore? store,
  AppBuildMode mode = AppBuildMode.debug,
  OwnerDatabaseFactory? databaseFactory,
  CashFlowClock? clock,
  IdGenerator? idGenerator,
  SecureKeyValueStore? secureStore,
  AuthAdapter? authAdapter,
  SupabaseConfigResolution? supabaseConfig,
  bool? debugPreview,
  AuthTerminationBarrier? terminationBarrier,
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final container = ProviderContainer(
    overrides: [
      appearanceStoreProvider.overrideWithValue(
        store ?? MemoryAppearanceStore(),
      ),
      appBuildModeProvider.overrideWithValue(mode),
      debugPreviewRequestedProvider.overrideWithValue(
        debugPreview ?? (supabaseConfig == null && authAdapter == null),
      ),
      authTerminationBarrierProvider.overrideWithValue(
        terminationBarrier ?? MemoryAuthTerminationBarrier(),
      ),
      ownerDatabaseFactoryProvider.overrideWithValue(
        databaseFactory ?? InMemoryOwnerDatabaseFactory(),
      ),
      secureKeyValueStoreProvider.overrideWithValue(
        secureStore ?? InMemorySecureKeyValueStore(),
      ),
      if (authAdapter != null)
        authAdapterOverrideProvider.overrideWithValue(authAdapter),
      if (supabaseConfig != null)
        supabaseConfigProvider.overrideWithValue(supabaseConfig),
      if (clock != null) cashFlowClockProvider.overrideWithValue(clock),
      if (idGenerator != null)
        idGeneratorProvider.overrideWithValue(idGenerator),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    // Let unmounted Drift StreamProvider subscriptions complete StreamQueryStore
    // cleanup before AppDatabase.close() iterates active streams.
    await tester.pump(Duration.zero);
    final db = container.read(ownerDatabaseProvider);
    container.dispose();
    if (db != null) {
      await tester.runAsync(db.close);
    }
    await tester.pump(Duration.zero);
  });
  if (databaseFactory is FileOwnerDatabaseFactory &&
      container.read(ownerDatabaseProvider) != null) {
    await tester.runAsync(() async {
      await container
          .read(requiredOwnerDatabaseProvider)
          .customSelect('SELECT 1 AS warmup_trigger')
          .get();
    });
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CashFlowApp()),
  );
  await tester.pumpAndSettle();
  return container;
}
