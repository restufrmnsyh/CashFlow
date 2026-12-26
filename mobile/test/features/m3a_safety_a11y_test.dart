import 'dart:async';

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
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/wallets/data/wallet_repository.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../main_screens_test.dart' show viewport;
import '../test_support.dart';

void main() {
  final fixedClock = FixedCashFlowClock(DateTime.utc(2026, 11, 24, 3, 0));

  testWidgets(
    'duplicate submit is blocked while saving; failed save retains draft, reuses operationId on retry, and regenerates after edit',
    (tester) async {
      viewport(tester, 390);
      final completer = Completer<void>();
      final spy = _ControllableWalletRepository();
      spy.delayNextCreate = completer.future;
      spy.failNextCreate = true;

      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            InMemoryOwnerDatabaseFactory(),
          ),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          walletRepositoryProvider.overrideWithValue(spy),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        container.dispose();
        await tester.pump(Duration.zero);
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).push('/wallets/new');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'Dompet Retry');
      await tester.enterText(find.byType(TextFormField).last, '250.000');
      await tester.ensureVisible(find.text('Simpan dompet'));

      // Tap twice rapidly while first submit is in flight
      await tester.tap(find.text('Simpan dompet'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pump();
      expect(spy.receivedCreateOpIds, hasLength(1));

      // First submit fails -> draft MUST be preserved, no fake success
      completer.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Gagal menyimpan'), findsOneWidget);
      expect(find.textContaining('tersimpan'), findsNothing);
      expect(find.text('Dompet Retry'), findsOneWidget);
      expect(find.text('250.000'), findsOneWidget);

      // Retry without changing draft -> reuses EXACT same operationId
      spy.failNextCreate = true;
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();
      expect(spy.receivedCreateOpIds, hasLength(2));
      expect(spy.receivedCreateOpIds[1], spy.receivedCreateOpIds[0]);

      // Edit draft after failure -> generates a NEW operationId and succeeds
      await tester.enterText(find.byType(TextFormField).first, 'Dompet Baru');
      await tester.pump();
      spy.failNextCreate = false;
      await tester.ensureVisible(find.text('Simpan dompet'));
      await tester.tap(find.text('Simpan dompet'));
      await tester.pumpAndSettle();

      expect(spy.receivedCreateOpIds, hasLength(3));
      expect(spy.receivedCreateOpIds[2], isNot(spy.receivedCreateOpIds[0]));
      expect(find.text('Dompet tersimpan di perangkat.'), findsOneWidget);
    },
  );

  testWidgets(
    'dirty Back/Cancel on wallet and category forms prompt discard sheet and never write on discard',
    (tester) async {
      viewport(tester, 360);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);

      // Wallet form dirty guard
      router.push('/wallets/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Draft Dompet');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Lanjut mengisi'));
      await tester.pumpAndSettle();
      expect(find.text('Draft Dompet'), findsOneWidget);

      await tester.ensureVisible(find.text('Batal'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/home');

      final db = container.read(requiredOwnerDatabaseProvider);
      expect(await db.select(db.wallets).get(), isEmpty);

      // Category form dirty guard
      router.push('/categories/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Draft Kat');
      await tester.pump();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect(await db.select(db.categories).get(), isEmpty);
    },
  );

  testWidgets(
    'owner isolation hides Owner A wallets and categories from Owner B in UI',
    (tester) async {
      viewport(tester, 390);
      final ownerA = OwnerIdentity.parse(
        '10000000-0000-4000-8000-00000000000a',
      );
      final ownerB = OwnerIdentity.parse(
        '20000000-0000-4000-8000-00000000000b',
      );
      final ids = const UuidV4Generator();
      final factoryA = InMemoryOwnerDatabaseFactory();
      final factoryB = InMemoryOwnerDatabaseFactory();

      // Owner A creates wallet and category
      final containerA = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerA),
          ownerDatabaseFactoryProvider.overrideWithValue(factoryA),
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
              name: 'Rahasia Owner A',
              type: WalletTypeValues.bank,
              initialBalance: 9000000,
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
              name: 'Kategori Owner A',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );

      // Owner B opens app UI
      final containerB = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          activeOwnerIdentityProvider.overrideWithValue(ownerB),
          ownerDatabaseFactoryProvider.overrideWithValue(factoryB),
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
      routerB.push('/wallets');
      await tester.pumpAndSettle();
      expect(find.text('Rahasia Owner A'), findsNothing);
      expect(find.text('Belum ada dompet'), findsOneWidget);

      // Deep-linking Owner A's wallet UUID as Owner B yields neutral unavailable
      routerB.push('/wallets/${walletA.id}');
      await tester.pumpAndSettle();
      expect(find.text('Dompet tidak ditemukan'), findsOneWidget);
      expect(find.text('Rahasia Owner A'), findsNothing);

      // Deep-linking Owner A's category UUID as Owner B yields neutral unavailable
      routerB.push('/categories/${catA.id}/edit');
      await tester.pumpAndSettle();
      expect(find.text('Kategori tidak ditemukan'), findsOneWidget);
      expect(find.text('Kategori Owner A'), findsNothing);
    },
  );

  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    testWidgets(
      '$mode blocks /wallets and /categories and never opens debug owner DB',
      (tester) async {
        final container = await pumpCashFlow(
          tester,
          mode: mode,
          clock: fixedClock,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);

        for (final path in [
          '/wallets',
          '/wallets/new',
          '/categories',
          '/categories/new',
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
          'M3A wallet & category screens render without overflow at $width / ${scale}x / dark=$dark',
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
                    name: 'Rekening Utama Panjang',
                    type: WalletTypeValues.bank,
                    initialBalance: 2450000,
                    openedOn: JakartaDate(2026, 11, 1),
                    iconKey: WalletIconKeyValues.bank,
                    colorKey: ColorKeyValues.indigo,
                  ),
                );
            final category = await container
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

            final router = container.read(appRouterProvider);
            for (final route in [
              '/wallets',
              '/wallets/new',
              '/wallets/${wallet.id}',
              '/wallets/${wallet.id}/edit',
              '/categories',
              '/categories/new',
              '/categories/${category.id}/edit',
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

            // Keyboard-visible scroll check at 360px & 200% text scale
            if (width == 360.0 && scale == 2.0 && !dark) {
              router.go('/wallets/new');
              await tester.pumpAndSettle();
              tester.view.viewInsets = const FakeViewPadding(bottom: 300);
              addTearDown(tester.view.resetViewInsets);
              await tester.pump();
              await tester.ensureVisible(find.text('Simpan dompet'));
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

class _ControllableWalletRepository implements WalletRepository {
  final List<String> receivedCreateOpIds = [];
  Future<void>? delayNextCreate;
  bool failNextCreate = false;

  @override
  Future<WalletRecord> createWallet(CreateWalletCommand command) async {
    receivedCreateOpIds.add(command.operationId);
    final delay = delayNextCreate;
    delayNextCreate = null;
    if (delay != null) {
      await delay;
    }
    if (failNextCreate) {
      throw const DatabaseWriteFailure();
    }
    return WalletRecord(
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      userId: '00000000-0000-4000-8000-000000000001',
      name: command.name,
      type: command.type,
      initialBalance: command.initialBalance,
      openedOn: command.openedOn ?? JakartaDate(2026, 11, 24),
      iconKey: command.iconKey,
      colorKey: command.colorKey,
      archivedAt: null,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 0,
      localRevision: 1,
    );
  }

  @override
  Future<WalletRecord> archiveWallet(ArchiveWalletCommand command) =>
      throw UnimplementedError();

  @override
  Future<WalletRecord> unarchiveWallet(UnarchiveWalletCommand command) =>
      throw UnimplementedError();

  @override
  Future<int> getHistoricalBalance(String walletId, JakartaDate asOf) async =>
      0;

  @override
  Future<int> getTotalWalletBalance({JakartaDate? asOf}) async => 0;

  @override
  Future<WalletRecord?> getWallet(String walletId) async => null;

  @override
  Future<int> getWalletBalance(String walletId) async => 0;

  @override
  Future<WalletRecord> updateWallet(UpdateWalletCommand command) =>
      throw UnimplementedError();

  @override
  Stream<int> watchTotalWalletBalance({JakartaDate? asOf}) => Stream.value(0);

  @override
  Stream<int> watchWalletBalance(String walletId, {JakartaDate? asOf}) =>
      Stream.value(0);

  @override
  Stream<List<WalletRecord>> watchWallets({bool includeArchived = false}) =>
      Stream.value(const []);
}
