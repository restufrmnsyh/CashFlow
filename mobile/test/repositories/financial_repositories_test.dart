import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/core/utils/money_math.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repository_test_fixtures.dart';

void main() {
  group('Profile and onboarding repository', () {
    late RepositoryTestHarness h;

    setUp(() {
      h = RepositoryTestHarness.inMemory();
    });

    tearDown(() async {
      await h.dispose();
    });

    test('enforces onboarding prerequisites and supports atomic multi-root completion', () async {
      // Cannot complete onboarding before profile exists.
      await expectLater(
        () => h.profiles.completeOnboarding(
          CompleteOnboardingCommand(
            operationId: h.ids.newUuid(),
            expectedLocalRevision: 1,
          ),
        ),
        throwsA(isA<ConstraintViolationFailure>()),
      );

      final profile = await h.profiles.createProfile(
        CreateProfileCommand(
          operationId: h.ids.newUuid(),
          displayName: '  Nadira Putri  ',
        ),
      );
      expect(profile.displayName, 'Nadira Putri');
      expect(profile.isOnboardingCompleted, isFalse);

      // Cannot complete onboarding without at least one active wallet.
      await expectLater(
        () => h.profiles.completeOnboarding(
          CompleteOnboardingCommand(
            operationId: h.ids.newUuid(),
            expectedLocalRevision: profile.localRevision,
          ),
        ),
        throwsA(isA<ConstraintViolationFailure>()),
      );

      // Atomic multi-root onboarding: creates first wallet + completes profile
      // and chains outbox dependency profile -> wallet creation.
      final walletOpId = h.ids.newUuid();
      final completeOpId = h.ids.newUuid();
      final completed = await h.profiles.completeOnboarding(
        CompleteOnboardingCommand(
          operationId: completeOpId,
          expectedLocalRevision: profile.localRevision,
          firstWallet: OnboardingFirstWalletInput(
            walletOperationId: walletOpId,
            name: 'Tunai',
            type: WalletTypeValues.cash,
            initialBalance: 500000,
            iconKey: WalletIconKeyValues.cash,
            colorKey: ColorKeyValues.green,
          ),
        ),
      );
      expect(completed.isOnboardingCompleted, isTrue);
      expect(completed.localRevision, 2);

      final deps = await h.db.select(h.db.outboxDependencies).get();
      expect(
        deps.any(
          (d) =>
              d.operationId == completeOpId &&
              d.dependsOnOperationId == walletOpId,
        ),
        isTrue,
      );
    });
  });

  group('Reconciled BUSINESS_RULES accounting vectors', () {
    late RepositoryTestHarness h;
    late ReconciledBaselineRefs base;

    setUp(() async {
      h = RepositoryTestHarness.inMemory();
      base = await seedReconciledBusinessRulesBaseline(h);
    });

    tearDown(() async {
      await h.dispose();
    });

    test('reconciles all frozen wallet balances, monthly totals, budgets, and Safe-to-Spend', () async {
      // Wallet balances: BCA 2,450,000; DANA 1,295,000; Tunai 1,500,000; Total 5,245,000
      expect(await h.wallets.getWalletBalance(base.bca.id), 2450000);
      expect(await h.wallets.getWalletBalance(base.dana.id), 1295000);
      expect(await h.wallets.getWalletBalance(base.cash.id), 1500000);
      expect(await h.wallets.getTotalWalletBalance(), 5245000);

      // Historical balance on Oct 31 (after October offset expenses) = 0
      expect(
        await h.wallets.getHistoricalBalance(
          base.bca.id,
          JakartaDate(2026, 10, 31),
        ),
        0,
      );
      // Historical balance before opening date (Sep 30) = 0
      expect(
        await h.wallets.getHistoricalBalance(
          base.bca.id,
          JakartaDate(2026, 9, 30),
        ),
        0,
      );

      // November income 6,500,000; expense 1,255,000; transfer fees 0
      final nov = MonthPeriod(2026, 11);
      expect(await h.queries.getMonthlyIncome(nov), 6500000);
      expect(await h.queries.getMonthlyExpense(nov), 1255000);
      expect(await h.queries.getMonthlyTransferFeeExpense(nov), 0);

      // Budgets: Food 520k/600k (87%, warning), Shopping 385k/700k (55%, normal), Transport 350k/850k (41%, normal)
      final overview = await h.budgets.watchMonthlyBudgetOverview(nov).first;
      expect(overview.totalLimit, 2150000);
      expect(overview.totalBudgetedSpent, 1255000);
      expect(overview.totalRemaining, 895000);
      expect(overview.overviewTenthsPercent, 584);
      expect(overview.hasUnbudgetedExpenses, isFalse);

      final foodProgress = overview.budgets.singleWhere(
        (b) => b.budget.id == base.foodBudget.id,
      );
      expect(foodProgress.spentAmount, 520000);
      expect(foodProgress.remainingAmount, 80000);
      expect(foodProgress.displayPercent, 87);
      expect(foodProgress.status, BudgetThresholdStatus.warning);

      // Safe-to-Spend: (5,245,000 - 3,405,000 - 1,000,000) / 10 = 84,000/day
      final sts = await h.safeToSpend.calculateSafeToSpend();
      expect(sts.status, SafeToSpendStatus.ok);
      expect(sts.eligibleBalance, 5245000);
      expect(sts.availableFunds, 840000);
      expect(sts.remainingDays, 10);
      expect(sts.dailyAllowance, 84000);
      expect(sts.remainder, 0);
    });

    test('handles transfer with fee, zero-fee transfer, same-wallet, negative consent, and tombstone', () async {
      final nov = MonthPeriod(2026, 11);
      final nowMs = h.clock.nowEpochMs();

      // Same-wallet transfer rejected
      await expectLater(
        () => h.transfers.createTransfer(
          CreateTransferCommand(
            operationId: h.ids.newUuid(),
            sourceWalletId: base.bca.id,
            destinationWalletId: base.bca.id,
            amount: 50000,
            occurredAt: nowMs,
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );

      // Transfer 3,000,000 + fee 2,500 projects BCA = -552,500 -> requires confirmation
      await expectLater(
        () => h.transfers.createTransfer(
          CreateTransferCommand(
            operationId: h.ids.newUuid(),
            sourceWalletId: base.bca.id,
            destinationWalletId: base.dana.id,
            amount: 3000000,
            feeAmount: 2500,
            occurredAt: nowMs,
          ),
        ),
        throwsA(
          isA<NegativeBalanceConfirmationRequiredFailure>()
              .having((e) => e.walletId, 'walletId', base.bca.id)
              .having((e) => e.projectedBalance, 'projectedBalance', -552500),
        ),
      );

      // Post-baseline transfer 200,000 + fee 2,500 from BCA -> DANA:
      // BCA 2,247,500; DANA 1,495,000; total 5,242,500; extra expense 2,500 once.
      final feeCatOpId = h.ids.newUuid();
      final transferOpId = h.ids.newUuid();
      final transfer = await h.transfers.createTransfer(
        CreateTransferCommand(
          operationId: transferOpId,
          sourceWalletId: base.bca.id,
          destinationWalletId: base.dana.id,
          amount: 200000,
          feeAmount: 2500,
          feeCategoryProvisionOperationId: feeCatOpId,
          occurredAt: nowMs,
          note: 'Transfer dengan biaya admin',
        ),
      );

      expect(transfer.feeCategoryId, isNotNull);
      expect(await h.wallets.getWalletBalance(base.bca.id), 2247500);
      expect(await h.wallets.getWalletBalance(base.dana.id), 1495000);
      expect(await h.wallets.getTotalWalletBalance(), 5242500);
      expect(await h.queries.getMonthlyExpense(nov), 1257500);
      expect(await h.queries.getMonthlyTransferFeeExpense(nov), 2500);

      // Unbudgeted fee: totalMonthlyExpense (1,257,500) > totalBudgetedSpent (1,255,000)
      final overviewWithFee = await h.budgets
          .watchMonthlyBudgetOverview(nov)
          .first;
      expect(overviewWithFee.totalBudgetedSpent, 1255000);
      expect(overviewWithFee.totalMonthlyExpense, 1257500);
      expect(overviewWithFee.hasUnbudgetedExpenses, isTrue);

      // Adding a budget for the transfer_fee category counts that 2,500 fee once.
      final feeBudget = await h.budgets.createBudget(
        CreateBudgetCommand(
          operationId: h.ids.newUuid(),
          categoryId: transfer.feeCategoryId!,
          period: nov,
          limitAmount: 10000,
        ),
      );
      expect(await h.budgets.getBudgetSpending(feeBudget.id), 2500);

      // Transfer outbox must depend on the auto-provisioned transfer_fee create op!
      final deps = await h.db.select(h.db.outboxDependencies).get();
      expect(
        deps.any(
          (d) =>
              d.operationId == transferOpId &&
              d.dependsOnOperationId == feeCatOpId,
        ),
        isTrue,
      );

      // No redundant transaction rows were created for transfer legs or fee!
      final txRows = await h.db.select(h.db.transactions).get();
      expect(
        txRows.where((t) => t.note == 'Transfer dengan biaya admin'),
        isEmpty,
      );

      // Internal tombstone reverses BOTH wallet legs AND the 2,500 fee together.
      await h.transfers.tombstoneTransferInternal(
        TombstoneTransferCommand(
          operationId: h.ids.newUuid(),
          transferId: transfer.id,
          expectedLocalRevision: transfer.localRevision,
        ),
      );
      expect(await h.wallets.getWalletBalance(base.bca.id), 2450000);
      expect(await h.wallets.getWalletBalance(base.dana.id), 1295000);
      expect(await h.wallets.getTotalWalletBalance(), 5245000);
      expect(await h.queries.getMonthlyExpense(nov), 1255000);
      expect(await h.queries.getMonthlyTransferFeeExpense(nov), 0);
    });

    test('handles transaction edit reversal, tombstone reversal, and archive retention rules', () async {
      final nov = MonthPeriod(2026, 11);

      // Edit lunch 35,000 -> 40,000: Tunai & Food budget remaining decrease by 5,000.
      final edited = await h.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: h.ids.newUuid(),
          transactionId: base.lunchTx.id,
          expectedLocalRevision: base.lunchTx.localRevision,
          walletId: base.lunchTx.walletId,
          categoryId: base.lunchTx.categoryId,
          kind: TransactionKindValues.expense,
          amount: 40000,
          occurredAt: base.lunchTx.occurredAt,
          note: 'Makan siang + minum',
        ),
      );
      expect(await h.wallets.getWalletBalance(base.cash.id), 1495000);
      expect(await h.budgets.getRemainingBudget(base.foodBudget.id), 75000);
      expect(await h.queries.getMonthlyExpense(nov), 1260000);

      // Archive Tunai and Food category: balances and history remain intact.
      await h.wallets.archiveWallet(
        ArchiveWalletCommand(
          operationId: h.ids.newUuid(),
          walletId: base.cash.id,
          expectedLocalRevision: base.cash.localRevision,
        ),
      );
      await h.categories.archiveCategory(
        ArchiveCategoryCommand(
          operationId: h.ids.newUuid(),
          categoryId: base.food.id,
          expectedLocalRevision: base.food.localRevision,
        ),
      );
      expect(await h.wallets.getTotalWalletBalance(), 5240000);

      // Cannot newly select archived wallet or archived category.
      await expectLater(
        () => h.transactions.createExpense(
          CreateTransactionCommand(
            operationId: h.ids.newUuid(),
            walletId: base.cash.id,
            categoryId: base.shopping.id,
            kind: TransactionKindValues.expense,
            amount: 10000,
            occurredAt: h.clock.nowEpochMs(),
          ),
        ),
        throwsA(isA<ArchivedEntityFailure>()),
      );

      // Existing transaction CAN retain its archived wallet/category when editing note!
      final retainedEdit = await h.transactions.updateTransaction(
        UpdateTransactionCommand(
          operationId: h.ids.newUuid(),
          transactionId: edited.id,
          expectedLocalRevision: edited.localRevision,
          walletId: edited.walletId,
          categoryId: edited.categoryId,
          kind: edited.kind,
          amount: 35000,
          occurredAt: edited.occurredAt,
          note: 'Dikembalikan ke 35k',
        ),
      );
      expect(await h.wallets.getWalletBalance(base.cash.id), 1500000);

      // Tombstone deletes the 35,000 expense: wallet and remaining budget rise by 35,000.
      await h.transactions.deleteTransaction(
        DeleteTransactionCommand(
          operationId: h.ids.newUuid(),
          transactionId: retainedEdit.id,
          expectedLocalRevision: retainedEdit.localRevision,
        ),
      );
      expect(await h.wallets.getWalletBalance(base.cash.id), 1535000);
      expect(await h.budgets.getRemainingBudget(base.foodBudget.id), 115000);
      expect(await h.queries.getMonthlyExpense(nov), 1220000);
    });

    test('protects wallet opening balance, category kind, system fee category, and budget rules', () async {
      // Wallet opening balance change requires confirmation.
      await expectLater(
        () => h.wallets.updateWallet(
          UpdateWalletCommand(
            operationId: h.ids.newUuid(),
            walletId: base.bca.id,
            expectedLocalRevision: base.bca.localRevision,
            name: 'BCA',
            type: WalletTypeValues.bank,
            initialBalance: 1300000,
            openedOn: base.bca.openedOn,
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.indigo,
            initialBalanceChangeConfirmed: false,
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );

      // Opening date cannot move after existing movements.
      await expectLater(
        () => h.wallets.updateWallet(
          UpdateWalletCommand(
            operationId: h.ids.newUuid(),
            walletId: base.bca.id,
            expectedLocalRevision: base.bca.localRevision,
            name: 'BCA',
            type: WalletTypeValues.bank,
            initialBalance: base.bca.initialBalance,
            openedOn: JakartaDate(2026, 11, 20),
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.indigo,
          ),
        ),
        throwsA(isA<InvalidDateFailure>()),
      );

      // Referenced category cannot change kind.
      await expectLater(
        () => h.categories.updateCategory(
          UpdateCategoryCommand(
            operationId: h.ids.newUuid(),
            categoryId: base.food.id,
            expectedLocalRevision: base.food.localRevision,
            name: 'Makanan',
            kind: CategoryKindValues.income,
            iconKey: CategoryIconKeyValues.food,
            colorKey: ColorKeyValues.amber,
          ),
        ),
        throwsA(isA<ConstraintViolationFailure>()),
      );

      // Provisioning transfer_fee twice is idempotent (same ID, no duplicate).
      final feeCat1 = await h.categories.provisionTransferFeeCategory(
        ProvisionTransferFeeCategoryCommand(operationId: h.ids.newUuid()),
      );
      final feeCat2 = await h.categories.provisionTransferFeeCategory(
        ProvisionTransferFeeCategoryCommand(operationId: h.ids.newUuid()),
      );
      expect(feeCat2.id, feeCat1.id);

      // System transfer_fee category cannot be archived.
      await expectLater(
        () => h.categories.archiveCategory(
          ArchiveCategoryCommand(
            operationId: h.ids.newUuid(),
            categoryId: feeCat1.id,
            expectedLocalRevision: feeCat1.localRevision,
          ),
        ),
        throwsA(isA<ConstraintViolationFailure>()),
      );

      // Duplicate active budget for same category/month rejected; income category rejected.
      await expectLater(
        () => h.budgets.createBudget(
          CreateBudgetCommand(
            operationId: h.ids.newUuid(),
            categoryId: base.food.id,
            period: MonthPeriod(2026, 11),
            limitAmount: 500000,
          ),
        ),
        throwsA(isA<ConstraintViolationFailure>()),
      );
      await expectLater(
        () => h.budgets.createBudget(
          CreateBudgetCommand(
            operationId: h.ids.newUuid(),
            categoryId: base.salary.id,
            period: MonthPeriod(2026, 11),
            limitAmount: 500000,
          ),
        ),
        throwsA(isA<ConstraintViolationFailure>()),
      );
    });

    test('handles Safe-to-Spend deficit, archived selection warning, expired date, and stable root reset', () async {
      // Selected mode using BCA only (2,450,000 - 3,405,000 - 1,000,000 = -1,955,000 -> deficit, allowance 0)
      final bcaOnly = await h.safeToSpend.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: h.ids.newUuid(),
          expectedLocalRevision: base.safeToSpendConfig.localRevision,
          selectionMode: SafeToSpendSelectionModeValues.selected,
          selectedWalletIds: [base.bca.id],
          plannedObligations: 3405000,
          emergencyReserve: 1000000,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      expect(bcaOnly.id, base.safeToSpendConfig.id); // Same stable root!

      final deficitCalc = await h.safeToSpend.calculateSafeToSpend();
      expect(deficitCalc.status, SafeToSpendStatus.deficit);
      expect(deficitCalc.availableFunds, -1955000);
      expect(deficitCalc.dailyAllowance, 0);

      // Expired date (today == nextIncomeOn -> remainingDays == 0 -> allowance 0, no div-by-zero)
      final expiredToday = await h.safeToSpend.calculateSafeToSpend(
        todayOverride: JakartaDate(2026, 12, 4),
      );
      expect(expiredToday.status, SafeToSpendStatus.expiredDate);
      expect(expiredToday.remainingDays, 0);
      expect(expiredToday.dailyAllowance, 0);

      // Archive the sole selected wallet (BCA) -> excluded warning & unconfigured state.
      await h.wallets.archiveWallet(
        ArchiveWalletCommand(
          operationId: h.ids.newUuid(),
          walletId: base.bca.id,
          expectedLocalRevision: base.bca.localRevision,
        ),
      );
      final archivedCalc = await h.safeToSpend.calculateSafeToSpend();
      expect(archivedCalc.status, SafeToSpendStatus.unconfigured);
      expect(archivedCalc.hasArchivedSelectionWarning, isTrue);
      expect(archivedCalc.excludedArchivedWalletIds, [base.bca.id]);

      // Reset configuration tombstones the stable root; re-saving reuses that SAME root UUID!
      await h.safeToSpend.resetConfiguration(
        ResetSafeToSpendConfigCommand(
          operationId: h.ids.newUuid(),
          expectedLocalRevision: bcaOnly.localRevision,
        ),
      );
      expect(await h.safeToSpend.getConfiguration(), isNull);
      expect(
        (await h.safeToSpend.calculateSafeToSpend()).status,
        SafeToSpendStatus.unconfigured,
      );

      final reSaved = await h.safeToSpend.saveConfiguration(
        SaveSafeToSpendConfigCommand(
          operationId: h.ids.newUuid(),
          expectedLocalRevision: bcaOnly.localRevision + 1,
          selectionMode: SafeToSpendSelectionModeValues.allActive,
          plannedObligations: 0,
          emergencyReserve: 0,
          nextIncomeOn: JakartaDate(2026, 12, 4),
        ),
      );
      expect(reSaved.id, base.safeToSpendConfig.id);
    });
  });
}
