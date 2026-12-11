import 'dart:io';

import 'package:cashflow/app/cashflow_app.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/activity/application/activity_controllers.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/dashboard/application/dashboard_controllers.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../main_screens_test.dart' show tab, viewport;
import '../../test_support.dart';

void main() {
  final fixedClock = FixedCashFlowClock(
    DateTime.utc(2026, 11, 24, 5, 30), // 2026-11-24 12:30 WIB
  );

  testWidgets(
    'Owner isolation: Owner B sees empty Beranda and Aktivitas with zero leakage from Owner A',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      final factory = const InMemoryOwnerDatabaseFactory();

      // Seed rich ledger under Owner A
      final ownerA = OwnerIdentity.parse(
        '10000000-0000-4000-8000-00000000000a',
      );
      final containerA = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerA),
          ownerDatabaseFactoryProvider.overrideWithValue(factory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );
      addTearDown(() async {
        containerA.dispose();
        await tester.pump(Duration.zero);
      });

      final wA = await containerA
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet Rahasia A',
              type: WalletTypeValues.bank,
              initialBalance: 9876000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final cA = await containerA
          .read(categoryRepositoryProvider)
          .createCategory(
            CreateCategoryCommand(
              operationId: ids.newUuid(),
              name: 'Kategori Rahasia A',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );
      await containerA
          .read(transactionRepositoryProvider)
          .createExpense(
            CreateTransactionCommand(
              operationId: ids.newUuid(),
              walletId: wA.id,
              categoryId: cA.id,
              kind: TransactionKindValues.expense,
              amount: 123000,
              occurredAt: fixedClock.nowEpochMs(),
              occurredOn: fixedClock.todayJakarta(),
              note: 'Transaksi Rahasia A',
            ),
          );

      // Open UI as Owner B
      final ownerB = OwnerIdentity.parse(
        '20000000-0000-4000-8000-00000000000b',
      );
      final containerB = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerB),
          ownerDatabaseFactoryProvider.overrideWithValue(factory),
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

      // Beranda Owner B is completely clean
      expect(find.text('Belum ada dompet'), findsOneWidget);
      expect(find.text('Dompet Rahasia A'), findsNothing);
      expect(find.text('Transaksi Rahasia A'), findsNothing);
      expect(find.textContaining('9.876.000'), findsNothing);

      // Aktivitas Owner B is completely clean
      await tab(tester, 3);
      expect(find.text('Belum ada transaksi'), findsOneWidget);
      expect(find.text('Transaksi Rahasia A'), findsNothing);
      expect(find.text('Kategori Rahasia A'), findsNothing);
    },
  );

  testWidgets(
    'Loading and query error states on Beranda and Aktivitas never fall back to fixtures or fake Rp0',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);

      // 1) Loading state -> shows loading spinner, never Rp0 or fixtures
      final loadingContainer = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          dashboardStateProvider.overrideWith((ref) => const Stream.empty()),
          activityHistoryProvider.overrideWith((ref) => const Stream.empty()),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        loadingContainer.dispose();
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: loadingContainer,
          child: const CashFlowApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Memuat ringkasan…'), findsOneWidget);
      expect(find.text('Rp0'), findsNothing);
      expect(find.text('Rp5.245.000'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Memuat aktivitas…'), findsOneWidget);
      expect(find.text('Makan siang'), findsNothing);
      expect(find.byType(EditableText), findsOneWidget);
      await tester.showKeyboard(find.byType(EditableText));
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'G',
          selection: TextSelection.collapsed(offset: 1),
        ),
      );
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(tester.testTextInput.isVisible, isTrue);

      // Unmount before creating error container
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);

      // 2) Error state -> shows safe Indonesian error + Coba lagi, never Rp0
      final errorContainer = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          dashboardStateProvider.overrideWith(
            (ref) => Stream.error(
              const DatabaseWriteFailure('Gagal membaca ringkasan lokal.'),
            ),
          ),
          activityHistoryProvider.overrideWith(
            (ref) => Stream.error(
              const DatabaseWriteFailure('Gagal membaca riwayat aktivitas.'),
            ),
          ),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        errorContainer.dispose();
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: errorContainer,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum dapat memuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Rp0'), findsNothing);
      expect(find.text('Rp5.245.000'), findsNothing);

      await tab(tester, 3);
      expect(find.text('Belum dapat memuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Makan siang'), findsNothing);
      expect(find.byType(EditableText), findsOneWidget);
    },
  );

  testWidgets(
    'File-backed SQLite database with active Dashboard and Activity streams closes and cleans up cleanly without errors',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cashflow_m4a_lifecycle_'),
      );
      final fileFactory = FileOwnerDatabaseFactory(tempDir!);

      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(fileFactory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
        ],
      );

      await tester.runAsync(
        () => container.read(walletRepositoryProvider).watchWallets().first,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Aktivitas as well so BOTH dashboardStateProvider and
      // activityHistoryProvider have live Drift StreamSubscriptions.
      await tab(tester, 3);
      await tab(tester, 0);

      // Dispose cleanly and await shared AppDatabase.close() completion
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        final db = container.read(ownerDatabaseProvider);
        container.dispose();
        if (db != null) {
          await db.close();
        }
        // Directory deletion must succeed once shared close Future completes
        await tempDir.delete(recursive: true);
      });
      expect(tempDir.existsSync(), isFalse);
    },
  );

  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    testWidgets(
      '$mode blocks /home and /activity without opening debug database or exposing fixtures',
      (tester) async {
        final container = await pumpCashFlow(tester, mode: mode);
        final router = container.read(appRouterProvider);
        expect(container.read(ownerDatabaseProvider), isNull);

        for (final path in ['/home', '/activity']) {
          router.go(path);
          await tester.pumpAndSettle();
          expect(find.text('Keuangan dalam satu catatan'), findsOneWidget);
          expect(find.byType(CashFlowBottomNavigation), findsNothing);
          expect(container.read(ownerDatabaseProvider), isNull);
        }
      },
    );
  }

  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'Live Beranda and Aktivitas with real data + search keyboard pass overflow and 48px a11y guidelines ($width / ${scale}x / dark=$dark)',
          (tester) async {
            viewport(tester, width);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            final semantics = tester.ensureSemantics();
            try {
              final container = await pumpCashFlow(
                tester,
                clock: fixedClock,
                store: MemoryAppearanceStore()
                  ..value = dark
                      ? AppearancePreference.dark
                      : AppearancePreference.light,
              );
              final ids = const UuidV4Generator();
              final bca = await container
                  .read(walletRepositoryProvider)
                  .createWallet(
                    CreateWalletCommand(
                      operationId: ids.newUuid(),
                      name: 'Rekening BCA Utama',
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
                      name: 'Dompet DANA',
                      type: WalletTypeValues.ewallet,
                      initialBalance: 500000,
                      openedOn: JakartaDate(2026, 11, 1),
                      iconKey: WalletIconKeyValues.wallet,
                      colorKey: ColorKeyValues.green,
                    ),
                  );
              final food = await container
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
              await container
                  .read(transactionRepositoryProvider)
                  .createExpense(
                    CreateTransactionCommand(
                      operationId: ids.newUuid(),
                      walletId: bca.id,
                      categoryId: food.id,
                      kind: TransactionKindValues.expense,
                      amount: 350000,
                      occurredAt: fixedClock.nowEpochMs(),
                      occurredOn: fixedClock.todayJakarta(),
                      note: 'Belanja mingguan keluarga',
                    ),
                  );
              await container
                  .read(transferRepositoryProvider)
                  .createTransfer(
                    CreateTransferCommand(
                      operationId: ids.newUuid(),
                      sourceWalletId: bca.id,
                      destinationWalletId: dana.id,
                      amount: 200000,
                      feeAmount: 2500,
                      occurredAt: fixedClock.nowEpochMs(),
                      occurredOn: fixedClock.todayJakarta(),
                      note: 'Isi saldo bulanan',
                    ),
                  );
              await tester.pumpAndSettle();

              // 1) Beranda overflow + a11y
              expect(tester.takeException(), isNull);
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

              // 2) Aktivitas overflow + keyboard open during search + a11y
              await tab(tester, 3);
              expect(tester.takeException(), isNull);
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

              await tester.enterText(find.byType(TextFormField), 'Belanja');
              tester.view.viewInsets = const FakeViewPadding(bottom: 300);
              addTearDown(tester.view.resetViewInsets);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expect(find.text('Belanja mingguan keluarga'), findsOneWidget);
              tester.view.resetViewInsets();
              await tester.pumpAndSettle();
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }
}
