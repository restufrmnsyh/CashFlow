import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'database_test_fixtures.dart';

void main() {
  group('Derived financial views', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.inMemory(owner: DbTestFixtures.ownerA);
      await DbTestFixtures.seedBaseWalletsAndCategories(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('computes income, expense, transfer legs, single fee expense, and canonical activity', () async {
      // Income +6.500.000 to BCA
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: DbTestFixtures.txIncomeId,
              userId: DbTestFixtures.ownerAId,
              walletId: DbTestFixtures.walletBcaId,
              categoryId: DbTestFixtures.catSalaryId,
              kind: TransactionKindValues.income,
              amount: 6500000,
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: '2026-11-01',
              note: const Value('Gaji November'),
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );

      // Expense -35.000 from Tunai (Makanan)
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: DbTestFixtures.txExpenseId,
              userId: DbTestFixtures.ownerAId,
              walletId: DbTestFixtures.walletCashId,
              categoryId: DbTestFixtures.catFoodId,
              kind: TransactionKindValues.expense,
              amount: 35000,
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              note: const Value('Makan siang'),
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );

      // Transfer 200.000 + fee 2.500 from BCA -> DANA
      await db
          .into(db.transfers)
          .insert(
            TransfersCompanion.insert(
              id: DbTestFixtures.transferWithFeeId,
              userId: DbTestFixtures.ownerAId,
              sourceWalletId: DbTestFixtures.walletBcaId,
              destinationWalletId: DbTestFixtures.walletDanaId,
              amount: 200000,
              feeAmount: const Value(2500),
              feeCategoryId: const Value(DbTestFixtures.catTransferFeeId),
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              note: const Value('Isi saldo DANA'),
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );

      // Zero-fee transfer 100.000 from BCA -> Tunai
      await db
          .into(db.transfers)
          .insert(
            TransfersCompanion.insert(
              id: DbTestFixtures.transferNoFeeId,
              userId: DbTestFixtures.ownerAId,
              sourceWalletId: DbTestFixtures.walletBcaId,
              destinationWalletId: DbTestFixtures.walletCashId,
              amount: 100000,
              occurredAt: DbTestFixtures.tLaterMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              note: const Value('Tarik tunai'),
              createdAt: DbTestFixtures.tLaterMs,
              updatedAt: DbTestFixtures.tLaterMs,
            ),
          );

      // 1. wallet_movements check: 2 tx rows + 4 transfer legs = 6 rows.
      // Opening balances are NOT in wallet_movements.
      final movements = await db.select(db.walletMovements).get();
      expect(movements, hasLength(6));

      int movementSum(String walletId) => movements
          .where((m) => m.walletId == walletId)
          .fold(0, (sum, m) => sum + m.signedAmount);

      // BCA: +6.500.000 - (200.000 + 2.500) - 100.000 = +6.197.500
      expect(movementSum(DbTestFixtures.walletBcaId), 6197500);
      // DANA: +200.000
      expect(movementSum(DbTestFixtures.walletDanaId), 200000);
      // Tunai: -35.000 + 100.000 = +65.000
      expect(movementSum(DbTestFixtures.walletCashId), 65000);

      // Total net across all wallets = +6.500.000 - 35.000 - 2.500 = +6.462.500
      // (transfer principals cancel out completely; only fee reduces total!)
      final allWalletMovementSum = movements.fold<int>(
        0,
        (sum, m) => sum + m.signedAmount,
      );
      expect(allWalletMovementSum, 6462500);

      // 2. expense_events check: exactly 1 expense tx + 1 transfer fee = 2 rows.
      // Zero-fee transfer and transfer principals are excluded.
      final expenses = await db.select(db.expenseEvents).get();
      expect(expenses, hasLength(2));
      expect(
        expenses.map((e) => (e.sourceKind, e.sourceId, e.amount)).toSet(),
        {
          ('transaction', DbTestFixtures.txExpenseId, 35000),
          ('transfer_fee', DbTestFixtures.transferWithFeeId, 2500),
        },
      );
      final totalExpense = expenses.fold<int>(0, (sum, e) => sum + e.amount);
      expect(totalExpense, 37500);

      // 3. activity_events check: 2 tx + 2 canonical transfers = 4 rows (no fee row).
      final activities = await db.select(db.activityEvents).get();
      expect(activities, hasLength(4));
      final transferActivities = activities
          .where((a) => a.eventKind == 'transfer')
          .toList();
      expect(transferActivities, hasLength(2));
      final feeTransferRow = transferActivities.singleWhere(
        (a) => a.sourceId == DbTestFixtures.transferWithFeeId,
      );
      expect(feeTransferRow.walletId, DbTestFixtures.walletBcaId);
      expect(feeTransferRow.destinationWalletId, DbTestFixtures.walletDanaId);
      expect(feeTransferRow.categoryId, isNull);
      expect(feeTransferRow.amount, 200000);
      expect(feeTransferRow.feeAmount, 2500);
      expect(feeTransferRow.feeCategoryId, DbTestFixtures.catTransferFeeId);

      final expenseActivity = activities.singleWhere(
        (a) => a.sourceId == DbTestFixtures.txExpenseId,
      );
      expect(expenseActivity.destinationWalletId, isNull);
      expect(expenseActivity.feeCategoryId, isNull);
      expect(expenseActivity.feeAmount, 0);
      expect(expenseActivity.categoryId, DbTestFixtures.catFoodId);
    });

    test(
      'excludes tombstones and preserves archived wallet and category history',
      () async {
        await db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: DbTestFixtures.txExpenseId,
                userId: DbTestFixtures.ownerAId,
                walletId: DbTestFixtures.walletCashId,
                categoryId: DbTestFixtures.catFoodId,
                kind: TransactionKindValues.expense,
                amount: 35000,
                occurredAt: DbTestFixtures.tBaseMs,
                occurredOn: DbTestFixtures.dOccurredOn,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            );
        await db
            .into(db.transfers)
            .insert(
              TransfersCompanion.insert(
                id: DbTestFixtures.transferWithFeeId,
                userId: DbTestFixtures.ownerAId,
                sourceWalletId: DbTestFixtures.walletBcaId,
                destinationWalletId: DbTestFixtures.walletDanaId,
                amount: 200000,
                feeAmount: const Value(2500),
                feeCategoryId: const Value(DbTestFixtures.catTransferFeeId),
                occurredAt: DbTestFixtures.tBaseMs,
                occurredOn: DbTestFixtures.dOccurredOn,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            );

        // Archive wallet and category: historical views MUST retain all rows.
        await (db.update(
          db.wallets,
        )..where((t) => t.id.equals(DbTestFixtures.walletCashId))).write(
          const WalletsCompanion(archivedAt: Value(DbTestFixtures.tLaterMs)),
        );
        await (db.update(
          db.categories,
        )..where((t) => t.id.equals(DbTestFixtures.catFoodId))).write(
          const CategoriesCompanion(archivedAt: Value(DbTestFixtures.tLaterMs)),
        );

        expect(await db.select(db.walletMovements).get(), hasLength(3));
        expect(await db.select(db.expenseEvents).get(), hasLength(2));
        expect(await db.select(db.activityEvents).get(), hasLength(2));

        // Tombstone the transfer: both wallet legs, fee expense, and activity vanish together.
        await (db.update(
          db.transfers,
        )..where((t) => t.id.equals(DbTestFixtures.transferWithFeeId))).write(
          const TransfersCompanion(deletedAt: Value(DbTestFixtures.tLaterMs)),
        );

        final remainingMovements = await db.select(db.walletMovements).get();
        expect(remainingMovements, hasLength(1));
        expect(remainingMovements.single.sourceId, DbTestFixtures.txExpenseId);

        final remainingExpenses = await db.select(db.expenseEvents).get();
        expect(remainingExpenses, hasLength(1));
        expect(remainingExpenses.single.sourceId, DbTestFixtures.txExpenseId);

        final remainingActivities = await db.select(db.activityEvents).get();
        expect(remainingActivities, hasLength(1));
        expect(remainingActivities.single.sourceId, DbTestFixtures.txExpenseId);
      },
    );

    test('reactive view streams and custom readsFrom queries invalidate on table mutations', () async {
      final typedMovements = <int>[];
      final customMovements = <int>[];
      final expensesCounts = <int>[];
      final activityCounts = <int>[];

      final sub1 = db.watchOwnerWalletMovements().listen(
        (rows) => typedMovements.add(rows.length),
      );
      final sub2 = db.watchOwnerWalletMovementRowsCustom().listen(
        (rows) => customMovements.add(rows.length),
      );
      final sub3 = db.watchOwnerExpenseEvents().listen(
        (rows) => expensesCounts.add(rows.length),
      );
      final sub4 = db.watchOwnerActivityEvents().listen(
        (rows) => activityCounts.add(rows.length),
      );
      addTearDown(() async {
        await sub1.cancel();
        await sub2.cancel();
        await sub3.cancel();
        await sub4.cancel();
      });

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(typedMovements.last, 0);
      expect(customMovements.last, 0);
      expect(expensesCounts.last, 0);
      expect(activityCounts.last, 0);

      // Insert an expense transaction
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: DbTestFixtures.txExpenseId,
              userId: DbTestFixtures.ownerAId,
              walletId: DbTestFixtures.walletCashId,
              categoryId: DbTestFixtures.catFoodId,
              kind: TransactionKindValues.expense,
              amount: 35000,
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(typedMovements.last, 1);
      expect(customMovements.last, 1);
      expect(expensesCounts.last, 1);
      expect(activityCounts.last, 1);

      // Insert a fee-bearing transfer (adds 2 wallet legs, 1 fee expense, 1 activity)
      await db
          .into(db.transfers)
          .insert(
            TransfersCompanion.insert(
              id: DbTestFixtures.transferWithFeeId,
              userId: DbTestFixtures.ownerAId,
              sourceWalletId: DbTestFixtures.walletBcaId,
              destinationWalletId: DbTestFixtures.walletDanaId,
              amount: 200000,
              feeAmount: const Value(2500),
              feeCategoryId: const Value(DbTestFixtures.catTransferFeeId),
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(typedMovements.last, 3);
      expect(customMovements.last, 3);
      expect(expensesCounts.last, 2);
      expect(activityCounts.last, 2);
    });
  });
}
