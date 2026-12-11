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
import 'package:cashflow/features/settings/application/appearance.dart';
import 'package:cashflow/features/transfers/data/transfer_repository.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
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
    'duplicate submit is blocked on review; failed save retains state, reuses operationId and feeProvisionOpId on retry, and regenerates after form edit',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final completer = Completer<void>();
      final spy = _ControllableTransferRepository();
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
          transferRepositoryProvider.overrideWithValue(spy),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
        container.dispose();
        await tester.pump(Duration.zero);
      });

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
              initialBalance: 200000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.wallet,
              colorKey: ColorKeyValues.green,
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).push('/transfers/new');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), '150.000');
      await tester.tap(find.text('Dari dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(bca.name),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ke dompet'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(dana.name),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(1), '2.500');
      await tester.enterText(find.byType(TextFormField).at(2), 'Transfer uji');
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();

      // Rapid double tap while first submit is in flight
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pump();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pump();
      expect(spy.receivedCreateOpIds, hasLength(1));

      // First submit fails -> stays on review with error, no fake success
      completer.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Gagal menyimpan'), findsOneWidget);
      expect(find.text('Transfer tersimpan di perangkat.'), findsNothing);
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/transfers/review',
      );

      // Retry without changing draft -> EXACT SAME operationId & feeOpId reused
      spy.failNextCreate = true;
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pumpAndSettle();
      expect(spy.receivedCreateOpIds, hasLength(2));
      expect(spy.receivedCreateOpIds[1], spy.receivedCreateOpIds[0]);
      expect(spy.receivedFeeOpIds[1], spy.receivedFeeOpIds[0]);

      // Go back, edit draft, proceed to review -> NEW operationId & feeOpId generated
      await tester.ensureVisible(find.text('Kembali ubah'));
      await tester.tap(find.text('Kembali ubah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Transfer uji revisi',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();

      spy.failNextCreate = false;
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pumpAndSettle();

      expect(spy.receivedCreateOpIds, hasLength(3));
      expect(spy.receivedCreateOpIds[2], isNot(spy.receivedCreateOpIds[0]));
      expect(spy.receivedFeeOpIds[2], isNot(spy.receivedFeeOpIds[0]));
      expect(find.text('Transfer tersimpan di perangkat.'), findsOneWidget);
    },
  );

  testWidgets(
    'injected storage fault rolls back transfer, auto-provisioned transfer_fee category, and outbox atomically while retaining review UI',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      var shouldFault = false;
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
                if (shouldFault &&
                    stage == MutationFaultStage.beforeOutboxInsert) {
                  throw const DatabaseWriteFailure(
                    'Simulasi kegagalan penyimpanan transfer.',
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

      final db = container.read(requiredOwnerDatabaseProvider);
      final outboxBefore = await db.select(db.syncOutbox).get();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CashFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).push('/transfers/new');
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
      await tester.ensureVisible(find.text('Lanjutkan'));
      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();

      // Enable fault before outbox insert -> BOTH transfer and auto-provisioned
      // transfer_fee category must roll back atomically!
      shouldFault = true;
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(appRouterProvider).state.uri.path,
        '/transfers/review',
      );
      expect(find.text('Transfer tersimpan di perangkat.'), findsNothing);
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
        1000000,
      );
      expect(
        await container
            .read(walletRepositoryProvider)
            .getWalletBalance(dana.id),
        500000,
      );
    },
  );

  testWidgets(
    'dirty transfer form Back and Cancel prompt discard confirmation with zero DB writes',
    (tester) async {
      viewport(tester, 360);
      final container = await pumpCashFlow(tester, clock: fixedClock);
      final router = container.read(appRouterProvider);

      router.push('/transfers/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '125.000');
      await tester.pump();
      tester.testTextInput.hide();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);

      await tester.tap(find.text('Lanjut mengisi'));
      await tester.pumpAndSettle();
      expect(find.text('125.000'), findsOneWidget);

      await tester.ensureVisible(find.text('Batal'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang perubahan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/home');
      expect(
        await container.read(transferRepositoryProvider).watchTransfers().first,
        isEmpty,
      );
    },
  );

  testWidgets(
    'Owner B cannot view Owner A transfer detail and non-UUID route returns neutral unavailable state',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      viewport(tester, 390);
      final ids = const UuidV4Generator();
      final sharedFactory = const InMemoryOwnerDatabaseFactory();

      // Seed transfer under Owner A
      final containerA = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appearanceStoreProvider.overrideWithValue(MemoryAppearanceStore()),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(sharedFactory),
          cashFlowClockProvider.overrideWithValue(fixedClock),
          activeOwnerIdentityProvider.overrideWithValue(
            OwnerIdentity.parse('11111111-1111-4111-8111-111111111111'),
          ),
        ],
      );
      addTearDown(() async {
        containerA.dispose();
        await tester.pump(Duration.zero);
      });

      final w1 = await containerA
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet A1',
              type: WalletTypeValues.bank,
              initialBalance: 500000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
      final w2 = await containerA
          .read(walletRepositoryProvider)
          .createWallet(
            CreateWalletCommand(
              operationId: ids.newUuid(),
              name: 'Dompet A2',
              type: WalletTypeValues.cash,
              initialBalance: 100000,
              openedOn: JakartaDate(2026, 11, 1),
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );
      final ownerATransfer = await containerA
          .read(transferRepositoryProvider)
          .createTransfer(
            CreateTransferCommand(
              operationId: ids.newUuid(),
              sourceWalletId: w1.id,
              destinationWalletId: w2.id,
              amount: 100000,
              feeAmount: 2500,
              occurredAt: fixedClock.nowEpochMs(),
              occurredOn: fixedClock.todayJakarta(),
              note: 'Rahasia Owner A',
            ),
          );

      // Open Owner B and attempt to inspect Owner A's transfer UUID and non-UUID
      final containerB = await pumpCashFlow(tester, clock: fixedClock);
      final routerB = containerB.read(appRouterProvider);

      routerB.push('/transfers/${ownerATransfer.id}');
      await tester.pumpAndSettle();
      expect(find.text('Transfer tidak ditemukan'), findsOneWidget);
      expect(find.text('Rahasia Owner A'), findsNothing);
      expect(find.text('Dompet A1'), findsNothing);

      routerB.push('/transfers/topup');
      await tester.pumpAndSettle();
      expect(find.text('Transfer tidak ditemukan'), findsOneWidget);
    },
  );

  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    testWidgets(
      '$mode blocks /transfers/new, /transfers/review, and /transfers/:id without opening debug database',
      (tester) async {
        final container = await pumpCashFlow(tester, mode: mode);
        final router = container.read(appRouterProvider);
        expect(container.read(ownerDatabaseProvider), isNull);

        for (final path in [
          '/transfers/new',
          '/transfers/review',
          '/transfers/11111111-1111-4111-8111-111111111111',
        ]) {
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
    for (final textScale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'transfer form, review, and detail pass overflow, keyboard scroll, and 48px a11y guidelines ($width / ${textScale}x / dark=$dark)',
          (tester) async {
            viewport(tester, width);
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            final semantics = tester.ensureSemantics();
            try {
              final container = await pumpCashFlow(
                tester,
                store: MemoryAppearanceStore()
                  ..value = dark
                      ? AppearancePreference.dark
                      : AppearancePreference.light,
                clock: fixedClock,
              );

              final ids = const UuidV4Generator();
              final bca = await container
                  .read(walletRepositoryProvider)
                  .createWallet(
                    CreateWalletCommand(
                      operationId: ids.newUuid(),
                      name: 'Rekening Utama',
                      type: WalletTypeValues.bank,
                      initialBalance: 1500000,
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
                      name: 'Dompet Digital',
                      type: WalletTypeValues.ewallet,
                      initialBalance: 250000,
                      openedOn: JakartaDate(2026, 11, 1),
                      iconKey: WalletIconKeyValues.wallet,
                      colorKey: ColorKeyValues.green,
                    ),
                  );
              final router = container.read(appRouterProvider);

              // 1) /transfers/new + keyboard scroll + a11y
              router.push('/transfers/new');
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );

              await tester.enterText(
                find.byType(TextFormField).at(0),
                '100.000',
              );
              await tester.tap(find.text('Dari dompet'));
              await tester.pumpAndSettle();
              await tester.tap(
                find.descendant(
                  of: find.byType(BottomSheet),
                  matching: find.text(bca.name),
                ),
              );
              await tester.pumpAndSettle();
              await tester.tap(find.text('Ke dompet'));
              await tester.pumpAndSettle();
              await tester.tap(
                find.descendant(
                  of: find.byType(BottomSheet),
                  matching: find.text(dana.name),
                ),
              );
              await tester.pumpAndSettle();
              await tester.enterText(find.byType(TextFormField).at(1), '2.500');

              tester.view.viewInsets = const FakeViewPadding(bottom: 300);
              addTearDown(tester.view.resetViewInsets);
              await tester.pump();
              await tester.ensureVisible(find.text('Lanjutkan'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              tester.view.resetViewInsets();
              await tester.pumpAndSettle();

              // 2) /transfers/review + a11y
              await tester.ensureVisible(find.text('Lanjutkan'));
              await tester.tap(find.text('Lanjutkan'));
              await tester.pumpAndSettle();
              expect(router.state.uri.path, '/transfers/review');
              expect(tester.takeException(), isNull);
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );

              // 3) Confirm -> /transfers/:id + a11y
              await tester.ensureVisible(
                find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
              );
              await tester.tap(
                find.widgetWithText(FilledButton, 'Konfirmasi transfer'),
              );
              await tester.pumpAndSettle();
              expect(router.state.uri.path, startsWith('/transfers/'));
              expect(tester.takeException(), isNull);
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }
}

class _ControllableTransferRepository implements TransferRepository {
  Future<void>? delayNextCreate;
  bool failNextCreate = false;
  final List<String> receivedCreateOpIds = [];
  final List<String?> receivedFeeOpIds = [];
  final List<TransferRecord> _records = [];

  @override
  Future<TransferRecord> createTransfer(CreateTransferCommand command) async {
    receivedCreateOpIds.add(command.operationId);
    receivedFeeOpIds.add(command.feeCategoryProvisionOperationId);
    final delay = delayNextCreate;
    delayNextCreate = null;
    if (delay != null) await delay;
    if (failNextCreate) {
      throw const DatabaseWriteFailure(
        'Gagal menyimpan perubahan ke database lokal.',
      );
    }
    final record = TransferRecord(
      id: const UuidV4Generator().newUuid(),
      userId: '00000000-0000-4000-8000-000000000001',
      sourceWalletId: command.sourceWalletId,
      destinationWalletId: command.destinationWalletId,
      amount: command.amount,
      feeAmount: command.feeAmount,
      feeCategoryId: command.feeAmount > 0
          ? const UuidV4Generator().newUuid()
          : null,
      occurredAt: command.occurredAt,
      occurredOn:
          command.occurredOn ?? JakartaDate.fromUtcEpochMs(command.occurredAt),
      note: command.note,
      negativeBalanceConfirmed: command.negativeBalanceConsent != null,
      createdAt: command.occurredAt,
      updatedAt: command.occurredAt,
      deletedAt: null,
      version: 0,
      localRevision: 1,
    );
    _records.add(record);
    return record;
  }

  @override
  Future<TransferRecord?> getTransfer(String transferId) async =>
      _records.where((t) => t.id == transferId).firstOrNull;

  @override
  Stream<List<TransferRecord>> watchTransfers({
    MonthPeriod? period,
    String? walletId,
  }) => Stream.value(List<TransferRecord>.unmodifiable(_records));

  @override
  Future<TransferRecord> tombstoneTransferInternal(
    TombstoneTransferCommand command,
  ) => throw UnimplementedError();
}
