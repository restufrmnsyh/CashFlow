import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show viewport;
import '../../test_support.dart';

void main() {
  testWidgets(
    'Unconfigured Safe-to-Spend starts empty, preserves draft on empty-wallet CTA, rejects invalid amounts, excludes archived wallets, and saves without mutating ledger',
    (tester) async {
      viewport(tester, 390);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final container = await pumpCashFlow(tester, clock: clock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final queries = container.read(financialQueryServiceProvider);

      // Home card shows unconfigured state -> tap opens real /safe-to-spend
      expect(find.text('Aman dibelanjakan'), findsOneWidget);
      expect(find.text('Belum diatur'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Aman dibelanjakan').hitTestable(),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('/home')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Aman dibelanjakan'));
      await tester.pumpAndSettle();

      expect(
        container.read(appRouterProvider).state.uri.path,
        '/safe-to-spend',
      );
      expect(find.text('Batas harian belum diatur'), findsOneWidget);
      expect(find.text('Rp84.000'), findsNothing);

      // Navigate to /safe-to-spend/edit
      await tester.tap(find.text('Atur batas harian'));
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/safe-to-spend/edit',
      );

      // Fill draft obligations & reserve before any wallet exists
      await tester.enterText(find.byType(TextFormField).at(0), '500.000');
      await tester.enterText(find.byType(TextFormField).at(1), '200.000');
      await tester.pump();

      // Open wallet picker -> empty CTA -> create wallet -> draft preserved
      await tester.tap(find.text('Saldo dompet'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Belum ada dompet aktif'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Tambah dompet'),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/wallets/new');

      await tester.enterText(find.byType(TextFormField).at(0), 'BCA');
      await tester.enterText(find.byType(TextFormField).at(1), '2.450.000');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      // Back on /safe-to-spend/edit with draft retained!
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/safe-to-spend/edit',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(0))
            .controller
            ?.text,
        '500.000',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller
            ?.text,
        '200.000',
      );

      // Seed an archived wallet and verify picker excludes it
      final archived = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Dompet Lama',
          type: WalletTypeValues.cash,
          initialBalance: 100000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );
      await walletRepo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: archived.id,
          expectedLocalRevision: archived.localRevision,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Saldo dompet'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Dompet Lama'),
        ),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Tutup lembar'));
      await tester.pumpAndSettle();

      // Reject invalid inputs (negative, decimal, > max)
      for (final invalid in ['-10000', '12.5', '1000000000001']) {
        await tester.enterText(find.byType(TextFormField).at(0), invalid);
        await tester.pump();
        await tester.ensureVisible(find.text('Simpan perhitungan'));
        await tester.tap(find.text('Simpan perhitungan'));
        await tester.pumpAndSettle();
        expect(
          container.read(appRouterProvider).state.uri.path,
          '/safe-to-spend/edit',
        );
      }

      // Save valid configuration
      await tester.enterText(find.byType(TextFormField).at(0), '500.000');
      await tester.enterText(find.byType(TextFormField).at(1), '200.000');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();

      expect(
        find.text('Pengaturan batas harian tersimpan di perangkat.'),
        findsOneWidget,
      );
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/safe-to-spend',
      );
      // Available = 2.450.000 - 500.000 - 200.000 = 1.750.000; 10 days -> Rp175.000
      expect(find.text('Rp175.000'), findsOneWidget);
      expect(find.text('Rp1.750.000'), findsOneWidget);

      // Saving Safe-to-Spend never alters wallet balances or inserts transactions
      expect(
        await queries.getTotalBalance(),
        2550000,
      ); // BCA 2.45M + archived 100k
      final activityRows = await container
          .read(requiredOwnerDatabaseProvider)
          .select(container.read(requiredOwnerDatabaseProvider).activityEvents)
          .get();
      expect(activityRows, isEmpty);
    },
  );

  testWidgets(
    'Section 15 Deterministic Verification: Baseline Rp84.000, Scenario A (BCA-only deficit -Rp1.955.000), Scenario B (expired + expired with deficit), Scenario C (Rp10 / 3 days = Rp3 + remainder Rp1)',
    (tester) async {
      viewport(tester, 390);
      final clock = FixedCashFlowClock(
        DateTime.utc(2026, 11, 24, 5, 30), // 24 Nov 2026 WIB
      );
      final container = await pumpCashFlow(tester, clock: clock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final stsRepo = container.read(safeToSpendRepositoryProvider);

      final bca = await walletRepo.createWallet(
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

      var cfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 3405000,
          emergencyReserve: 1000000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();

      // Baseline check on Beranda + /safe-to-spend
      expect(find.text('Rp84.000'), findsOneWidget);
      container.read(appRouterProvider).go('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.text('Rp84.000'), findsOneWidget);
      expect(find.text('Rp5.245.000'), findsOneWidget);
      expect(find.text('Rp3.405.000'), findsOneWidget);
      expect(find.text('Rp1.000.000'), findsOneWidget);
      expect(find.text('Rp840.000'), findsOneWidget);
      expect(find.text('10 hari'), findsOneWidget);
      expect(find.text('4 Desember 2026'), findsOneWidget);

      // Scenario A: Select ONLY BCA via UI -> deficit −Rp1.955.000, daily Rp0
      await tester.ensureVisible(find.text('Atur perhitungan'));
      await tester.tap(find.text('Atur perhitungan'));
      await tester.pumpAndSettle();
      // Edit prefill check
      expect(find.text('3.405.000'), findsOneWidget);
      expect(find.text('1.000.000'), findsOneWidget);

      await tester.tap(find.text('Saldo dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pump();
      // Invalidate the outer sheet builder while the selection is still a draft.
      tester.view.viewInsets = const FakeViewPadding(bottom: 80);
      addTearDown(tester.view.resetViewInsets);
      tester.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await container
          .read(appearancePreferenceProvider.notifier)
          .setPreference(AppearancePreference.dark);
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Terapkan'));
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Terapkan'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BCA'), findsOneWidget);
      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();

      expect(find.text('Rp0'), findsOneWidget);
      expect(find.text('Rp2.450.000'), findsOneWidget);
      expect(find.text('−Rp1.955.000'), findsOneWidget);
      expect(find.text('Dana tersedia kurang dari Rp0.'), findsOneWidget);

      // Scenario B: Expired date (today = 24 Nov) while ALSO in deficit ->
      // allowance Rp0, expired guidance, AND deficit remains visible!
      cfg = (await stsRepo.getConfiguration())!;
      cfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          configId: cfg.id,
          expectedLocalRevision: cfg.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [bca.id],
          plannedObligations: 3405000,
          emergencyReserve: 1000000,
          nextIncomeOn: JakartaDate(2026, 11, 24),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp0'), findsOneWidget);
      expect(find.text('0 hari'), findsOneWidget);
      expect(
        find.text('Batas harian Rp0 sampai tanggal pemasukan diperbarui.'),
        findsOneWidget,
      );
      expect(find.text('−Rp1.955.000'), findsOneWidget);
      expect(find.textContaining('Dana tersedia juga defisit'), findsOneWidget);

      // Scenario C: Available Rp10 with 3 days -> allowance Rp3, remainder Rp1
      // Using BCA (2.450.000) - obligations (2.449.990) - reserve (0) = Rp10
      cfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          configId: cfg.id,
          expectedLocalRevision: cfg.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [bca.id],
          plannedObligations: 2449990,
          emergencyReserve: 0,
          nextIncomeOn: JakartaDate(2026, 11, 27),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp3'), findsOneWidget);
      expect(find.text('Rp10'), findsOneWidget);
      expect(find.text('3 hari'), findsOneWidget);
      expect(
        find.text('Sisa pembulatan Rp1 belum dialokasikan.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Section 15 Scenarios D, E, F, G: Jakarta midnight timer & app resume rollover, expense -35k, transfer with fee (selected vs unselected), and archived selected wallets warning -> unconfigured',
    (tester) async {
      viewport(tester, 390);
      // Start 5 seconds before Asia/Jakarta midnight (2026-11-24 23:59:55 WIB)
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 16, 59, 55));
      final container = await pumpCashFlow(tester, clock: clock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final catRepo = container.read(categoryRepositoryProvider);
      final txRepo = container.read(transactionRepositoryProvider);
      final transferRepo = container.read(transferRepositoryProvider);
      final stsRepo = container.read(safeToSpendRepositoryProvider);

      final bca = await walletRepo.createWallet(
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
      final dana = await walletRepo.createWallet(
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
      final tunai = await walletRepo.createWallet(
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
      final food = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );

      var cfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 3405000,
          emergencyReserve: 1000000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();

      // Verify 24 Nov on Beranda & /safe-to-spend
      expect(find.text('Rp84.000'), findsOneWidget);
      container.read(appRouterProvider).push('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.text('10 hari'), findsOneWidget);
      expect(find.text('Rp84.000'), findsOneWidget);

      // Scenario D (Timer Rollover): Advance clock past Jakarta midnight -> 25 Nov
      clock.advance(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('9 hari'), findsOneWidget);
      expect(find.text('Rp93.333'), findsOneWidget);
      expect(
        find.text('Sisa pembulatan Rp3 belum dialokasikan.'),
        findsOneWidget,
      );

      // Pop back to Beranda -> SafeToSpendCard ALSO reflects 9 days / Rp93.333
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Rp93.333'), findsOneWidget);
      expect(find.textContaining('Sisa 9 hari'), findsOneWidget);

      // App Resume Rollover: Jump clock to 26 Nov 08:00 WIB & trigger full background -> resumed lifecycle
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      clock.setNowUtc(DateTime.utc(2026, 11, 26, 1, 0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      // 840.000 ~/ 8 = Rp105.000
      expect(find.text('Rp105.000'), findsOneWidget);
      expect(find.textContaining('Sisa 8 hari'), findsOneWidget);

      // Reset clock to 24 Nov baseline via background -> resumed for Scenarios E, F, G
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      clock.setNowUtc(DateTime.utc(2026, 11, 24, 5, 30));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Rp84.000'), findsOneWidget);

      // Scenario E: Expense Rp35.000 -> Available Rp805.000, Daily Rp80.500
      final expense = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: tunai.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 35000,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Makan siang',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp80.500'), findsOneWidget);

      // Delete expense -> reverts cleanly to Rp84.000
      await txRepo.deleteTransaction(
        DeleteTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: expense.id,
          expectedLocalRevision: expense.localRevision,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp84.000'), findsOneWidget);

      // Scenario F: Transfer Rp200.000 + fee Rp2.500 between two selected wallets
      // Eligible = 5.242.500, Available = 837.500, Daily = Rp83.750
      await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          feeCategoryProvisionOperationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: dana.id,
          amount: 200000,
          feeAmount: 2500,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Transfer internal',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp83.750'), findsOneWidget);

      // Transfer from selected wallet (BCA) to UNSELECTED wallet (Tunai):
      // Switch to selected = [BCA, DANA] -> Eligible = 3.742.500; obligations 0, reserve 0
      cfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          configId: cfg.id,
          expectedLocalRevision: cfg.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [bca.id, dana.id],
          plannedObligations: 0,
          emergencyReserve: 0,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp374.250'), findsOneWidget);

      await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: tunai.id,
          amount: 100000,
          feeAmount: 0,
          occurredAt: clock.nowEpochMs(),
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Tarik tunai',
        ),
      );
      await tester.pumpAndSettle();
      // Eligible drops by 100.000 -> 3.642.500 / 10 = Rp364.250
      expect(find.text('Rp364.250'), findsOneWidget);

      // Scenario G: Archive one selected wallet -> warning shown; archive ALL selected -> unconfigured
      await walletRepo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: dana.id,
          expectedLocalRevision: dana.localRevision,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Dompet terarsip dikecualikan'),
        findsOneWidget,
      );

      container.read(appRouterProvider).push('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.textContaining('DANA'), findsOneWidget);
      expect(
        find.textContaining('dikecualikan dari saldo terpilih'),
        findsOneWidget,
      );

      await walletRepo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          expectedLocalRevision: bca.localRevision,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Batas harian belum diatur'), findsOneWidget);
      expect(
        find.textContaining('Semua dompet terpilih telah diarsipkan'),
        findsOneWidget,
      );
      // Historical config is NOT silently deleted
      expect(await stsRepo.getConfiguration(), isNotNull);
    },
  );

  testWidgets(
    'Reactive updates on wallet creation in all_active mode, opening balance correction, and stable root reuse across reset + recreate',
    (tester) async {
      viewport(tester, 390);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final container = await pumpCashFlow(tester, clock: clock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final stsRepo = container.read(safeToSpendRepositoryProvider);

      var bca = await walletRepo.createWallet(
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

      final createdCfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 0,
          emergencyReserve: 0,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();
      container.read(appRouterProvider).go('/safe-to-spend');
      await tester.pumpAndSettle();
      expect(find.text('Rp100.000'), findsOneWidget);

      // Adding a new active wallet dynamically increases all_active balance
      await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Tunai',
          type: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp150.000'), findsOneWidget);

      // Opening balance correction updates Safe-to-Spend reactively
      bca = await walletRepo.updateWallet(
        UpdateWalletCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          expectedLocalRevision: bca.localRevision,
          name: bca.name,
          type: bca.type,
          initialBalance: 1500000,
          openedOn: bca.openedOn,
          iconKey: bca.iconKey,
          colorKey: bca.colorKey,
          initialBalanceChangeConfirmed: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp200.000'), findsOneWidget);

      // Reset & recreate reuses the exact stable root UUID!
      await stsRepo.resetConfiguration(
        ResetSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          expectedLocalRevision: createdCfg.localRevision,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Batas harian belum diatur'), findsOneWidget);

      final recreatedCfg = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          expectedLocalRevision: createdCfg.localRevision + 1,
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 200000,
          emergencyReserve: 0,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      expect(recreatedCfg.id, createdCfg.id);
      await tester.pumpAndSettle();
      expect(find.text('Rp180.000'), findsOneWidget);
    },
  );
  testWidgets(
    'Picker preserves the applied draft and saves only the selected owner wallet',
    (tester) async {
      viewport(tester, 390);
      final clock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 5, 30));
      final container = await pumpCashFlow(tester, clock: clock);
      final ids = const UuidV4Generator();
      final router = container.read(appRouterProvider);
      final walletRepo = container.read(walletRepositoryProvider);
      final stsRepo = container.read(safeToSpendRepositoryProvider);
      final db = container.read(requiredOwnerDatabaseProvider);

      Future<WalletRecord> addWallet(String name, int balance) =>
          walletRepo.createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: name,
              type: WalletTypeValues.bank,
              initialBalance: balance,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );

      final bca = await addWallet('BCA', 6897500);
      final dana = await addWallet('DANA', 700000);
      await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 4647500,
          emergencyReserve: 1000000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      final operations = await db.select(db.syncOutbox).get();

      router.go('/safe-to-spend');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Atur perhitungan'));
      await tester.tap(find.text('Atur perhitungan'));
      await tester.pumpAndSettle();

      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      Future<void> openPicker() async {
        await tester.tap(find.text('Saldo dompet'));
        await tester.pumpAndSettle();
      }

      Future<void> tapInSheet(String label) async {
        final target = inSheet(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await openPicker();
      await tapInSheet('DANA');
      await tapInSheet('Terapkan');
      expect(find.text('DANA'), findsOneWidget);
      expect(
        (await stsRepo.getConfiguration())!.selectionMode,
        SafeToSpendSelectionModeValues.allActive,
      );

      await openPicker();
      await tapInSheet('DANA');
      expect(find.text('Pilih minimal satu dompet aktif.'), findsOneWidget);
      final apply = find.widgetWithText(FilledButton, 'Terapkan');
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('DANA'), findsOneWidget);

      await openPicker();
      await tapInSheet('BCA');
      await tapInSheet('Terapkan');
      expect(find.text('2 dompet dipilih'), findsOneWidget);
      await openPicker();
      await tapInSheet('Semua dompet');
      await tapInSheet('Terapkan');
      expect(find.text('Semua dompet'), findsOneWidget);
      expect(await db.select(db.syncOutbox).get(), operations);

      await openPicker();
      await tapInSheet('DANA');
      await tapInSheet('Terapkan');
      expect(find.text('DANA'), findsOneWidget);
      await tester.ensureVisible(find.text('Simpan perhitungan'));
      await tester.tap(find.text('Simpan perhitungan'));
      await tester.pumpAndSettle();

      final saved = (await stsRepo.getConfiguration())!;
      expect(saved.selectionMode, SafeToSpendSelectionModeValues.selected);
      expect(saved.selectedWalletIds, [dana.id]);
      final rows = await db.select(db.safeToSpendWallets).get();
      expect(rows.single.userId, dana.userId);
      expect(rows.single.walletId, dana.id);
      expect(rows.single.configId, saved.id);
      expect(
        (await db.select(db.syncOutbox).get()).length,
        operations.length + 1,
      );
      expect(await walletRepo.getWalletBalance(bca.id), 6897500);
      expect(await walletRepo.getWalletBalance(dana.id), 700000);
      expect(find.text('Rp0'), findsOneWidget);
      expect(find.text('−Rp4.947.500'), findsOneWidget);
      expect(find.text('Rp700.000'), findsOneWidget);

      router.go('/home');
      await tester.pumpAndSettle();
      expect(find.text('Rp7.597.500'), findsOneWidget);
      expect(find.text('Dana tersedia minus'), findsOneWidget);

      router.push('/safe-to-spend/edit');
      await tester.pumpAndSettle();
      await openPicker();
      await tapInSheet('BCA');
      container
          .read(debugSessionProvider.notifier)
          .setSession(DebugSession.signedOut);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('BCA'), findsNothing);
      expect(find.text('DANA'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
