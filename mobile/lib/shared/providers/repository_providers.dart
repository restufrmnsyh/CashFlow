import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/atomic_mutation_writer.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/financial_queries.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/id_generator.dart';
import '../../features/budgets/data/budget_repository.dart';
import '../../features/categories/data/category_repository.dart';
import '../../features/safe_to_spend/data/safe_to_spend_repository.dart';
import '../../features/settings/data/profile_repository.dart';
import '../../features/transactions/data/transaction_repository.dart';
import '../../features/transfers/data/transfer_repository.dart';
import '../../features/wallets/data/wallet_repository.dart';

/// Injectable UTC clock provider (override with [FixedCashFlowClock] in tests).
final cashFlowClockProvider = Provider<CashFlowClock>(
  (ref) => const SystemCashFlowClock(),
);

/// Injectable canonical UUID generator provider.
final idGeneratorProvider = Provider<IdGenerator>(
  (ref) => const UuidV4Generator(),
);

/// Owner-scoped transactional mutation and durable outbox writer.
final atomicMutationWriterProvider = Provider<AtomicMutationWriter>((ref) {
  final db = ref.watch(requiredOwnerDatabaseProvider);
  return AtomicMutationWriter(db);
});

/// Owner-scoped shared financial query and reactive projection service.
final financialQueryServiceProvider = Provider<FinancialQueryService>((ref) {
  final db = ref.watch(requiredOwnerDatabaseProvider);
  return FinancialQueryService(db);
});

/// Reactive durable count of pending local outbox operations for the active
/// owner (`0` when no owner database is active).
final pendingSyncCountProvider = StreamProvider.autoDispose<int>((ref) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream.value(0);
  }
  return ref.watch(financialQueryServiceProvider).watchPendingSyncCount();
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return DriftProfileRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return DriftWalletRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    queryService: ref.watch(financialQueryServiceProvider),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return DriftCategoryRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return DriftTransactionRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    queryService: ref.watch(financialQueryServiceProvider),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  final categoryRepo = ref.watch(categoryRepositoryProvider);
  return DriftTransferRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    queryService: ref.watch(financialQueryServiceProvider),
    categoryRepository: categoryRepo is DriftCategoryRepository
        ? categoryRepo
        : DriftCategoryRepository(
            db: ref.watch(requiredOwnerDatabaseProvider),
            mutationWriter: ref.watch(atomicMutationWriterProvider),
            clock: ref.watch(cashFlowClockProvider),
            idGenerator: ref.watch(idGeneratorProvider),
          ),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return DriftBudgetRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    queryService: ref.watch(financialQueryServiceProvider),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});

final safeToSpendRepositoryProvider = Provider<SafeToSpendRepository>((ref) {
  return DriftSafeToSpendRepository(
    db: ref.watch(requiredOwnerDatabaseProvider),
    mutationWriter: ref.watch(atomicMutationWriterProvider),
    queryService: ref.watch(financialQueryServiceProvider),
    clock: ref.watch(cashFlowClockProvider),
    idGenerator: ref.watch(idGeneratorProvider),
  );
});
