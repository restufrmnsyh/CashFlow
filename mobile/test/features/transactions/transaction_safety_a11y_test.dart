import 'dart:async';

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/atomic_mutation_writer.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transactions/data/transaction_repository.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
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

  testWidgets(
    'duplicate submit is blocked while saving; failed save retains draft, reuses operationId on retry, and regenerates after edit',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final completer = Completer<void>();
      final spy = _ControllableTransactionRepository();
      spy.delayNextCreate = completer.future;
      spy.failNextCreate = true;

      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          transactionRepositoryProvider.overrideWithValue(spy),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        container.dispose();
        await tester.pump(Duration.zero);
      });

      final ids = const UuidV4Generator();
      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Uji',
              type: WalletTypeValues.cash,
              initialBalance: 500000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).push('/transactions/new?kind=expense');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '45.000');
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
          matching: find.text(cat.name),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, 'Bakso');

      await tester.ensureVisible(find.text('Simpan transaksi'));
      // Rapid double tap while first submit is in flight
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pump();
      expect(spy.receivedCreateOpIds, hasLength(1));

      // First submit fails -> draft retained, no fake local-save snackbar
      completer.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Gagal menyimpan'), findsOneWidget);
      expect(find.text('Transaksi tersimpan di perangkat.'), findsNothing);
      expect(find.text('45.000'), findsOneWidget);
      expect(find.text('Bakso'), findsOneWidget);

      // Retry without changing draft -> EXACT SAME operationId reused
      spy.failNextCreate = true;
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(spy.receivedCreateOpIds, hasLength(2));
      expect(spy.receivedCreateOpIds[1], spy.receivedCreateOpIds[0]);

      // Edit draft after failure -> NEW operationId generated and succeeds
      await tester.enterText(find.byType(TextFormField).last, 'Bakso urat');
      await tester.pump();
      spy.failNextCreate = false;
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      expect(spy.receivedCreateOpIds, hasLength(3));
      expect(spy.receivedCreateOpIds[2], isNot(spy.receivedCreateOpIds[0]));
      expect(find.text('Transaksi tersimpan di perangkat.'), findsOneWidget);
    },
  );

  testWidgets(
    'injected storage fault rolls back domain and outbox atomically while retaining UI draft',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      var faultArmed = false;

      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          atomicMutationWriterProvider.overrideWith((ref) {
            final db = ref.watch(requiredOwnerDatabaseProvider);
            return AtomicMutationWriter(
              db,
              faultInjector: (stage) {
                if (faultArmed &&
                    stage == MutationFaultStage.beforeOutboxInsert) {
                  faultArmed = false;
                  throw const DatabaseWriteFailure(
                    'Simulasi kegagalan penyimpanan lokal.',
                  );
                }
              },
            );
          }),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        container.dispose();
        await tester.pump(Duration.zero);
      });

      final ids = const UuidV4Generator();
      final wallet = await container
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Atomik',
              type: WalletTypeValues.cash,
              initialBalance: 400000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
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

      // Arm fault for the next transaction write only
      faultArmed = true;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).push('/transactions/new?kind=expense');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '60.000');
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
          matching: find.text(cat.name),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, 'Nasi padang');

      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();

      // Atomic rollback: zero transaction rows, zero transaction outbox rows, balance untouched, draft kept!
      final db = container.read(requiredOwnerDatabaseProvider);
      expect(await db.select(db.transactions).get(), isEmpty);
      final txOutbox = (await db.select(db.syncOutbox).get())
          .where((o) => o.entityType == SyncEntityTypeValues.transactions)
          .toList();
      expect(txOutbox, isEmpty);
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(wallet.id),
        400000,
      );
      expect(find.text('60.000'), findsOneWidget);
      expect(find.text('Nasi padang'), findsOneWidget);
      expect(find.text('Transaksi tersimpan di perangkat.'), findsNothing);
    },
  );

  testWidgets(
    'owner isolation hides Owner A transactions from Owner B on detail and edit routes',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ownerA = OwnerIdentity.parse(
        '10000000-0000-4000-8000-00000000000a',
      );
      final ownerB = OwnerIdentity.parse(
        '20000000-0000-4000-8000-00000000000b',
      );
      final ids = const UuidV4Generator();

      final containerA = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerA),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      addTearDown(() async {
        containerA.dispose();
        await tester.pump(Duration.zero);
      });

      final walletA = await containerA
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet A',
              type: WalletTypeValues.bank,
              initialBalance: 1000000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final catA = await containerA
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Makanan A',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );
      final txA = await containerA
          .read(transactionRepositoryProvider)
          .createExpense(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              walletId: walletA.id,
              categoryId: catA.id,
              kind: TransactionKindValues.expense,
              amount: 99000,
              occurredAt: fixedClock.nowEpochMs(),
              occurredOn: fixedClock.todayJakarta(),
              note: 'Catatan Rahasia Owner A',
            ),
          );

      final containerB = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerB),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        containerB.dispose();
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: containerB,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      final routerB = containerB.read(appRouterProvider);
      routerB.push('/transactions/${txA.id}');
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      expect(find.text('Catatan Rahasia Owner A'), findsNothing);

      routerB.push('/transactions/${txA.id}/edit');
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      expect(find.text('Catatan Rahasia Owner A'), findsNothing);
    },
  );

  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    testWidgets(
      '$mode blocks all M3B transaction routes and never opens debug owner DB',
      (tester) async {
        final container = await pumpCashFlow(
          tester,
          mode: mode,
          clock: fixedClock,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);

        for (final path in [
          '/transactions/new?kind=expense',
          '/transactions/new?kind=income',
          '/transactions/11111111-1111-4111-8111-111111111111',
          '/transactions/11111111-1111-4111-8111-111111111111/edit',
        ]) {
          container.read(appRouterProvider).go(path);
          await tester.pumpAndSettle();
          expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
          expect(find.byType(CashFlowBottomNavigation), findsNothing);
        }
      },
    );
  }

  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'M3B transaction screens render without overflow at $width / ${scale}x / dark=$dark',
          (tester) async {
            viewport(tester, width);
            final semantics = tester.ensureSemantics();
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            final container = await pumpCashFlow(
              tester,
              store: MemoryAppearanceStore()
                ..value = dark
                    ? AppearancePreference.dark
                    : AppearancePreference.light,
              clock: fixedClock,
            );
            final ids = const UuidV4Generator();
            final wallet = await container
                .read(walletRepositoryProvider)
                .createWallet(
                  CreateWalletCommand(
                    operationId: ids.newUuid(),
                    name: 'Rekening Harian Utama',
                    type: WalletTypeValues.bank,
                    initialBalance: 1500000,
                    openedOn: JakartaDate(2026, 11, 1),
                    iconKey: WalletIconKeyValues.bank,
                    colorKey: ColorKeyValues.indigo,
                  ),
                );
            final cat = await container
                .read(categoryRepositoryProvider)
                .createCategory(
                  CreateCategoryCommand(
                    operationId: ids.newUuid(),
                    name: 'Makanan & Minuman',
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
                    walletId: wallet.id,
                    categoryId: cat.id,
                    kind: TransactionKindValues.expense,
                    amount: 35000,
                    occurredAt: fixedClock.nowEpochMs(),
                    occurredOn: fixedClock.todayJakarta(),
                    note: 'Makan siang bersama tim proyek',
                  ),
                );

            final router = container.read(appRouterProvider);
            for (final route in [
              '/transactions/new?kind=expense',
              '/transactions/new?kind=income',
              '/transactions/${tx.id}',
              '/transactions/${tx.id}/edit',
            ]) {
              router.go(route);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'Route $route');
              if (scale == 1.0) {
                await expectLater(
                  tester,
                  meetsGuideline(androidTapTargetGuideline),
                );
                await expectLater(
                  tester,
                  meetsGuideline(labeledTapTargetGuideline),
                );
              }
            }

            // Keyboard-visible form scrolling check at 360px & 200% text scale
            if (width == 360.0 && scale == 2.0 && !dark) {
              router.go('/transactions/new?kind=expense');
              await tester.pumpAndSettle();
              tester.view.viewInsets = const FakeViewPadding(bottom: 300);
              addTearDown(tester.view.resetViewInsets);
              await tester.pump();
              await tester.ensureVisible(find.text('Simpan transaksi'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }

            semantics.dispose();
          },
        );
      }
    }
  }
}

class _ControllableTransactionRepository implements TransactionRepository {
  final List<String> receivedCreateOpIds = [];
  Future<void>? delayNextCreate;
  bool failNextCreate = false;

  @override
  Future<TransactionRecord> createExpense(CreateTransactionCommand command) =>
      createTransaction(command);

  @override
  Future<TransactionRecord> createIncome(CreateTransactionCommand command) =>
      createTransaction(command);

  @override
  Future<TransactionRecord> createTransaction(
    CreateTransactionCommand command,
  ) async {
    receivedCreateOpIds.add(command.operationId);
    final delay = delayNextCreate;
    delayNextCreate = null;
    if (delay != null) {
      await delay;
    }
    if (failNextCreate) {
      throw const DatabaseWriteFailure();
    }
    return TransactionRecord(
      id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      userId: '00000000-0000-4000-8000-000000000001',
      walletId: command.walletId,
      categoryId: command.categoryId,
      kind: command.kind,
      amount: command.amount,
      occurredAt: command.occurredAt,
      occurredOn:
          command.occurredOn ?? JakartaDate.fromUtcEpochMs(command.occurredAt),
      note: command.note,
      negativeBalanceConfirmed: command.negativeBalanceConsent != null,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 0,
      localRevision: 1,
    );
  }

  @override
  Future<TransactionRecord> deleteTransaction(
    DeleteTransactionCommand command,
  ) => throw UnimplementedError();

  @override
  Future<TransactionRecord?> getTransaction(String transactionId) async => null;

  @override
  Future<TransactionRecord> updateTransaction(
    UpdateTransactionCommand command,
  ) => throw UnimplementedError();

  @override
  Stream<List<TransactionRecord>> watchTransactions({
    MonthPeriod? period,
    String? walletId,
    String? categoryId,
    String? kind,
  }) => Stream.value(const []);
}
