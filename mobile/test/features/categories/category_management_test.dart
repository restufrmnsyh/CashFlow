import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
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
  final fixedClock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 3, 0));

  testWidgets(
    'category list starts empty on both tabs, creates expense & income categories atomically, and separates icon allowlists',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);

      router.push('/categories');
      await tester.pumpAndSettle();

      expect(find.text('Kategori'), findsOneWidget);
      expect(find.text('Belum ada kategori pengeluaran'), findsOneWidget);

      // Switch to Pemasukan tab
      await tester.tap(find.text('Pemasukan'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada kategori pemasukan'), findsOneWidget);

      // Create income category from Pemasukan tab
      await tester.tap(find.text('Tambah kategori'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/categories/new');
      expect(find.text('Pemasukan'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'Gaji Bulanan');
      await tester.tap(find.text('Ikon'));
      await tester.pumpAndSettle();
      // Category icon picker must offer canonical category icons only
      final iconSheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: iconSheet, matching: find.text('Peralatan makan')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: iconSheet, matching: find.text('Gaji')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: iconSheet, matching: find.text('Transfer')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: iconSheet, matching: find.text('Kartu')),
        findsNothing,
      );
      await tester.tap(
        find.descendant(of: iconSheet, matching: find.text('Gaji')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Warna'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Hijau'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.pumpAndSettle();

      expect(find.text('Kategori tersimpan di perangkat.'), findsOneWidget);
      expect(find.text('Gaji Bulanan'), findsOneWidget);

      // Switch back to Pengeluaran and create an expense category
      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah kategori'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'Makanan');
      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.pumpAndSettle();

      expect(find.text('Makanan'), findsOneWidget);

      // Verify atomic domain + outbox persistence in Drift
      final db = container.read(requiredOwnerDatabaseProvider);
      final categories = await db.select(db.categories).get();
      final outbox = await db.select(db.syncOutbox).get();
      expect(categories, hasLength(2));
      expect(outbox, hasLength(2));
      expect(
        outbox.every((o) => o.entityType == SyncEntityTypeValues.categories),
        isTrue,
      );
      expect(categories.every((c) => c.systemKey == null), isTrue);
    },
  );

  testWidgets(
    'duplicate category name in same kind shows soft warning without blocking save',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final ids = const UuidV4Generator();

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

      container.read(appRouterProvider).push('/categories/new?kind=expense');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'makanan');
      await tester.pump();
      expect(
        find.textContaining('Nama kategori yang sama sudah ada'),
        findsOneWidget,
      );

      // User can still save if desired (no unagreed DB unique constraint)
      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.pumpAndSettle();

      final list = await container
          .read(categoryRepositoryProvider)
          .watchCategories(kind: CategoryKindValues.expense)
          .first;
      expect(list, hasLength(2));
    },
  );

  testWidgets(
    'editing category rejects kind change when referenced and handles archive + exclusion from active list',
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
              name: 'Tunai',
              type: WalletTypeValues.cash,
              initialBalance: 200000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final category = await container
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
      await container
          .read(transactionRepositoryProvider)
          .createTransaction(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              kind: TransactionKindValues.expense,
              walletId: wallet.id,
              categoryId: category.id,
              amount: 50000,
              occurredOn: JakartaDate(2026, 11, 20),
              occurredAt: DateTime.utc(
                2026,
                11,
                20,
                3,
                0,
              ).millisecondsSinceEpoch,
              note: 'Sabun',
            ),
          );

      router.push('/categories');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Belanja'));
      await tester.pumpAndSettle();

      // Pre-populated from DB
      expect(find.text('Edit kategori'), findsOneWidget);
      expect(find.text('Belanja'), findsOneWidget);
      expect(find.text('Pengeluaran'), findsOneWidget);

      // Attempt to change kind on a referenced category
      await tester.tap(find.text('Jenis transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pemasukan'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.pumpAndSettle();

      // Repository rejects kind change and UI preserves draft + shows error
      expect(
        find.textContaining('Jenis kategori tidak dapat diubah'),
        findsOneWidget,
      );
      expect(find.text('Edit kategori'), findsOneWidget);

      // Revert kind back to Pengeluaran and archive category
      await tester.tap(find.text('Jenis transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Arsipkan kategori'));
      await tester.tap(find.text('Arsipkan kategori'));
      await tester.pumpAndSettle();
      expect(find.text('Arsipkan kategori ini?'), findsOneWidget);

      // Cancel first -> stays active
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Batal'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        (await container
                .read(categoryRepositoryProvider)
                .getCategory(category.id))!
            .isArchived,
        isFalse,
      );

      // Confirm archive
      await tester.ensureVisible(find.text('Arsipkan kategori'));
      await tester.tap(find.text('Arsipkan kategori'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arsipkan kategori').last);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/categories');
      expect(find.text('Kategori diarsipkan'), findsOneWidget);
      expect(find.text('Belanja'), findsOneWidget);

      // Archived category excluded from active choices
      final activeOnly = await container
          .read(categoryRepositoryProvider)
          .watchCategories(
            kind: CategoryKindValues.expense,
            includeArchived: false,
          )
          .first;
      expect(activeOnly, isEmpty);
    },
  );

  testWidgets(
    'protected transfer_fee system category cannot be archived or repurposed via UI',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      final feeCategory = await container
          .read(categoryRepositoryProvider)
          .provisionTransferFeeCategory(
            ProvisionTransferFeeCategoryCommand(operationId: ids.newUuid()),
          );

      router.push('/categories');
      await tester.pumpAndSettle();
      expect(find.text('Biaya transfer'), findsOneWidget);
      expect(find.text('Kategori sistem · Dilindungi'), findsOneWidget);

      await tester.tap(find.text('Biaya transfer'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/categories/${feeCategory.id}/edit');
      expect(
        find.textContaining('Kategori sistem biaya transfer dilindungi'),
        findsOneWidget,
      );
      // Archive action must not be available for system category
      expect(find.text('Arsipkan kategori'), findsNothing);

      // Tapping Jenis transaksi does not open kind picker
      await tester.tap(find.text('Jenis transaksi'));
      await tester.pumpAndSettle();
      expect(find.text('Jenis kategori'), findsNothing);
    },
  );

  testWidgets(
    'invalid category UUID shows neutral unavailable view and stale revision offers reload',
    (tester) async {
      viewport(tester, 390);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);
      final ids = const UuidV4Generator();

      router.push('/categories/invalid-id/edit');
      await tester.pumpAndSettle();
      expect(find.text('Kategori tidak ditemukan'), findsOneWidget);
      expect(find.textContaining('invalid-id'), findsNothing);

      final cat = await container
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Kopi',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );

      router.push('/categories/${cat.id}/edit');
      await tester.pumpAndSettle();

      // External concurrent update bumps local_revision
      await container
          .read(categoryRepositoryProvider)
          .updateCategory(
            UpdateCategoryCommand(
              operationId: ids.newUuid(),
              categoryId: cat.id,
              expectedLocalRevision: cat.localRevision,
              name: 'Kopi & Camilan',
              kind: cat.kind,
              iconKey: cat.iconKey,
              colorKey: cat.colorKey,
            ),
          );

      await tester.enterText(find.byType(TextFormField).first, 'Kopi Lama');
      await tester.ensureVisible(find.text('Simpan kategori'));
      await tester.tap(find.text('Simpan kategori'));
      await tester.pumpAndSettle();

      expect(find.text('Muat ulang data'), findsOneWidget);
      expect(
        (await container.read(categoryRepositoryProvider).getCategory(cat.id))!
            .name,
        'Kopi & Camilan',
      );

      await tester.ensureVisible(find.text('Muat ulang data'));
      await tester.tap(find.text('Muat ulang data'));
      await tester.pumpAndSettle();
      expect(find.text('Kopi & Camilan'), findsOneWidget);
    },
  );
}
