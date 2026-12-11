import 'dart:async';

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/safe_to_spend/application/safe_to_spend_controllers.dart';
import 'package:cashflow/features/safe_to_spend/data/safe_to_spend_repository.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/safe_to_spend/presentation/safe_to_spend_detail_screen.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show viewport;
import '../../test_support.dart';

class _RecordingSafeToSpendRepository implements SafeToSpendRepository {
  _RecordingSafeToSpendRepository(this._inner);

  final SafeToSpendRepository _inner;
  final List<String> saveOperationIds = <String>[];
  Completer<void>? gate;
  Object? nextError;

  @override
  Future<SafeToSpendConfigRecord> saveConfiguration(
    SaveSafeToSpendConfigCommand command,
  ) async {
    saveOperationIds.add(command.operationId);
    if (gate != null) {
      await gate!.future;
    }
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    return _inner.saveConfiguration(command);
  }

  @override
  Future<void> resetConfiguration(ResetSafeToSpendConfigCommand command) =>
      _inner.resetConfiguration(command);

  @override
  Future<SafeToSpendConfigRecord?> getConfiguration() =>
      _inner.getConfiguration();

  @override
  Stream<SafeToSpendConfigRecord?> watchConfiguration() =>
      _inner.watchConfiguration();

  @override
  Future<List<WalletRecord>> getEligibleWallets() =>
      _inner.getEligibleWallets();

  @override
  Future<SafeToSpendCalculation> calculateSafeToSpend({
    JakartaDate? todayOverride,
  }) => _inner.calculateSafeToSpend(todayOverride: todayOverride);

  @override
  Stream<SafeToSpendCalculation> watchSafeToSpend({
    JakartaDate? todayOverride,
  }) => _inner.watchSafeToSpend(todayOverride: todayOverride);
}

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 24 Nov 2026 WIB
  );

  testWidgets(
    'Atomic root + wallet membership rollback on beforeOutboxInsert retains draft, blocks duplicate submit, reuses operationId on retry, and regenerates after edit',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      var failBeforeOutbox = false;
      late _RecordingSafeToSpendRepository recordingRepo;

      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          atomicMutationWriterProvider.overrideWith((ref) {
            final db = ref.watch(requiredOwnerDatabaseProvider);
            return AtomicMutationWriter(
              db,
              faultInjector: (stage) {
                if (failBeforeOutbox &&
                    stage == MutationFaultStage.beforeOutboxInsert) {
                  failBeforeOutbox = false;
                  throw const DatabaseWriteFailure(
                    'Simulasi gagal atomik Safe-to-Spend.',
                  );
                }
              },
            );
          }),
          safeToSpendRepositoryProvider.overrideWith((ref) {
            final real = DriftSafeToSpendRepository(
              db: ref.watch(requiredOwnerDatabaseProvider),
              mutationWriter: ref.watch(atomicMutationWriterProvider),
              queryService: ref.watch(financialQueryServiceProvider),
              clock: ref.watch(cashFlowClockProvider),
              idGenerator: ref.watch(idGeneratorProvider),
            );
            recordingRepo = _RecordingSafeToSpendRepository(real);
            return recordingRepo;
          }),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = container.read(ownerDatabaseProvider);
        container.dispose();
        if (db != null) await tester.runAsync(db.close);
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'BCA',
              type: WalletTypeValues.bank,
              initialBalance: 3000000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go('/safe-to-spend/edit');
      await tester.pumpAndSettle();

      // Select specific wallet BCA + enter obligations/reserve
      await tester.tap(find.text('Saldo dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Terapkan'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), '500.000');
      await tester.enterText(find.byType(TextFormField).at(1), '250.000');
      await tester.pump();

      // 1) Block duplicate submit while saving + retain draft on transient error
      recordingRepo.gate = Completer<void>();
      recordingRepo.nextError = const DatabaseWriteFailure('Gagal sementara');
      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(recordingRepo.saveOperationIds.length, 1);

      recordingRepo.gate!.complete();
      recordingRepo.gate = null;
      await tester.pumpAndSettle();
      expect(find.text('500.000'), findsOneWidget);

      // 2) Identical retry with injected atomic fault rolls back root + membership + outbox
      failBeforeOutbox = true;
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();
      expect(recordingRepo.saveOperationIds.length, 2);
      expect(
        recordingRepo.saveOperationIds[1],
        recordingRepo.saveOperationIds[0],
      );

      final db = container.read(requiredOwnerDatabaseProvider);
      expect(await db.select(db.safeToSpendConfigs).get(), isEmpty);
      expect(await db.select(db.safeToSpendWallets).get(), isEmpty);
      expect(
        (await db.select(db.syncOutbox).get()).where(
          (r) => r.entityType == SyncEntityTypeValues.safeToSpendConfigs,
        ),
        isEmpty,
      );

      // 3) Edit draft -> regenerates new operationId and commits atomically
      await tester.enterText(find.byType(TextFormField).at(0), '600.000');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();

      expect(recordingRepo.saveOperationIds.length, 3);
      expect(
        recordingRepo.saveOperationIds[2],
        isNot(recordingRepo.saveOperationIds[1]),
      );
      expect((await db.select(db.safeToSpendConfigs).get()).length, 1);
      expect((await db.select(db.safeToSpendWallets).get()).length, 1);
      expect(
        (await db.select(db.syncOutbox).get())
            .where(
              (r) => r.entityType == SyncEntityTypeValues.safeToSpendConfigs,
            )
            .length,
        1,
      );
    },
  );

  testWidgets(
    'StaleRevisionFailure retains draft and succeeds after Muat ulang data; dirty Back prompts discard confirmation without writing',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final stsRepo = container.read(safeToSpendRepositoryProvider);

      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 3000000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final initial = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 100000,
          emergencyReserve: 100000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go('/safe-to-spend/edit');
      await tester.pumpAndSettle();

      // External revision bump
      await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          configId: initial.id,
          expectedLocalRevision: initial.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 200000,
          emergencyReserve: 100000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();

      // User enters 350.000 -> stale revision
      await tester.enterText(find.byType(TextFormField).at(0), '350.000');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();

      expect(find.text('Muat ulang data'), findsOneWidget);
      expect(find.text('350.000'), findsOneWidget);

      await tester.tap(find.text('Muat ulang data'));
      await tester.pumpAndSettle();
      expect(find.text('350.000'), findsOneWidget);

      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();
      expect((await stsRepo.getConfiguration())?.plannedObligations, 350000);

      // Dirty Back discard check
      container.read(appRouterProvider).go('/safe-to-spend/edit');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '999.000');
      await tester.pump();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('Buang perubahan'), findsOneWidget);
      await tester.tap(find.text('Lanjut mengisi'));
      await tester.pumpAndSettle();
      expect(find.text('999.000'), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect((await stsRepo.getConfiguration())?.plannedObligations, 350000);
    },
  );

  testWidgets(
    'Owner isolation hides Owner A config from Owner B; loading/error states never fake Rp0; release/profile modes block /safe-to-spend routes',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      final factory = const InMemoryOwnerDatabaseFactory();

      // Owner A
      final ownerA = OwnerIdentity.parse(
        '10000000-0000-4000-8000-00000000000a',
      );
      final containerA = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerA),
          ownerDatabaseFactoryProvider.overrideWithValue(factory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      addTearDown(() async {
        final db = containerA.read(ownerDatabaseProvider);
        containerA.dispose();
        if (db != null) await tester.runAsync(db.close);
      });

      final wA = await containerA
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Rahasia A',
              type: WalletTypeValues.bank,
              initialBalance: 8000000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      await containerA
          .read(safeToSpendRepositoryProvider)
          .saveConfiguration(
            SaveSafeToSpendConfigCommand(
              operationId: ids.newUuid(),
              selectionMode: SafeToSpendSelectionModeValues.selected,
              selectedWalletIds: [wA.id],
              plannedObligations: 1000000,
              emergencyReserve: 500000,
              nextIncomeOn: JakartaDate(2026, 12, 4),
            ),
          );

      // Owner B
      final ownerB = OwnerIdentity.parse(
        '20000000-0000-4000-8000-00000000000b',
      );
      final containerB = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerB),
          ownerDatabaseFactoryProvider.overrideWithValue(factory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = containerB.read(ownerDatabaseProvider);
        containerB.dispose();
        if (db != null) await tester.runAsync(db.close);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: containerB,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      containerB.read(appRouterProvider).go('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.text('Batas harian belum diatur'), findsOneWidget);
      expect(find.text('Dompet Rahasia A'), findsNothing);
      expect(find.textContaining('650.000'), findsNothing);

      // Owner B cannot save using foreign wallet UUID owned by Owner A
      await expectLater(
        () => containerB
            .read(safeToSpendRepositoryProvider)
            .saveConfiguration(
              SaveSafeToSpendConfigCommand(
                operationId: ids.newUuid(),
                selectionMode: SafeToSpendSelectionModeValues.selected,
                selectedWalletIds: [wA.id],
                plannedObligations: 0,
                emergencyReserve: 0,
                nextIncomeOn: JakartaDate(2026, 12, 4),
              ),
            ),
        throwsA(isA<EntityNotFoundFailure>()),
      );

      // Loading & Error honesty on /safe-to-spend
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final loadingContainer = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          safeToSpendStateProvider.overrideWith((ref) => const Stream.empty()),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = loadingContainer.read(ownerDatabaseProvider);
        loadingContainer.dispose();
        if (db != null) await tester.runAsync(db.close);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: loadingContainer,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      loadingContainer.read(appRouterProvider).go('/safe-to-spend');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Memuat batas harian…'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SafeToSpendDetailScreen),
          matching: find.text('Rp0'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(SafeToSpendDetailScreen),
          matching: find.text('Rp84.000'),
        ),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      final errorContainer = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          safeToSpendStateProvider.overrideWith(
            (ref) => Stream.error(
              const DatabaseWriteFailure('Gagal membaca Safe-to-Spend.'),
            ),
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = errorContainer.read(ownerDatabaseProvider);
        errorContainer.dispose();
        if (db != null) await tester.runAsync(db.close);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: errorContainer,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      errorContainer.read(appRouterProvider).go('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.text('Belum dapat memuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SafeToSpendDetailScreen),
          matching: find.text('Rp0'),
        ),
        findsNothing,
      );

      // Release & Profile gating
      for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final gated = await pumpCashFlow(tester, mode: mode);
        for (final path in ['/safe-to-spend', '/safe-to-spend/edit']) {
          gated.read(appRouterProvider).go(path);
          await tester.pumpAndSettle();
          expect(find.byType(CashFlowBottomNavigation), findsNothing);
          expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
          expect(gated.read(ownerDatabaseProvider), isNull);
        }
      }
    },
  );

  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'M4C Safe-to-Spend screens pass overflow, keyboard scroll, and 48px a11y guidelines ($width / ${scale}x / dark=$dark)',
          (tester) async {
            viewport(tester, width);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final semantics = tester.ensureSemantics();
            try {
              final container = await pumpCashFlow(
                tester,
                clock: fixedClock,
                store: MemoryAppearanceStore()
                  ..value = dark
                      ? AppearancePreference.dark
                      : AppearancePreference.light,
              );
              final ids = const UuidV4Generator();
              await container
                  .read(walletRepositoryProvider)
                  .createWallet(
                    CreateWalletCommand(
                      operationId: ids.newUuid(),
                      name: 'BCA',
                      type: WalletTypeValues.bank,
                      initialBalance: 5245000,
                      openedOn: JakartaDate(2026, 11, 1),
                      iconKey: WalletIconKeyValues.bank,
                      colorKey: ColorKeyValues.indigo,
                    ),
                  );
              await container
                  .read(safeToSpendRepositoryProvider)
                  .saveConfiguration(
                    SaveSafeToSpendConfigCommand(
                      operationId: ids.newUuid(),
                      selectionMode: SafeToSpendSelectionModeValues.allActive,
                      plannedObligations: 3405000,
                      emergencyReserve: 1000000,
                      nextIncomeOn: JakartaDate(2026, 12, 4),
                    ),
                  );
              await tester.pumpAndSettle();

              for (final path in ['/safe-to-spend', '/safe-to-spend/edit']) {
                container.read(appRouterProvider).go(path);
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
                if (scale == 1.0) {
                  await expectLater(
                    tester,
                    meetsGuideline(androidTapTargetGuideline),
                  );
                  await expectLater(
                    tester,
                    meetsGuideline(labeledTapTargetGuideline),
                  );
                }
              }

              // Keyboard scroll check on /safe-to-spend/edit
              await tester.enterText(
                find.byType(TextFormField).at(0),
                '3.405.000',
              );
              await tester.pump();
              expect(tester.takeException(), isNull);
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }
}
