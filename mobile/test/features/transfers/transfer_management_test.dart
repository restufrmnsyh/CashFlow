import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show viewport;
import '../../test_support.dart';

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 2026-11-24 12:30 WIB
  );
  final nov2026 = MonthPeriod(2026, 11);

  testWidgets(
    'Quick Add Transfer without fee commits atomically, keeps total and income/expense invariant, and Back from detail returns to branch without reopening review/form',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final bca = await container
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
      final dana = await container
          .read(walletRepositoryProvider)
          .createWallet(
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

      // Open Quick Add from /home -> Transfer
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Transfer'),
        ),
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');
      expect(find.text('Transfer antardompet'), findsOneWidget);

      // Fill principal only (fee empty = 0)
      await tester.enterText(find.byType(TextFormField).at(0), '250.000');

      await tester.tap(find.text('Dari dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ke dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('DANA'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(2), 'Isi saldo');
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();

      // Now on Review screen: ZERO DB writes must have occurred yet
      expect(router.state.uri.path, '/transfers/review');
      expect(find.text('Konfirmasi transfer'), findsWidgets);
      expect(find.text('Rp250.000'), findsWidgets);
      expect(find.text('Rp0'), findsOneWidget);
      expect(find.text('Rp750.000'), findsOneWidget); // projected source after
      expect(find.text('Isi saldo'), findsOneWidget);
      expect(
        await container.read(transferRepositoryProvider).watchTransfers().first,
        isEmpty,
      );
      expect(
        await container.read(walletRepositoryProvider).getWalletBalance(bca.id),
        1000000,
      );

      // Confirm transfer
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pumpAndSettle();

      // Lands on Detail screen with honest local-save confirmation and no edit/delete
      expect(router.state.uri.path, startsWith('/transfers/'));
      expect(router.state.uri.path, isNot('/transfers/review'));
      expect(router.state.uri.path, isNot('/transfers/new'));
      expect(find.text('Detail transfer'), findsOneWidget);
      expect(find.text('Transfer tersimpan'), findsOneWidget);
      expect(find.text('Transfer tersimpan di perangkat.'), findsOneWidget);
      expect(find.text('Tersimpan di perangkat'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsNothing);
      expect(find.text('Ubah'), findsNothing);
      expect(find.text('Hapus'), findsNothing);

      // Verify exact financial accounting invariants
      final queries = container.read(financialQueryServiceProvider);
      expect(
        await container.read(walletRepositoryProvider).getWalletBalance(bca.id),
        750000,
      );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(dana.id),
        750000,
      );
      expect(await queries.getTotalBalance(), 1500000);
      expect(await queries.getMonthlyIncome(nov2026), 0);
      expect(await queries.getMonthlyExpense(nov2026), 0);
      expect(await queries.getMonthlyTransferFeeExpense(nov2026), 0);

      final transfers = await container
          .read(transferRepositoryProvider)
          .watchTransfers()
          .first;
      expect(transfers, hasLength(1));
      expect(transfers.first.feeAmount, 0);
      expect(
        await container
            .read(transactionRepositoryProvider)
            .watchTransactions()
            .first,
        isEmpty,
      );
      // No transfer_fee category provisioned when fee == 0
      final categories = await container
          .read(categoryRepositoryProvider)
          .watchCategories(includeArchived: true)
          .first;
      expect(categories, isEmpty);

      // Back from Transfer Detail returns straight to /home (never reopens review/form)
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/home');
    },
  );

  testWidgets(
    'Transfer with fee counts fee once as expense, reuses transfer_fee idempotently, links both Wallet Details to canonical Transfer Detail, preserves archived labels, and updates AccountScreen pending count',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final bca = await container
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
      final dana = await container
          .read(walletRepositoryProvider)
          .createWallet(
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

      Future<void> submitTransferViaUi({
        required String principal,
        required String fee,
        required String note,
      }) async {
        router.push('/transfers/new');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).at(0), principal);
        await tester.tap(find.text('Dari dompet'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('BCA'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ke dompet'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('DANA'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).at(1), fee);
        await tester.enterText(find.byType(TextFormField).at(2), note);
        await tester.ensureVisible(find.text('Lanjutkan'));
        await tester.tap(find.text('Lanjutkan'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
        );
        await tester.tap(
          find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
        );
        await tester.pumpAndSettle();
      }

      // Transfer #1: 200.000 + fee 2.500
      await submitTransferViaUi(
        principal: '200.000',
        fee: '2.500',
        note: 'Top up pertama',
      );
      expect(find.text('Rp202.500'), findsOneWidget); // total outflow
      expect(find.text('Rp2.500'), findsOneWidget);

      final queries = container.read(financialQueryServiceProvider);
      expect(
        await container.read(walletRepositoryProvider).getWalletBalance(bca.id),
        797500,
      );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(dana.id),
        700000,
      );
      expect(await queries.getTotalBalance(), 1497500);
      expect(await queries.getMonthlyIncome(nov2026), 0);
      expect(await queries.getMonthlyExpense(nov2026), 2500);
      expect(await queries.getMonthlyTransferFeeExpense(nov2026), 2500);

      // Return to /home and submit Transfer #2 with fee 1.500
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await submitTransferViaUi(
        principal: '100.000',
        fee: '1.500',
        note: 'Top up kedua',
      );

      // Verify transfer_fee category provisioned ONLY ONCE and reused idempotently
      final categories = await container
          .read(categoryRepositoryProvider)
          .watchCategories(includeArchived: true)
          .first;
      expect(
        categories
            .where((c) => c.systemKey == CategorySystemKeyValues.transferFee)
            .length,
        1,
      );
      expect(await queries.getMonthlyIncome(nov2026), 0);
      expect(await queries.getMonthlyExpense(nov2026), 4000);
      expect(await queries.getMonthlyTransferFeeExpense(nov2026), 4000);
      expect(await queries.getTotalBalance(), 1496000);
      expect(
        await container
            .read(transactionRepositoryProvider)
            .watchTransactions()
            .first,
        isEmpty,
      );

      final transfers = await container
          .read(transferRepositoryProvider)
          .watchTransfers()
          .first;
      expect(transfers, hasLength(2));
      final firstTransfer = transfers.firstWhere(
        (t) => t.note == 'Top up pertama',
      );

      // Return to /home, open source Wallet Detail (BCA) and tap first transfer
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      router.push('/wallets/${bca.id}');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Top up pertama'));
      await tester.tap(find.text('Top up pertama'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/${firstTransfer.id}');
      expect(find.text('Detail transfer'), findsOneWidget);

      // Go back, open destination Wallet Detail (DANA) and tap same canonical transfer
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      router.push('/wallets/${dana.id}');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Top up pertama'));
      await tester.tap(find.text('Top up pertama'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/${firstTransfer.id}');

      // Archive DANA -> Transfer Detail preserves historical archived wallet label
      final currentDana = (await container
          .read(walletRepositoryProvider)
          .getWallet(dana.id))!;
      await container
          .read(walletRepositoryProvider)
          .archiveWallet(
            ArchiveWalletCommand(
              operationId: ids.newUuid(),
              walletId: dana.id,
              expectedLocalRevision: currentDana.localRevision,
            ),
          );
      await tester.pumpAndSettle();
      expect(find.text('DANA (Diarsipkan)'), findsOneWidget);

      // Navigate to AccountScreen -> durable pending outbox count is displayed honestly
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-4')));
      await tester.pumpAndSettle();
      final pendingCount = await queries.getPendingSyncCount();
      expect(pendingCount, greaterThanOrEqualTo(6));
      expect(find.textContaining('$pendingCount tertunda'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsNothing);
    },
  );

  testWidgets(
    'Transfer form enforces < 2 wallets CTA draft preservation, excludes archived wallets, rejects same-wallet/invalid inputs, swaps wallets, preserves draft back from review, and guards direct review route',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final bca = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'BCA',
              type: WalletTypeValues.bank,
              initialBalance: 800000,
              openedOn: JakartaDate(2026, 11, 20),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final archivedWallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Lama',
              type: WalletTypeValues.cash,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.amber,
            ),
          );
      await container
          .read(walletRepositoryProvider)
          .archiveWallet(
            ArchiveWalletCommand(
              operationId: ids.newUuid(),
              walletId: archivedWallet.id,
              expectedLocalRevision: archivedWallet.localRevision,
            ),
          );

      router.push('/transfers/new');
      await tester.pumpAndSettle();

      // Only 1 active wallet -> inline guidance + Tambah dompet CTA
      expect(find.textContaining('minimal dua dompet aktif'), findsOneWidget);
      expect(find.text('Tambah dompet'), findsOneWidget);

      // Type draft values before creating second wallet
      await tester.enterText(find.byType(TextFormField).at(0), '150.000');
      await tester.enterText(find.byType(TextFormField).at(1), '2.500');
      await tester.enterText(find.byType(TextFormField).at(2), 'Pindah dana');

      // Archived wallet must not appear in picker; select BCA as Dari dompet
      await tester.tap(find.text('Dari dompet'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Dompet Lama'),
        ),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pumpAndSettle();

      // Choosing same wallet as Ke dompet shows clear Indonesian validation error
      await tester.tap(find.text('Ke dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Dompet asal dan tujuan tidak boleh sama.'),
        findsOneWidget,
      );

      // Add second wallet via inline CTA -> returns preserving typed draft
      await tester.tap(find.text('Tambah dompet'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/new');
      await tester.enterText(find.byType(TextFormField).first, 'GoPay');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/transfers/new');
      expect(find.text('150.000'), findsOneWidget);
      expect(find.text('2.500'), findsOneWidget);
      expect(find.text('Pindah dana'), findsOneWidget);
      expect(find.text('GoPay'), findsOneWidget);

      // Swap source & destination works cleanly
      await tester.tap(find.text('Tukar dompet asal dan tujuan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tukar dompet asal dan tujuan'));
      await tester.pumpAndSettle();

      // Reject decimal, zero, negative principal and overlong note
      await tester.enterText(find.byType(TextFormField).at(0), '12.500,5');
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');

      await tester.enterText(find.byType(TextFormField).at(0), '0');
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');

      await tester.enterText(find.byType(TextFormField).at(0), '-100');
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');

      await tester.enterText(find.byType(TextFormField).at(0), '150.000');
      await tester.enterText(find.byType(TextFormField).at(1), '10,5');
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');

      await tester.enterText(find.byType(TextFormField).at(1), '2.500');
      await tester.enterText(find.byType(TextFormField).at(2), 'a' * 501);
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan maksimal 500 karakter.'), findsOneWidget);
      expect(router.state.uri.path, '/transfers/new');

      // Date before wallet opened_on (BCA opened 2026-11-20; pick day 10)
      await tester.enterText(find.byType(TextFormField).at(2), 'Pindah dana');
      await tester.ensureVisible(find.text('Tanggal & waktu'));
      await tester.tap(find.text('Tanggal & waktu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gunakan tanggal'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Tanggal transfer tidak boleh mendahului tanggal pembukaan dompet.',
        ),
        findsOneWidget,
      );
      expect(router.state.uri.path, '/transfers/new');

      // Fix date back to 24 and proceed to Review -> Back preserves draft
      await tester.ensureVisible(find.text('Tanggal & waktu'));
      await tester.tap(find.text('Tanggal & waktu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('24'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gunakan tanggal'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/review');

      await tester.ensureVisible(find.text('Kembali ubah'));
      await tester.tap(find.text('Kembali ubah'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');
      expect(find.text('150.000'), findsOneWidget);
      expect(find.text('2.500'), findsOneWidget);
      expect(find.text('Pindah dana'), findsOneWidget);
      expect(
        await container.read(walletRepositoryProvider).getWalletBalance(bca.id),
        800000,
      );

      // Direct navigation to /transfers/review without TransferDraft shows safe empty state
      router.push('/transfers/review');
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan transfer tidak tersedia'), findsOneWidget);
      await tester.tap(find.text('Kembali').last);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/new');
    },
  );

  testWidgets(
    'Negative balance confirmation cancels cleanly without writing transfer or transfer_fee category, and commits atomically on explicit approval',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final bca = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'BCA',
              type: WalletTypeValues.bank,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final dana = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'DANA',
              type: WalletTypeValues.ewallet,
              initialBalance: 0,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.wallet,
              colorKey: ColorKeyValues.green,
            ),
          );

      final db = container.read(requiredOwnerDatabaseProvider);
      final outboxBefore = await db.select(db.syncOutbox).get();

      router.push('/transfers/new');
      await tester.pumpAndSettle();

      // Principal 99.000 + fee 2.500 = 101.500 > 100.000 -> projected -1.500
      await tester.enterText(find.byType(TextFormField).at(0), '99.000');
      await tester.tap(find.text('Dari dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ke dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('DANA'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(1), '2.500');
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();

      expect(find.text('−Rp1.500'), findsOneWidget);

      // Attempt confirm -> negative balance confirmation modal opens
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saldo akan menjadi negatif'), findsOneWidget);
      expect(find.text('−Rp1.500'), findsWidgets);

      // Cancel -> ZERO transfers, ZERO transfer_fee categories, ZERO new outbox rows
      await tester.tap(find.text('Kembali mengedit'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/review');
      expect(
        await container.read(transferRepositoryProvider).watchTransfers().first,
        isEmpty,
      );
      expect(
        await container
            .read(categoryRepositoryProvider)
            .watchCategories(includeArchived: true)
            .first,
        isEmpty,
      );
      expect(
        (await db.select(db.syncOutbox).get()).length,
        outboxBefore.length,
      );
      expect(
        await container.read(walletRepositoryProvider).getWalletBalance(bca.id),
        100000,
      );

      // A wallet correction while the sheet is open invalidates the first tap.
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saldo akan menjadi negatif'), findsOneWidget);
      await container
          .read(walletRepositoryProvider)
          .updateWallet(
            UpdateWalletCommand(
              operationId: ids.newUuid(),
              walletId: bca.id,
              expectedLocalRevision: bca.localRevision,
              name: bca.name,
              type: bca.type,
              initialBalance: 90000,
              openedOn: bca.openedOn,
              iconKey: bca.iconKey,
              colorKey: bca.colorKey,
              initialBalanceChangeConfirmed: true,
            ),
          );
      final beforeStaleTap = await db.select(db.syncOutbox).get();
      await tester.tap(find.text('Setujui saldo negatif'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('−Rp11.500')),
        findsOneWidget,
      );
      expect(await db.select(db.syncOutbox).get(), beforeStaleTap);
      expect(await db.select(db.transfers).get(), isEmpty);
      expect(await db.select(db.categories).get(), isEmpty);
      await tester.tap(find.text('Setujui saldo negatif'));
      await tester.pumpAndSettle();

      expect(router.state.uri.path, startsWith('/transfers/'));
      expect(find.text('Transfer tersimpan di perangkat.'), findsOneWidget);
      expect(
        await container.read(walletRepositoryProvider).getWalletBalance(bca.id),
        -11500,
      );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(dana.id),
        99000,
      );
      expect(
        await container.read(financialQueryServiceProvider).getTotalBalance(),
        87500,
      );
      expect(
        await container
            .read(financialQueryServiceProvider)
            .getMonthlyExpense(nov2026),
        2500,
      );
    },
  );
}
