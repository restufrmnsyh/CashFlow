import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../debug_preview.dart';
import '../../shared/models/finance_view_data.dart';
export '../../shared/models/finance_view_data.dart';

/// Static visual fixtures, never a repository or source for a financial write.
/// Construction is only reachable through the compile-time gated provider below.
class FinancialFixture {
  const FinancialFixture();
  String get profileName => 'Nadira Putri';
  String get email => 'nadira.putri@email.id';
  int get totalBalance => 5245000;
  int get income => 6500000;
  int get expense => 1255000;
  int get budget => 2150000;
  int get budgetRemaining => budget - expense;
  int get safeDaily => 84000;
  DateTime get referenceDate => DateTime.utc(2026, 11, 24);

  List<PreviewWallet> get wallets => const [
    PreviewWallet('bca', 'BCA', 1200000, 2450000),
    PreviewWallet('dana', 'DANA', 850000, 1295000),
    PreviewWallet('cash', 'Tunai', 1500000, 1500000),
  ];
  String walletName(String id) =>
      wallets.firstWhere((wallet) => wallet.id == id).name;
  List<PreviewBudget> budgets(PreviewScenario scenario) => [
    PreviewBudget(FinanceCategory.food, 520000, switch (scenario) {
      PreviewScenario.budgetReached => 520000,
      PreviewScenario.budgetExceeded => 400000,
      _ => 600000,
    }),
    const PreviewBudget(FinanceCategory.shopping, 385000, 700000),
    const PreviewBudget(FinanceCategory.transport, 350000, 850000),
  ];

  // The five rows published in the frozen Activity reference are a subset.
  List<PreviewEntry> get visibleEntries => const [
    PreviewEntry(
      'lunch',
      'Makan siang',
      EntryKind.expense,
      35000,
      'cash',
      FinanceCategory.food,
      24,
    ),
    PreviewEntry(
      'topup',
      'Isi saldo DANA',
      EntryKind.transfer,
      200000,
      'bca',
      FinanceCategory.transfer,
      24,
      destinationId: 'dana',
    ),
    PreviewEntry(
      'shopping',
      'Belanja bulanan',
      EntryKind.expense,
      185000,
      'bca',
      FinanceCategory.shopping,
      23,
    ),
    PreviewEntry(
      'ride',
      'Transportasi',
      EntryKind.expense,
      24000,
      'dana',
      FinanceCategory.transport,
      23,
    ),
    PreviewEntry(
      'salary',
      'Gaji November',
      EntryKind.income,
      6500000,
      'bca',
      FinanceCategory.salary,
      1,
    ),
  ];

  // Reconciles the displayed aggregates using BUSINESS_RULES seed guidance.
  // These supporting rows are intentionally not extra rows in the frozen list.
  List<PreviewEntry> get reconciliationEntries => [
    ...visibleEntries,
    const PreviewEntry(
      'food-rest',
      'Makanan lainnya',
      EntryKind.expense,
      485000,
      'cash',
      FinanceCategory.food,
      22,
    ),
    const PreviewEntry(
      'shopping-rest',
      'Belanja lainnya',
      EntryKind.expense,
      200000,
      'bca',
      FinanceCategory.shopping,
      20,
    ),
    const PreviewEntry(
      'transport-rest',
      'Transportasi lainnya',
      EntryKind.expense,
      326000,
      'dana',
      FinanceCategory.transport,
      19,
    ),
    const PreviewEntry(
      'dana-rest',
      'Alokasi DANA',
      EntryKind.transfer,
      1445000,
      'bca',
      FinanceCategory.transfer,
      2,
      destinationId: 'dana',
    ),
    const PreviewEntry(
      'cash-rest',
      'Alokasi tunai',
      EntryKind.transfer,
      2020000,
      'bca',
      FinanceCategory.transfer,
      2,
      destinationId: 'cash',
    ),
    for (final wallet in wallets)
      PreviewEntry(
        'october-${wallet.id}',
        'Pengeluaran Oktober',
        EntryKind.expense,
        wallet.openingBalance,
        wallet.id,
        FinanceCategory.shopping,
        31,
        month: 10,
      ),
  ];
}

final financialFixtureProvider = Provider<FinancialFixture?>((ref) {
  if (!kDebugMode || !ref.watch(debugPreviewEnabledProvider)) return null;
  if (ref.watch(debugSessionProvider) != DebugSession.preview) return null;
  return const FinancialFixture();
});

final previewScenarioProvider =
    NotifierProvider<PreviewScenarioController, PreviewScenario>(
      PreviewScenarioController.new,
    );

class PreviewScenarioController extends Notifier<PreviewScenario> {
  @override
  PreviewScenario build() {
    ref.watch(debugSessionProvider);
    return PreviewScenario.standard;
  }

  void select(PreviewScenario value) {
    if (kDebugMode && ref.read(debugPreviewEnabledProvider)) state = value;
  }
}
