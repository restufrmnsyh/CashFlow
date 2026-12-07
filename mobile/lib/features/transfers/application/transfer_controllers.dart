import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/negative_balance_consent.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/quick_add.dart';
import '../../wallets/domain/wallet_models.dart';
import '../domain/transfer_models.dart';

/// Typed in-memory draft passed between `/transfers/new` and `/transfers/review`.
///
/// Never serialized into route URLs or query parameters.
@immutable
final class TransferDraft {
  const TransferDraft({
    required this.operationId,
    required this.feeCategoryProvisionOperationId,
    required this.sourceWalletId,
    required this.destinationWalletId,
    required this.amount,
    required this.feeAmount,
    required this.occurredAt,
    required this.occurredOn,
    required this.note,
    this.origin,
  });

  final String operationId;
  final String feeCategoryProvisionOperationId;
  final String sourceWalletId;
  final String destinationWalletId;
  final int amount;
  final int feeAmount;
  final int occurredAt;
  final JakartaDate occurredOn;
  final String note;
  final QuickAddOrigin? origin;

  /// Checked integer sum of transfer principal and optional admin fee.
  int get totalOutflow => MoneyMath.checkedAdd(amount, feeAmount);
}

@immutable
final class TransferDetailState {
  const TransferDetailState({
    required this.transfer,
    required this.sourceWallet,
    required this.destinationWallet,
    required this.sourceCurrentBalance,
    required this.destinationCurrentBalance,
  });

  final TransferRecord transfer;
  final WalletRecord? sourceWallet;
  final WalletRecord? destinationWallet;
  final int? sourceCurrentBalance;
  final int? destinationCurrentBalance;

  int get totalOutflow =>
      MoneyMath.checkedAdd(transfer.amount, transfer.feeAmount);
}

/// Reactive detail view model for a canonical transfer record, preserving
/// historical references to archived source or destination wallets.
///
/// Invalid UUIDs, missing, tombstoned, or foreign-owner IDs emit `null`.
final transferDetailProvider = StreamProvider.autoDispose
    .family<TransferDetailState?, String>((ref, transferId) {
      if (!isValidCanonicalUuid(transferId)) {
        return Stream.value(null);
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }
      final transferRepo = ref.watch(transferRepositoryProvider);
      final walletRepo = ref.watch(walletRepositoryProvider);
      final queryService = ref.watch(financialQueryServiceProvider);

      return _combine3<
        List<TransferRecord>,
        List<WalletRecord>,
        Map<String, int>,
        TransferDetailState?
      >(
        transferRepo.watchTransfers(),
        walletRepo.watchWallets(includeArchived: true),
        queryService.watchAllWalletBalances(includeArchived: true),
        (transfers, wallets, balances) {
          TransferRecord? target;
          for (final item in transfers) {
            if (item.id == transferId) {
              target = item;
              break;
            }
          }
          if (target == null) return null;

          WalletRecord? sourceWallet;
          WalletRecord? destWallet;
          for (final w in wallets) {
            if (w.id == target.sourceWalletId) sourceWallet = w;
            if (w.id == target.destinationWalletId) destWallet = w;
          }

          return TransferDetailState(
            transfer: target,
            sourceWallet: sourceWallet,
            destinationWallet: destWallet,
            sourceCurrentBalance: balances[target.sourceWalletId],
            destinationCurrentBalance: balances[target.destinationWalletId],
          );
        },
      );
    });

/// Re-entrancy-safe Riverpod controller for creating canonical transfers.
///
/// Screens must `ref.watch(transferMutationControllerProvider)` while mounted
/// so the controller remains alive across async negative-balance dialogs.
final transferMutationControllerProvider =
    NotifierProvider.autoDispose<TransferMutationController, bool>(
      TransferMutationController.new,
    );

class TransferMutationController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<TransferRecord> createTransfer({
    required String operationId,
    required String feeCategoryProvisionOperationId,
    required String sourceWalletId,
    required String destinationWalletId,
    required int amount,
    required int feeAmount,
    required int occurredAt,
    required JakartaDate occurredOn,
    required String note,
    NegativeBalanceConsent? negativeBalanceConsent,
  }) => _runGuarded(() {
    final repo = ref.read(transferRepositoryProvider);
    return repo.createTransfer(
      CreateTransferCommand(
        operationId: operationId,
        feeCategoryProvisionOperationId: feeCategoryProvisionOperationId,
        sourceWalletId: sourceWalletId,
        destinationWalletId: destinationWalletId,
        amount: amount,
        feeAmount: feeAmount,
        occurredAt: occurredAt,
        occurredOn: occurredOn,
        note: note,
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

Stream<R> _combine3<A, B, C, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  Stream<C> streamC,
  R Function(A a, B b, C c) combine,
) {
  late StreamController<R> controller;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  StreamSubscription<C>? subC;
  A? latestA;
  B? latestB;
  C? latestC;
  var hasA = false;
  var hasB = false;
  var hasC = false;

  void emitIfReady() {
    if (!hasA || !hasB || !hasC || controller.isClosed) return;
    try {
      controller.add(combine(latestA as A, latestB as B, latestC as C));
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
    },
    onCancel: () async {
      await subA?.cancel();
      await subB?.cancel();
      await subC?.cancel();
    },
  );
  return controller.stream;
}
