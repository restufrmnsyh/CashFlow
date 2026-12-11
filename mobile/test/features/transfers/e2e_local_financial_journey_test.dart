import 'dart:io';

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    'End-to-end offline local financial journey: wallets -> categories -> income -> expense -> transfer with fee -> exact reconciliation -> SQLite reopen persistence',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);

      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cashflow_m3c_e2e_'),
      );
      addTearDown(() async {
        await tester.runAsync(() async {
          if (tempDir != null && tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });
      });

      final fileFactory = FileOwnerDatabaseFactory(tempDir!);
      final container1 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(fileFactory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );

      // Warm up file-backed SQLite database on real I/O before pumping UI.
      await tester.runAsync(
        () => container1.read(walletRepositoryProvider).watchWallets().first,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container1,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container1.read(appRouterProvider);

      // 1) Create two wallets via real UI: BCA (Rp1.000.000) and DANA (Rp500.000)
      router.push('/wallets/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'BCA');
      await tester.enterText(find.byType(TextFormField).at(1), '1.000.000');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      router.push('/wallets/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'DANA');
      await tester.enterText(find.byType(TextFormField).at(1), '500.000');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      // 2) Create income category (Gaji) and expense category (Makanan) via real UI
      router.push('/categories/new?kind=income');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Gaji');
      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      router.push('/categories/new?kind=expense');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Makanan');
      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      // 3) Record income via Quick Add (+Rp6.500.000 into BCA / Gaji)
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pemasukan'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '6.500.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Gaji'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Detail transaksi'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // 4) Record expense via Quick Add (-Rp350.000 from BCA / Makanan)
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pengeluaran'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '350.000');
      await tester.tap(find.text('Dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('BCA'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Makanan'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Detail transaksi'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // 5) Record transfer with fee via Quick Add (Rp200.000 + Rp2.500 fee, BCA -> DANA)
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Transfer'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '200.000');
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
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Top up bulanan',
      );
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Detail transfer'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // 6) Verify AccountScreen displays durable pending outbox count honestly
      await tester.tap(find.byKey(const ValueKey('nav-4')));
      await tester.pumpAndSettle();
      // 2 wallets + 2 categories + 2 transactions + 1 auto transfer_fee + 1 transfer = 8
      expect(find.textContaining('8 tertunda'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsNothing);

      // 7) Close widget tree & SQLite handle completely
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        final db = container1.read(ownerDatabaseProvider);
        container1.dispose();
        if (db != null) await db.close();
      });
      await tester.pump(Duration.zero);

      // 8) Reopen fresh ProviderContainer against the same file-backed SQLite DB
      final container2 = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(fileFactory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      addTearDown(() async {
        await tester.runAsync(() async {
          final db = container2.read(ownerDatabaseProvider);
          container2.dispose();
          if (db != null) await db.close();
        });
      });

      await tester.runAsync(() async {
        final wallets = await container2
            .read(walletRepositoryProvider)
            .watchWallets()
            .first;
        final categories = await container2
            .read(categoryRepositoryProvider)
            .watchCategories(includeArchived: true)
            .first;
        final transactions = await container2
            .read(transactionRepositoryProvider)
            .watchTransactions()
            .first;
        final transfers = await container2
            .read(transferRepositoryProvider)
            .watchTransfers()
            .first;
        final queries = container2.read(financialQueryServiceProvider);

        expect(wallets, hasLength(2));
        final bca = wallets.firstWhere((w) => w.name == 'BCA');
        final dana = wallets.firstWhere((w) => w.name == 'DANA');

        // Exact integer IDR balances after restart
        expect(
          await container2
              .read(walletRepositoryProvider)
              .getWalletBalance(bca.id),
          6947500, // 1.000.000 + 6.500.000 - 350.000 - 200.000 - 2.500
        );
        expect(
          await container2
              .read(walletRepositoryProvider)
              .getWalletBalance(dana.id),
          700000, // 500.000 + 200.000
        );
        expect(await queries.getTotalBalance(), 7647500);

        // Exact monthly financial summaries: principal excluded, fee counted ONCE
        expect(await queries.getMonthlyIncome(nov2026), 6500000);
        expect(await queries.getMonthlyExpense(nov2026), 352500);
        expect(await queries.getMonthlyTransferFeeExpense(nov2026), 2500);

        // Canonical record invariants
        expect(transactions, hasLength(2));
        expect(transfers, hasLength(1));
        expect(transfers.first.amount, 200000);
        expect(transfers.first.feeAmount, 2500);
        expect(transfers.first.note, 'Top up bulanan');
        expect(
          categories
              .where((c) => c.systemKey == CategorySystemKeyValues.transferFee)
              .length,
          1,
        );
        final activities = await queries.watchActivityHistory().first;
        expect(activities, hasLength(3));
        expect(activities.where((a) => a.eventKind == 'transfer').length, 1);

        // Durable pending outbox survived restart
        expect(await queries.watchPendingSyncCount().first, 8);
      });
    },
  );
}
