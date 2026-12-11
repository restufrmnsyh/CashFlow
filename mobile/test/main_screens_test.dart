import 'package:cashflow/app/preview/financial_fixture.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:cashflow/shared/widgets/finance_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_support.dart';

void viewport(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> tab(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(ValueKey('nav-$index')));
  await tester.pumpAndSettle();
}

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 2026-11-24 12:30 WIB
  );

  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'four main screens $width / $scale text / dark=$dark scroll without overflow',
          (tester) async {
            viewport(tester, width);
            final semantics = tester.ensureSemantics();
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            await pumpCashFlow(
              tester,
              clock: fixedClock,
              store: MemoryAppearanceStore()
                ..value = dark
                    ? AppearancePreference.dark
                    : AppearancePreference.light,
            );
            for (final (index, path) in [
              (0, '/home'),
              (1, '/budget'),
              (3, '/activity'),
              (4, '/account'),
            ]) {
              await tab(tester, index);
              final scroll = find.byKey(PageStorageKey(path));
              expect(scroll, findsOneWidget);
              expect(tester.takeException(), isNull);
              if (scale == 1) {
                await expectLater(
                  tester,
                  meetsGuideline(androidTapTargetGuideline),
                );
                await expectLater(
                  tester,
                  meetsGuideline(labeledTapTargetGuideline),
                );
              }
              for (var i = 0; i < 5; i++) {
                await tester.drag(scroll, const Offset(0, -400));
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
              }
            }
            semantics.dispose();
          },
        );
      }
    }
  }

  testWidgets('balance masking and horizontal wallet position survive tabs', (
    tester,
  ) async {
    viewport(tester, 360);
    final container = await pumpCashFlow(tester, clock: fixedClock);
    final ids = const UuidV4Generator();
    final walletRepo = container.read(walletRepositoryProvider);

    await walletRepo.createWallet(
      CreateWalletCommand(
        operationId: ids.newUuid(),
        name: 'BCA',
        type: WalletTypeValues.bank,
        initialBalance: 2450000,
        openedOn: JakartaDate(2026, 11, 1),
        iconKey: WalletIconKeyValues.bank,
        colorKey: ColorKeyValues.indigo,
      ),
    );
    await walletRepo.createWallet(
      CreateWalletCommand(
        operationId: ids.newUuid(),
        name: 'DANA',
        type: WalletTypeValues.ewallet,
        initialBalance: 1295000,
        openedOn: JakartaDate(2026, 11, 1),
        iconKey: WalletIconKeyValues.wallet,
        colorKey: ColorKeyValues.indigo,
      ),
    );
    await walletRepo.createWallet(
      CreateWalletCommand(
        operationId: ids.newUuid(),
        name: 'Tunai',
        type: WalletTypeValues.cash,
        initialBalance: 1500000,
        openedOn: JakartaDate(2026, 11, 1),
        iconKey: WalletIconKeyValues.cash,
        colorKey: ColorKeyValues.green,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rp5.245.000'), findsOneWidget);
    await tester.tap(find.byTooltip('Sembunyikan saldo'));
    await tester.pump();
    expect(find.text('Rp5.245.000'), findsNothing);
    final rail = find.byKey(const PageStorageKey('wallet-rail'));
    await tester.ensureVisible(rail);
    await tester.drag(rail, const Offset(-180, 0));
    await tester.pumpAndSettle();
    final scroll = find.descendant(of: rail, matching: find.byType(Scrollable));
    final offset = tester.state<ScrollableState>(scroll).position.pixels;
    expect(offset, greaterThan(0));
    await tab(tester, 3);
    await tab(tester, 0);
    expect(tester.state<ScrollableState>(scroll).position.pixels, offset);
    await tester.ensureVisible(find.byTooltip('Tampilkan saldo'));
    await tester.tap(find.byTooltip('Tampilkan saldo'));
    await tester.pump();
    expect(find.text('Rp5.245.000'), findsOneWidget);
  });

  testWidgets(
    'activity searches and applies wallet/type/date filters with clearable empty results',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final catRepo = container.read(categoryRepositoryProvider);
      final txRepo = container.read(transactionRepositoryProvider);
      final transferRepo = container.read(transferRepositoryProvider);

      final bca = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 1000000,
          openedOn: JakartaDate(2026, 10, 1),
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
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.wallet,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final tunai = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Tunai',
          type: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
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
      final salary = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Gaji',
          kind: CategoryKindValues.income,
          iconKey: CategoryIconKeyValues.briefcase,
          colorKey: ColorKeyValues.green,
        ),
      );

      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: tunai.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 35000,
          occurredAt: DateTime.utc(2026, 11, 24, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Makan siang',
        ),
      );
      await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: dana.id,
          amount: 200000,
          feeAmount: 0,
          occurredAt: DateTime.utc(2026, 11, 24, 4, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Isi saldo DANA',
        ),
      );
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: shopping.id,
          kind: TransactionKindValues.expense,
          amount: 185000,
          occurredAt: DateTime.utc(2026, 11, 23, 8, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 23),
          note: 'Belanja bulanan',
        ),
      );
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: dana.id,
          categoryId: transport.id,
          kind: TransactionKindValues.expense,
          amount: 24000,
          occurredAt: DateTime.utc(2026, 11, 23, 6, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 23),
          note: 'Transportasi',
        ),
      );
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
      await tester.pumpAndSettle();

      await tab(tester, 3);
      expect(find.byType(CanonicalActivityRow), findsNWidgets(5));
      await tester.enterText(find.byType(TextFormField), 'MAKAN');
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'tidak ditemukan');
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      await tester.tap(find.text('Hapus filter').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('DANA'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsNWidgets(2));

      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Transfer'),
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Terapkan'));
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsOneWidget);
      expect(find.text('Isi saldo DANA'), findsOneWidget);

      await tester.tap(find.text('Tanggal'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bulan lalu'));
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);

      await tab(tester, 0);
      await tab(tester, 3);
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
    },
  );

  testWidgets(
    'budget period empty state and reached/exceeded scenarios are honest',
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
      final foodBudget = await budgetRepo.createBudget(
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

      await tab(tester, 1);
      expect(find.text('Rp895.000'), findsOneWidget);
      expect(find.text('58,4%'), findsOneWidget);
      expect(find.text('87%'), findsOneWidget);

      await tester.tap(find.text('Nov 2026'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Desember 2026'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belum ada anggaran'), findsOneWidget);

      await tester.tap(find.text('Des 2026'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('November 2026'),
        ),
      );
      await tester.pumpAndSettle();

      // Reached (100%): add Rp80.000 to reach exact Rp600.000 limit.
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 80000,
          occurredAt: DateTime.utc(2026, 11, 20, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 20),
          note: 'Tambahan makan',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);

      // Exceeded (130%): update food limit to Rp400.000 against Rp520.000 or
      // add Rp180.000 against Rp600.000 -> Rp780.000 / Rp600.000 = 130%.
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 180000,
          occurredAt: DateTime.utc(2026, 11, 21, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 21),
          note: 'Makan malam besar',
        ),
      );
      await tester.pumpAndSettle();
      expect(foodBudget.limitAmount, 600000);
      expect(find.text('130%'), findsOneWidget);
      expect(find.text('Melebihi batas Rp180.000.'), findsOneWidget);
    },
  );

  testWidgets(
    'loading, retryable error, empty and offline scenarios never fake cloud success',
    (tester) async {
      final container = await pumpCashFlow(tester, clock: fixedClock);
      // Live Home, Budget & Activity start honestly empty on an empty database.
      expect(find.text('Belum ada dompet'), findsOneWidget);
      await tab(tester, 1);
      expect(find.text('Belum ada anggaran'), findsOneWidget);
      await tab(tester, 3);
      expect(find.text('Belum ada transaksi'), findsOneWidget);

      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.offline);
      await tester.pumpAndSettle();
      await tab(tester, 1);
      expect(find.text('Tidak ada koneksi internet.'), findsOneWidget);
      await tab(tester, 3);
      expect(find.text('Tidak ada koneksi internet.'), findsOneWidget);
      await tab(tester, 4);
      expect(find.text('• Luring'), findsOneWidget);
      expect(find.text('Tersinkron'), findsNothing);
    },
  );

  testWidgets(
    'appearance sheet changes theme and confirmed preview logout replaces all protected routes',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      await tab(tester, 4);
      await tester.ensureVisible(find.text('Tampilan'));
      await tester.tap(find.text('Tampilan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelap'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      await tester.ensureVisible(find.text('Keluar dari akun'));
      await tester.tap(find.text('Keluar dari akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/account');
      await tester.tap(find.text('Keluar dari akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
      expect(container.read(financialFixtureProvider), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CashFlowBottomNavigation), findsNothing);
    },
  );
}
