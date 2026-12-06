import 'dart:io';

import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'repository_test_fixtures.dart';

void main() {
  group('Atomicity and rollback on injected faults', () {
    for (final stage in MutationFaultStage.values) {
      test(
        'rolls back domain, sync_state, outbox, and dependencies when fault hits $stage',
        () async {
          var armed = false;
          final h = RepositoryTestHarness.inMemory(
            faultInjector: (currentStage) {
              if (armed && currentStage == stage) {
                throw StateError('Injected fault at $stage');
              }
            },
          );
          addTearDown(h.dispose);

          // Seed parent wallet and category first (so child transaction has parent dependencies).
          final wallet = await h.wallets.createWallet(
            CreateWalletCommand(
              operationId: h.ids.newUuid(),
              name: 'BCA',
              type: WalletTypeValues.bank,
              initialBalance: 1000000,
              openedOn: JakartaDate(2026, 10, 1),
              iconKey: WalletIconKeyValues.bank,
              colorKey: ColorKeyValues.indigo,
            ),
          );
          final category = await h.categories.createCategory(
            CreateCategoryCommand(
              operationId: h.ids.newUuid(),
              name: 'Makanan',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
            ),
          );

          final txCountBefore =
              (await h.db.select(h.db.transactions).get()).length;
          final syncStateBefore =
              (await h.db.select(h.db.entitySyncState).get()).length;
          final outboxBefore =
              (await h.db.select(h.db.syncOutbox).get()).length;
          final depsBefore =
              (await h.db.select(h.db.outboxDependencies).get()).length;

          armed = true;
          await expectLater(
            () => h.transactions.createExpense(
              CreateTransactionCommand(
                operationId: h.ids.newUuid(),
                walletId: wallet.id,
                categoryId: category.id,
                kind: TransactionKindValues.expense,
                amount: 50000,
                occurredAt: h.clock.nowEpochMs(),
                note: 'Harus rollback',
              ),
            ),
            throwsA(isA<DatabaseWriteFailure>()),
          );
          armed = false;

          // Every single table MUST be completely unchanged after rollback!
          expect(
            await h.db.select(h.db.transactions).get(),
            hasLength(txCountBefore),
          );
          expect(
            await h.db.select(h.db.entitySyncState).get(),
            hasLength(syncStateBefore),
          );
          expect(
            await h.db.select(h.db.syncOutbox).get(),
            hasLength(outboxBefore),
          );
          expect(
            await h.db.select(h.db.outboxDependencies).get(),
            hasLength(depsBefore),
          );
          expect(await h.wallets.getWalletBalance(wallet.id), 1000000);
        },
      );
    }

    test('rolls back auto-provisioned transfer_fee category and transfer together on fault', () async {
      var armed = false;
      final h = RepositoryTestHarness.inMemory(
        faultInjector: (stage) {
          if (armed && stage == MutationFaultStage.beforeDependencyInsert) {
            throw StateError('Injected fault on transfer dependency insert');
          }
        },
      );
      addTearDown(h.dispose);

      final bca = await h.wallets.createWallet(
        CreateWalletCommand(
          operationId: h.ids.newUuid(),
          name: 'BCA',
          type: WalletTypeValues.bank,
          initialBalance: 1000000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.bank,
          colorKey: ColorKeyValues.indigo,
        ),
      );
      final dana = await h.wallets.createWallet(
        CreateWalletCommand(
          operationId: h.ids.newUuid(),
          name: 'DANA',
          type: WalletTypeValues.ewallet,
          initialBalance: 500000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.wallet,
          colorKey: ColorKeyValues.indigo,
        ),
      );

      expect(await h.categories.getTransferFeeCategory(), isNull);
      final outboxBefore = (await h.db.select(h.db.syncOutbox).get()).length;

      armed = true;
      await expectLater(
        () => h.transfers.createTransfer(
          CreateTransferCommand(
            operationId: h.ids.newUuid(),
            sourceWalletId: bca.id,
            destinationWalletId: dana.id,
            amount: 200000,
            feeAmount: 2500,
            occurredAt: h.clock.nowEpochMs(),
          ),
        ),
        throwsA(isA<DatabaseWriteFailure>()),
      );
      armed = false;

      // Both the auto-provisioned transfer_fee category AND the transfer rolled back!
      expect(await h.categories.getTransferFeeCategory(), isNull);
      expect(await h.db.select(h.db.transfers).get(), isEmpty);
      expect(await h.db.select(h.db.syncOutbox).get(), hasLength(outboxBefore));
      expect(await h.db.select(h.db.outboxDependencies).get(), isEmpty);
      expect(await h.wallets.getWalletBalance(bca.id), 1000000);
      expect(await h.wallets.getWalletBalance(dana.id), 500000);
    });
  });

  group('Operation idempotency, revisions, sealing, and predecessor chains', () {
    late RepositoryTestHarness h;
    late WalletRecord wallet;
    late CategoryRecord food;

    setUp(() async {
      h = RepositoryTestHarness.inMemory();
      wallet = await h.wallets.createWallet(
        CreateWalletCommand(
          operationId: h.ids.newUuid(),
          name: 'Tunai',
          type: WalletTypeValues.cash,
          initialBalance: 1000000,
          openedOn: JakartaDate(2026, 10, 1),
          iconKey: WalletIconKeyValues.cash,
          colorKey: ColorKeyValues.green,
        ),
      );
      food = await h.categories.createCategory(
        CreateCategoryCommand(
          operationId: h.ids.newUuid(),
          name: 'Makanan',
          kind: CategoryKindValues.expense,
          iconKey: CategoryIconKeyValues.food,
          colorKey: ColorKeyValues.amber,
        ),
      );
    });

    tearDown(() async {
      await h.dispose();
    });

    test('deduplicates identical operationId and rejects payload mismatch on reuse', () async {
      final opId = h.ids.newUuid();
      final txId = h.ids.newUuid();
      final cmd = CreateTransactionCommand(
        operationId: opId,
        transactionId: txId,
        walletId: wallet.id,
        categoryId: food.id,
        kind: TransactionKindValues.expense,
        amount: 35000,
        occurredAt: h.clock.nowEpochMs(),
        note: 'Makan siang',
      );

      final first = await h.transactions.createExpense(cmd);
      final second = await h.transactions.createExpense(cmd);

      expect(second.id, first.id);
      expect(await h.wallets.getWalletBalance(wallet.id), 965000);
      expect(await h.db.select(h.db.transactions).get(), hasLength(1));

      // Reusing the same operationId with a different amount MUST be rejected.
      await expectLater(
        () => h.transactions.createExpense(
          CreateTransactionCommand(
            operationId: opId,
            transactionId: txId,
            walletId: wallet.id,
            categoryId: food.id,
            kind: TransactionKindValues.expense,
            amount: 45000,
            occurredAt: h.clock.nowEpochMs(),
            note: 'Makan siang',
          ),
        ),
        throwsA(isA<DuplicateCommandConflictFailure>()),
      );
      expect(await h.wallets.getWalletBalance(wallet.id), 965000);
    });

    test('rejects stale revision, preserves server_version, and appends without mutating sealed ops', () async {
      final createOpId = h.ids.newUuid();
      final tx = await h.transactions.createExpense(
        CreateTransactionCommand(
          operationId: createOpId,
          walletId: wallet.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 35000,
          occurredAt: h.clock.nowEpochMs(),
          note: 'Awal',
        ),
      );

      // Simulate M6 sealing the create operation in flight (base_version + payload_hash + sealed_at).
      const sampleHash =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      await (h.db.update(
        h.db.syncOutbox,
      )..where((t) => t.operationId.equals(createOpId))).write(
        SyncOutboxCompanion(
          baseVersion: const Value(0),
          payloadHash: const Value(sampleHash),
          sealedAt: Value(h.clock.nowEpochMs()),
          status: const Value(OutboxStatusValues.sending),
        ),
      );

      // Local edit while previous op is sealed/in-flight appends a successor row.
      final editOpId = h.ids.newUuid();
      final edited = await h.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: editOpId,
          transactionId: tx.id,
          expectedLocalRevision: 1,
          walletId: wallet.id,
          categoryId: food.id,
          kind: TransactionKindValues.expense,
          amount: 40000,
          occurredAt: tx.occurredAt,
          note: 'Diubah',
        ),
      );

      expect(edited.localRevision, 2);
      expect(edited.version, 0); // server_version MUST NOT increment locally!

      // Sync state check: local_revision = 2, server_version still 0.
      final state = await (h.db.select(
        h.db.entitySyncState,
      )..where((t) => t.entityId.equals(tx.id))).getSingle();
      expect(state.localRevision, 2);
      expect(state.serverVersion, 0);
      expect(state.acknowledgedLocalRevision, 0);
      expect(state.dirty, isTrue);

      // Sealed create op was NOT modified; new edit op links predecessor_operation_id!
      final ops =
          await (h.db.select(h.db.syncOutbox)
                ..where((t) => t.entityId.equals(tx.id))
                ..orderBy([(t) => OrderingTerm.asc(t.localRevision)]))
              .get();
      expect(ops, hasLength(2));
      expect(ops[0].operationId, createOpId);
      expect(ops[0].payloadHash, sampleHash);
      expect(ops[0].status, OutboxStatusValues.sending);
      expect(ops[1].operationId, editOpId);
      expect(ops[1].predecessorOperationId, createOpId);
      expect(ops[1].status, OutboxStatusValues.waiting);
      expect(ops[1].baseVersion, isNull);

      // Stale revision (using old revision 1 again) MUST fail with StaleRevisionFailure.
      await expectLater(
        () => h.transactions.updateTransaction(
          UpdateTransactionCommand(
            operationId: h.ids.newUuid(),
            transactionId: tx.id,
            expectedLocalRevision: 1,
            walletId: wallet.id,
            categoryId: food.id,
            kind: TransactionKindValues.expense,
            amount: 50000,
            occurredAt: tx.occurredAt,
            note: 'Basi',
          ),
        ),
        throwsA(
          isA<StaleRevisionFailure>()
              .having((e) => e.expectedRevision, 'expectedRevision', 1)
              .having((e) => e.actualRevision, 'actualRevision', 2),
        ),
      );
    });
  });

  group('File-backed persistence across close and reopen', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cashflow_m2b_file_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('retains domain records, balances, sync_outbox, and dependencies after reopen', () async {
      final first = RepositoryTestHarness.forFile(rootDir: tempDir);
      final base = await seedReconciledBusinessRulesBaseline(first);
      final pendingBefore = await first.queries.getPendingSyncCount();
      expect(pendingBefore, greaterThan(0));
      await first.dispose();

      // Reopen exact same owner database from disk.
      final reopened = RepositoryTestHarness.forFile(rootDir: tempDir);
      addTearDown(reopened.dispose);

      await reopened.db.verifyIntegrity();
      expect(await reopened.wallets.getWalletBalance(base.bca.id), 2450000);
      expect(await reopened.wallets.getTotalWalletBalance(), 5245000);
      expect(await reopened.queries.getPendingSyncCount(), pendingBefore);
      expect(
        await reopened.db.select(reopened.db.outboxDependencies).get(),
        isNotEmpty,
      );
      expect(
        (await reopened.safeToSpend.calculateSafeToSpend()).dailyAllowance,
        84000,
      );
    });
  });
}
