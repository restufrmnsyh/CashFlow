import 'dart:convert';
import 'dart:io';

import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/overlays.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show viewport;
import '../../test_support.dart';

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 3, 0), // 2026-11-24 10:00 WIB
  );

  testWidgets(
    'wallet list starts genuinely empty with zero fake records and creates a wallet atomically',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);

      router.push('/wallets');
      await tester.pumpAndSettle();

      expect(find.text('Dompet saya'), findsOneWidget);
      expect(find.text('Rp0'), findsOneWidget);
      expect(find.text('0 dompet aktif'), findsOneWidget);
      expect(find.text('Belum ada dompet'), findsOneWidget);
      expect(find.text('BCA'), findsNothing);
      expect(find.text('DANA'), findsNothing);

      // Navigate to create wallet form
      await tester.tap(find.text('Tambah dompet'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/new');
      expect(find.text('Tambah dompet'), findsOneWidget);

      // Fill form: name, type, icon, color, opening balance
      await tester.enterText(
        find.byType(TextFormField).first,
        'Rekening Utama',
      );
      await tester.tap(find.text('Jenis dompet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rekening bank'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ikon'));
      await tester.pumpAndSettle();
      // Wallet icon picker must contain only wallet icons (never category icons)
      final iconSheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: iconSheet, matching: find.text('Dompet')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: iconSheet, matching: find.text('Kartu')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: iconSheet, matching: find.text('Tunai')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: iconSheet, matching: find.text('Peralatan makan')),
        findsNothing,
      );
      await tester.tap(
        find.descendant(of: iconSheet, matching: find.text('Kartu')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Warna'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hijau'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).last, '1.250.000');
      await tester.pump();

      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      // Honest local-save feedback (never claims cloud sync)
      expect(find.text('Dompet tersimpan di perangkat.'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsNothing);

      // Reactive list & total balance updated
      expect(router.state.uri.path, '/wallets');
      expect(find.text('Rekening Utama'), findsOneWidget);
      expect(find.text('Rekening bank'), findsOneWidget);
      expect(find.text('Rp1.250.000'), findsNWidgets(2)); // Hero + card
      expect(find.text('1 dompet aktif'), findsOneWidget);

      // Verify atomic domain + sync_state + sync_outbox rows in Drift
      final db = container.read(requiredOwnerDatabaseProvider);
      final wallets = await db.select(db.wallets).get();
      final outbox = await db.select(db.syncOutbox).get();
      final syncState = await db.select(db.entitySyncState).get();
      expect(wallets, hasLength(1));
      expect(wallets.single.name, 'Rekening Utama');
      expect(wallets.single.type, WalletTypeValues.bank);
      expect(wallets.single.iconKey, WalletIconKeyValues.bank);
      expect(wallets.single.colorKey, ColorKeyValues.green);
      expect(wallets.single.initialBalance, 1250000);
      expect(outbox, hasLength(1));
      expect(outbox.single.entityType, SyncEntityTypeValues.wallets);
      expect(outbox.single.action, OutboxActionValues.create);
      expect(syncState, hasLength(1));
      expect(syncState.single.localRevision, 1);

      // The app feedback stays reachable in native semantics above a pushed route.
      final semantics = tester.ensureSemantics();
      try {
        await tester.pump();
        expect(
          find.bySemanticsLabel('Dompet tersimpan di perangkat.'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Tutup'), findsOneWidget);
      } finally {
        semantics.dispose();
      }

      // This tap must reach the bottom CTA while save feedback is still visible.
      final add = find.text('Tambah dompet');
      expect(add.hitTestable(), findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/new');
      expect(find.text('Dompet tersimpan di perangkat.'), findsOneWidget);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Dompet tersimpan di perangkat.'), findsNothing);
      expect(await db.select(db.syncOutbox).get(), outbox);
    },
  );

  testWidgets(
    'wallet form rejects invalid opening balance inputs and allows empty as Rp0',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      container.read(appRouterProvider).push('/wallets/new');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'Dompet Uji');

      for (final invalid in [
        '100.5',
        '100,50',
        '-5000',
        'abc',
        '1000000000001',
      ]) {
        await tester.enterText(find.byType(TextFormField).last, invalid);
        await tester.ensureVisible(find.text('Simpan dompet'));
        await tester.tap(find.text('Simpan dompet'));
        await tester.pumpAndSettle();
        final db = container.read(requiredOwnerDatabaseProvider);
        expect(await db.select(db.wallets).get(), isEmpty);
      }

      // Empty opening balance is valid and persists as Rp0
      await tester.enterText(find.byType(TextFormField).last, '');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      final db = container.read(requiredOwnerDatabaseProvider);
      final wallets = await db.select(db.wallets).get();
      expect(wallets, hasLength(1));
      expect(wallets.single.initialBalance, 0);
    },
  );

  testWidgets(
    'wallet detail displays real derived balance, empty then real history, and neutral unavailable for invalid IDs',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      // Invalid fixture ID must never display fake data
      router.push('/wallets/bca');
      await tester.pumpAndSettle();
      expect(find.text('Dompet tidak ditemukan'), findsOneWidget);
      expect(find.textContaining('bca'), findsNothing);

      // Missing canonical UUID shows neutral unavailable view
      router.push('/wallets/11111111-1111-4111-8111-111111111111');
      await tester.pumpAndSettle();
      expect(find.text('Dompet tidak ditemukan'), findsOneWidget);

      // Create real wallet and inspect detail
      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Harian',
              type: WalletTypeValues.cash,
              initialBalance: 500000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );

      router.push('/wallets/${wallet.id}');
      await tester.pumpAndSettle();

      expect(find.text('Detail dompet'), findsOneWidget);
      expect(find.text('Dompet Harian'), findsOneWidget);
      expect(find.text('Rp500.000'), findsNWidgets(2)); // Current + opening
      expect(find.text('Belum ada riwayat transaksi'), findsOneWidget);

      // Record a real expense transaction and verify reactive update on detail
      final food = await container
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
      await container
          .read(transactionRepositoryProvider)
          .createTransaction(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              kind: TransactionKindValues.expense,
              walletId: wallet.id,
              categoryId: food.id,
              amount: 35000,
              occurredOn: JakartaDate(2026, 11, 24),
              occurredAt: fixedClock.nowEpochMs(),
              note: 'Makan siang',
            ),
          );
      await tester.pumpAndSettle();

      expect(find.text('Rp465.000'), findsOneWidget);
      expect(find.text('Makan siang'), findsOneWidget);
      expect(find.text('−Rp35.000'), findsOneWidget);
    },
  );

  testWidgets(
    'editing wallet pre-populates record, requires opening-balance & negative-balance confirmations, and handles stale revision',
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
              name: 'Dompet Kerja',
              type: WalletTypeValues.ewallet,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.wallet,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final cat = await container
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
      // Spend Rp80.000 -> current balance is Rp20.000
      await container
          .read(transactionRepositoryProvider)
          .createTransaction(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              kind: TransactionKindValues.expense,
              walletId: wallet.id,
              categoryId: cat.id,
              amount: 80000,
              occurredOn: JakartaDate(2026, 11, 20),
              occurredAt: DateTime.utc(
                2026,
                11,
                20,
                3,
                0,
              ).millisecondsSinceEpoch,
              note: 'Ojek',
            ),
          );

      // Open edit form and confirm fields are pre-populated (never empty!)
      router.push('/wallets/${wallet.id}/edit');
      await tester.pumpAndSettle();
      expect(find.text('Edit dompet'), findsOneWidget);
      expect(find.text('Dompet Kerja'), findsOneWidget);
      expect(find.text('100.000'), findsOneWidget);

      // Lower initial balance to 50.000 -> projected balance = -30.000
      await tester.enterText(find.byType(TextFormField).last, '50.000');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      // Step 1: Opening balance correction confirmation
      expect(find.text('Ubah saldo awal?'), findsOneWidget);
      await tester.tap(find.text('Lanjutkan koreksi'));
      await tester.pumpAndSettle();

      // Step 2: Negative balance confirmation
      expect(find.text('Saldo akan menjadi negatif'), findsOneWidget);
      expect(find.textContaining('−Rp30.000'), findsOneWidget);
      await tester.tap(find.text('Tetap simpan'));
      await tester.pumpAndSettle();

      expect(
        find.text('Perubahan dompet tersimpan di perangkat.'),
        findsOneWidget,
      );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        -30000,
      );

      // Now test StaleRevisionFailure handling
      router.push('/wallets/${wallet.id}/edit');
      await tester.pumpAndSettle();
      final latestBeforeEdit = await container
          .read(walletRepositoryProvider)
          .getWallet(wallet.id);

      // Concurrent external update bumps local_revision
      await container
          .read(walletRepositoryProvider)
          .updateWallet(
            UpdateWalletCommand(
              operationId: ids.newUuid(),
              walletId: wallet.id,
              expectedLocalRevision: latestBeforeEdit!.localRevision,
              name: 'Dompet Kerja Baru',
              type: latestBeforeEdit.type,
              initialBalance: latestBeforeEdit.initialBalance,
              openedOn: latestBeforeEdit.openedOn,
              iconKey: latestBeforeEdit.iconKey,
              colorKey: latestBeforeEdit.colorKey,
            ),
          );

      // User edits draft and tries to save against stale revision
      await tester.enterText(find.byType(TextFormField).first, 'Nama Lama');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Muat ulang'), findsWidgets);
      expect(find.text('Muat ulang data'), findsOneWidget);
      // Verify newer persisted name was NOT silently overwritten
      final persisted = await container
          .read(walletRepositoryProvider)
          .getWallet(wallet.id);
      expect(persisted!.name, 'Dompet Kerja Baru');

      // Reload refreshes latest record
      await tester.ensureVisible(find.text('Muat ulang data'));
      await tester.tap(find.text('Muat ulang data'));
      await tester.pumpAndSettle();
      expect(find.text('Dompet Kerja Baru'), findsOneWidget);
    },
  );

  testWidgets(
    'archiving a wallet moves it to archived section while preserving total balance and history',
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
              initialBalance: 1000000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Tunai B',
              type: WalletTypeValues.cash,
              initialBalance: 500000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );

      router.push('/wallets');
      await tester.pumpAndSettle();
      expect(find.text('Rp1.500.000'), findsOneWidget);
      expect(find.text('2 dompet aktif'), findsOneWidget);

      await tester.tap(find.text('Bank A'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/${walletA.id}');

      // Open archive modal and cancel first
      await tester.ensureVisible(find.text('Arsipkan dompet'));
      await tester.tap(find.text('Arsipkan dompet'));
      await tester.pumpAndSettle();
      expect(find.text('Arsipkan dompet ini?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(
        (await container.read(walletRepositoryProvider).getWallet(walletA.id))!
            .isArchived,
        isFalse,
      );

      // Confirm archive
      await tester.ensureVisible(find.text('Arsipkan dompet'));
      await tester.tap(find.text('Arsipkan dompet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arsipkan dompet').last);
      await tester.pumpAndSettle();

      // Back on list: total balance STILL Rp1.500.000!
      expect(router.state.uri.path, '/wallets');
      expect(find.text('Rp1.500.000'), findsOneWidget);
      expect(find.text('1 dompet aktif · 1 diarsipkan'), findsOneWidget);
      expect(find.text('Dompet diarsipkan'), findsOneWidget);
      expect(find.text('Bank A'), findsOneWidget);
      expect(find.text('Rekening bank · Diarsipkan'), findsOneWidget);
    },
  );

  testWidgets(
    'wallet data and outbox survive closing and reopening file-backed SQLite database',
    (tester) async {
      viewport(tester, 390);
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cashflow_m3a_persist_'),
      );
      addTearDown(() async {
        await tester.runAsync(() async {
          if (tempDir != null && await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      });

      final factory = FileOwnerDatabaseFactory(tempDir!);

      // Session 1: create wallet via UI against file-backed SQLite
      final container1 = await pumpCashFlow(
        tester,
        databaseFactory: factory,
        clock: fixedClock,
      );
      // Warm up real file-backed database inside runAsync before UI pumping
      await tester.runAsync(
        () => container1.read(walletRepositoryProvider).getTotalWalletBalance(),
      );

      container1.read(appRouterProvider).push('/wallets/new');
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'Tabungan Abadi',
      );
      await tester.enterText(find.byType(TextFormField).last, '2.750.000');
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pump();
      await tester.runAsync(() async {
        for (var i = 0; i < 40; i++) {
          final rows = await container1
              .read(requiredOwnerDatabaseProvider)
              .select(container1.read(requiredOwnerDatabaseProvider).wallets)
              .get();
          if (rows.isNotEmpty) break;
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await tester.pumpAndSettle();

      // Unmount widget tree and close SQLite handle cleanly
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
      final pendingCount = await tester.runAsync(() async {
        final wallets = await container2
            .read(walletRepositoryProvider)
            .watchWallets(includeArchived: true)
            .first;
        expect(wallets, hasLength(1));
        expect(wallets.single.name, 'Tabungan Abadi');
        expect(wallets.single.initialBalance, 2750000);
        return container2
            .read(financialQueryServiceProvider)
            .getPendingSyncCount();
      });
      expect(pendingCount, 1);

      container2.read(appRouterProvider).push('/wallets');
      await tester.pumpAndSettle();

      expect(find.text('Tabungan Abadi'), findsOneWidget);
      expect(find.text('Rp2.750.000'), findsNWidgets(2));
    },
  );

  testWidgets(
    'unarchiveWallet clears archived_at locally, enqueues update outbox with null archived_at, and is idempotent',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final repo = container.read(walletRepositoryProvider);
      final db = container.read(requiredOwnerDatabaseProvider);
      final ids = const UuidV4Generator();

      final created = await repo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Dompet Cadangan',
          type: WalletTypeValues.ewallet,
          initialBalance: 450000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.wallet,
          colorKey: ColorKeyValues.amber,
        ),
      );
      final archived = await repo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: created.id,
          expectedLocalRevision: created.localRevision,
        ),
      );
      expect(archived.isArchived, isTrue);

      final restoreOpId = ids.newUuid();
      final restored = await repo.unarchiveWallet(
        UnarchiveWalletCommand(
          operationId: restoreOpId,
          walletId: archived.id,
          expectedLocalRevision: archived.localRevision,
        ),
      );
      expect(restored.isArchived, isFalse);
      expect(restored.archivedAt, isNull);
      expect(restored.localRevision, archived.localRevision + 1);

      final persistedRow = await (db.select(
        db.wallets,
      )..where((t) => t.id.equals(created.id))).getSingle();
      expect(persistedRow.archivedAt, isNull);

      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(3)); // create, archive, unarchive
      final restoreOutbox = outboxRows.singleWhere(
        (row) => row.operationId == restoreOpId,
      );
      expect(restoreOutbox.entityType, SyncEntityTypeValues.wallets);
      expect(restoreOutbox.entityId, created.id);
      expect(restoreOutbox.action, OutboxActionValues.update);
      final payload = jsonDecode(restoreOutbox.payload) as Map<String, Object?>;
      expect(payload.containsKey('archived_at'), isTrue);
      expect(payload['archived_at'], isNull);

      // Duplicate submit with same operationId returns cleanly without new outbox row.
      final duplicate = await repo.unarchiveWallet(
        UnarchiveWalletCommand(
          operationId: restoreOpId,
          walletId: archived.id,
          expectedLocalRevision: archived.localRevision,
        ),
      );
      expect(duplicate.isArchived, isFalse);
      expect(duplicate.localRevision, restored.localRevision);
      expect(await db.select(db.syncOutbox).get(), hasLength(3));

      // Calling unarchiveWallet on an already-active wallet is a clean no-op.
      final noOp = await repo.unarchiveWallet(
        UnarchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: restored.id,
          expectedLocalRevision: restored.localRevision,
        ),
      );
      expect(noOp.isArchived, isFalse);
      expect(noOp.localRevision, restored.localRevision);
      expect(await db.select(db.syncOutbox).get(), hasLength(3));
    },
  );

  testWidgets(
    'restoring an archived wallet from WalletDetailScreen confirms via CashFlowConfirmationDialog, shows floating feedback, and returns it to active list',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final repo = container.read(walletRepositoryProvider);
      final ids = const UuidV4Generator();

      final walletA = await repo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Bank Arsip',
          type: WalletTypeValues.bank,
          initialBalance: 1000000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      await repo.createWallet(
        CreateWalletCommand(
          operationId: ids.newUuid(),
          name: 'Tunai Aktif',
          type: WalletTypeValues.cash,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 11, 1),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );
      await repo.archiveWallet(
        ArchiveWalletCommand(
          operationId: ids.newUuid(),
          walletId: walletA.id,
          expectedLocalRevision: walletA.localRevision,
        ),
      );

      router.push('/wallets');
      await tester.pumpAndSettle();
      expect(find.text('1 dompet aktif · 1 diarsipkan'), findsOneWidget);

      await tester.tap(find.text('Bank Arsip'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/wallets/${walletA.id}');
      expect(
        find.text(
          'Dompet ini sudah diarsipkan. Riwayat transaksi dan saldo historis tetap tersimpan.',
        ),
        findsOneWidget,
      );
      expect(find.text('Aktifkan kembali dompet'), findsOneWidget);

      // Cancel in confirmation dialog first.
      await tester.ensureVisible(find.text('Aktifkan kembali dompet'));
      await tester.tap(find.text('Aktifkan kembali dompet'));
      await tester.pumpAndSettle();

      expect(find.byType(CashFlowConfirmationDialog), findsOneWidget);
      expect(find.text('Aktifkan kembali dompet?'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Batal'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Aktifkan kembali'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect((await repo.getWallet(walletA.id))!.isArchived, isTrue);

      // Confirm restoration.
      await tester.ensureVisible(find.text('Aktifkan kembali dompet'));
      await tester.tap(find.text('Aktifkan kembali dompet'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Aktifkan kembali'));
      await tester.pumpAndSettle();

      expect(find.text('Dompet diaktifkan kembali.'), findsOneWidget);
      expect(router.state.uri.path, '/wallets');
      expect(find.text('2 dompet aktif'), findsOneWidget);
      expect(find.text('Dompet diarsipkan'), findsNothing);
      expect(find.text('Rp1.500.000'), findsOneWidget);
      expect((await repo.getWallet(walletA.id))!.isArchived, isFalse);

      // Wait for auto-dismiss timer to settle cleanly.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );

  for (final appearance in [
    AppearancePreference.light,
    AppearancePreference.dark,
  ]) {
    testWidgets(
      'archived WalletDetailScreen and restore confirmation dialog stay overflow-free at 360dp and 200% font scale (${appearance.name})',
      (tester) async {
        viewport(tester, 360);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final container = await pumpCashFlow(
          tester,
          store: MemoryAppearanceStore()..value = appearance,
          clock: fixedClock,
        );

        final repo = container.read(walletRepositoryProvider);
        final ids = const UuidV4Generator();
        final wallet = await repo.createWallet(
          CreateWalletCommand(
            operationId: ids.newUuid(),
            name: 'Dompet Uji Skala',
            type: WalletTypeValues.ewallet,
            initialBalance: 250000,
            openedOn: JakartaDate(2026, 11, 1),
            iconKey: WalletIconKeyValues.wallet,
            colorKey: ColorKeyValues.indigo,
          ),
        );
        await repo.archiveWallet(
          ArchiveWalletCommand(
            operationId: ids.newUuid(),
            walletId: wallet.id,
            expectedLocalRevision: wallet.localRevision,
          ),
        );

        container.read(appRouterProvider).push('/wallets/${wallet.id}');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final detailScrollable = find.descendant(
          of: find.byKey(PageStorageKey('/wallets/${wallet.id}')),
          matching: find.byType(Scrollable),
        );
        final restoreBtn = find.widgetWithText(
          FilledButton,
          'Aktifkan kembali dompet',
        );
        await tester.scrollUntilVisible(
          restoreBtn,
          200,
          scrollable: detailScrollable,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(restoreBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(restoreBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(CashFlowConfirmationDialog), findsOneWidget);

        final confirmBtn = find.widgetWithText(
          FilledButton,
          'Aktifkan kembali',
        );
        final cancelBtn = find.widgetWithText(TextButton, 'Batal');
        expect(tester.getSize(confirmBtn).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(cancelBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
