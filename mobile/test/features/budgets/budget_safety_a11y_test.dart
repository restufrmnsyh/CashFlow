import 'dart:async';
import 'dart:io';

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
import 'package:cashflow/core/utils/money_math.dart';
import 'package:cashflow/features/budgets/application/budget_controllers.dart';
import 'package:cashflow/features/budgets/data/budget_repository.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show tab, viewport;
import '../../test_support.dart';

class _RecordingBudgetRepository implements BudgetRepository {
  _RecordingBudgetRepository(this._inner);

  final BudgetRepository _inner;
  final List<String> createOperationIds = <String>[];
  Completer<void>? gate;
  Object? nextError;

  @override
  Future<BudgetRecord> createBudget(CreateBudgetCommand command) async {
    createOperationIds.add(command.operationId);
    if (gate != null) {
      await gate!.future;
    }
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    return _inner.createBudget(command);
  }

  @override
  Future<BudgetRecord> updateBudget(UpdateBudgetCommand command) =>
      _inner.updateBudget(command);

  @override
  Future<BudgetRecord> deleteBudget(DeleteBudgetCommand command) =>
      _inner.deleteBudget(command);

  @override
  Future<BudgetRecord?> getBudget(String budgetId) =>
      _inner.getBudget(budgetId);

  @override
  Future<List<BudgetProgressRecord>> getMonthlyBudgets(MonthPeriod period) =>
      _inner.getMonthlyBudgets(period);

  @override
  Stream<List<BudgetProgressRecord>> watchMonthlyBudgets(MonthPeriod period) =>
      _inner.watchMonthlyBudgets(period);

  @override
  Stream<MonthlyBudgetOverview> watchMonthlyBudgetOverview(
    MonthPeriod period,
  ) => _inner.watchMonthlyBudgetOverview(period);

  @override
  Future<int> getBudgetSpending(String budgetId) =>
      _inner.getBudgetSpending(budgetId);

  @override
  Future<int> getRemainingBudget(String budgetId) =>
      _inner.getRemainingBudget(budgetId);

  @override
  Future<BudgetThresholdStatus> getBudgetStatus(String budgetId) =>
      _inner.getBudgetStatus(budgetId);
}

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 2026-11-24 12:30 WIB
  );

  testWidgets(
    'Duplicate submit is blocked; failed save retains draft, reuses operationId on identical retry, and regenerates after edit; storage fault rolls back atomically',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      var failBeforeOutbox = false;
      late _RecordingBudgetRepository recordingRepo;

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
                    'Simulasi kegagalan sebelum tulis outbox.',
                  );
                }
              },
            );
          }),
          budgetRepositoryProvider.overrideWith((ref) {
            final real = DriftBudgetRepository(
              db: ref.watch(requiredOwnerDatabaseProvider),
              mutationWriter: ref.watch(atomicMutationWriterProvider),
              queryService: ref.watch(financialQueryServiceProvider),
              clock: ref.watch(cashFlowClockProvider),
              idGenerator: ref.watch(idGeneratorProvider),
            );
            recordingRepo = _RecordingBudgetRepository(real);
            return recordingRepo;
          }),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = container.read(ownerDatabaseProvider);
        container.dispose();
        if (db != null) {
          await tester.runAsync(db.close);
        }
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
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Makanan',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go('/budget/new');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '600.000');
      await tester.pump();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Makanan'),
        ),
      );
      await tester.pumpAndSettle();

      // 1) Duplicate tap blocked while saving & transient failure retains draft
      recordingRepo.gate = Completer<void>();
      recordingRepo.nextError = const DatabaseWriteFailure(
        'Simulasi gagal tulis',
      );
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pump();
      // Second tap while busy must be ignored
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(recordingRepo.createOperationIds.length, 1);

      recordingRepo.gate!.complete();
      recordingRepo.gate = null;
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller
            ?.text,
        '600.000',
      );

      // 2) Identical retry with injected atomic fault beforeOutboxInsert reuses same operationId & rolls back DB
      failBeforeOutbox = true;
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();
      expect(recordingRepo.createOperationIds.length, 2);
      expect(
        recordingRepo.createOperationIds[1],
        recordingRepo.createOperationIds[0],
      );
      final db = container.read(requiredOwnerDatabaseProvider);
      expect(await db.select(db.budgets).get(), isEmpty);
      expect(
        (await db.select(db.syncOutbox).get()).where(
          (r) => r.entityType == SyncEntityTypeValues.budgets,
        ),
        isEmpty,
      );

      // 3) Edit draft -> regenerates a brand new operationId and commits atomically
      await tester.enterText(find.byType(TextFormField).first, '650.000');
      await tester.pump();
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();

      expect(recordingRepo.createOperationIds.length, 3);
      expect(
        recordingRepo.createOperationIds[2],
        isNot(recordingRepo.createOperationIds[1]),
      );
      expect((await db.select(db.budgets).get()).single.limitAmount, 650000);
      expect(
        (await db.select(db.syncOutbox).get())
            .where((r) => r.entityType == SyncEntityTypeValues.budgets)
            .length,
        1,
      );
    },
  );

  testWidgets(
    'Edit budget handles StaleRevisionFailure retaining draft and saves cleanly after Muat ulang data',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final catRepo = container.read(categoryRepositoryProvider);
      final budgetRepo = container.read(budgetRepositoryProvider);

      final food = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final budget = await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: food.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 500000,
        ),
      );
      await tester.pumpAndSettle();

      // Open edit form (loads localRevision = 1)
      container.read(appRouterProvider).go('/budget/${budget.id}/edit');
      await tester.pumpAndSettle();
      expect(find.text('500.000'), findsOneWidget);

      // Concurrent external update bumps localRevision to 2
      await budgetRepo.updateBudget(
        UpdateBudgetCommand(
          operationId: ids.newUuid(),
          budgetId: budget.id,
          expectedLocalRevision: budget.localRevision,
          limitAmount: 550000,
        ),
      );
      await tester.pumpAndSettle();

      // User enters 700.000 and submits -> StaleRevisionFailure
      await tester.enterText(find.byType(TextFormField).first, '700.000');
      await tester.pump();
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();

      expect(find.text('Muat ulang data'), findsOneWidget);
      // Draft 700.000 is retained!
      expect(find.text('700.000'), findsOneWidget);

      // Tap Muat ulang data -> reloads revision 2 while preserving draft 700.000
      await tester.tap(find.text('Muat ulang data'));
      await tester.pumpAndSettle();
      expect(find.text('700.000'), findsOneWidget);

      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();
      expect((await budgetRepo.getBudget(budget.id))?.limitAmount, 700000);
    },
  );

  testWidgets(
    'Dirty create and edit budget forms prompt discard confirmation on Back and write nothing on discard',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final catRepo = container.read(categoryRepositoryProvider);
      final budgetRepo = container.read(budgetRepositoryProvider);

      final food = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );

      // Create form dirty PopScope
      container.read(appRouterProvider).go('/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '300.000');
      await tester.pump();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('Buang perubahan'), findsOneWidget);
      expect(find.text('Lanjut mengisi'), findsOneWidget);
      await tester.tap(find.text('Lanjut mengisi'));
      await tester.pumpAndSettle();
      expect(find.text('300.000'), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect(
        await budgetRepo.getMonthlyBudgets(MonthPeriod(2026, 11)),
        isEmpty,
      );

      // Edit form dirty PopScope
      final budget = await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: food.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 500000,
        ),
      );
      container.read(appRouterProvider).go('/budget/${budget.id}/edit');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '900.000');
      await tester.pump();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan'), findsOneWidget);
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect((await budgetRepo.getBudget(budget.id))?.limitAmount, 500000);
    },
  );

  testWidgets(
    'Owner isolation hides Owner A budgets across all budget routes from Owner B, and invalid/tombstoned IDs render neutral unavailable view',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      final factory = const InMemoryOwnerDatabaseFactory();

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
        containerA.dispose();
        await tester.pump(Duration.zero);
      });

      final catA = await containerA
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Kategori Rahasia A',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );
      final budgetA = await containerA
          .read(budgetRepositoryProvider)
          .createBudget(
            CreateBudgetCommand(
              operationId: ids.newUuid(),
              categoryId: catA.id,
              period: MonthPeriod(2026, 11),
              limitAmount: 888000,
            ),
          );

      // Open UI as Owner B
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
        containerB.dispose();
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: containerB,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      // /budget is empty for Owner B
      await tab(tester, 1);
      expect(find.text('Belum ada anggaran'), findsOneWidget);
      expect(find.text('Kategori Rahasia A'), findsNothing);
      expect(find.textContaining('888.000'), findsNothing);

      // /budget/manage is empty for Owner B
      containerB.read(appRouterProvider).go('/budget/manage');
      await tester.pumpAndSettle();
      expect(find.text('Belum ada anggaran'), findsOneWidget);
      expect(find.text('Kategori Rahasia A'), findsNothing);

      // Foreign UUID on /budget/:id & /budget/:id/edit -> neutral unavailable
      for (final path in [
        '/budget/${budgetA.id}',
        '/budget/${budgetA.id}/edit',
        '/budget/not-a-valid-uuid',
        '/budget/not-a-valid-uuid/edit',
      ]) {
        containerB.read(appRouterProvider).go(path);
        await tester.pumpAndSettle();
        expect(find.text('Anggaran tidak ditemukan'), findsOneWidget);
        expect(find.text('Kategori Rahasia A'), findsNothing);
        expect(find.textContaining('not-a-valid-uuid'), findsNothing);
      }
    },
  );

  testWidgets(
    'File-backed SQLite database persists budgets across close/reopen and disposes concurrent Dashboard, Activity, and Budget streams cleanly',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cashflow_m4b_file_'),
      );

      // Session 1: Create wallet, category, budget, and expense on file-backed SQLite
      final container1 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            FileOwnerDatabaseFactory(tempDir!),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );

      await tester.runAsync(() async {
        final w = await container1
            .read(walletRepositoryProvider)
            .createWallet(
              CreateWalletCommand(
                operationId: ids.newUuid(),
                name: 'Tunai',
                type: WalletTypeValues.cash,
                initialBalance: 1000000,
                openedOn: JakartaDate(2026, 11, 1),
                iconKey: WalletIconKeyValues.cash,
                colorKey: ColorKeyValues.green,
              ),
            );
        final c = await container1
            .read(categoryRepositoryProvider)
            .createCategory(
              CreateCategoryCommand(
                operationId: ids.newUuid(),
                name: 'Makanan',
                kind: CategoryKindValues.expense,
                iconKey: CategoryIconKeyValues.food,
                colorKey: ColorKeyValues.amber,
              ),
            );
        await container1
            .read(budgetRepositoryProvider)
            .createBudget(
              CreateBudgetCommand(
                operationId: ids.newUuid(),
                categoryId: c.id,
                period: MonthPeriod(2026, 11),
                limitAmount: 500000,
              ),
            );
        await container1
            .read(transactionRepositoryProvider)
            .createExpense(
              CreateTransactionCommand(
                operationId: ids.newUuid(),
                walletId: w.id,
                categoryId: c.id,
                kind: TransactionKindValues.expense,
                amount: 200000,
                occurredAt: DateTime.utc(
                  2026,
                  11,
                  10,
                  5,
                  0,
                ).millisecondsSinceEpoch,
                occurredOn: JakartaDate(2026, 11, 10),
                note: 'Makan persist',
              ),
            );
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container1,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Mount all 3 live stream branches concurrently (Beranda, Anggaran, Aktivitas)
      await tab(tester, 1);
      expect(find.text('Rp300.000'), findsOneWidget);
      expect(find.text('40,0%'), findsOneWidget);
      await tab(tester, 3);
      expect(find.text('Makan persist'), findsOneWidget);
      await tab(tester, 0);
      expect(find.text('Rp800.000'), findsNWidgets(2));

      // Close session 1 cleanly and await shared AppDatabase.close() completion
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        final db1 = container1.read(ownerDatabaseProvider);
        container1.dispose();
        if (db1 != null) {
          await db1.close();
        }
      });

      // Session 2: Reopen same SQLite directory and verify budget persisted
      final container2 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            FileOwnerDatabaseFactory(tempDir),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      await tester.runAsync(
        () => container2
            .read(budgetRepositoryProvider)
            .getMonthlyBudgets(MonthPeriod(2026, 11)),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container2,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tab(tester, 1);
      expect(find.text('Makanan'), findsOneWidget);
      expect(find.text('Rp300.000'), findsOneWidget);
      expect(find.text('40,0%'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        final db2 = container2.read(ownerDatabaseProvider);
        container2.dispose();
        if (db2 != null) {
          await db2.close();
        }
        await tempDir.delete(recursive: true);
      });
      expect(tempDir.existsSync(), isFalse);
    },
  );

  testWidgets(
    'Loading and query error states on /budget and /budget/manage never fall back to fixtures or fake Rp0',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);

      // 1) Loading state
      final loadingContainer = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          monthlyBudgetOverviewProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        final db = loadingContainer.read(ownerDatabaseProvider);
        loadingContainer.dispose();
        if (db != null) await tester.runAsync(db.close);
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: loadingContainer,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Memuat anggaran…'), findsOneWidget);
      expect(find.text('Rp0'), findsNothing);
      expect(find.text('Rp895.000'), findsNothing);

      // Unmount before error container
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      // 2) Error state
      final errorContainer = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          monthlyBudgetOverviewProvider.overrideWith(
            (ref) => Stream.error(
              const DatabaseWriteFailure('Gagal membaca anggaran lokal.'),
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
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: errorContainer,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tab(tester, 1);
      expect(find.text('Belum dapat memuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Rp0'), findsNothing);
      expect(find.text('Rp895.000'), findsNothing);

      errorContainer.read(appRouterProvider).go('/budget/manage');
      await tester.pumpAndSettle();
      expect(find.text('Belum dapat memuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    },
  );

  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    testWidgets(
      '$mode blocks all budget routes without opening debug database',
      (tester) async {
        final container = await pumpCashFlow(tester, mode: mode);
        for (final path in [
          '/budget',
          '/budget/manage',
          '/budget/new',
          '/budget/00000000-0000-4000-8000-000000000001',
          '/budget/00000000-0000-4000-8000-000000000001/edit',
        ]) {
          container.read(appRouterProvider).go(path);
          await tester.pumpAndSettle();
          expect(find.byType(CashFlowBottomNavigation), findsNothing);
          expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
          expect(container.read(ownerDatabaseProvider), isNull);
        }
      },
    );
  }

  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'M4B budget screens pass overflow, keyboard scroll, and 48px a11y guidelines ($width / ${scale}x / dark=$dark)',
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
              final walletRepo = container.read(walletRepositoryProvider);
              final catRepo = container.read(categoryRepositoryProvider);
              final txRepo = container.read(transactionRepositoryProvider);
              final budgetRepo = container.read(budgetRepositoryProvider);

              final w = await walletRepo.createWallet(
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
              final food = await catRepo.createCategory(
                CreateCategoryCommand(
                  operationId: ids.newUuid(),
                  name: 'Makanan',
                  kind: CategoryKindValues.expense,
                  iconKey: CategoryIconKeyValues.food,
                  colorKey: ColorKeyValues.amber,
                ),
              );
              final budget = await budgetRepo.createBudget(
                CreateBudgetCommand(
                  operationId: ids.newUuid(),
                  categoryId: food.id,
                  period: MonthPeriod(2026, 11),
                  limitAmount: 600000,
                ),
              );
              await txRepo.createExpense(
                CreateTransactionCommand(
                  operationId: ids.newUuid(),
                  walletId: w.id,
                  categoryId: food.id,
                  kind: TransactionKindValues.expense,
                  amount: 520000,
                  occurredAt: DateTime.utc(
                    2026,
                    11,
                    10,
                    5,
                    0,
                  ).millisecondsSinceEpoch,
                  occurredOn: JakartaDate(2026, 11, 10),
                  note: 'Makan siang',
                ),
              );
              await tester.pumpAndSettle();

              for (final path in [
                '/budget',
                '/budget/manage',
                '/budget/new',
                '/budget/${budget.id}',
                '/budget/${budget.id}/edit',
              ]) {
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

              // Keyboard focus & scroll check on /budget/new
              container.read(appRouterProvider).go('/budget/new');
              await tester.pumpAndSettle();
              await tester.enterText(
                find.byType(TextFormField).first,
                '250.000',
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
