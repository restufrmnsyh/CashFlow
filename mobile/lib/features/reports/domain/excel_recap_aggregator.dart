import 'package:flutter/foundation.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../categories/domain/category_models.dart';
import '../../transactions/domain/transaction_models.dart';
import '../../transfers/domain/transfer_models.dart';
import '../../wallets/application/wallet_controllers.dart';

@immutable
final class ExcelRecapScope {
  const ExcelRecapScope.all() : period = null;
  const ExcelRecapScope.month(MonthPeriod this.period);

  final MonthPeriod? period;

  bool get isAll => period == null;

  String get displayLabel =>
      period == null ? 'Semua Riwayat' : formatIndonesianMonthYear(period!);

  String get fileSlug => period == null ? 'Semua' : period!.toYearMonth();
}

@immutable
final class ExcelCategoryBreakdownRow {
  const ExcelCategoryBreakdownRow({
    required this.kindLabel,
    required this.categoryName,
    required this.count,
    required this.totalAmount,
  });

  final String kindLabel;
  final String categoryName;
  final int count;
  final int totalAmount;
}

@immutable
final class ExcelHistoryRow {
  const ExcelHistoryRow({
    required this.occurredOn,
    required this.occurredAt,
    required this.id,
    required this.dateLabel,
    required this.timeLabel,
    required this.kindLabel,
    required this.categoryName,
    required this.walletName,
    required this.destinationWalletName,
    required this.amount,
    required this.fee,
    required this.note,
  });

  final JakartaDate occurredOn;
  final int occurredAt;
  final String id;
  final String dateLabel;
  final String timeLabel;
  final String kindLabel;
  final String categoryName;
  final String walletName;
  final String destinationWalletName;
  final int amount;
  final int fee;
  final String note;
}

@immutable
final class ExcelRecapReport {
  const ExcelRecapReport({
    required this.scope,
    required this.exportedAtLabel,
    required this.fileName,
    required this.totalIncome,
    required this.totalExpense,
    required this.netCashFlow,
    required this.totalTransferPrincipal,
    required this.totalTransferFee,
    required this.transactionCount,
    required this.transferCount,
    required this.totalWalletBalance,
    required this.wallets,
    required this.categoryBreakdown,
    required this.historyRows,
  });

  final ExcelRecapScope scope;
  final String exportedAtLabel;
  final String fileName;
  final int totalIncome;
  final int totalExpense;
  final int netCashFlow;
  final int totalTransferPrincipal;
  final int totalTransferFee;
  final int transactionCount;
  final int transferCount;
  final int totalWalletBalance;
  final List<WalletWithBalance> wallets;
  final List<ExcelCategoryBreakdownRow> categoryBreakdown;
  final List<ExcelHistoryRow> historyRows;

  int get totalRecordCount => transactionCount + transferCount;
}

/// Pure integer-IDR financial recap aggregator strictly adhering to
/// `docs/BUSINESS_RULES.md`:
/// - Transfer principal is neutral (neither income nor expense).
/// - Transfer fee is counted once as expense.
/// - Total wallet balance includes archived wallets.
final class ExcelRecapAggregator {
  const ExcelRecapAggregator();

  ExcelRecapReport build({
    required ExcelRecapScope scope,
    required int exportedAtEpochMs,
    required List<TransactionRecord> transactions,
    required List<TransferRecord> transfers,
    required List<WalletWithBalance> allWallets,
    required List<CategoryRecord> allCategories,
  }) {
    final walletsById = {for (final w in allWallets) w.wallet.id: w.wallet};
    final categoriesById = {for (final c in allCategories) c.id: c};

    String walletLabel(String walletId) {
      final w = walletsById[walletId];
      if (w == null) return 'Dompet tidak diketahui';
      return w.isArchived ? '${w.name} (Diarsipkan)' : w.name;
    }

    String categoryLabel(String categoryId) {
      final c = categoriesById[categoryId];
      if (c == null) return 'Kategori tidak diketahui';
      return c.isArchived ? '${c.name} (Diarsipkan)' : c.name;
    }

    var totalIncome = 0;
    var totalExpense = 0;
    var totalTransferPrincipal = 0;
    var totalTransferFee = 0;
    var transferFeeCount = 0;

    final breakdownAcc =
        <String, ({String kind, String name, int count, int sum})>{};
    final rows = <ExcelHistoryRow>[];

    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (scope.period != null &&
          tx.occurredOn.toMonthPeriod() != scope.period) {
        continue;
      }
      final isIncome = tx.kind == TransactionKindValues.income;
      if (isIncome) {
        totalIncome += tx.amount;
      } else {
        totalExpense += tx.amount;
      }

      final catName = categoryLabel(tx.categoryId);
      final kindText = isIncome ? 'Pemasukan' : 'Pengeluaran';
      final key = '${tx.kind}::${tx.categoryId}';
      final prev = breakdownAcc[key];
      breakdownAcc[key] = (
        kind: kindText,
        name: catName,
        count: (prev?.count ?? 0) + 1,
        sum: (prev?.sum ?? 0) + tx.amount,
      );

      final time = jakartaTimeOfDayFromUtcEpochMs(tx.occurredAt);
      rows.add(
        ExcelHistoryRow(
          occurredOn: tx.occurredOn,
          occurredAt: tx.occurredAt,
          id: tx.id,
          dateLabel: _isoDate(tx.occurredOn),
          timeLabel:
              '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
          kindLabel: kindText,
          categoryName: catName,
          walletName: walletLabel(tx.walletId),
          destinationWalletName: '',
          amount: tx.amount,
          fee: 0,
          note: tx.note,
        ),
      );
    }

    var filteredTransferCount = 0;
    for (final tr in transfers) {
      if (tr.deletedAt != null) continue;
      if (scope.period != null &&
          tr.occurredOn.toMonthPeriod() != scope.period) {
        continue;
      }
      filteredTransferCount += 1;
      totalTransferPrincipal += tr.amount;
      if (tr.feeAmount > 0) {
        totalTransferFee += tr.feeAmount;
        totalExpense += tr.feeAmount;
        transferFeeCount += 1;
      }

      final time = jakartaTimeOfDayFromUtcEpochMs(tr.occurredAt);
      rows.add(
        ExcelHistoryRow(
          occurredOn: tr.occurredOn,
          occurredAt: tr.occurredAt,
          id: tr.id,
          dateLabel: _isoDate(tr.occurredOn),
          timeLabel:
              '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
          kindLabel: 'Transfer',
          categoryName: tr.feeAmount > 0
              ? 'Transfer (+ biaya admin)'
              : 'Transfer',
          walletName: walletLabel(tr.sourceWalletId),
          destinationWalletName: walletLabel(tr.destinationWalletId),
          amount: tr.amount,
          fee: tr.feeAmount,
          note: tr.note,
        ),
      );
    }

    if (totalTransferFee > 0) {
      breakdownAcc['expense::system_transfer_fee'] = (
        kind: 'Pengeluaran',
        name: 'Biaya admin transfer',
        count: transferFeeCount,
        sum: totalTransferFee,
      );
    }

    rows.sort((a, b) {
      final byDate = b.occurredOn.compareTo(a.occurredOn);
      if (byDate != 0) return byDate;
      final byTime = b.occurredAt.compareTo(a.occurredAt);
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id);
    });

    final breakdown =
        breakdownAcc.values
            .map(
              (e) => ExcelCategoryBreakdownRow(
                kindLabel: e.kind,
                categoryName: e.name,
                count: e.count,
                totalAmount: e.sum,
              ),
            )
            .toList()
          ..sort((a, b) {
            if (a.kindLabel != b.kindLabel) {
              return a.kindLabel == 'Pengeluaran' ? -1 : 1;
            }
            final bySum = b.totalAmount.compareTo(a.totalAmount);
            if (bySum != 0) return bySum;
            return a.categoryName.compareTo(b.categoryName);
          });

    var totalWalletBalance = 0;
    for (final w in allWallets) {
      if (w.wallet.deletedAt == null) {
        totalWalletBalance += w.balance;
      }
    }

    final exportedDate = JakartaDate.fromUtcEpochMs(exportedAtEpochMs);
    final exportedTime = jakartaTimeOfDayFromUtcEpochMs(exportedAtEpochMs);
    final exportedAtLabel =
        '${formatIndonesianDate(exportedDate)}, ${exportedTime.hour.toString().padLeft(2, '0')}:${exportedTime.minute.toString().padLeft(2, '0')} WIB';

    final filteredTxCount = rows.length - filteredTransferCount;

    return ExcelRecapReport(
      scope: scope,
      exportedAtLabel: exportedAtLabel,
      fileName: 'CashFlow-Rekap-${scope.fileSlug}.xlsx',
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCashFlow: totalIncome - totalExpense,
      totalTransferPrincipal: totalTransferPrincipal,
      totalTransferFee: totalTransferFee,
      transactionCount: filteredTxCount,
      transferCount: filteredTransferCount,
      totalWalletBalance: totalWalletBalance,
      wallets: allWallets
          .where((w) => w.wallet.deletedAt == null)
          .toList(growable: false),
      categoryBreakdown: breakdown,
      historyRows: rows,
    );
  }

  static String _isoDate(JakartaDate d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
