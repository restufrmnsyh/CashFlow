import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/activity/application/activity_controllers.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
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
    'Live Activity renders stable chronological Jakarta date groups, single canonical transfer row with fee, archived references, tombstone exclusion, and real UUID detail navigation',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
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
          initialBalance: 3000000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final oldWallet = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Dompet Arsip',
          type: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.cash,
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
      final oldCat = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Hobi Lama',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.shopping,
          colorKey: ColorKeyValues.red,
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

      // Today (24 Nov): expense + transfer with fee
      final todayTx = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 45000,
          occurredAt: DateTime.utc(2026, 11, 24, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Nasi padang',
        ),
      );
      final todayTransfer = await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: oldWallet.id,
          amount: 150000,
          feeAmount: 2500,
          occurredAt: DateTime.utc(2026, 11, 24, 4, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Kirim arsip',
        ),
      );
      // Yesterday (23 Nov): archived category & wallet expense + tombstoned expense
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: oldWallet.id,
          categoryId: oldCat.id,
          kind: TransactionKindValues.expense,
          amount: 75000,
          occurredAt: DateTime.utc(2026, 11, 23, 6, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 23),
          note: 'Komik lama',
        ),
      );
      final deletedTx = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: foodCat.id,
          kind: TransactionKindValues.expense,
          amount: 99000,
          occurredAt: DateTime.utc(2026, 11, 23, 7, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 23),
          note: 'Harus hilang',
        ),
      );
      // Earlier Sunday (1 Nov): income
      await txRepo.createIncome(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: salaryCat.id,
          kind: TransactionKindValues.income,
          amount: 5000000,
          occurredAt: DateTime.utc(2026, 11, 1, 2, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 1),
          note: 'Gaji pokok',
        ),
      );

      // Tombstone deletedTx & archive oldWallet and oldCat
      await txRepo.deleteTransaction(
        DeleteTransactionCommand(
          operationId: ids.newUuid(),
          transactionId: deletedTx.id,
          expectedLocalRevision: deletedTx.localRevision,
        ),
      );
      await walletRepo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: oldWallet.id,
          expectedLocalRevision: oldWallet.localRevision,
        ),
      );
      await catRepo.archiveCategory(
        ArchiveCategoryCommand(
          operationId: ids.newUuid(),
          categoryId: oldCat.id,
          expectedLocalRevision: oldCat.localRevision,
        ),
      );

      await tab(tester, 3);

      // Exact 4 live canonical rows (tombstoned row excluded, transfer is 1 row)
      expect(find.byType(CanonicalActivityRow), findsNWidgets(4));
      expect(find.text('Harus hilang'), findsNothing);

      // Jakarta date grouping headers
      expect(find.text('Hari ini'), findsOneWidget);
      expect(find.text('24 NOV'), findsOneWidget);
      expect(find.text('Kemarin'), findsOneWidget);
      expect(find.text('23 NOV'), findsOneWidget);
      expect(find.text('Minggu'), findsOneWidget);
      expect(find.text('1 NOV'), findsOneWidget);

      // Chronological order verified via vertical y-positions
      final yToday = tester.getTopLeft(find.text('Nasi padang')).dy;
      final yTransfer = tester.getTopLeft(find.text('Kirim arsip')).dy;
      final yYesterday = tester.getTopLeft(find.text('Komik lama')).dy;
      final yEarlier = tester.getTopLeft(find.text('Gaji pokok')).dy;
      expect(yToday, lessThan(yTransfer));
      expect(yTransfer, lessThan(yYesterday));
      expect(yYesterday, lessThan(yEarlier));

      // Archived historical names preserved on both transfer and expense
      expect(
        find.text('BCA → Dompet Arsip (Diarsipkan) · Biaya Rp2.500'),
        findsOneWidget,
      );
      expect(
        find.text('Dompet Arsip (Diarsipkan) · Hobi Lama (Diarsipkan)'),
        findsOneWidget,
      );

      // Tap expense -> real /transactions/:id
      await tester.tap(find.text('Nasi padang'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transactions/${todayTx.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/activity');

      // Tap transfer -> real /transfers/:id
      await tester.tap(find.text('Kirim arsip'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transfers/${todayTransfer.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/activity');
    },
  );

  testWidgets(
    'Activity search (note/category/wallet), combined filters, reset, and filter+scroll preservation across tab switches and detail round-trips',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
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
          initialBalance: 5000000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final gopay = await walletRepo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'GoPay',
          type: WalletTypeValues.ewallet,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.wallet,
          colorKey: ColorKeyValues.green,
        ),
      );
      final food = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Kuliner',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final transport = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Ojek',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.transport,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final bonus = await catRepo.createCategory(
        CreateCategoryCommand(
          operationId: ids.newUuid(),
          name: 'Bonus',
          kind: CategoryKindValues.income,
          iconKey: CategoryIconKeyValues.briefcase,
          colorKey: ColorKeyValues.green,
        ),
      );

      // October expense
      await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 55000,
          occurredAt: DateTime.utc(2026, 10, 15, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 10, 15),
          note: 'Sate Oktober',
        ),
      );
      // November today expense (search by category name 'Kuliner')
      final todayFood = await txRepo.createExpense(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 40000,
          occurredAt: DateTime.utc(2026, 11, 24, 5, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Bakso siang',
        ),
      );
      // November today transfer (search by destination wallet name 'GoPay')
      await transferRepo.createTransfer(
        CreateTransferCommand(
          operationId: ids.newUuid(),
          sourceWalletId: bca.id,
          destinationWalletId: gopay.id,
          amount: 100000,
          feeAmount: 1000,
          occurredAt: DateTime.utc(2026, 11, 24, 4, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 24),
          note: 'Isi saldo',
        ),
      );
      // Multiple November rows so scroll offset can be tested
      for (var i = 0; i < 8; i++) {
        await txRepo.createExpense(
          CreateTransactionCommand(
            operationId: ids.newUuid(),
            walletId: gopay.id,
            categoryId: transport.id,
            kind: TransactionKindValues.expense,
            amount: 15000 + i * 1000,
            occurredAt: DateTime.utc(
              2026,
              11,
              20 - (i ~/ 2),
              3 + i,
              0,
            ).millisecondsSinceEpoch,
            occurredOn: JakartaDate(2026, 11, 20 - (i ~/ 2)),
            note: 'Perjalanan #$i',
          ),
        );
      }
      await txRepo.createIncome(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: bonus.id,
          kind: TransactionKindValues.income,
          amount: 1000000,
          occurredAt: DateTime.utc(2026, 11, 5, 3, 0).millisecondsSinceEpoch,
          occurredOn: JakartaDate(2026, 11, 5),
          note: 'Bonus proyek',
        ),
      );

      await tab(tester, 3);

      // 1) Scroll preservation across tab switch
      final activityScroll = find.byKey(const PageStorageKey('/activity'));
      await tester.drag(activityScroll, const Offset(0, -240));
      await tester.pumpAndSettle();
      final scrollable = find.descendant(
        of: activityScroll,
        matching: find.byType(Scrollable),
      );
      final savedOffset = tester
          .state<ScrollableState>(scrollable)
          .position
          .pixels;
      expect(savedOffset, greaterThan(0));

      await tab(tester, 0);
      await tab(tester, 3);
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        savedOffset,
      );

      // Scroll back to top to interact with search & filter chips
      await tester.drag(activityScroll, Offset(0, savedOffset + 100));
      await tester.pumpAndSettle();

      // Send editing values through the platform connection one key at a time.
      final field = find.byType(EditableText);
      await tester.showKeyboard(field);
      final focus = tester.widget<EditableText>(field).focusNode;
      final liveQuery = container.read(activityHistoryProvider);
      final db = container.read(requiredOwnerDatabaseProvider);
      final beforeOutbox = await db.select(db.syncOutbox).get();
      for (final text in ['B', 'Ba', 'Bak', 'Baks', 'Bakso', 'Baks', 'Bak']) {
        final editing = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
          composing: TextRange(start: 0, end: text.length),
        );
        tester.testTextInput.updateEditingValue(editing);
        await tester.pump();
        expect(field, findsOneWidget);
        expect(focus.hasFocus, isTrue, reason: 'Focus after typing $text');
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.widget<EditableText>(field).controller.value, editing);
        expect(container.read(activityHistoryProvider), same(liveQuery));
      }
      expect(find.text('Bakso siang'), findsOneWidget);
      expect(await db.select(db.syncOutbox).get(), beforeOutbox);
      await tester.tap(find.byTooltip('Hapus pencarian'));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);

      // 2) Search by category name ('kuliner') matches 2 Kuliner expenses
      await tester.enterText(find.byType(TextFormField), 'kuliner');
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsNWidgets(2));

      // 3) Combine with Date filter 'Hari ini' -> narrows to only Bakso siang!
      await tester.tap(find.text('Tanggal'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hari ini'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsOneWidget);
      expect(find.text('Bakso siang'), findsOneWidget);

      // 4) Open Detail and return -> combined filters survive round-trip!
      await tester.tap(find.text('Bakso siang'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/transactions/${todayFood.id}');
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsOneWidget);
      expect(find.text('Bakso siang'), findsOneWidget);

      // 5) Reset filters -> clears search and date filter
      await tester.tap(find.text('Hapus filter').first);
      await tester.pumpAndSettle();

      // 6) Search by destination wallet name ('gopay') includes BCA->GoPay transfer
      await tester.enterText(find.byType(TextFormField), 'gopay');
      await tester.pumpAndSettle();
      expect(find.text('Isi saldo'), findsOneWidget);

      // 7) Filter Kategori sheet: Jenis = Pemasukan + Kategori = Kuliner -> empty
      await tester.tap(find.text('Hapus filter').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pemasukan'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Kuliner'),
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Terapkan'));
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);

      // Clear from empty state CTA
      await tester.tap(find.text('Hapus filter').last);
      await tester.pumpAndSettle();

      // 8) Filter Period = Bulan lalu (Okt 2026) -> shows only Sate Oktober
      await tester.tap(find.text('Tanggal'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bulan lalu'));
      await tester.pumpAndSettle();
      expect(find.byType(CanonicalActivityRow), findsOneWidget);
      expect(find.text('Sate Oktober'), findsOneWidget);

      await tester.tap(find.text('Hapus filter').first);
      await tester.pumpAndSettle();
      await tester.showKeyboard(field);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Pencarian reaktif',
          selection: TextSelection.collapsed(offset: 17),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await txRepo.createIncome(
        CreateTransactionCommand(
          operationId: ids.newUuid(),
          walletId: bca.id,
          categoryId: bonus.id,
          kind: TransactionKindValues.income,
          amount: 25000,
          occurredAt: fixedClock.nowEpochMs(),
          occurredOn: fixedClock.todayJakarta(),
          note: 'Pencarian reaktif',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsNothing);
      expect(find.byType(CanonicalActivityRow), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(
        (await db.select(db.syncOutbox).get()).length,
        beforeOutbox.length + 1,
      );
      await tab(tester, 0);
      await tab(tester, 3);
      expect(container.read(activityFilterProvider).query, 'Pencarian reaktif');
      expect(find.byType(CanonicalActivityRow), findsOneWidget);

      container
          .read(debugSessionProvider.notifier)
          .setSession(DebugSession.signedOut);
      await tester.pumpAndSettle();
      expect(container.read(activityFilterProvider).query, isEmpty);
      expect(find.text('Pencarian reaktif'), findsNothing);
    },
  );
}
