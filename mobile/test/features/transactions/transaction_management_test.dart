import 'dart:io';

import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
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

  testWidgets(
    'Quick Add creates income and expense atomically, updates wallet balance reactively, and links Wallet Detail to Transaction Detail',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Utama',
              type: WalletTypeValues.bank,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      await container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Gaji',
              kind: CategoryKindValues.income,
              iconKey: CategoryIconKeyValues.briefcase,
              colorKey: ColorKeyValues.green,
            ),
          );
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

      // 1) Create income via Quick Add
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pemasukan'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tambah pemasukan'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, '500.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Dompet Utama'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      // Only income categories appear; expense category must not appear
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Makanan'),
        ),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Gaji'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).last, 'Gaji bonus');
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      // Local-save feedback (never claims cloud sync) & lands on Transaction Detail
      expect(find.text('Transaksi tersimpan di perangkat.'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsNothing);
      expect(find.text('Detail transaksi'), findsOneWidget);
      expect(find.text('+Rp500.000'), findsOneWidget);
      expect(find.text('Gaji bonus'), findsWidgets);
      expect(find.text('Tersimpan di perangkat'), findsOneWidget);
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        600000,
      );

      // Return to home branch
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/home');

      // 2) Create expense via Quick Add
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pengeluaran'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tambah pengeluaran'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, '150.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Dompet Utama'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Gaji'),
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

      await tester.enterText(
        find.byType(TextFormField).last,
        'Belanja mingguan',
      );
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      expect(find.text('−Rp150.000'), findsOneWidget);
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        450000,
      );

      // Verify atomic domain + entity_sync_state + sync_outbox + dependencies
      final db = container.read(requiredOwnerDatabaseProvider);
      final txRows = await db.select(db.transactions).get();
      final txOutbox = (await db.select(db.syncOutbox).get())
          .where((o) => o.entityType == SyncEntityTypeValues.transactions)
          .toList();
      final deps = await db.select(db.outboxDependencies).get();
      expect(txRows, hasLength(2));
      expect(txOutbox, hasLength(2));
      expect(deps.length, greaterThanOrEqualTo(4));

      // 3) Browse saved transaction from Wallet Detail -> Transaction Detail
      router.go('/wallets/${wallet.id}');
      await tester.pumpAndSettle();
      expect(find.text('Rp450.000'), findsOneWidget);
      expect(find.text('Belanja mingguan'), findsOneWidget);
      await tester.tap(find.text('Belanja mingguan'));
      await tester.pumpAndSettle();
      expect(find.text('Detail transaksi'), findsOneWidget);
      expect(find.text('−Rp150.000'), findsOneWidget);
    },
  );

  testWidgets(
    'transaction form rejects invalid amount, overlong note, and date before wallet opened_on',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();

      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Baru',
              type: WalletTypeValues.cash,
              initialBalance: 200000,
              openedOn: JakartaDate(2026, 11, 20),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final category = await container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Transportasi',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.transport,
              colorKey: ColorKeyValues.indigo,
            ),
          );

      container.read(appRouterProvider).push('/transactions/new?kind=expense');
      await tester.pumpAndSettle();

      // Select wallet and category
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(wallet.name),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(category.name),
        ),
      );
      await tester.pumpAndSettle();

      // Invalid amounts
      for (final invalid in ['0', '100.5', '-5000', 'abc', '1000000000001']) {
        await tester.enterText(find.byType(TextFormField).first, invalid);
        await tester.ensureVisible(find.text('Simpan transaksi'));
        await tester.tap(find.text('Simpan transaksi'));
        await tester.pumpAndSettle();
        final db = container.read(requiredOwnerDatabaseProvider);
        expect(await db.select(db.transactions).get(), isEmpty);
      }

      // Valid amount, overlong note (> 500 chars)
      await tester.enterText(find.byType(TextFormField).first, '25.000');
      await tester.enterText(find.byType(TextFormField).last, 'a' * 501);
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('500 karakter'), findsOneWidget);

      // Valid note, date before wallet opened_on (Nov 10 < Nov 20)
      await tester.enterText(find.byType(TextFormField).last, 'Ojek');
      await tester.ensureVisible(find.text('Tanggal & waktu'));
      await tester.tap(find.text('Tanggal & waktu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gunakan tanggal'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('tidak boleh mendahului tanggal pembukaan dompet'),
        findsOneWidget,
      );
      final db = container.read(requiredOwnerDatabaseProvider);
      expect(await db.select(db.transactions).get(), isEmpty);
    },
  );

  testWidgets(
    'archived wallets/categories and transfer_fee are excluded; empty state adds entity without losing draft',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();

      // Seed ONLY archived wallet, archived category, and system transfer_fee
      final archivedWallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Arsip',
              type: WalletTypeValues.cash,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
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
      final archivedCategory = await container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Kategori Arsip',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );
      await container
          .read(categoryRepositoryProvider)
          .archiveCategory(
            ArchiveCategoryCommand(
              operationId: ids.newUuid(),
              categoryId: archivedCategory.id,
              expectedLocalRevision: archivedCategory.localRevision,
            ),
          );
      await container
          .read(categoryRepositoryProvider)
          .provisionTransferFeeCategory(
            ProvisionTransferFeeCategoryCommand(operationId: ids.newUuid()),
          );

      container.read(appRouterProvider).push('/transactions/new?kind=expense');
      await tester.pumpAndSettle();

      // Enter draft fields before navigating to create a wallet
      await tester.enterText(find.byType(TextFormField).first, '75.000');
      await tester.enterText(
        find.byType(TextFormField).last,
        'Draft tetap aman',
      );
      await tester.pump();

      // Category picker must exclude archived category and Biaya transfer
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      expect(find.text('Kategori Arsip'), findsNothing);
      expect(find.text('Biaya transfer'), findsNothing);
      expect(find.text('Belum ada kategori pengeluaran aktif'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup lembar'));
      await tester.pumpAndSettle();

      // Wallet picker excludes archived wallet and offers Tambah dompet
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      expect(find.text('Dompet Arsip'), findsNothing);
      expect(find.text('Belum ada dompet aktif'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Tambah dompet'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tambah dompet'), findsOneWidget);

      // Create wallet and return -> draft preserved & new wallet auto-selected
      await tester.enterText(find.byType(TextFormField).first, 'Dompet Segar');
      await tester.enterText(find.byType(TextFormField).last, '300.000');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      expect(find.text('Tambah pengeluaran'), findsOneWidget);
      expect(find.text('75.000'), findsOneWidget);
      expect(find.text('Draft tetap aman'), findsOneWidget);
      expect(find.text('Dompet Segar'), findsOneWidget);
    },
  );

  testWidgets(
    'negative balance confirmation works on expense create and income delete, and cancel writes nothing',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();

      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Tipis',
              type: WalletTypeValues.cash,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final expenseCat = await container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Belanja',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.shopping,
              colorKey: ColorKeyValues.red,
            ),
          );
      final incomeCat = await container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Bonus',
              kind: CategoryKindValues.income,
              iconKey: CategoryIconKeyValues.income,
              colorKey: ColorKeyValues.green,
            ),
          );

      // Expense Rp180.000 on Rp100.000 wallet -> projected -Rp80.000
      container.read(appRouterProvider).push('/transactions/new?kind=expense');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '180.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Dompet Tipis'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(expenseCat.name),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      expect(find.text('Saldo akan menjadi negatif'), findsOneWidget);
      expect(find.text('−Rp80.000'), findsOneWidget);

      // Cancel first -> zero writes, draft retained
      await tester.tap(find.text('Kembali mengedit'));
      await tester.pumpAndSettle();
      expect(find.text('180.000'), findsOneWidget);
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        100000,
      );

      // Submit again and confirm negative balance
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      // Another posting changes the balance while the first sheet is open.
      await container
          .read(transactionRepositoryProvider)
          .createExpense(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              walletId: wallet.id,
              categoryId: expenseCat.id,
              kind: TransactionKindValues.expense,
              amount: 10000,
              occurredAt: fixedClock.nowEpochMs(),
            ),
          );
      final consentDb = container.read(requiredOwnerDatabaseProvider);
      final beforeStaleTap = await consentDb.select(consentDb.syncOutbox).get();
      await tester.tap(find.text('Setujui saldo negatif'));
      await tester.pumpAndSettle();
      expect(find.text('−Rp90.000'), findsOneWidget);
      expect(
        await consentDb.select(consentDb.syncOutbox).get(),
        beforeStaleTap,
      );
      await tester.tap(find.text('Setujui saldo negatif'));
      await tester.pumpAndSettle();

      expect(find.text('Transaksi tersimpan di perangkat.'), findsOneWidget);
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        -90000,
      );

      // Add Rp200.000 income, then test reversal at the new balance.
      final income = await container
          .read(transactionRepositoryProvider)
          .createIncome(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              walletId: wallet.id,
              categoryId: incomeCat.id,
              kind: TransactionKindValues.income,
              amount: 200000,
              occurredAt: fixedClock.nowEpochMs(),
              occurredOn: fixedClock.todayJakarta(),
              note: 'Bonus proyek',
            ),
          );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        110000,
      );

      container.read(appRouterProvider).push('/transactions/${income.id}');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hapus transaksi'));
      await tester.tap(find.text('Hapus transaksi'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus transaksi ini?'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hapus transaksi'),
        ),
      );
      await tester.pumpAndSettle();

      // Second modal: negative balance confirmation for income reversal
      expect(find.text('Saldo akan menjadi negatif'), findsOneWidget);
      expect(find.text('−Rp90.000'), findsOneWidget);
      await tester.tap(find.text('Tetap hapus'));
      await tester.pumpAndSettle();

      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        -90000,
      );
      // Verify tombstone in DB (never hard deleted)
      final db = container.read(requiredOwnerDatabaseProvider);
      final rawRows = await db.select(db.transactions).get();
      final deletedRow = rawRows.singleWhere((r) => r.id == income.id);
      expect(deletedRow.deletedAt, isNotNull);
    },
  );

  testWidgets(
    'edit transaction reverses old amount/wallet, retains archived references, and handles stale revision + tombstone delete',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final walletA = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Bank A',
              type: WalletTypeValues.bank,
              initialBalance: 500000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final walletB = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Tunai B',
              type: WalletTypeValues.cash,
              initialBalance: 300000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );
      final cat = await container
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
      final tx = await container
          .read(transactionRepositoryProvider)
          .createExpense(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              walletId: walletA.id,
              categoryId: cat.id,
              kind: TransactionKindValues.expense,
              amount: 100000,
              occurredAt: fixedClock.nowEpochMs(),
              occurredOn: fixedClock.todayJakarta(),
              note: 'Makan malam',
            ),
          );

      // Invalid/fixture transaction UUID renders neutral unavailable view
      router.push('/transactions/lunch');
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      expect(find.textContaining('lunch'), findsNothing);

      // Open real edit form and verify prefilled values
      router.push('/transactions/${tx.id}');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit transaksi'));
      await tester.tap(find.text('Edit transaksi'));
      await tester.pumpAndSettle();

      expect(find.text('Edit transaksi'), findsOneWidget);
      expect(find.text('100.000'), findsOneWidget);
      expect(find.text('Bank A'), findsOneWidget);
      expect(find.text('Makan malam'), findsOneWidget);

      // Change amount to 150.000 and switch wallet from Bank A to Tunai B
      await tester.enterText(find.byType(TextFormField).first, '150.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Tunai B'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      expect(
        find.text('Perubahan transaksi tersimpan di perangkat.'),
        findsOneWidget,
      );
      // Bank A restored to 500.000; Tunai B debited to 150.000!
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(walletA.id),
        500000,
      );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(walletB.id),
        150000,
      );

      // Archive Tunai B & Makanan -> historical references preserved on detail & edit
      await container
          .read(walletRepositoryProvider)
          .archiveWallet(
            ArchiveWalletCommand(
              operationId: ids.newUuid(),
              walletId: walletB.id,
              expectedLocalRevision: walletB.localRevision,
            ),
          );
      await container
          .read(categoryRepositoryProvider)
          .archiveCategory(
            ArchiveCategoryCommand(
              operationId: ids.newUuid(),
              categoryId: cat.id,
              expectedLocalRevision: cat.localRevision,
            ),
          );
      await tester.pumpAndSettle();
      expect(find.text('Tunai B (Diarsipkan)'), findsOneWidget);
      expect(find.text('Makanan (Diarsipkan)'), findsOneWidget);

      // Test stale revision during edit
      await tester.ensureVisible(find.text('Edit transaksi'));
      await tester.tap(find.text('Edit transaksi'));
      await tester.pumpAndSettle();
      final currentTx = await container
          .read(transactionRepositoryProvider)
          .getTransaction(tx.id);
      await container
          .read(transactionRepositoryProvider)
          .updateTransaction(
            UpdateTransactionCommand(
              operationId: ids.newUuid(),
              transactionId: tx.id,
              expectedLocalRevision: currentTx!.localRevision,
              walletId: currentTx.walletId,
              categoryId: currentTx.categoryId,
              kind: currentTx.kind,
              amount: currentTx.amount,
              occurredAt: currentTx.occurredAt,
              occurredOn: currentTx.occurredOn,
              note: 'Catatan terbaru eksternal',
            ),
          );

      await tester.enterText(find.byType(TextFormField).last, 'Catatan basi');
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      expect(find.text('Muat ulang data'), findsOneWidget);
      expect(find.text('Catatan basi'), findsOneWidget); // Draft retained
      expect(
        (await container
                .read(transactionRepositoryProvider)
                .getTransaction(tx.id))!
            .note,
        'Catatan terbaru eksternal',
      );

      await tester.ensureVisible(find.text('Muat ulang data'));
      await tester.tap(find.text('Muat ulang data'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan terbaru eksternal'), findsOneWidget);

      // Pop back to detail and perform tombstone delete (with cancel test first)
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hapus transaksi'));
      await tester.tap(find.text('Hapus transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Batal'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(walletB.id),
        150000,
      );

      await tester.ensureVisible(find.text('Hapus transaksi'));
      await tester.tap(find.text('Hapus transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hapus transaksi'),
        ),
      );
      await tester.pumpAndSettle();

      // Tunai B restored back to Rp300.000!
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(walletB.id),
        300000,
      );
      // Revisiting tombstoned transaction shows neutral unavailable view
      router.push('/transactions/${tx.id}');
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
    },
  );

  testWidgets(
    'transaction and updated wallet balance survive closing and reopening file-backed SQLite database',
    (tester) async {
      viewport(tester, 390);
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cashflow_m3b_persist_'),
      );
      addTearDown(() async {
        await tester.runAsync(() async {
          if (tempDir != null && await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      });

      final factory = FileOwnerDatabaseFactory(tempDir!);
      final ids = const UuidV4Generator();

      // Session 1: seed wallet & category, create transaction through UI
      final container1 = await pumpCashFlow(
        tester,
        databaseFactory: factory,
        clock: fixedClock,
      );
      final seeded = await tester.runAsync(() async {
        final w = await container1
            .read(walletRepositoryProvider)
            .createWallet(
              CreateWalletCommand(
                operationId: ids.newUuid(),
                name: 'Dompet Persisten',
                type: WalletTypeValues.bank,
                initialBalance: 1000000,
                openedOn: JakartaDate(2026, 11, 1),
                iconKey: WalletIconKeyValues.bank,
                colorKey: ColorKeyValues.indigo,
              ),
            );
        final c = await container1
            .read(categoryRepositoryProvider)
            .createCategory(
              CreateCategoryCommand(
                operationId: ids.newUuid(),
                name: 'Konsumsi',
                kind: CategoryKindValues.expense,
                iconKey: CategoryIconKeyValues.food,
                colorKey: ColorKeyValues.amber,
              ),
            );
        return (wallet: w, category: c);
      });

      container1.read(appRouterProvider).push('/transactions/new?kind=expense');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '225.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(seeded!.wallet.name),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(seeded.category.name),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, 'Makan tim');

      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pump();

      String? createdId;
      await tester.runAsync(() async {
        final db = container1.read(requiredOwnerDatabaseProvider);
        for (var i = 0; i < 40; i++) {
          final rows = await db.select(db.transactions).get();
          if (rows.isNotEmpty) {
            createdId = rows.single.id;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      expect(createdId, isNotNull);
      await tester.pumpAndSettle();

      // Close Session 1 cleanly
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        await container1.read(requiredOwnerDatabaseProvider).close();
      });

      // Session 2: reopen fresh container against same directory
      final container2 = await pumpCashFlow(
        tester,
        databaseFactory: factory,
        clock: fixedClock,
      );
      final persistedState = await tester.runAsync(() async {
        final balance = await container2
            .read(walletRepositoryProvider)
            .getWalletBalance(seeded.wallet.id);
        final tx = await container2
            .read(transactionRepositoryProvider)
            .getTransaction(createdId!);
        final pending = await container2
            .read(financialQueryServiceProvider)
            .getPendingSyncCount();
        return (balance: balance, tx: tx, pending: pending);
      });
      expect(persistedState!.balance, 775000);
      expect(persistedState.tx!.note, 'Makan tim');
      expect(persistedState.pending, 3); // wallet + category + transaction

      container2.read(appRouterProvider).push('/transactions/$createdId');
      await tester.pumpAndSettle();
      expect(find.text('−Rp225.000'), findsOneWidget);
      expect(find.text('Makan tim'), findsWidgets);
    },
  );
}
