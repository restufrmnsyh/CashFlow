import 'dart:io';

import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repository_test_fixtures.dart';

void main() {
  late RepositoryTestHarness h;
  late _Ledger ledger;

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp(
      'cashflow_m3s_consent_',
    );
    h = RepositoryTestHarness.forFile(rootDir: directory);
    addTearDown(() async {
      await h.dispose();
      await directory.delete(recursive: true);
    });
    ledger = await _Ledger.seed(h);
  });

  test(
    'expense needs fresh owner, wallet, command and ledger consent',
    () async {
      final op = h.ids.newUuid();
      Future<TransactionRecord> expense({
        NegativeBalanceConsent? consent,
        int amount = 150,
        String? wallet,
        String? operation,
      }) => ledger.record(
        false,
        amount,
        wallet: wallet,
        op: operation ?? op,
        consent: consent,
      );

      final first = await ledger.rejected(() => expense(), [-50]);
      await ledger.rejected(() => expense(consent: first, amount: 151), [-51]);
      await ledger.rejected(
        () => expense(consent: first, wallet: ledger.b.id),
        [-50],
      );
      await ledger.rejected(
        () => expense(consent: first, operation: h.ids.newUuid()),
        [-50],
      );

      final other = RepositoryTestHarness.inMemory(
        owner: RepositoryTestHarness.ownerB,
      );
      addTearDown(other.dispose);
      final otherLedger = await _Ledger.seed(other);
      expect(otherLedger.a.id, ledger.a.id);
      await otherLedger.rejected(
        () => otherLedger.record(false, 150, op: op, consent: first),
        [-50],
      );

      // Equal balance, different ledger: an income and an offsetting expense.
      await ledger.record(true, 20);
      await ledger.record(false, 20);
      final unchangedBalance = await ledger.rejected(
        () => expense(consent: first),
        [-50],
      );
      await ledger.record(false, 30);
      final fresh = await ledger.rejected(
        () => expense(consent: unchangedBalance),
        [-80],
      );
      final saved = await expense(consent: fresh);
      expect(saved.negativeBalanceConfirmed, isTrue);
      expect(await h.wallets.getWalletBalance(ledger.a.id), -80);
      final afterCommit = await ledger.snapshot();
      expect((await expense(consent: fresh)).id, saved.id);
      await expectLater(
        expense(consent: fresh, amount: 151),
        throwsA(isA<DuplicateCommandConflictFailure>()),
      );
      expect(await ledger.snapshot(), afterCommit);
    },
  );

  test(
    'expense uses fresh balance when the wallet becomes sufficient',
    () async {
      final op = h.ids.newUuid();
      final first = await ledger.rejected(
        () => ledger.record(false, 150, op: op),
        [-50],
      );
      await ledger.record(true, 100);
      final saved = await ledger.record(false, 150, op: op, consent: first);
      expect(saved.negativeBalanceConfirmed, isFalse);
      final committed = await ledger.snapshot();
      expect(
        (await ledger.record(false, 150, op: op, consent: first)).id,
        saved.id,
      );
      expect(await ledger.snapshot(), committed);
    },
  );

  test(
    'editing expense requires a new projection after a wallet movement',
    () async {
      final saved = await ledger.record(false, 40);
      final op = h.ids.newUuid();
      Future<TransactionRecord> edit([NegativeBalanceConsent? consent]) =>
          h.transactions.updateTransaction(
            UpdateTransactionCommand(
              operationId: op,
              transactionId: saved.id,
              expectedLocalRevision: saved.localRevision,
              walletId: ledger.a.id,
              categoryId: ledger.expenseId,
              kind: TransactionKindValues.expense,
              amount: 150,
              occurredAt: saved.occurredAt,
              negativeBalanceConsent: consent,
            ),
          );
      final old = await ledger.rejected(edit, [-50]);
      await ledger.record(false, 10);
      final fresh = await ledger.rejected(() => edit(old), [-60]);
      await edit(fresh);
      expect(await h.wallets.getWalletBalance(ledger.a.id), -60);
    },
  );

  test(
    'wallet switch covers both negative wallets and rejects stale projections',
    () async {
      final income = await ledger.record(true, 100);
      await ledger.record(false, 170);
      final bExpense = await ledger.rejected(
        () => ledger.record(false, 180, wallet: ledger.b.id, op: _bExpenseOp),
        [-80],
      );
      await ledger.record(
        false,
        180,
        wallet: ledger.b.id,
        op: _bExpenseOp,
        consent: bExpense,
      );
      final op = h.ids.newUuid();
      Future<TransactionRecord> edit([NegativeBalanceConsent? consent]) =>
          h.transactions.updateTransaction(
            UpdateTransactionCommand(
              operationId: op,
              transactionId: income.id,
              expectedLocalRevision: income.localRevision,
              walletId: ledger.b.id,
              categoryId: ledger.incomeId,
              kind: TransactionKindValues.income,
              amount: 20,
              occurredAt: income.occurredAt,
              negativeBalanceConsent: consent,
            ),
          );
      final old = await ledger.rejected(edit, [-70, -60]);
      expect(old.projections.map((p) => p.walletId), [
        ledger.a.id,
        ledger.b.id,
      ]);
      await ledger.record(false, 10);
      final fresh = await ledger.rejected(() => edit(old), [-80, -60]);
      await edit(fresh);
      expect(await h.wallets.getWalletBalance(ledger.a.id), -80);
      expect(await h.wallets.getWalletBalance(ledger.b.id), -60);
    },
  );

  test(
    'income tombstone needs fresh consent and keeps its idempotent receipt',
    () async {
      final income = await ledger.record(true, 100);
      await ledger.record(false, 170);
      final op = h.ids.newUuid();
      Future<TransactionRecord> remove([NegativeBalanceConsent? consent]) =>
          h.transactions.deleteTransaction(
            DeleteTransactionCommand(
              operationId: op,
              transactionId: income.id,
              expectedLocalRevision: income.localRevision,
              negativeBalanceConsent: consent,
            ),
          );
      final old = await ledger.rejected(remove, [-70]);
      await ledger.record(false, 10);
      final fresh = await ledger.rejected(() => remove(old), [-80]);
      await remove(fresh);
      final committed = await ledger.snapshot();
      await remove(fresh);
      expect(await ledger.snapshot(), committed);
    },
  );

  for (final fee in [0, 5]) {
    test(
      'transfer fee $fee validates before provisioning and never duplicates',
      () async {
        final op = h.ids.newUuid();
        final feeOp = h.ids.newUuid();
        Future<TransferRecord> transfer([NegativeBalanceConsent? consent]) =>
            h.transfers.createTransfer(
              CreateTransferCommand(
                operationId: op,
                feeCategoryProvisionOperationId: feeOp,
                sourceWalletId: ledger.a.id,
                destinationWalletId: ledger.b.id,
                amount: 130,
                feeAmount: fee,
                occurredAt: h.clock.nowEpochMs(),
                negativeBalanceConsent: consent,
              ),
            );
        final old = await ledger.rejected(transfer, [-30 - fee]);
        await ledger.record(false, 10);
        final fresh = await ledger.rejected(() => transfer(old), [-40 - fee]);
        final saved = await transfer(fresh);
        final committed = await ledger.snapshot();
        expect((await transfer(fresh)).id, saved.id);
        expect(await ledger.snapshot(), committed);
        expect(await h.wallets.getWalletBalance(ledger.a.id), -40 - fee);
        expect(await h.wallets.getWalletBalance(ledger.b.id), 230);
        expect((await h.categories.getTransferFeeCategory()) != null, fee > 0);
      },
    );
  }

  test(
    'internal transfer reversal checks the latest destination balance',
    () async {
      final transfer = await h.transfers.createTransfer(
        CreateTransferCommand(
          operationId: h.ids.newUuid(),
          sourceWalletId: ledger.a.id,
          destinationWalletId: ledger.b.id,
          amount: 60,
          occurredAt: h.clock.nowEpochMs(),
        ),
      );
      await ledger.record(false, 130, wallet: ledger.b.id);
      final op = h.ids.newUuid();
      Future<TransferRecord> reverse([NegativeBalanceConsent? consent]) =>
          h.transfers.tombstoneTransferInternal(
            TombstoneTransferCommand(
              operationId: op,
              transferId: transfer.id,
              expectedLocalRevision: transfer.localRevision,
              negativeBalanceConsent: consent,
            ),
          );
      final old = await ledger.rejected(reverse, [-30]);
      await ledger.record(false, 10, wallet: ledger.b.id);
      final fresh = await ledger.rejected(() => reverse(old), [-40]);
      await reverse(fresh);
      expect(await h.wallets.getWalletBalance(ledger.a.id), 100);
      expect(await h.wallets.getWalletBalance(ledger.b.id), -40);
    },
  );

  test(
    'opening balance correction validates current ledger atomically',
    () async {
      await ledger.record(false, 70);
      final op = h.ids.newUuid();
      Future<WalletRecord> correct([NegativeBalanceConsent? consent]) =>
          h.wallets.updateWallet(
            UpdateWalletCommand(
              operationId: op,
              walletId: ledger.a.id,
              expectedLocalRevision: ledger.a.localRevision,
              name: ledger.a.name,
              type: ledger.a.type,
              initialBalance: 40,
              openedOn: ledger.a.openedOn,
              iconKey: ledger.a.iconKey,
              colorKey: ledger.a.colorKey,
              initialBalanceChangeConfirmed: true,
              negativeBalanceConsent: consent,
            ),
          );
      final old = await ledger.rejected(correct, [-30]);
      await ledger.record(false, 10);
      final fresh = await ledger.rejected(() => correct(old), [-40]);
      await correct(fresh);
      expect(await h.wallets.getWalletBalance(ledger.a.id), -40);
    },
  );
}

const _bExpenseOp = '11111111-1111-4111-8111-111111111123';

class _Ledger {
  _Ledger(this.h, this.a, this.b, this.incomeId, this.expenseId);
  final RepositoryTestHarness h;
  final WalletRecord a;
  final WalletRecord b;
  final String incomeId;
  final String expenseId;

  static Future<_Ledger> seed(RepositoryTestHarness h) async {
    Future<WalletRecord> wallet(String name) => h.wallets.createWallet(
      CreateWalletCommand(
        operationId: h.ids.newUuid(),
        name: name,
        type: WalletTypeValues.cash,
        initialBalance: 100,
        openedOn: JakartaDate(2026, 11, 1),
        iconKey: WalletIconKeyValues.cash,
        colorKey: ColorKeyValues.indigo,
      ),
    );
    Future<String> category(String name, String kind) async =>
        (await h.categories.createCategory(
          CreateCategoryCommand(
            operationId: h.ids.newUuid(),
            name: name,
            kind: kind,
            iconKey: CategoryIconKeyValues.income,
            colorKey: ColorKeyValues.green,
          ),
        )).id;
    return _Ledger(
      h,
      await wallet('A'),
      await wallet('B'),
      await category('Pemasukan', CategoryKindValues.income),
      await category('Pengeluaran', CategoryKindValues.expense),
    );
  }

  Future<TransactionRecord> record(
    bool income,
    int amount, {
    String? wallet,
    String? op,
    NegativeBalanceConsent? consent,
  }) => h.transactions.createTransaction(
    CreateTransactionCommand(
      operationId: op ?? h.ids.newUuid(),
      walletId: wallet ?? a.id,
      categoryId: income ? incomeId : expenseId,
      kind: income
          ? TransactionKindValues.income
          : TransactionKindValues.expense,
      amount: amount,
      occurredAt: h.clock.nowEpochMs(),
      negativeBalanceConsent: consent,
    ),
  );

  Future<List<Object>> snapshot() async => [
    await h.wallets.getWalletBalance(a.id),
    await h.wallets.getWalletBalance(b.id),
    await h.db.select(h.db.wallets).get(),
    await h.db.select(h.db.transactions).get(),
    await h.db.select(h.db.transfers).get(),
    await h.db.select(h.db.categories).get(),
    await h.db.select(h.db.entitySyncState).get(),
    await h.db.select(h.db.syncOutbox).get(),
    await h.db.select(h.db.outboxDependencies).get(),
  ];

  Future<NegativeBalanceConsent> rejected(
    Future<Object> Function() command,
    List<int> projected,
  ) async {
    final before = await snapshot();
    try {
      await command();
    } on NegativeBalanceConfirmationRequiredFailure catch (failure) {
      expect(
        failure.consent.projections.map((p) => p.projectedBalance),
        projected,
      );
      expect(await snapshot(), before);
      return failure.consent;
    }
    throw StateError('Expected consent requirement before committing.');
  }
}
