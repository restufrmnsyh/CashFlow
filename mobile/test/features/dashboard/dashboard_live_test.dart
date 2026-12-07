import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/finance_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show tab, viewport;
import '../../test_support.dart';

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 2026-11-24 12:30 WIB
  );

  testWidgets(
    'Empty database renders honest Rp0 totals, empty wallet/activity guidance, unconfigured Safe-to-Spend, and zero M1 fixtures',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);

      expect(find.text('SELASA, 24 NOVEMBER'), findsOneWidget);
      expect(find.text('Halo'), findsOneWidget);
      expect(find.text('Rp0'), findsNWidgets(3)); // total, income, expense
      expect(find.text('Belum ada dompet'), findsOneWidget);
      expect(find.text('Tambah dompet'), findsOneWidget);
      expect(find.text('Belum diatur'), findsOneWidget);
      expect(find.text('Belum ada transaksi'), findsOneWidget);

      // Zero M1 preview fixtures must masquerade as real data
      expect(find.textContaining('Nadira'), findsNothing);
      expect(find.text('Rp5.245.000'), findsNothing);
      expect(find.text('Rp84.000'), findsNothing);
      expect(find.text('Makan siang'), findsNothing);
      expect(find.text('Isi saldo DANA'), findsNothing);

      // Empty wallet CTA opens real /wallets/new
      await tester.ensureVisible(find.text('Tambah dompet'));
      await tester.tap(find.text('Tambah dompet'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/new');
    },
  );

  testWidgets(
    'Financial Verification Scenario reconciles live on Beranda and Aktivitas from database with real UUID navigation',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);
      final catRepo = container.read(categoryRepositoryProvider);
      final txRepo = container.read(transactionRepositoryProvider);
      final transferRepo = container.read(transferRepositoryProvider);

      // Seed exact Section 13 deterministic scenario via repositories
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
      final dana = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'DANA',
          type: WalletTypeValues.ewallet,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.wallet,
          colorKey: ColorKeyValues.green,
        ),
      );
      final salaryCat = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Gaji',
          kind: CategoryKindValues.income,
          iconKey: CategoryIconKeyValues.briefcase,
          colorKey: ColorKeyValues.green,
        ),
      );
      final foodCat = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );

      final incomeTx = await txRepo.createIncome(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: salaryCat.id,
          kind: TransactionKindValues.income,
          amount: 6500000,
          occurredAt: DateTime.utc(2026, 11, 24, 2, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Gaji bulanan',
        ),
      );
      final expenseTx = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 350000,
          occurredAt: DateTime.utc(2026, 11, 24, 3, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Belanja makan',
        ),
      );
      final transfer = await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: dana.id,
          amount: 200000,
          feeAmount: 2500,
          occurredAt: DateTime.utc(2026, 11, 24, 4, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Top up DANA',
        ),
      );
      await tester.pumpAndSettle();

      // Exact reconciled Beranda totals directly from Drift
      expect(find.text('Rp7.647.500'), findsOneWidget); // Total balance
      expect(find.text('Rp6.500.000'), findsOneWidget); // Monthly income
      expect(
        find.text('Rp352.500'),
        findsOneWidget,
      ); // Monthly expense (350k + 2.5k fee)
      expect(find.text('Rp6.947.500'), findsOneWidget); // BCA
      expect(find.text('Rp700.000'), findsOneWidget); // DANA
      expect(find.byType(CanonicalActivityRow), findsNWidgets(3));

      // Tap BCA wallet card -> opens real Wallet Detail UUID
      await tester.tap(find.text('BCA').first);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/${bca.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // Tap recent transfer -> opens real Transfer Detail UUID
      await tester.ensureVisible(find.text('Top up DANA'));
      await tester.tap(find.text('Top up DANA'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/${transfer.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // Tap recent expense -> opens real Transaction Detail UUID
      await tester.ensureVisible(find.text('Belanja makan'));
      await tester.tap(find.text('Belanja makan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transactions/${expenseTx.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // Tap recent income -> opens real Transaction Detail UUID
      await tester.ensureVisible(find.text('Gaji bulanan'));
      await tester.tap(find.text('Gaji bulanan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transactions/${incomeTx.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // Switch to Aktivitas -> exact 3 canonical events with single neutral transfer + fee
      await tab(tester, 3);
      expect(find.byType(CanonicalActivityRow), findsNWidgets(3));
      expect(find.text('Top up DANA'), findsOneWidget);
      expect(find.text('BCA → DANA · Biaya Rp2.500'), findsOneWidget);
      expect(find.text('Rp200.000'), findsOneWidget);
      expect(find.text('−Rp350.000'), findsOneWidget);
      expect(find.text('+Rp6.500.000'), findsOneWidget);
    },
  );

  testWidgets(
    'Archived wallets stay in total balance while hidden from active carousel, and opening balance corrections never count as income',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final walletRepo = container.read(walletRepositoryProvider);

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
      final tabungan = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Tabungan Lama',
          type: WalletTypeValues.bank,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.green,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp1.500.000'), findsOneWidget);
      expect(find.text('Tabungan Lama'), findsOneWidget);

      // Archive Tabungan Lama -> total remains Rp1.500.000 with explicit note,
      // while carousel only displays active wallet BCA.
      await walletRepo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: tabungan.id,
          expectedLocalRevision: tabungan.localRevision,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rp1.500.000'), findsOneWidget);
      expect(find.text('Termasuk saldo dompet diarsipkan'), findsOneWidget);
      expect(find.text('Tabungan Lama'), findsNothing);
      expect(find.text('BCA'), findsOneWidget);

      // Opening balance correction changes total balance, NOT monthly income
      await walletRepo.updateWallet(
        UpdateWalletCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          expectedLocalRevision: bca.localRevision,
          name: bca.name,
          type: bca.type,
          initialBalance: 1200000,
          openedOn: bca.openedOn,
          iconKey: bca.iconKey,
          colorKey: bca.colorKey,
          initialBalanceChangeConfirmed: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rp1.700.000'), findsOneWidget);
      expect(find.text('Rp1.200.000'), findsOneWidget); // BCA balance
      expect(
        find.text('Rp0'),
        findsNWidgets(2),
      ); // Monthly income & expense still Rp0
    },
  );

  testWidgets(
    'Jakarta month boundaries, period selector, cross-month edit, tombstone delete, and zero-fee transfer update Beranda reactively',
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
          initialBalance: 2000000,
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
          initialBalance: 0,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.wallet,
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

      // 2026-10-31 23:50 WIB (UTC 16:50) -> October
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 100000,
          occurredAt: DateTime.utc(2026, 10, 31, 16, 50).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 10, 31),
          note: 'Makan akhir Oktober',
        ),
      );
      // 2026-11-01 00:10 WIB (UTC 2026-10-31 17:10!) -> November in Asia/Jakarta
      final novTx = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 250000,
          occurredAt: DateTime.utc(2026, 10, 31, 17, 10).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 1),
          note: 'Makan awal November',
        ),
      );
      await tester.pumpAndSettle();

      // Default period is Nov 2026: Total = 1.650.000, Nov expense = 250.000
      expect(find.text('Rp1.650.000'), findsWidgets);
      expect(find.text('Rp250.000'), findsOneWidget);

      // Zero-fee transfer changes wallet balances, NOT total or monthly totals
      await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: dana.id,
          amount: 400000,
          feeAmount: 0,
          occurredAt: DateTime.utc(2026, 11, 24, 4, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Pindah bebas biaya',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp1.650.000'), findsOneWidget); // Total unchanged
      expect(find.text('Rp1.250.000'), findsOneWidget); // BCA
      expect(find.text('Rp400.000'), findsWidgets); // DANA + transfer row
      expect(find.text('Rp250.000'), findsOneWidget); // Nov expense unchanged

      // Switch period selector to Oktober 2026 -> Oct expense = Rp100.000
      await tester.tap(find.text('Nov 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oktober 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Okt 2026'), findsOneWidget);
      expect(find.text('Rp100.000'), findsOneWidget);

      // Move novTx (Rp250.000 -> Rp300.000) into October -> Oct becomes Rp400.000
      final edited = await txRepo.updateTransaction(
        UpdateTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: novTx.id,
          expectedLocalRevision: novTx.localRevision,
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 300000,
          occurredAt: DateTime.utc(2026, 10, 20, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 10, 20),
          note: 'Dipindah ke Oktober',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Rp1.600.000'),
        findsOneWidget,
      ); // Total decreased by 50k
      expect(find.text('Rp400.000'), findsWidgets); // Oct expense = 100k + 300k

      // Switch back to November -> Nov expense is now Rp0!
      await tester.tap(find.text('Okt 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('November 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Rp0'), findsNWidgets(2)); // Nov income & expense

      // Tombstone delete the moved transaction -> total restored to Rp1.900.000
      await txRepo.deleteTransaction(
        DeleteTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: edited.id,
          expectedLocalRevision: edited.localRevision,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp1.900.000'), findsOneWidget);
      expect(find.text('Dipindah ke Oktober'), findsNothing);
    },
  );

  testWidgets(
    'Balance visibility hides all dashboard amounts without leaking monetary values into accessibility labels',
    (tester) async {
      viewport(tester, 390);
      final semantics = tester.ensureSemantics();
      try {
        final container = await pumpCashFlow(tester, clock: fixedClock);
        final ids = const UuidV4Generator();
        final wallet = await container
            .read(walletRepositoryProvider)
            .createWallet(
              CreateWalletCommand(
                operationId: ids.newUuid(),
                name: 'Dompet Utama',
                type: WalletTypeValues.bank,
                initialBalance: 1000000,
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
                selectionMode: SafeToSpendSelectionModeValues.selected,
                selectedWalletIds: [wallet.id],
                plannedObligations: 100000,
                emergencyReserve: 100000,
                nextIncomeOn: JakartaDate(
                  2026,
                  12,
                  4,
                ), // 10 days -> Rp80.000/day
              ),
            );
        await tester.pumpAndSettle();

        expect(find.text('Rp1.000.000'), findsWidgets);
        expect(find.text('Rp80.000'), findsOneWidget);

        await tester.tap(find.byTooltip('Sembunyikan saldo'));
        await tester.pumpAndSettle();

        // Visible text hidden
        expect(find.text('Rp1.000.000'), findsNothing);
        expect(find.text('Rp80.000'), findsNothing);
        expect(find.text('••••••'), findsWidgets);

        // Accessibility labels must NOT leak hidden amounts anywhere
        expect(find.bySemanticsLabel(RegExp(r'1\.000\.000')), findsNothing);
        expect(find.bySemanticsLabel(RegExp(r'80\.000')), findsNothing);
        final maskedTexts = tester
            .widgetList<Text>(find.text('••••••'))
            .map((t) => t.semanticsLabel)
            .toList();
        expect(maskedTexts, contains('Saldo disembunyikan'));
        expect(maskedTexts, contains('Pemasukan disembunyikan'));
        expect(maskedTexts, contains('Pengeluaran disembunyikan'));
        expect(maskedTexts, contains('Saldo Dompet Utama disembunyikan'));
        expect(maskedTexts, contains('Batas harian disembunyikan'));
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'Safe-to-Spend card on Beranda reflects read-only repository states (unconfigured, ok, expiredDate, deficit)',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();
      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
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
      final stsRepo = container.read(safeToSpendRepositoryProvider);
      await tester.pumpAndSettle();

      // 1) Unconfigured
      expect(find.text('Belum diatur'), findsOneWidget);

      // 2) Configured OK: (1.000.000 - 160.000) ~/ 10 = 84.000
      final saved1 = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [wallet.id],
          plannedObligations: 100000,
          emergencyReserve: 60000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp84.000'), findsOneWidget);
      expect(find.textContaining('Sisa 10 hari'), findsOneWidget);

      // 3) Expired date (nextIncomeOn == today)
      final saved2 = await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          configId: saved1.id,
          expectedLocalRevision: saved1.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [wallet.id],
          plannedObligations: 100000,
          emergencyReserve: 60000,
          nextIncomeOn: JakartaDate(2026, 11, 24),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tanggal pemasukan tiba'), findsOneWidget);

      // 4) Deficit (obligations > wallet balance)
      await stsRepo.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: ids.newUuid(),
          configId: saved2.id,
          expectedLocalRevision: saved2.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [wallet.id],
          plannedObligations: 1500000,
          emergencyReserve: 0,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dana tersedia minus'), findsOneWidget);
    },
  );
}
