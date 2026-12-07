import 'package:drift/drift.dart';

import '../constants/cashflow_constants.dart';
import '../errors/financial_failure.dart';
import '../utils/jakarta_date.dart';
import '../utils/money_math.dart';
import 'app_database.dart';

/// Shared owner-scoped financial read and reactive query service built over
/// M2A's derived views (`wallet_movements`, `expense_events`, `activity_events`).
///
/// All monetary aggregations are computed in Dart using [MoneyMath.checkedSum]
/// rather than raw SQL `SUM` so integer overflow is detected deterministically
/// against `±1.000.000.000.000.000`.
class FinancialQueryService {
  FinancialQueryService(this.db);

  final AppDatabase db;

  String get ownerId => db.owner.userId;

  void _assertOpen() {
    if (db.isClosed) {
      throw const DatabaseLifecycleFailure();
    }
  }

  /// Computes a single wallet's balance (current, or as of [asOf] inclusive).
  ///
  /// Includes `initial_balance` once iff `opened_on <= asOf` (or always when
  /// [asOf] is omitted). Archived wallets retain their balance.
  Future<int> getWalletBalance(String walletId, {JakartaDate? asOf}) async {
    _assertOpen();
    final wallet =
        await (db.select(db.wallets)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.id.equals(walletId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (wallet == null) {
      throw const EntityNotFoundFailure('Dompet tidak ditemukan.');
    }

    final movements = await _fetchWalletMovementAmounts(
      walletId: walletId,
      asOf: asOf,
    );
    return _computeWalletBalanceFromRows(
      wallet: wallet,
      movementAmounts: movements,
      asOf: asOf,
    );
  }

  /// Reactive stream of a single wallet's derived balance.
  ///
  /// Re-evaluates automatically whenever `wallets`, `transactions`, or
  /// `transfers` change.
  Stream<int> watchWalletBalance(String walletId, {JakartaDate? asOf}) {
    _assertOpen();
    final asOfIso = asOf?.toIsoDate();
    final query = db.customSelect(
      '''
      SELECT id, initial_balance, opened_on
      FROM wallets
      WHERE user_id = ? AND id = ? AND deleted_at IS NULL
      ''',
      variables: [Variable.withString(ownerId), Variable.withString(walletId)],
      readsFrom: {db.wallets, db.transactions, db.transfers},
    );

    return query.watch().asyncMap((walletRows) async {
      _assertOpen();
      if (walletRows.isEmpty) {
        throw const EntityNotFoundFailure('Dompet tidak ditemukan.');
      }
      final row = walletRows.single;
      final openedOn = JakartaDate.parse(row.read<String>('opened_on'));
      final initialBalance = row.read<int>('initial_balance');
      final includeOpening = asOf == null || openedOn.isOnOrBefore(asOf);

      final moveRows = await db
          .customSelect(
            asOfIso == null
                ? 'SELECT signed_amount FROM wallet_movements '
                      'WHERE user_id = ? AND wallet_id = ?'
                : 'SELECT signed_amount FROM wallet_movements '
                      'WHERE user_id = ? AND wallet_id = ? AND occurred_on <= ?',
            variables: [
              Variable.withString(ownerId),
              Variable.withString(walletId),
              if (asOfIso != null) Variable.withString(asOfIso),
            ],
            readsFrom: {db.transactions, db.transfers},
          )
          .get();

      return MoneyMath.checkedSum([
        if (includeOpening) initialBalance,
        for (final m in moveRows) m.read<int>('signed_amount'),
      ]);
    });
  }

  /// Computes balances for all non-deleted wallets (keyed by `walletId`).
  ///
  /// Set [includeArchived] to `true` (default) for total net worth because
  /// archiving a wallet never removes money.
  Future<Map<String, int>> getAllWalletBalances({
    JakartaDate? asOf,
    bool includeArchived = true,
  }) async {
    _assertOpen();
    final walletQuery = db.select(db.wallets)
      ..where((t) {
        var predicate = t.userId.equals(ownerId) & t.deletedAt.isNull();
        if (!includeArchived) {
          predicate = predicate & t.archivedAt.isNull();
        }
        return predicate;
      });
    final wallets = await walletQuery.get();
    if (wallets.isEmpty) return const {};

    final asOfIso = asOf?.toIsoDate();
    final movementQuery = db.select(db.walletMovements)
      ..where((t) {
        var predicate = t.userId.equals(ownerId);
        if (asOfIso != null) {
          predicate = predicate & t.occurredOn.isSmallerOrEqualValue(asOfIso);
        }
        return predicate;
      });
    final movements = await movementQuery.get();

    final byWallet = <String, List<int>>{};
    for (final m in movements) {
      (byWallet[m.walletId] ??= <int>[]).add(m.signedAmount);
    }

    final result = <String, int>{};
    for (final wallet in wallets) {
      result[wallet.id] = _computeWalletBalanceFromRows(
        wallet: wallet,
        movementAmounts: byWallet[wallet.id] ?? const [],
        asOf: asOf,
      );
    }
    return result;
  }

  /// Reactive stream of all non-deleted wallet balances (keyed by `walletId`).
  Stream<Map<String, int>> watchAllWalletBalances({
    JakartaDate? asOf,
    bool includeArchived = true,
  }) {
    _assertOpen();
    final trigger = db.customSelect(
      'SELECT 1 AS wallet_balances_trigger',
      readsFrom: {db.wallets, db.transactions, db.transfers},
    );
    return trigger.watch().asyncMap(
      (_) => getAllWalletBalances(asOf: asOf, includeArchived: includeArchived),
    );
  }

  /// Total balance across ALL non-deleted wallets (including archived wallets).
  Future<int> getTotalBalance({JakartaDate? asOf}) async {
    final balances = await getAllWalletBalances(
      asOf: asOf,
      includeArchived: true,
    );
    return MoneyMath.checkedSum(balances.values);
  }

  /// Reactive total balance across ALL non-deleted wallets (including archived).
  Stream<int> watchTotalBalance({JakartaDate? asOf}) => watchAllWalletBalances(
    asOf: asOf,
    includeArchived: true,
  ).map((balances) => MoneyMath.checkedSum(balances.values));

  /// Total income within `[period.startDate, period.nextMonthStartDate)`.
  Future<int> getMonthlyIncome(MonthPeriod period) async {
    _assertOpen();
    final rows =
        await (db.select(db.transactions)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.deletedAt.isNull() &
                  t.kind.equals(TransactionKindValues.income) &
                  t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
                  t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
            ))
            .get();
    return MoneyMath.checkedSum(rows.map((r) => r.amount));
  }

  /// Reactive monthly income total for [period].
  Stream<int> watchMonthlyIncome(MonthPeriod period) {
    _assertOpen();
    return (db.select(db.transactions)..where(
          (t) =>
              t.userId.equals(ownerId) &
              t.deletedAt.isNull() &
              t.kind.equals(TransactionKindValues.income) &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
        ))
        .watch()
        .map((rows) => MoneyMath.checkedSum(rows.map((r) => r.amount)));
  }

  /// Total expense within [period] from `expense_events` (expense transactions
  /// + canonical transfer fees counted once; transfer principal excluded).
  Future<int> getMonthlyExpense(MonthPeriod period) async {
    _assertOpen();
    final rows =
        await (db.select(db.expenseEvents)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
                  t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
            ))
            .get();
    return MoneyMath.checkedSum(rows.map((r) => r.amount));
  }

  /// Reactive monthly expense total for [period] (includes transfer fees once).
  Stream<int> watchMonthlyExpense(MonthPeriod period) {
    _assertOpen();
    return (db.select(db.expenseEvents)..where(
          (t) =>
              t.userId.equals(ownerId) &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
        ))
        .watch()
        .map((rows) => MoneyMath.checkedSum(rows.map((r) => r.amount)));
  }

  /// Total transfer fee expenses within [period].
  Future<int> getMonthlyTransferFeeExpense(MonthPeriod period) async {
    _assertOpen();
    final rows =
        await (db.select(db.expenseEvents)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.sourceKind.equals('transfer_fee') &
                  t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
                  t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
            ))
            .get();
    return MoneyMath.checkedSum(rows.map((r) => r.amount));
  }

  /// Reactive transfer fee expenses within [period].
  Stream<int> watchMonthlyTransferFeeExpense(MonthPeriod period) {
    _assertOpen();
    return (db.select(db.expenseEvents)..where(
          (t) =>
              t.userId.equals(ownerId) &
              t.sourceKind.equals('transfer_fee') &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
        ))
        .watch()
        .map((rows) => MoneyMath.checkedSum(rows.map((r) => r.amount)));
  }

  /// Total expense spending for a single [categoryId] within [period]
  /// (includes transfer fees when [categoryId] is the `transfer_fee` category).
  Future<int> getCategoryMonthlySpending({
    required String categoryId,
    required MonthPeriod period,
  }) async {
    _assertOpen();
    final rows =
        await (db.select(db.expenseEvents)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.categoryId.equals(categoryId) &
                  t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
                  t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
            ))
            .get();
    return MoneyMath.checkedSum(rows.map((r) => r.amount));
  }

  /// Reactive expense spending for [categoryId] within [period].
  Stream<int> watchCategoryMonthlySpending({
    required String categoryId,
    required MonthPeriod period,
  }) {
    _assertOpen();
    return (db.select(db.expenseEvents)..where(
          (t) =>
              t.userId.equals(ownerId) &
              t.categoryId.equals(categoryId) &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso),
        ))
        .watch()
        .map((rows) => MoneyMath.checkedSum(rows.map((r) => r.amount)));
  }

  /// Reactive canonical activity history from `activity_events` with stable
  /// ordering (`occurred_on DESC, occurred_at DESC, source_id ASC`).
  ///
  /// When [walletId] is provided, matches both transaction wallets and
  /// transfer source/destination wallets.
  Stream<List<ActivityEvent>> watchActivityHistory({
    MonthPeriod? period,
    String? walletId,
    String? categoryId,
    String? eventKind,
  }) {
    _assertOpen();
    final query = db.select(db.activityEvents)
      ..where((t) {
        var predicate = t.userId.equals(ownerId);
        if (period != null) {
          predicate =
              predicate &
              t.occurredOn.isBiggerOrEqualValue(period.periodStartIso) &
              t.occurredOn.isSmallerThanValue(period.nextMonthStartIso);
        }
        if (walletId != null) {
          predicate =
              predicate &
              (t.walletId.equals(walletId) |
                  t.destinationWalletId.equals(walletId));
        }
        if (categoryId != null) {
          predicate =
              predicate &
              (t.categoryId.equals(categoryId) |
                  t.feeCategoryId.equals(categoryId));
        }
        if (eventKind != null) {
          predicate = predicate & t.eventKind.equals(eventKind);
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.occurredOn),
        (t) => OrderingTerm.desc(t.occurredAt),
        (t) => OrderingTerm.asc(t.sourceId),
      ]);
    return query.watch();
  }

  /// Count of pending (unacknowledged and unsuperseded) outbox operations for
  /// this owner.
  Future<int> getPendingSyncCount() async {
    _assertOpen();
    final rows =
        await (db.select(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(ownerId) &
                  t.status.isNotIn(const [
                    OutboxStatusValues.acknowledged,
                    OutboxStatusValues.superseded,
                  ]),
            ))
            .get();
    return rows.length;
  }

  /// Reactive count of pending outbox operations for this owner.
  Stream<int> watchPendingSyncCount() {
    _assertOpen();
    return (db.select(db.syncOutbox)..where(
          (t) =>
              t.userId.equals(ownerId) &
              t.status.isNotIn(const [
                OutboxStatusValues.acknowledged,
                OutboxStatusValues.superseded,
              ]),
        ))
        .watch()
        .map((rows) => rows.length);
  }

  Future<List<int>> _fetchWalletMovementAmounts({
    required String walletId,
    JakartaDate? asOf,
  }) async {
    final asOfIso = asOf?.toIsoDate();
    final query = db.select(db.walletMovements)
      ..where((t) {
        var predicate = t.userId.equals(ownerId) & t.walletId.equals(walletId);
        if (asOfIso != null) {
          predicate = predicate & t.occurredOn.isSmallerOrEqualValue(asOfIso);
        }
        return predicate;
      });
    final rows = await query.get();
    return [for (final row in rows) row.signedAmount];
  }

  int _computeWalletBalanceFromRows({
    required Wallet wallet,
    required List<int> movementAmounts,
    JakartaDate? asOf,
  }) {
    final openedOn = JakartaDate.parse(wallet.openedOn);
    final includeOpening = asOf == null || openedOn.isOnOrBefore(asOf);
    return MoneyMath.checkedSum([
      if (includeOpening) wallet.initialBalance,
      ...movementAmounts,
    ]);
  }
}
