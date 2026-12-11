import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/app/preview/financial_fixture.dart';
import 'package:cashflow/core/utils/rupiah.dart';
import 'package:cashflow/features/activity/presentation/activity_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const data = FinancialFixture();
  test('reconciled fixture equals all frozen wallet and monthly totals', () {
    for (final wallet in data.wallets) {
      var balance = wallet.openingBalance;
      for (final entry in data.reconciliationEntries) {
        if (entry.walletId == wallet.id) {
          balance += entry.kind == EntryKind.income
              ? entry.amount
              : -entry.amount;
        }
        if (entry.kind == EntryKind.transfer &&
            entry.destinationId == wallet.id) {
          balance += entry.amount;
        }
      }
      expect(balance, wallet.balance);
    }
    final month = data.reconciliationEntries.where(
      (entry) => entry.month == 11,
    );
    expect(
      month
          .where((entry) => entry.kind == EntryKind.income)
          .fold(0, (sum, entry) => sum + entry.amount),
      data.income,
    );
    expect(
      month
          .where((entry) => entry.kind == EntryKind.expense)
          .fold(0, (sum, entry) => sum + entry.amount),
      data.expense,
    );
    expect(
      data.wallets.fold(0, (sum, wallet) => sum + wallet.balance),
      data.totalBalance,
    );
    expect(data.income - data.expense, data.totalBalance);
    expect(data.budgetRemaining, 895000);
    expect(
      (data.totalBalance - 3405000 - 1000000) ~/
          DateTime.utc(2026, 12, 4).difference(data.referenceDate).inDays,
      data.safeDaily,
    );
    expect(
      data.reconciliationEntries.map((entry) => entry.id).toSet().length,
      data.reconciliationEntries.length,
    );
    for (final budget in data.budgets(PreviewScenario.standard)) {
      expect(
        month
            .where(
              (entry) =>
                  entry.kind == EntryKind.expense &&
                  entry.category == budget.category,
            )
            .fold(0, (sum, entry) => sum + entry.amount),
        budget.spent,
      );
    }
  });
  test(
    'budget state uses unrounded integer thresholds at 80 and 100 percent',
    () {
      for (final (spent, warning, reached) in [
        (79999, false, false),
        (80000, true, false),
        (99999, true, false),
        (100000, false, true),
        (130000, false, true),
      ]) {
        final budget = PreviewBudget(FinanceCategory.food, spent, 100000);
        expect(budget.warning, warning);
        expect(budget.reached, reached);
      }
      expect(data.budgets(PreviewScenario.standard).first.percent, 87);
      expect(data.budgets(PreviewScenario.budgetReached).first.percent, 100);
      expect(data.budgets(PreviewScenario.budgetExceeded).first.percent, 130);
    },
  );
  test(
    'search and combined filters include the destination wallet of a transfer',
    () {
      expect(
        filterPreviewEntries(data.visibleEntries, query: ' MAKAN ').single.id,
        'lunch',
      );
      expect(
        filterPreviewEntries(
          data.visibleEntries,
          walletId: 'dana',
          kind: EntryKind.transfer,
        ).single.id,
        'topup',
      );
      expect(
        filterPreviewEntries(
          data.visibleEntries,
          day: 23,
          category: FinanceCategory.transport,
        ).single.id,
        'ride',
      );
      expect(
        filterPreviewEntries(
          data.visibleEntries,
          kind: EntryKind.income,
          category: FinanceCategory.food,
        ),
        isEmpty,
      );
    },
  );
  test('rupiah preserves integer precision, sign and full grouping', () {
    expect(rupiah(5245000), 'Rp5.245.000');
    expect(rupiah(-552500), '−Rp552.500');
    expect(rupiah(1000000000000000), 'Rp1.000.000.000.000.000');
  });
  for (final mode in [AppBuildMode.release, AppBuildMode.profile]) {
    test('$mode exposes no financial fixture', () {
      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appBuildModeProvider.overrideWithValue(mode),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(financialFixtureProvider), isNull);
      container
          .read(previewScenarioProvider.notifier)
          .select(PreviewScenario.budgetExceeded);
      expect(container.read(previewScenarioProvider), PreviewScenario.standard);
    });
  }
}
