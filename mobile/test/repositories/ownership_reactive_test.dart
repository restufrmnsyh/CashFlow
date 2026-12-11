import 'dart:io';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/data/category_repository.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/transactions/data/transaction_repository.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/wallets/data/wallet_repository.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repository_test_fixtures.dart';

void main() {
  group('Owner isolation, account switch, and Riverpod lifecycle', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('cashflow_m2b_owner_');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('isolates Owner A and Owner B completely and blocks post-switch writes', () async {
      final manager = OwnerDatabaseManager(FileOwnerDatabaseFactory(tempRoot));
      final clock = FixedCashFlowClock(RepositoryTestHarness.referenceNowUtc);
      final ids = SequentialIdGenerator();

      // Open Owner A and write wallet + category + transaction.
      final dbA = await manager.openForOwner(RepositoryTestHarness.ownerA);
      final writerA = AtomicMutationWriter(dbA);
      final queriesA = FinancialQueryService(dbA);
      final walletsA = DriftWalletRepository(
        db: dbA,
        mutationWriter: writerA,
        queryService: queriesA,
        clock: clock,
        idGenerator: ids,
      );
      final categoriesA = DriftCategoryRepository(
        db: dbA,
        mutationWriter: writerA,
        clock: clock,
        idGenerator: ids,
      );

      final walletA = await walletsA.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'BCA Milik A',
          type: WalletTypeValues.bank,
          initialBalance: 1000000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final catA = await categoriesA.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Makan A',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );

      // Account switch (including concurrent calls serialized safely) -> Owner B.
      final results = await Future.wait([
        manager.openForOwner(RepositoryTestHarness.ownerB),
        manager.openForOwner(RepositoryTestHarness.ownerB),
      ]);
      final dbB = results.last;
      expect(dbA.isClosed, isTrue);
      expect(dbB.owner, RepositoryTestHarness.ownerB);

      final writerB = AtomicMutationWriter(dbB);
      final queriesB = FinancialQueryService(dbB);
      final walletsB = DriftWalletRepository(
        db: dbB,
        mutationWriter: writerB,
        queryService: queriesB,
        clock: clock,
        idGenerator: ids,
      );
      final txB = DriftTransactionRepository(
        db: dbB,
        mutationWriter: writerB,
        queryService: queriesB,
        clock: clock,
        idGenerator: ids,
      );

      // Owner B cannot read Owner A's wallet or reference Owner A's entity IDs.
      expect(await walletsB.getWallet(walletA.id), isNull);
      expect(await walletsB.getTotalWalletBalance(), 0);
      expect(await queriesB.getPendingSyncCount(), 0);
      await expectLater(
        () => txB.createExpense(
          CreateTransactionCommand(
            operationId: ids.newUuid(),
            walletId: walletA.id,
            categoryId: catA.id,
            kind: TransactionKindValues.expense,
            amount: 10000,
            occurredAt: clock.nowEpochMs(),
          ),
        ),
        throwsA(isA<EntityNotFoundFailure>()),
      );

      // Any late operation on Owner A's old repository fails with DatabaseLifecycleFailure
      // and NEVER mutates Owner B's database.
      await expectLater(
        () => walletsA.createWallet(
          CreateWalletCommand(
            operationId: ids.newUuid(),
            name: 'Bocor A',
            type: WalletTypeValues.cash,
            iconKey: WalletIconKeyValues.cash,
            colorKey: ColorKeyValues.green,
          ),
        ),
        throwsA(isA<DatabaseLifecycleFailure>()),
      );
      expect(await walletsB.watchWallets(includeArchived: true).first, isEmpty);

      await manager.dispose();
    });

    test('Riverpod repository providers dispose cleanly on sign-out and container dispose', () async {
      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(
            FixedCashFlowClock(RepositoryTestHarness.referenceNowUtc),
          ),
          idGeneratorProvider.overrideWithValue(SequentialIdGenerator()),
        ],
      );

      final walletRepo = container.read(walletRepositoryProvider);
      final created = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: container.read(idGeneratorProvider).newUuid(),
          name: 'Dompet Debug',
          type: WalletTypeValues.cash,
          initialBalance: 250000,
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );
      expect(await walletRepo.getWalletBalance(created.id), 250000);

      // Sign out closes the owner DB and prevents stale repo writes.
      container
          .read(debugSessionProvider.notifier)
          .setSession(DebugSession.signedOut);
      expect(container.read(ownerDatabaseProvider), isNull);
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        () => walletRepo.createWallet(
          CreateWalletCommand(
            operationId: container.read(idGeneratorProvider).newUuid(),
            name: 'Setelah Logout',
            type: WalletTypeValues.cash,
            iconKey: WalletIconKeyValues.cash,
            colorKey: ColorKeyValues.green,
          ),
        ),
        throwsA(isA<DatabaseLifecycleFailure>()),
      );

      container.dispose();
    });
  });

  group('Reactive financial queries', () {
    late RepositoryTestHarness h;

    setUp(() {
      h = RepositoryTestHarness.inMemory();
    });

    tearDown(() async {
      await h.dispose();
    });

    test('streams update on wallet, expense, edit, delete, budget, Safe-to-Spend, and outbox mutations', () async {
      final wallet = await h.wallets.createWallet(
        CreateWalletCommand(
          operationId: h.ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 1000000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final food = await h.categories.createCategory(
        CreateCategoryCommand(
          operationId: h.ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final nov = MonthPeriod(2026, 11);
      await h.budgets.createBudget(
        CreateBudgetCommand(
          operationId: h.ids.newUuid(),
          categoryId: food.id,
          period: nov,
          limitAmount: 500000,
        ),
      );
      await h.safeToSpend.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: h.ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );

      final balanceUpdates = <int>[];
      final budgetSpentUpdates = <int>[];
      final activityCounts = <int>[];
      final pendingCounts = <int>[];
      final stsDailyUpdates = <int>[];

      final subs = [
        h.wallets.watchWalletBalance(wallet.id).listen(balanceUpdates.add),
        h.budgets
            .watchMonthlyBudgets(nov)
            .listen(
              (items) => budgetSpentUpdates.add(items.single.spentAmount),
            ),
        h.queries
            .watchActivityHistory(period: nov)
            .listen((items) => activityCounts.add(items.length)),
        h.queries.watchPendingSyncCount().listen(pendingCounts.add),
        h.safeToSpend.watchSafeToSpend().listen(
          (calc) => stsDailyUpdates.add(calc.dailyAllowance),
        ),
      ];
      addTearDown(() async {
        for (final s in subs) {
          await s.cancel();
        }
      });

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(balanceUpdates.last, 1000000);
      expect(budgetSpentUpdates.last, 0);
      expect(activityCounts.last, 0);
      expect(pendingCounts.last, 4); // wallet + category + budget + sts config
      expect(stsDailyUpdates.last, 100000); // 1,000,000 / 10 days

      // 1. Insert expense 100,000
      final tx = await h.transactions.createExpense(
        CreateTransactionCommand(
          operationId: h.ids.newUuid(),
          walletId: wallet.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 100000,
          occurredAt: h.clock.nowEpochMs(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(balanceUpdates.last, 900000);
      expect(budgetSpentUpdates.last, 100000);
      expect(activityCounts.last, 1);
      expect(pendingCounts.last, 5);
      expect(stsDailyUpdates.last, 90000);

      // 2. Edit expense 100,000 -> 200,000
      final edited = await h.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: h.ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: wallet.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 200000,
          occurredAt: tx.occurredAt,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(balanceUpdates.last, 800000);
      expect(budgetSpentUpdates.last, 200000);
      expect(activityCounts.last, 1);
      expect(pendingCounts.last, 6);
      expect(stsDailyUpdates.last, 80000);

      // 3. Tombstone delete expense -> reverses fully
      await h.transactions.deleteTransaction(
        DeleteTransactionCommand(
          operationId: h.ids.newUuid(),
          transactionId: edited.id,
          expectedLocalRevision: edited.localRevision,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(balanceUpdates.last, 1000000);
      expect(budgetSpentUpdates.last, 0);
      expect(activityCounts.last, 0);
      expect(pendingCounts.last, 7);
      expect(stsDailyUpdates.last, 100000);
    });

    test('reactive streams and owner guard never emit or accept another owner data', () async {
      // Directly insert a foreign owner B wallet and outbox row into SQLite.
      const foreignWalletId = 'bbbbbbbb-0000-4000-8000-000000000010';
      const foreignOpId = 'bbbbbbbb-0000-4000-8000-000000000070';
      final nowMs = h.clock.nowEpochMs();
      await h.db
          .into(h.db.wallets)
          .insert(
            WalletsCompanion.insert(
              id: foreignWalletId,
              userId: RepositoryTestHarness.ownerB.userId,
              name: 'Dompet Asing',
              type: WalletTypeValues.cash,
              openedOn: '2026-10-01',
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      await h.db
          .into(h.db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: foreignOpId,
              userId: RepositoryTestHarness.ownerB.userId,
              entityType: SyncEntityTypeValues.wallets,
              entityId: foreignWalletId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: '{"name":"Dompet Asing"}',
              status: OutboxStatusValues.ready,
              createdAt: nowMs,
            ),
          );

      // Owner A's streams and queries MUST return zero foreign rows.
      expect(
        await h.wallets.watchWallets(includeArchived: true).first,
        isEmpty,
      );
      expect(await h.wallets.watchTotalWalletBalance().first, 0);
      expect(await h.queries.watchPendingSyncCount().first, 0);
      expect(await h.wallets.getWallet(foreignWalletId), isNull);
      expect(
        () => h.writer.assertActiveOwner(RepositoryTestHarness.ownerB.userId),
        throwsA(isA<OwnerMismatchFailure>()),
      );
    });
  });
}
