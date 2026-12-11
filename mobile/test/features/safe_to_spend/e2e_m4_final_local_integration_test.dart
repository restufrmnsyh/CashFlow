import 'dart:io';

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/finance_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show tab, viewport;
import '../../test_support.dart';

/// Section 17 — Full End-to-End Local Finance Integration Journey across
/// Beranda, Anggaran, Aktivitas, Wallets, Categories, Transactions, Transfers,
/// Safe-to-Spend, durable sync_outbox, and file-backed SQLite close/reopen.
void main() {
  testWidgets(
    'End-to-end M4 local finance journey: empty DB -> wallets/categories -> income/expense/transfer+fee -> budgets -> Safe-to-Spend -> reactive edit -> outbox -> file-backed close/reopen full reconciliation',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final clock = FixedCashFlowClock(
        DateTime.utc(2026, 11, 24, 5, 30), // 24 Nov 2026 WIB
      );
      final ids = const UuidV4Generator();
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cashflow_m4c_e2e_'),
      );

      // 1) Session 0: Open empty file-backed SQLite DB and verify genuine empty UI
      final container0 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            FileOwnerDatabaseFactory(tempDir!),
          ),
          cashFlowClockProvider.overrideWithValue(clock),
        ],
      );
      await tester.runAsync(
        () => container0.read(walletRepositoryProvider).watchWallets().first,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container0,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada dompet'), findsOneWidget);
      expect(find.text('Belum diatur'), findsOneWidget);
      await tab(tester, 1);
      expect(find.text('Belum ada anggaran'), findsOneWidget);
      await tab(tester, 3);
      expect(find.text('Belum ada transaksi'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        final db0 = container0.read(ownerDatabaseProvider);
        container0.dispose();
        if (db0 != null) await db0.close();
      });

      // 2-8) Session 1: Seed consistent scenario BEFORE mounting UI streams
      final container1 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            FileOwnerDatabaseFactory(tempDir),
          ),
          cashFlowClockProvider.overrideWithValue(clock),
        ],
      );

      late WalletRecord bca;
      late WalletRecord dana;
      late CategoryRecord food;
      late CategoryRecord shopping;
      late TransactionRecord foodExpense;
      late int expectedOutboxCount;

      await tester.runAsync(() async {
        final walletRepo = container1.read(walletRepositoryProvider);
        final catRepo = container1.read(categoryRepositoryProvider);
        final txRepo = container1.read(transactionRepositoryProvider);
        final transferRepo = container1.read(transferRepositoryProvider);
        final budgetRepo = container1.read(budgetRepositoryProvider);
        final stsRepo = container1.read(safeToSpendRepositoryProvider);
        final queries = container1.read(financialQueryServiceProvider);

        bca = await walletRepo.createWallet(
          CreateWalletCommand(
            operationId: ids.newUuid(),
            name: 'BCA',
            type: WalletTypeValues.bank,
            initialBalance: 2000000,
            openedOn: JakartaDate(2026, 11, 1),
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.indigo,
          ),
        );
        dana = await walletRepo.createWallet(
          CreateWalletCommand(
            operationId: ids.newUuid(),
            name: 'DANA',
            type: WalletTypeValues.ewallet,
            initialBalance: 500000,
            openedOn: JakartaDate(2026, 11, 1),
            iconKey: WalletIconKeyValues.wallet,
            colorKey: ColorKeyValues.indigo,
          ),
        );

        final salary = await catRepo.createCategory(
          CreateCategoryCommand(
            operationId: ids.newUuid(),
            name: 'Gaji',
            kind: CategoryKindValues.income,
            iconKey: CategoryIconKeyValues.briefcase,
            colorKey: ColorKeyValues.green,
          ),
        );
        food = await catRepo.createCategory(
          CreateCategoryCommand(
            operationId: ids.newUuid(),
            name: 'Makanan',
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.food,
            colorKey: ColorKeyValues.amber,
          ),
        );
        shopping = await catRepo.createCategory(
          CreateCategoryCommand(
            operationId: ids.newUuid(),
            name: 'Belanja',
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.shopping,
            colorKey: ColorKeyValues.red,
          ),
        );

        // Income +6.500.000 -> BCA (8.500.000)
        await txRepo.createIncome(
          CreateTransactionCommand(
            operationId: ids.newUuid(),
            walletId: bca.id,
            categoryId: salary.id,
            kind: TransactionKindValues.income,
            amount: 6500000,
            occurredAt: DateTime.utc(2026, 11, 1, 2, 0).millisecondsSinceEpoch,
            occurredOn: JakartaDate(2026, 11, 1),
            note: 'Gaji November',
          ),
        );
        // Expense -520.000 Makanan from BCA (7.980.000)
        foodExpense = await txRepo.createExpense(
          CreateTransactionCommand(
            operationId: ids.newUuid(),
            walletId: bca.id,
            categoryId: food.id,
            kind: TransactionKindValues.expense,
            amount: 520000,
            occurredAt: DateTime.utc(2026, 11, 10, 5, 0).millisecondsSinceEpoch,
            occurredOn: JakartaDate(2026, 11, 10),
            note: 'Makan bulanan',
          ),
        );
        // Expense -385.000 Belanja from DANA (115.000)
        await txRepo.createExpense(
          CreateTransactionCommand(
            operationId: ids.newUuid(),
            walletId: dana.id,
            categoryId: shopping.id,
            kind: TransactionKindValues.expense,
            amount: 385000,
            occurredAt: DateTime.utc(2026, 11, 12, 5, 0).millisecondsSinceEpoch,
            occurredOn: JakartaDate(2026, 11, 12),
            note: 'Belanja kebutuhan',
          ),
        );
        // Transfer BCA -> DANA 200.000 + fee 2.500:
        // BCA = 7.777.500, DANA = 315.000, Total = 8.092.500, Monthly expense = 907.500
        await transferRepo.createTransfer(
          CreateTransferCommand(
            operationId: ids.newUuid(),
            feeCategoryProvisionOperationId: ids.newUuid(),
            sourceWalletId: bca.id,
            destinationWalletId: dana.id,
            amount: 200000,
            feeAmount: 2500,
            occurredAt: DateTime.utc(2026, 11, 15, 5, 0).millisecondsSinceEpoch,
            occurredOn: JakartaDate(2026, 11, 15),
            note: 'Isi saldo DANA',
          ),
        );

        final totalBeforePlanning = await queries.getTotalBalance();
        expect(totalBeforePlanning, 8092500);

        // Budgets (Makanan 600k, Belanja 700k) -> must NOT alter wallet balances
        final period = MonthPeriod(2026, 11);
        await budgetRepo.createBudget(
          CreateBudgetCommand(
            operationId: ids.newUuid(),
            categoryId: food.id,
            period: period,
            limitAmount: 600000,
          ),
        );
        await budgetRepo.createBudget(
          CreateBudgetCommand(
            operationId: ids.newUuid(),
            categoryId: shopping.id,
            period: period,
            limitAmount: 700000,
          ),
        );

        // Safe-to-Spend -> must NOT alter wallet balances
        // Available = 8.092.500 - 5.000.000 - 1.000.000 = 2.092.500; 10 days -> Rp209.250
        await stsRepo.saveConfiguration(
          SaveSafeToSpendConfigCommand(
            operationId: ids.newUuid(),
            selectionMode: SafeToSpendSelectionModeValues.allActive,
            plannedObligations: 5000000,
            emergencyReserve: 1000000,
            nextIncomeOn: JakartaDate(2026, 12, 4),
          ),
        );

        expect(await queries.getTotalBalance(), totalBeforePlanning);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container1,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Live Dashboard reconciliation
      expect(find.text('Rp8.092.500'), findsOneWidget);
      expect(find.text('Rp6.500.000'), findsOneWidget);
      expect(find.text('Rp907.500'), findsOneWidget);
      expect(find.text('Rp209.250'), findsOneWidget);

      // Verify Aktivitas canonical rows (4 canonical records)
      await tab(tester, 3);
      expect(find.byType(CanonicalActivityRow), findsNWidgets(4));
      expect(find.text('Isi saldo DANA'), findsOneWidget);

      // Verify Anggaran live overview (total limit 1.3M, spent 905k, remaining 395k, 69,6%, unbudgeted 2.500)
      await tab(tester, 1);
      expect(find.text('Rp395.000'), findsOneWidget);
      expect(find.text('69,6%'), findsOneWidget);
      expect(find.text('Pengeluaran belum dianggarkan'), findsOneWidget);
      expect(find.text('Rp2.500'), findsOneWidget);

      // 9) Edit food expense 520.000 -> 600.000 (+80.000) via real UI & verify cross-feature reactivity
      container1
          .read(appRouterProvider)
          .push('/transactions/${foodExpense.id}/edit');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '600.000');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();

      // Anggaran updates reactively: Makanan 100%, remaining 315.000
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Rp315.000'), findsOneWidget);

      // Beranda updates reactively: Total 8.012.500, Expense 987.500, Safe-to-Spend Rp201.250
      await tab(tester, 0);
      expect(find.text('Rp8.012.500'), findsOneWidget);
      expect(find.text('Rp987.500'), findsOneWidget);
      expect(find.text('Rp201.250'), findsOneWidget);

      // 10) Verify durable pending outbox indicator on AccountScreen
      await tab(tester, 4);
      expect(find.textContaining('tertunda'), findsOneWidget);

      // 11) Cleanly close file-backed SQLite session 1
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        expectedOutboxCount = await container1
            .read(financialQueryServiceProvider)
            .getPendingSyncCount();
        expect(expectedOutboxCount, greaterThanOrEqualTo(12));
        final db1 = container1.read(ownerDatabaseProvider);
        container1.dispose();
        if (db1 != null) await db1.close();
      });

      // 12) Reopen fresh ProviderContainer on same SQLite directory & reconcile EVERYTHING
      final container2 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            FileOwnerDatabaseFactory(tempDir),
          ),
          cashFlowClockProvider.overrideWithValue(clock),
        ],
      );
      await tester.runAsync(() async {
        final queries = container2.read(financialQueryServiceProvider);
        expect(await queries.getWalletBalance(bca.id), 7697500);
        expect(await queries.getWalletBalance(dana.id), 315000);
        expect(await queries.getTotalBalance(), 8012500);
        expect(await queries.getMonthlyIncome(MonthPeriod(2026, 11)), 6500000);
        expect(await queries.getMonthlyExpense(MonthPeriod(2026, 11)), 987500);
        expect(await queries.getPendingSyncCount(), expectedOutboxCount);
        final sts = await container2
            .read(safeToSpendRepositoryProvider)
            .calculateSafeToSpend(todayOverride: JakartaDate(2026, 11, 24));
        expect(sts.availableFunds, 2012500);
        expect(sts.dailyAllowance, 201250);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container2,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      // UI reconciliation after reopen across Beranda, Anggaran, Aktivitas, Safe-to-Spend
      expect(find.text('Rp8.012.500'), findsOneWidget);
      expect(find.text('Rp201.250'), findsOneWidget);

      await tab(tester, 1);
      expect(find.text('Rp315.000'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);

      await tab(tester, 3);
      expect(find.byType(CanonicalActivityRow), findsNWidgets(4));

      container2.read(appRouterProvider).go('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.text('Rp201.250'), findsOneWidget);
      expect(find.text('Rp2.012.500'), findsOneWidget);
      expect(find.text('10 hari'), findsOneWidget);

      // Final clean close & temp directory cleanup
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        final db2 = container2.read(ownerDatabaseProvider);
        container2.dispose();
        if (db2 != null) await db2.close();
        await tempDir.delete(recursive: true);
      });
      expect(tempDir.existsSync(), isFalse);
    },
  );
}
