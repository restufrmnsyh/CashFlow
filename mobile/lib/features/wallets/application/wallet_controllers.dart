import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/negative_balance_consent.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../categories/domain/category_models.dart';
import '../domain/wallet_models.dart';

@immutable
final class WalletWithBalance {
  const WalletWithBalance({required this.wallet, required this.balance});

  final WalletRecord wallet;
  final int balance;
}

@immutable
final class WalletListState {
  const WalletListState({
    required this.activeWallets,
    required this.archivedWallets,
    required this.totalBalance,
  });

  const WalletListState.empty()
    : activeWallets = const [],
      archivedWallets = const [],
      totalBalance = 0;

  final List<WalletWithBalance> activeWallets;
  final List<WalletWithBalance> archivedWallets;
  final int totalBalance;

  bool get isEmpty => activeWallets.isEmpty && archivedWallets.isEmpty;
}

@immutable
final class WalletDetailState {
  const WalletDetailState({
    required this.wallet,
    required this.currentBalance,
    required this.history,
    required this.walletsById,
    required this.categoriesById,
  });

  final WalletRecord wallet;
  final int currentBalance;
  final List<ActivityEvent> history;
  final Map<String, WalletRecord> walletsById;
  final Map<String, CategoryRecord> categoriesById;
}

/// Reactive owner-scoped list of active + archived wallets with derived balances.
///
/// Total balance always includes archived wallets per `docs/BUSINESS_RULES.md`.
final walletListProvider = StreamProvider.autoDispose<WalletListState>((ref) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream.value(const WalletListState.empty());
  }
  final walletRepo = ref.watch(walletRepositoryProvider);
  final queryService = ref.watch(financialQueryServiceProvider);

  return _combine2<List<WalletRecord>, Map<String, int>, WalletListState>(
    walletRepo.watchWallets(includeArchived: true),
    queryService.watchAllWalletBalances(includeArchived: true),
    (wallets, balances) {
      final active = <WalletWithBalance>[];
      final archived = <WalletWithBalance>[];
      final allBalances = <int>[];
      for (final wallet in wallets) {
        final balance = balances[wallet.id] ?? wallet.initialBalance;
        allBalances.add(balance);
        final item = WalletWithBalance(wallet: wallet, balance: balance);
        if (wallet.isArchived) {
          archived.add(item);
        } else {
          active.add(item);
        }
      }
      return WalletListState(
        activeWallets: active,
        archivedWallets: archived,
        totalBalance: MoneyMath.checkedSum(allBalances),
      );
    },
  );
});

/// Reactive count of active wallets for the current owner (null while loading).
final activeWalletCountProvider = Provider.autoDispose<int?>((ref) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) return null;
  return ref.watch(walletListProvider).asData?.value.activeWallets.length;
});

/// Reactive detail view model for a single owner-scoped wallet.
///
/// Invalid UUIDs, deleted wallets, or wallets belonging to another owner emit
/// `null` so the UI displays a neutral unavailable screen.
final walletDetailProvider = StreamProvider.autoDispose
    .family<WalletDetailState?, String>((ref, walletId) {
      if (!isValidCanonicalUuid(walletId)) {
        return Stream.value(null);
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }
      final walletRepo = ref.watch(walletRepositoryProvider);
      final categoryRepo = ref.watch(categoryRepositoryProvider);
      final queryService = ref.watch(financialQueryServiceProvider);

      return _combine4<
        List<WalletRecord>,
        Map<String, int>,
        List<ActivityEvent>,
        List<CategoryRecord>,
        WalletDetailState?
      >(
        walletRepo.watchWallets(includeArchived: true),
        queryService.watchAllWalletBalances(includeArchived: true),
        queryService.watchActivityHistory(walletId: walletId),
        categoryRepo.watchCategories(includeArchived: true),
        (wallets, balances, history, categories) {
          WalletRecord? target;
          final walletsById = <String, WalletRecord>{};
          for (final w in wallets) {
            walletsById[w.id] = w;
            if (w.id == walletId) {
              target = w;
            }
          }
          if (target == null) return null;
          final categoriesById = <String, CategoryRecord>{
            for (final c in categories) c.id: c,
          };
          return WalletDetailState(
            wallet: target,
            currentBalance: balances[target.id] ?? target.initialBalance,
            history: history,
            walletsById: walletsById,
            categoriesById: categoriesById,
          );
        },
      );
    });

/// Reactive single wallet record for edit screens.
final walletRecordProvider = StreamProvider.autoDispose
    .family<WalletRecord?, String>((ref, walletId) {
      if (!isValidCanonicalUuid(walletId)) {
        return Stream.value(null);
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return Stream.value(null);
      }
      final walletRepo = ref.watch(walletRepositoryProvider);
      return walletRepo.watchWallets(includeArchived: true).map((wallets) {
        for (final w in wallets) {
          if (w.id == walletId) return w;
        }
        return null;
      });
    });

/// Re-entrancy-safe application controller for wallet mutations.
final walletMutationControllerProvider =
    NotifierProvider.autoDispose<WalletMutationController, bool>(
      WalletMutationController.new,
    );

class WalletMutationController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<WalletRecord> createWallet({
    required String operationId,
    required String name,
    required String type,
    required int initialBalance,
    required JakartaDate openedOn,
    required String iconKey,
    required String colorKey,
  }) => _runGuarded(() {
    final repo = ref.read(walletRepositoryProvider);
    return repo.createWallet(
      CreateWalletCommand(
        operationId: operationId,
        name: name,
        type: type,
        initialBalance: initialBalance,
        openedOn: openedOn,
        iconKey: iconKey,
        colorKey: colorKey,
      ),
    );
  });

  Future<WalletRecord> updateWallet({
    required String operationId,
    required String walletId,
    required int expectedLocalRevision,
    required String name,
    required String type,
    required int initialBalance,
    required JakartaDate openedOn,
    required String iconKey,
    required String colorKey,
    bool initialBalanceChangeConfirmed = false,
    NegativeBalanceConsent? negativeBalanceConsent,
  }) => _runGuarded(() {
    final repo = ref.read(walletRepositoryProvider);
    return repo.updateWallet(
      UpdateWalletCommand(
        operationId: operationId,
        walletId: walletId,
        expectedLocalRevision: expectedLocalRevision,
        name: name,
        type: type,
        initialBalance: initialBalance,
        openedOn: openedOn,
        iconKey: iconKey,
        colorKey: colorKey,
        initialBalanceChangeConfirmed: initialBalanceChangeConfirmed,
        negativeBalanceConsent: negativeBalanceConsent,
      ),
    );
  });

  Future<WalletRecord> archiveWallet({
    required String operationId,
    required String walletId,
    required int expectedLocalRevision,
  }) => _runGuarded(() {
    final repo = ref.read(walletRepositoryProvider);
    return repo.archiveWallet(
      ArchiveWalletCommand(
        operationId: operationId,
        walletId: walletId,
        expectedLocalRevision: expectedLocalRevision,
      ),
    );
  });

  Future<WalletRecord> unarchiveWallet({
    required String operationId,
    required String walletId,
    required int expectedLocalRevision,
  }) => _runGuarded(() {
    final repo = ref.read(walletRepositoryProvider);
    return repo.unarchiveWallet(
      UnarchiveWalletCommand(
        operationId: operationId,
        walletId: walletId,
        expectedLocalRevision: expectedLocalRevision,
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

Stream<R> _combine2<A, B, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  R Function(A a, B b) combine,
) {
  late StreamController<R> controller;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  A? latestA;
  B? latestB;
  var hasA = false;
  var hasB = false;

  void emitIfReady() {
    if (!hasA || !hasB || controller.isClosed) return;
    try {
      controller.add(combine(latestA as A, latestB as B));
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
    },
    onCancel: () async {
      await subA?.cancel();
      await subB?.cancel();
    },
  );
  return controller.stream;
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
