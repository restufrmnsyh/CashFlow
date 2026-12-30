import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../categories/domain/category_models.dart';
import '../../transactions/domain/transaction_models.dart';
import '../../transfers/domain/transfer_models.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../data/file_export_channel.dart';
import '../domain/excel_recap_aggregator.dart';
import '../domain/excel_recap_workbook_builder.dart';

@immutable
final class ExcelExportDataset {
  const ExcelExportDataset({
    required this.today,
    required this.exportedAtEpochMs,
    required this.availablePeriods,
    required this.transactions,
    required this.transfers,
    required this.allWallets,
    required this.allCategories,
  });

  final JakartaDate today;
  final int exportedAtEpochMs;
  final List<MonthPeriod> availablePeriods;
  final List<TransactionRecord> transactions;
  final List<TransferRecord> transfers;
  final List<WalletWithBalance> allWallets;
  final List<CategoryRecord> allCategories;
}

final excelExportDatasetProvider =
    FutureProvider.autoDispose<ExcelExportDataset>((ref) async {
      final clock = ref.read(cashFlowClockProvider);
      final nowMs = clock.nowEpochMs();
      final today = clock.todayJakarta();
      final currentMonth = today.toMonthPeriod();
      final prevMonth = previousMonthPeriod(currentMonth);

      final db = ref.watch(ownerDatabaseProvider);
      if (db == null) {
        return ExcelExportDataset(
          today: today,
          exportedAtEpochMs: nowMs,
          availablePeriods: [currentMonth, prevMonth],
          transactions: const [],
          transfers: const [],
          allWallets: const [],
          allCategories: const [],
        );
      }

      final txRepo = ref.read(transactionRepositoryProvider);
      final transferRepo = ref.read(transferRepositoryProvider);
      final walletRepo = ref.read(walletRepositoryProvider);
      final categoryRepo = ref.read(categoryRepositoryProvider);
      final queryService = ref.read(financialQueryServiceProvider);

      // Query repositories and financialQueryService directly in parallel.
      // Do NOT await autoDispose StreamProvider `.future` via `ref.read` — in
      // Riverpod 3 an un-watched autoDispose stream provider can dispose before
      // emitting its first Drift event, leaving the sheet stuck loading.
      final (transactions, transfers, wallets, balances, categories) = await (
        txRepo.watchTransactions().first,
        transferRepo.watchTransfers().first,
        walletRepo.watchWallets(includeArchived: true).first,
        queryService.getAllWalletBalances(includeArchived: true),
        categoryRepo.watchCategories(includeArchived: true).first,
      ).wait;

      final allWallets = [
        for (final wallet in wallets)
          WalletWithBalance(
            wallet: wallet,
            balance: balances[wallet.id] ?? wallet.initialBalance,
          ),
      ];

      final periodSet = <MonthPeriod>{currentMonth, prevMonth};
      for (final tx in transactions) {
        periodSet.add(tx.occurredOn.toMonthPeriod());
      }
      for (final tr in transfers) {
        periodSet.add(tr.occurredOn.toMonthPeriod());
      }
      final sortedPeriods = periodSet.toList()..sort((a, b) => b.compareTo(a));

      return ExcelExportDataset(
        today: today,
        exportedAtEpochMs: nowMs,
        availablePeriods: sortedPeriods,
        transactions: transactions,
        transfers: transfers,
        allWallets: allWallets,
        allCategories: categories,
      );
    });

final excelExportServiceProvider = Provider<ExcelExportService>(
  (ref) => ExcelExportService(ref),
);

final class ExcelExportService {
  const ExcelExportService(this._ref);

  static const _aggregator = ExcelRecapAggregator();
  static const _builder = ExcelRecapWorkbookBuilder();

  final Ref _ref;

  ExcelRecapReport buildReport({
    required ExcelExportDataset dataset,
    required ExcelRecapScope scope,
  }) => _aggregator.build(
    scope: scope,
    exportedAtEpochMs: dataset.exportedAtEpochMs,
    transactions: dataset.transactions,
    transfers: dataset.transfers,
    allWallets: dataset.allWallets,
    allCategories: dataset.allCategories,
  );

  Future<FileExportOutcome> exportSave({
    required ExcelExportDataset dataset,
    required ExcelRecapScope scope,
  }) async {
    final report = buildReport(dataset: dataset, scope: scope);
    final bytes = _builder.buildXlsxBytes(report);
    return _ref
        .read(fileExportGatewayProvider)
        .saveXlsx(fileName: report.fileName, bytes: bytes);
  }

  Future<FileExportOutcome> exportShare({
    required ExcelExportDataset dataset,
    required ExcelRecapScope scope,
  }) async {
    final report = buildReport(dataset: dataset, scope: scope);
    final bytes = _builder.buildXlsxBytes(report);
    return _ref
        .read(fileExportGatewayProvider)
        .shareXlsx(fileName: report.fileName, bytes: bytes);
  }
}
