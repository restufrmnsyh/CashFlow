import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show tab, viewport;
import '../../test_support.dart';

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 2026-11-24 12:30 WIB
  );

  testWidgets(
    'Live Budget starts empty with zero fake fixtures, validates limits, excludes income/archived categories, and preserves draft on empty-category CTA',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final catRepo = container.read(categoryRepositoryProvider);

      // Open Anggaran tab on empty DB
      await tab(tester, 1);
      expect(find.text('RENCANA BULANAN'), findsOneWidget);
      expect(find.textContaining('PRATINJAU'), findsNothing);
      expect(find.text('Belum ada anggaran'), findsOneWidget);
      expect(find.text('Rp895.000'), findsNothing);

      // Tap Tambah anggaran -> /budget/new
      await tester.tap(find.text('Tambah anggaran'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/budget/new');

      // Enter draft limit before any expense category exists
      await tester.enterText(find.byType(TextFormField).first, '600.000');
      await tester.pump();

      // Open category picker -> empty CTA -> create expense category -> draft retained
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada kategori pengeluaran aktif'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Tambah kategori'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/categories/new',
      );
      await tester.enterText(find.byType(TextFormField).first, 'Makanan');
      await tester.pump();
      await tester.tap(find.text('Simpan kategori'));
      await tester.pumpAndSettle();

      // Returned to /budget/new with draft limit still intact!
      expect(container.read(appRouterProvider).state.uri.path, '/budget/new');
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller
            ?.text,
        '600.000',
      );

      // Also seed an income category and an archived expense category
      await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Gaji',
          kind: CategoryKindValues.income,
          iconKey: CategoryIconKeyValues.briefcase,
          colorKey: ColorKeyValues.green,
        ),
      );
      final hiburan = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Hiburan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.shopping,
          colorKey: ColorKeyValues.red,
        ),
      );
      await catRepo.archiveCategory(
        ArchiveCategoryCommand(
          operationId: ids.newUuid(),
          categoryId: hiburan.id,
          expectedLocalRevision: hiburan.localRevision,
        ),
      );
      await tester.pumpAndSettle();

      // Category picker must show ONLY active expense category 'Makanan'
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Makanan'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Gaji'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hiburan'),
        ),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Makanan'),
        ),
      );
      await tester.pumpAndSettle();

      // Reject invalid limits: 0, decimal, negative, > max
      for (final invalid in ['0', '12.5', '-50000', '1000000000001', '']) {
        await tester.enterText(find.byType(TextFormField).first, invalid);
        await tester.pump();
        await tester.tap(find.text('Simpan anggaran'));
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/budget/new');
      }

      // Save valid positive integer IDR limit
      await tester.enterText(find.byType(TextFormField).first, '600.000');
      await tester.pump();
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();

      expect(find.text('Anggaran tersimpan di perangkat.'), findsOneWidget);
      expect(container.read(appRouterProvider).state.uri.path, '/budget');
      expect(find.text('Makanan'), findsOneWidget);
      expect(find.text('Rp600.000'), findsOneWidget);
      expect(find.text('Rp0 / Rp600.000'), findsOneWidget);
      expect(find.text('0,0%'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
    },
  );

  testWidgets(
    'Duplicate category-month budget is rejected while different month succeeds and ?month=YYYY-MM validates safely',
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
      await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: food.id,
          period: MonthPeriod(2026, 11),
          limitAmount: 600000,
        ),
      );
      await tester.pumpAndSettle();

      // Try creating duplicate Makanan budget for Nov 2026
      container.read(appRouterProvider).go('/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '500.000');
      await tester.pump();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Sudah memiliki anggaran di bulan ini'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Makanan'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('sudah memiliki anggaran di bulan yang dipilih'),
        findsOneWidget,
      );
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/budget/new');
      expect(
        (await budgetRepo.getMonthlyBudgets(MonthPeriod(2026, 11))).length,
        1,
      );

      // Change period to Desember 2026 -> succeeds cleanly
      await tester.tap(find.text('Periode'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Desember 2026'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();

      expect(
        (await budgetRepo.getMonthlyBudgets(MonthPeriod(2026, 12))).length,
        1,
      );

      // Deep link with valid ?month=2026-11 switches back to November
      container.read(appRouterProvider).go('/budget?month=2026-11');
      await tester.pumpAndSettle();
      expect(find.text('Nov 2026'), findsOneWidget);
      expect(find.text('Rp600.000'), findsOneWidget);

      // Deep link with invalid ?month=2026-13 rejects cleanly without echoing raw value
      container.read(appRouterProvider).go('/budget?month=2026-13');
      await tester.pumpAndSettle();
      expect(
        find.text('Format periode tidak valid. Menampilkan bulan berjalan.'),
        findsOneWidget,
      );
      expect(find.textContaining('2026-13'), findsNothing);
    },
  );

  testWidgets(
    'Section 20 Financial Verification Scenario: 58,4% overview -> +Rp2.500 unbudgeted transfer fee -> +Rp100.000 transfer_fee budget -> 55,9% with zero wallet balance drift',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final catRepo = container.read(categoryRepositoryProvider);
      final txRepo = container.read(transactionRepositoryProvider);
      final transferRepo = container.read(transferRepositoryProvider);
      final budgetRepo = container.read(budgetRepositoryProvider);
      final queries = container.read(financialQueryServiceProvider);

      final bca = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 5000000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final dana = await walletRepo.createWallet(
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

      final food = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final shopping = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Belanja',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.shopping,
          colorKey: ColorKeyValues.red,
        ),
      );
      final transport = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Transportasi',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.transport,
          colorKey: ColorKeyValues.indigo,
        ),
      );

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
      await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: transport.id,
          period: period,
          limitAmount: 850000,
        ),
      );

      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 520000,
          occurredAt: DateTime.utc(2026, 11, 10, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 10),
          note: 'Makan bulan ini',
        ),
      );
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: shopping.id,
          kind: TransactionKindValues.expense,
          amount: 385000,
          occurredAt: DateTime.utc(2026, 11, 11, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 11),
          note: 'Belanja bulanan',
        ),
      );
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: transport.id,
          kind: TransactionKindValues.expense,
          amount: 350000,
          occurredAt: DateTime.utc(2026, 11, 12, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 12),
          note: 'Komuter',
        ),
      );
      await tester.pumpAndSettle();

      // Phase 1: Base scenario verification
      await tab(tester, 1);
      expect(find.text('Rp895.000'), findsOneWidget);
      expect(find.text('dari Rp2.150.000'), findsOneWidget);
      expect(find.text('Terpakai Rp1.255.000'), findsOneWidget);
      expect(find.text('58,4%'), findsOneWidget);
      expect(find.text('87%'), findsOneWidget);
      expect(find.text('55%'), findsOneWidget);
      expect(find.text('41%'), findsOneWidget);
      expect(find.text('Pengeluaran belum dianggarkan'), findsNothing);

      // Phase 2: Add transfer with Rp2.500 fee (no transfer_fee budget yet)
      final transfer = await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          feeCategoryProvisionOperationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: dana.id,
          amount: 200000,
          feeAmount: 2500,
          occurredAt: DateTime.utc(2026, 11, 15, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 15),
          note: 'Top up DANA',
        ),
      );
      await tester.pumpAndSettle();

      final bcaBalanceBeforeBudget = await queries.getWalletBalance(bca.id);
      final danaBalanceBeforeBudget = await queries.getWalletBalance(dana.id);
      expect(await queries.getMonthlyExpense(period), 1257500);
      expect(find.text('Terpakai Rp1.255.000'), findsOneWidget);
      expect(find.text('Pengeluaran belum dianggarkan'), findsOneWidget);
      expect(find.text('Rp2.500'), findsOneWidget);
      expect(
        find.textContaining('Total pengeluaran bulan ini Rp1.257.500'),
        findsOneWidget,
      );

      // Phase 3: Add Rp100.000 budget for transfer_fee via UI
      await tester.scrollUntilVisible(
        find.text('Kelola anggaran').hitTestable(),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('/budget')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Kelola anggaran'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Tambah anggaran').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Tambah anggaran'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '100.000');
      await tester.pump();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Biaya transfer'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();

      // Return to /budget overview and verify exact Phase 3 numbers
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Rp992.500'), findsOneWidget);
      expect(find.text('dari Rp2.250.000'), findsOneWidget);
      expect(find.text('Terpakai Rp1.257.500'), findsOneWidget);
      expect(find.text('55,9%'), findsOneWidget);
      expect(find.text('Pengeluaran belum dianggarkan'), findsNothing);

      // Verify wallet balances were NEVER altered by budget creation
      expect(await queries.getWalletBalance(bca.id), bcaBalanceBeforeBudget);
      expect(await queries.getWalletBalance(dana.id), danaBalanceBeforeBudget);

      // Open Biaya transfer budget detail -> shows fee & links to /transfers/:id
      await tester.scrollUntilVisible(
        find.text('Biaya transfer').hitTestable(),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('/budget')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Biaya transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Rp2.500'), findsOneWidget);
      expect(find.text('3%'), findsOneWidget);
      expect(find.text('Top up DANA'), findsOneWidget);
      expect(find.text('−Rp2.500'), findsOneWidget);
      await tester.tap(find.text('Top up DANA'));
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/transfers/${transfer.id}',
      );
    },
  );

  testWidgets(
    'Exact rational thresholds (79.999% normal, 80% warning, 99.999% warning, 100% reached, 130% exceeded) and reactive cross-feature updates',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final catRepo = container.read(categoryRepositoryProvider);
      final txRepo = container.read(transactionRepositoryProvider);
      final budgetRepo = container.read(budgetRepositoryProvider);

      final bca = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 5000000,
          openedOn: JakartaDate(2026, 10, 1),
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
      final other = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Lainnya',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.expense,
          colorKey: ColorKeyValues.red,
        ),
      );

      final period = MonthPeriod(2026, 11);
      final budget = await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: food.id,
          period: period,
          limitAmount: 100000,
        ),
      );

      // 79.999 / 100.000 = 79.999% -> rounds to 80% display, MUST stay normal ('Aman')!
      var tx = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 79999,
          occurredAt: DateTime.utc(2026, 11, 10, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 10),
          note: 'Batas tepat',
        ),
      );
      await tester.pumpAndSettle();

      // Open budget detail directly
      container.read(appRouterProvider).go('/budget/${budget.id}');
      await tester.pumpAndSettle();
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('Aman'), findsOneWidget);

      // 80.000 / 100.000 = 80% -> warning ('Mendekati batas')
      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 80000,
          occurredAt: tx.occurredAt,
          occurredOn: tx.occurredOn,
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('Mendekati batas'), findsOneWidget);

      // 99.999 / 100.000 = 99.999% -> rounds to 100% display, MUST stay warning ('Mendekati batas')!
      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 99999,
          occurredAt: tx.occurredAt,
          occurredOn: tx.occurredOn,
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Mendekati batas'), findsOneWidget);

      // 100.000 / 100.000 = 100% -> reached ('Batas tercapai')
      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 100000,
          occurredAt: tx.occurredAt,
          occurredOn: tx.occurredOn,
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Batas tercapai'), findsOneWidget);

      // 130.000 / 100.000 = 130% -> exceeded ('Melebihi batas') & negative remaining −Rp30.000
      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 130000,
          occurredAt: tx.occurredAt,
          occurredOn: tx.occurredOn,
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('130%'), findsOneWidget);
      expect(find.text('Melebihi batas'), findsOneWidget);
      expect(find.text('−Rp30.000'), findsOneWidget);

      // Change expense category to 'Lainnya' -> Makanan spent drops back to Rp0!
      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: other.id,
          kind: TransactionKindValues.expense,
          amount: 130000,
          occurredAt: tx.occurredAt,
          occurredOn: tx.occurredOn,
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp0'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Aman'), findsOneWidget);

      // Move back to Makanan then move to October -> November drops back to Rp0!
      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 50000,
          occurredAt: tx.occurredAt,
          occurredOn: JakartaDate(2026, 11, 10),
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);

      tx = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: tx.id,
          expectedLocalRevision: tx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 50000,
          occurredAt: DateTime.utc(2026, 10, 15, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 10, 15),
          note: tx.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
    },
  );

  testWidgets(
    'Budget edit, archived category preservation, delete tombstone preserving transactions/balances, and recreate with new UUID',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final catRepo = container.read(categoryRepositoryProvider);
      final txRepo = container.read(transactionRepositoryProvider);
      final budgetRepo = container.read(budgetRepositoryProvider);
      final queries = container.read(financialQueryServiceProvider);

      final bca = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 1000000,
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
      final shopping = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Belanja',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.shopping,
          colorKey: ColorKeyValues.red,
        ),
      );
      final period = MonthPeriod(2026, 11);
      final foodBudget = await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: food.id,
          period: period,
          limitAmount: 500000,
        ),
      );
      final shopBudget = await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: shopping.id,
          period: period,
          limitAmount: 400000,
        ),
      );
      final foodExpense = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 100000,
          occurredAt: DateTime.utc(2026, 11, 10, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 10),
          note: 'Makan siang tim',
        ),
      );

      // Archive Makanan -> historical budget still shows Makanan (Diarsipkan)
      await catRepo.archiveCategory(
        ArchiveCategoryCommand(
          operationId: ids.newUuid(),
          categoryId: food.id,
          expectedLocalRevision: food.localRevision,
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go('/budget/${foodBudget.id}');
      await tester.pumpAndSettle();
      expect(find.text('Makanan (Diarsipkan)'), findsOneWidget);
      expect(find.text('Makan siang tim'), findsOneWidget);

      // Tap related expense -> opens /transactions/:id
      await tester.tap(find.text('Makan siang tim'));
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/transactions/${foodExpense.id}',
      );
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // Edit budget limit via UI
      await tester.scrollUntilVisible(
        find.text('Edit anggaran').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Edit anggaran'));
      await tester.pumpAndSettle();
      expect(find.text('500.000'), findsOneWidget);
      expect(
        find.textContaining('Kategori dan periode tetap terkunci'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField).first, '750.000');
      await tester.pump();
      await tester.tap(find.text('Simpan anggaran'));
      await tester.pumpAndSettle();

      expect(
        find.text('Perubahan anggaran tersimpan di perangkat.'),
        findsOneWidget,
      );
      expect(find.text('Rp750.000'), findsOneWidget);

      // Delete confirmation: Cancel writes nothing
      await tester.scrollUntilVisible(
        find.text('Hapus anggaran').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Hapus anggaran'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus anggaran ini?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Batal'),
        ),
      );
      await tester.pumpAndSettle();
      expect(await budgetRepo.getBudget(foodBudget.id), isNotNull);

      // Confirm delete -> tombstones budget while preserving expense & wallet balance
      await tester.tap(find.text('Hapus anggaran'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.widgetWithText(FilledButton, 'Hapus anggaran'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Anggaran dihapus di perangkat.'), findsOneWidget);
      expect(await budgetRepo.getBudget(foodBudget.id), isNull);
      expect(await txRepo.getTransaction(foodExpense.id), isNotNull);
      expect(await queries.getWalletBalance(bca.id), 900000);

      // Tombstone active-category budget then recreate -> succeeds with a NEW UUID
      await budgetRepo.deleteBudget(
        DeleteBudgetCommand(
          operationId: ids.newUuid(),
          budgetId: shopBudget.id,
          expectedLocalRevision: shopBudget.localRevision,
        ),
      );
      final recreated = await budgetRepo.createBudget(
        CreateBudgetCommand(
          operationId: ids.newUuid(),
          categoryId: shopping.id,
          period: period,
          limitAmount: 450000,
        ),
      );
      expect(recreated.id, isNot(shopBudget.id));
      expect(recreated.limitAmount, 450000);

      // Verify SQLite outbox logged create/update/delete cleanly
      final db = container.read(requiredOwnerDatabaseProvider);
      final outbox = await db.select(db.syncOutbox).get();
      expect(
        outbox
            .where((r) => r.entityType == SyncEntityTypeValues.budgets)
            .length,
        greaterThanOrEqualTo(5),
      );
    },
  );
}
