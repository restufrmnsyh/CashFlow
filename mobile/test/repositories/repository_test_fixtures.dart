import 'dart:io';

import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database.dart';
import 'package:cashflow/core/utils/clock.dart';
import 'package:cashflow/core/utils/id_generator.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/budgets/data/budget_repository.dart';
import 'package:cashflow/features/budgets/domain/budget_models.dart';
import 'package:cashflow/features/categories/data/category_repository.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/safe_to_spend/data/safe_to_spend_repository.dart';
import 'package:cashflow/features/safe_to_spend/domain/safe_to_spend_models.dart';
import 'package:cashflow/features/settings/data/profile_repository.dart';
import 'package:cashflow/features/settings/domain/profile_models.dart';
import 'package:cashflow/features/transactions/data/transaction_repository.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/data/transfer_repository.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/data/wallet_repository.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';

/// Isolated deterministic repository test harness backed by real Drift/SQLite.
///
/// Completely separate from M1 UI preview fixtures and production account data.
class RepositoryTestHarness {
  RepositoryTestHarness._({
    required this.db,
    required this.clock,
    required this.ids,
    required this.writer,
    required this.queries,
    required this.profiles,
    required this.wallets,
    required this.categories,
    required this.transactions,
    required this.transfers,
    required this.budgets,
    required this.safeToSpend,
  });

  factory RepositoryTestHarness.inMemory({
    OwnerIdentity? owner,
    DateTime? initialUtc,
    void Function(MutationFaultStage stage)? faultInjector,
  }) {
    final resolvedOwner = owner ?? ownerA;
    final db = AppDatabase.inMemory(owner: resolvedOwner);
    return _build(
      db: db,
      initialUtc: initialUtc ?? referenceNowUtc,
      faultInjector: faultInjector,
    );
  }

  factory RepositoryTestHarness.forFile({
    required Directory rootDir,
    OwnerIdentity? owner,
    DateTime? initialUtc,
    void Function(MutationFaultStage stage)? faultInjector,
  }) {
    final resolvedOwner = owner ?? ownerA;
    final db = AppDatabase.forFile(owner: resolvedOwner, rootDir: rootDir);
    return _build(
      db: db,
      initialUtc: initialUtc ?? referenceNowUtc,
      faultInjector: faultInjector,
    );
  }

  static RepositoryTestHarness _build({
    required AppDatabase db,
    required DateTime initialUtc,
    void Function(MutationFaultStage stage)? faultInjector,
  }) {
    final clock = FixedCashFlowClock(initialUtc);
    final ids = SequentialIdGenerator();
    final writer = AtomicMutationWriter(db, faultInjector: faultInjector);
    final queries = FinancialQueryService(db);
    final categoryRepo = DriftCategoryRepository(
      db: db,
      mutationWriter: writer,
      clock: clock,
      idGenerator: ids,
    );
    return RepositoryTestHarness._(
      db: db,
      clock: clock,
      ids: ids,
      writer: writer,
      queries: queries,
      profiles: DriftProfileRepository(
        db: db,
        mutationWriter: writer,
        clock: clock,
        idGenerator: ids,
      ),
      wallets: DriftWalletRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: ids,
      ),
      categories: categoryRepo,
      transactions: DriftTransactionRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: ids,
      ),
      transfers: DriftTransferRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        categoryRepository: categoryRepo,
        clock: clock,
        idGenerator: ids,
      ),
      budgets: DriftBudgetRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: ids,
      ),
      safeToSpend: DriftSafeToSpendRepository(
        db: db,
        mutationWriter: writer,
        queryService: queries,
        clock: clock,
        idGenerator: ids,
      ),
    );
  }

  static final OwnerIdentity ownerA = OwnerIdentity.parse(
    '11111111-1111-4111-8111-111111111111',
  );
  static final OwnerIdentity ownerB = OwnerIdentity.parse(
    '22222222-2222-4222-8222-222222222222',
  );

  /// Reference instant: 24 November 2026 15:00:00 Asia/Jakarta (08:00:00 UTC).
  static final DateTime referenceNowUtc = DateTime.utc(2026, 11, 24, 8, 0, 0);

  final AppDatabase db;
  final FixedCashFlowClock clock;
  final SequentialIdGenerator ids;
  final AtomicMutationWriter writer;
  final FinancialQueryService queries;
  final DriftProfileRepository profiles;
  final DriftWalletRepository wallets;
  final DriftCategoryRepository categories;
  final DriftTransactionRepository transactions;
  final DriftTransferRepository transfers;
  final DriftBudgetRepository budgets;
  final DriftSafeToSpendRepository safeToSpend;

  Future<void> dispose() => db.close();
}

/// References returned after seeding the reconciled October/November baseline
/// from `docs/BUSINESS_RULES.md`.
class ReconciledBaselineRefs {
  const ReconciledBaselineRefs({
    required this.profile,
    required this.bca,
    required this.dana,
    required this.cash,
    required this.food,
    required this.shopping,
    required this.transport,
    required this.salary,
    required this.lunchTx,
    required this.foodBudget,
    required this.shoppingBudget,
    required this.transportBudget,
    required this.safeToSpendConfig,
  });

  final ProfileRecord profile;
  final WalletRecord bca;
  final WalletRecord dana;
  final WalletRecord cash;
  final CategoryRecord food;
  final CategoryRecord shopping;
  final CategoryRecord transport;
  final CategoryRecord salary;
  final TransactionRecord lunchTx;
  final BudgetRecord foodBudget;
  final BudgetRecord shoppingBudget;
  final BudgetRecord transportBudget;
  final SafeToSpendConfigRecord safeToSpendConfig;
}

/// Seeds the exact reconciled October/November financial ledger specified in
/// `docs/BUSINESS_RULES.md` through the real repositories (zero direct table
/// shortcuts, zero fake balance caches).
Future<ReconciledBaselineRefs> seedReconciledBusinessRulesBaseline(
  RepositoryTestHarness h,
) async {
  // Helper: convert Jakarta wall-clock date/hour to UTC epoch ms.
  int jakartaMs(int year, int month, int day, [int hour = 10]) =>
      DateTime.utc(year, month, day, hour - 7).millisecondsSinceEpoch;

  final profileCreated = await h.profiles.createProfile(
    CreateProfileCommand(
      operationId: h.ids.newUuid(),
      displayName: 'Nadira Putri',
    ),
  );

  final oct1 = JakartaDate(2026, 10, 1);
  final bca = await h.wallets.createWallet(
    CreateWalletCommand(
      operationId: h.ids.newUuid(),
      name: 'BCA',
      type: WalletTypeValues.bank,
      initialBalance: 1200000,
      openedOn: oct1,
      iconKey: WalletIconKeyValues.bank,
      colorKey: ColorKeyValues.indigo,
    ),
  );
  final dana = await h.wallets.createWallet(
    CreateWalletCommand(
      operationId: h.ids.newUuid(),
      name: 'DANA',
      type: WalletTypeValues.ewallet,
      initialBalance: 850000,
      openedOn: oct1,
      iconKey: WalletIconKeyValues.wallet,
      colorKey: ColorKeyValues.indigo,
    ),
  );
  final cash = await h.wallets.createWallet(
    CreateWalletCommand(
      operationId: h.ids.newUuid(),
      name: 'Tunai',
      type: WalletTypeValues.cash,
      initialBalance: 1500000,
      openedOn: oct1,
      iconKey: WalletIconKeyValues.cash,
      colorKey: ColorKeyValues.green,
    ),
  );

  final profile = await h.profiles.completeOnboarding(
    CompleteOnboardingCommand(
      operationId: h.ids.newUuid(),
      expectedLocalRevision: profileCreated.localRevision,
    ),
  );

  final food = await h.categories.createCategory(
    CreateCategoryCommand(
      operationId: h.ids.newUuid(),
      name: 'Makanan',
      kind: CategoryKindValues.expense,
      iconKey: CategoryIconKeyValues.food,
      colorKey: ColorKeyValues.amber,
    ),
  );
  final shopping = await h.categories.createCategory(
    CreateCategoryCommand(
      operationId: h.ids.newUuid(),
      name: 'Belanja',
      kind: CategoryKindValues.expense,
      iconKey: CategoryIconKeyValues.shopping,
      colorKey: ColorKeyValues.red,
    ),
  );
  final transport = await h.categories.createCategory(
    CreateCategoryCommand(
      operationId: h.ids.newUuid(),
      name: 'Transportasi',
      kind: CategoryKindValues.expense,
      iconKey: CategoryIconKeyValues.transport,
      colorKey: ColorKeyValues.indigo,
    ),
  );
  final salary = await h.categories.createCategory(
    CreateCategoryCommand(
      operationId: h.ids.newUuid(),
      name: 'Gaji',
      kind: CategoryKindValues.income,
      iconKey: CategoryIconKeyValues.briefcase,
      colorKey: ColorKeyValues.green,
    ),
  );

  // October 31 offsetting expenses -> zero carry on 1 November.
  for (final wallet in [bca, dana, cash]) {
    await h.transactions.createExpense(
      CreateTransactionCommand(
        operationId: h.ids.newUuid(),
        walletId: wallet.id,
        categoryId: shopping.id,
        kind: TransactionKindValues.expense,
        amount: wallet.initialBalance,
        occurredAt: jakartaMs(2026, 10, 31, 18),
        note: 'Pengeluaran Oktober',
      ),
    );
  }

  // November 1 salary income +6,500,000 to BCA.
  await h.transactions.createIncome(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: bca.id,
      categoryId: salary.id,
      kind: TransactionKindValues.income,
      amount: 6500000,
      occurredAt: jakartaMs(2026, 11, 1, 9),
      note: 'Gaji November',
    ),
  );

  // November zero-fee transfers: BCA -> DANA total 1,645,000; BCA -> Tunai 2,020,000.
  await h.transfers.createTransfer(
    CreateTransferCommand(
      operationId: h.ids.newUuid(),
      sourceWalletId: bca.id,
      destinationWalletId: dana.id,
      amount: 1445000,
      occurredAt: jakartaMs(2026, 11, 2, 10),
      note: 'Alokasi DANA',
    ),
  );
  await h.transfers.createTransfer(
    CreateTransferCommand(
      operationId: h.ids.newUuid(),
      sourceWalletId: bca.id,
      destinationWalletId: cash.id,
      amount: 2020000,
      occurredAt: jakartaMs(2026, 11, 2, 11),
      note: 'Alokasi tunai',
    ),
  );
  await h.transfers.createTransfer(
    CreateTransferCommand(
      operationId: h.ids.newUuid(),
      sourceWalletId: bca.id,
      destinationWalletId: dana.id,
      amount: 200000,
      occurredAt: jakartaMs(2026, 11, 24, 11),
      note: 'Isi saldo DANA',
    ),
  );

  // November expenses: BCA 385,000; DANA 350,000; Tunai 520,000.
  await h.transactions.createExpense(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: bca.id,
      categoryId: shopping.id,
      kind: TransactionKindValues.expense,
      amount: 200000,
      occurredAt: jakartaMs(2026, 11, 20, 12),
      note: 'Belanja lainnya',
    ),
  );
  await h.transactions.createExpense(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: bca.id,
      categoryId: shopping.id,
      kind: TransactionKindValues.expense,
      amount: 185000,
      occurredAt: jakartaMs(2026, 11, 23, 14),
      note: 'Belanja bulanan',
    ),
  );
  await h.transactions.createExpense(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: dana.id,
      categoryId: transport.id,
      kind: TransactionKindValues.expense,
      amount: 326000,
      occurredAt: jakartaMs(2026, 11, 19, 8),
      note: 'Transportasi lainnya',
    ),
  );
  await h.transactions.createExpense(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: dana.id,
      categoryId: transport.id,
      kind: TransactionKindValues.expense,
      amount: 24000,
      occurredAt: jakartaMs(2026, 11, 23, 9),
      note: 'Transportasi',
    ),
  );
  await h.transactions.createExpense(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: cash.id,
      categoryId: food.id,
      kind: TransactionKindValues.expense,
      amount: 485000,
      occurredAt: jakartaMs(2026, 11, 22, 13),
      note: 'Makanan lainnya',
    ),
  );
  final lunchTx = await h.transactions.createExpense(
    CreateTransactionCommand(
      operationId: h.ids.newUuid(),
      walletId: cash.id,
      categoryId: food.id,
      kind: TransactionKindValues.expense,
      amount: 35000,
      occurredAt: jakartaMs(2026, 11, 24, 12),
      note: 'Makan siang',
    ),
  );

  // November budgets: Food 600k, Shopping 700k, Transport 850k.
  final nov2026 = MonthPeriod(2026, 11);
  final foodBudget = await h.budgets.createBudget(
    CreateBudgetCommand(
      operationId: h.ids.newUuid(),
      categoryId: food.id,
      period: nov2026,
      limitAmount: 600000,
    ),
  );
  final shoppingBudget = await h.budgets.createBudget(
    CreateBudgetCommand(
      operationId: h.ids.newUuid(),
      categoryId: shopping.id,
      period: nov2026,
      limitAmount: 700000,
    ),
  );
  final transportBudget = await h.budgets.createBudget(
    CreateBudgetCommand(
      operationId: h.ids.newUuid(),
      categoryId: transport.id,
      period: nov2026,
      limitAmount: 850000,
    ),
  );

  final stsConfig = await h.safeToSpend.saveConfiguration(
    SaveSafeToSpendConfigCommand(
      operationId: h.ids.newUuid(),
      selectionMode: SafeToSpendSelectionModeValues.allActive,
      plannedObligations: 3405000,
      emergencyReserve: 1000000,
      nextIncomeOn: JakartaDate(2026, 12, 4),
    ),
  );

  return ReconciledBaselineRefs(
    profile: profile,
    bca: bca,
    dana: dana,
    cash: cash,
    food: food,
    shopping: shopping,
    transport: transport,
    salary: salary,
    lunchTx: lunchTx,
    foodBudget: foodBudget,
    shoppingBudget: shoppingBudget,
    transportBudget: transportBudget,
    safeToSpendConfig: stsConfig,
  );
}
