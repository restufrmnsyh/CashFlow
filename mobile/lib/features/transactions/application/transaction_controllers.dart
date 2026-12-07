import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/negative_balance_consent.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../categories/application/category_controllers.dart';
import '../../categories/domain/category_models.dart';
import '../../wallets/domain/wallet_models.dart';
import '../domain/transaction_models.dart';

@immutable
final class TransactionDetailState {
  const TransactionDetailState({
    required this.transaction,
    required this.wallet,
    required this.category,
    required this.currentWalletBalance,
  });

  final TransactionRecord transaction;
  final WalletRecord? wallet;
  final CategoryRecord? category;
  final int? currentWalletBalance;
}

/// Active, non-system categories eligible for creating/editing transactions of
/// [kind] (`'expense'` or `'income'`).
///
/// Archived categories and the protected `transfer_fee` system category are
/// excluded per `docs/BUSINESS_RULES.md`.
final selectableTransactionCategoriesProvider = Provider.autoDispose
    .family<AsyncValue<List<CategoryRecord>>, String>((ref, kind) {
      final resolvedKind = kind == TransactionKindValues.income
          ? CategoryKindValues.income
          : CategoryKindValues.expense;
      return ref
          .watch(allCategoriesProvider)
          .whenData(
            (all) => [
              for (final category in all)
                if (!category.isArchived &&
                    !category.isSystemCategory &&
                    category.kind == resolvedKind)
                  category,
            ],
          );
    });

/// Reactive single transaction record lookup for edit screens.
///
/// Invalid UUIDs, missing, tombstoned, or foreign-owner IDs emit `null`.
final transactionRecordProvider = StreamProvider.autoDispose
    .family<TransactionRecord?, String>((ref, transactionId) {
      if (!isValidCanonicalUuid(transactionId)) {
        return Stream.value(null);
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }
      final txRepo = ref.watch(transactionRepositoryProvider);
      return txRepo.watchTransactions().map((records) {
        for (final record in records) {
          if (record.id == transactionId) return record;
        }
        return null;
      });
    });

/// Reactive transaction detail state including historical archived wallet and
/// category references.
final transactionDetailProvider = StreamProvider.autoDispose
    .family<TransactionDetailState?, String>((ref, transactionId) {
      if (!isValidCanonicalUuid(transactionId)) {
        return Stream.value(null);
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }
      final txRepo = ref.watch(transactionRepositoryProvider);
      final walletRepo = ref.watch(walletRepositoryProvider);
      final categoryRepo = ref.watch(categoryRepositoryProvider);
      final queryService = ref.watch(financialQueryServiceProvider);

      return _combine4<
        List<TransactionRecord>,
        List<WalletRecord>,
        List<CategoryRecord>,
        Map<String, int>,
        TransactionDetailState?
      >(
        txRepo.watchTransactions(),
        walletRepo.watchWallets(includeArchived: true),
        categoryRepo.watchCategories(includeArchived: true),
        queryService.watchAllWalletBalances(includeArchived: true),
        (transactions, wallets, categories, balances) {
          TransactionRecord? target;
          for (final tx in transactions) {
            if (tx.id == transactionId) {
              target = tx;
              break;
            }
          }
          if (target == null) return null;

          WalletRecord? wallet;
          for (final w in wallets) {
            if (w.id == target.walletId) {
              wallet = w;
              break;
            }
          }
          CategoryRecord? category;
          for (final c in categories) {
            if (c.id == target.categoryId) {
              category = c;
              break;
            }
          }

          return TransactionDetailState(
            transaction: target,
            wallet: wallet,
            category: category,
            currentWalletBalance: balances[target.walletId],
          );
        },
      );
    });

/// Re-entrancy-safe application controller for transaction mutations.
///
/// Screens must `ref.watch(transactionMutationControllerProvider)` while
/// mounted so the controller remains alive across async confirmation modals.
final transactionMutationControllerProvider =
    NotifierProvider.autoDispose<TransactionMutationController, bool>(
      TransactionMutationController.new,
    );

class TransactionMutationController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<TransactionRecord> createTransaction({
    required String operationId,
    required String walletId,
    required String categoryId,
    required String kind,
    required int amount,
    required int occurredAt,
    required JakartaDate occurredOn,
    required String note,
    NegativeBalanceConsent? negativeBalanceConsent,
  }) => _runGuarded(() {
    final repo = ref.read(transactionRepositoryProvider);
    final command = CreateTransactionCommand(
      operationId: operationId,
      walletId: walletId,
      categoryId: categoryId,
      kind: kind,
      amount: amount,
      occurredAt: occurredAt,
      occurredOn: occurredOn,
      note: note,
      negativeBalanceConsent: negativeBalanceConsent,
    );
    return kind == TransactionKindValues.income
        ? repo.createIncome(command)
        : repo.createExpense(command);
  });

  Future<TransactionRecord> updateTransaction({
    required String operationId,
    required String transactionId,
    required int expectedLocalRevision,
    required String walletId,
    required String categoryId,
    required String kind,
    required int amount,
    required int occurredAt,
    required JakartaDate occurredOn,
    required String note,
    NegativeBalanceConsent? negativeBalanceConsent,
  }) => _runGuarded(() {
    final repo = ref.read(transactionRepositoryProvider);
    return repo.updateTransaction(
      UpdateTransactionCommand(
        operationId: operationId,
        transactionId: transactionId,
        expectedLocalRevision: expectedLocalRevision,
        walletId: walletId,
        categoryId: categoryId,
        kind: kind,
        amount: amount,
        occurredAt: occurredAt,
        occurredOn: occurredOn,
        note: note,
        negativeBalanceConsent: negativeBalanceConsent,
      ),
    );
  });

  Future<TransactionRecord> deleteTransaction({
    required String operationId,
    required String transactionId,
    required int expectedLocalRevision,
    NegativeBalanceConsent? negativeBalanceConsent,
  }) => _runGuarded(() {
    final repo = ref.read(transactionRepositoryProvider);
    return repo.deleteTransaction(
      DeleteTransactionCommand(
        operationId: operationId,
        transactionId: transactionId,
        expectedLocalRevision: expectedLocalRevision,
        negativeBalanceConsent: negativeBalanceConsent,
      ),
    );
  });

  Future<T> _runGuarded<T>(Future<T> Function() action) async {
    state = true;
    try {
      return await action();
    } finally {
      if (ref.mounted) {
        state = false;
      }
    }
  }
}

Stream<R> _combine4<A, B, C, D, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  Stream<C> streamC,
  Stream<D> streamD,
  R Function(A a, B b, C c, D d) combine,
) {
  late StreamController<R> controller;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  StreamSubscription<C>? subC;
  StreamSubscription<D>? subD;
  A? latestA;
  B? latestB;
  C? latestC;
  D? latestD;
  var hasA = false;
  var hasB = false;
  var hasC = false;
  var hasD = false;

  void emitIfReady() {
    if (!hasA || !hasB || !hasC || !hasD || controller.isClosed) return;
    try {
      controller.add(
        combine(latestA as A, latestB as B, latestC as C, latestD as D),
      );
    } catch (error, stackTrace) {
      controller.addError(error, stackTrace);
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = streamA.listen((value) {
        latestA = value;
        hasA = true;
        emitIfReady();
      }, onError: controller.addError);
      subB = streamB.listen((value) {
        latestB = value;
        hasB = true;
        emitIfReady();
      }, onError: controller.addError);
      subC = streamC.listen((value) {
        latestC = value;
        hasC = true;
        emitIfReady();
      }, onError: controller.addError);
      subD = streamD.listen((value) {
        latestD = value;
        hasD = true;
        emitIfReady();
      }, onError: controller.addError);
    },
    onCancel: () async {
      await subA?.cancel();
      await subB?.cancel();
      await subC?.cancel();
      await subD?.cancel();
    },
  );
  return controller.stream;
}
