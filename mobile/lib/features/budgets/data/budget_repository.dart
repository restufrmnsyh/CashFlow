import 'package:drift/drift.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/atomic_mutation_writer.dart';
import '../../../core/database/financial_queries.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../domain/budget_models.dart';

abstract interface class BudgetRepository {
  Future<BudgetRecord?> getBudget(String budgetId);
  Future<List<BudgetProgressRecord>> getMonthlyBudgets(MonthPeriod period);
  Stream<List<BudgetProgressRecord>> watchMonthlyBudgets(MonthPeriod period);
  Stream<MonthlyBudgetOverview> watchMonthlyBudgetOverview(MonthPeriod period);
  Future<BudgetRecord> createBudget(CreateBudgetCommand command);
  Future<BudgetRecord> updateBudget(UpdateBudgetCommand command);
  Future<BudgetRecord> deleteBudget(DeleteBudgetCommand command);
  Future<int> getBudgetSpending(String budgetId);
  Future<int> getRemainingBudget(String budgetId);
  Future<BudgetThresholdStatus> getBudgetStatus(String budgetId);
}

class DriftBudgetRepository implements BudgetRepository {
  DriftBudgetRepository({
    required this._db,
    required AtomicMutationWriter mutationWriter,
    required FinancialQueryService queryService,
    required this._clock,
    required this._idGenerator,
  }) : _writer = mutationWriter,
       _queries = queryService;

  final AppDatabase _db;
  final AtomicMutationWriter _writer;
  final FinancialQueryService _queries;
  final CashFlowClock _clock;
  final IdGenerator _idGenerator;

  String get _ownerId => _db.owner.userId;

  @override
  Future<BudgetRecord?> getBudget(String budgetId) async {
    _writer.assertActiveOwner();
    if (!isValidCanonicalUuid(budgetId)) return null;
    final row =
        await (_db.select(_db.budgets)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.id.equals(budgetId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.budgets,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Future<List<BudgetProgressRecord>> getMonthlyBudgets(
    MonthPeriod period,
  ) async {
    _writer.assertActiveOwner();
    final rows =
        await (_db.select(_db.budgets)
              ..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.deletedAt.isNull() &
                    t.periodStart.equals(period.periodStartIso),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();

    final result = <BudgetProgressRecord>[];
    for (final row in rows) {
      final rev =
          await _writer.getLocalRevision(
            entityType: SyncEntityTypeValues.budgets,
            entityId: row.id,
          ) ??
          1;
      final budget = _toRecord(row, rev);
      final spent = await _queries.getCategoryMonthlySpending(
        categoryId: budget.categoryId,
        period: period,
      );
      result.add(_buildProgress(budget, spent));
    }
    return result;
  }

  @override
  Stream<List<BudgetProgressRecord>> watchMonthlyBudgets(MonthPeriod period) {
    _writer.assertActiveOwner();
    final trigger = _db.customSelect(
      'SELECT 1 AS monthly_budgets_trigger',
      readsFrom: {_db.budgets, _db.transactions, _db.transfers},
    );
    return trigger.watch().asyncMap((_) => getMonthlyBudgets(period));
  }

  @override
  Stream<MonthlyBudgetOverview> watchMonthlyBudgetOverview(MonthPeriod period) {
    _writer.assertActiveOwner();
    final trigger = _db.customSelect(
      'SELECT 1 AS budget_overview_trigger',
      readsFrom: {_db.budgets, _db.transactions, _db.transfers},
    );
    return trigger.watch().asyncMap((_) async {
      final items = await getMonthlyBudgets(period);
      final totalLimit = MoneyMath.checkedSum(
        items.map((item) => item.budget.limitAmount),
      );
      final totalBudgetedSpent = MoneyMath.checkedSum(
        items.map((item) => item.spentAmount),
      );
      final totalMonthlyExpense = await _queries.getMonthlyExpense(period);
      final totalRemaining = MoneyMath.checkedSubtract(
        totalLimit,
        totalBudgetedSpent,
      );
      final tenths = totalLimit > 0
          ? MoneyMath.budgetOverviewTenthsPercent(
              spent: totalBudgetedSpent,
              limit: totalLimit,
            )
          : null;

      return MonthlyBudgetOverview(
        period: period,
        budgets: items,
        totalLimit: totalLimit,
        totalBudgetedSpent: totalBudgetedSpent,
        totalMonthlyExpense: totalMonthlyExpense,
        totalRemaining: totalRemaining,
        overviewTenthsPercent: tenths,
      );
    });
  }

  @override
  Future<BudgetRecord> createBudget(CreateBudgetCommand command) {
    return _writer.runAtomic(() async {
      MoneyMath.validatePositiveAmount(
        command.limitAmount,
        fieldName: 'Batas anggaran',
      );
      if (!isValidCanonicalUuid(command.categoryId)) {
        throw const InvalidInputFailure('ID kategori anggaran tidak valid.');
      }

      final existingByOp = await _findExistingOutboxBudget(command.operationId);
      final budgetId =
          command.budgetId ?? existingByOp ?? _idGenerator.newUuid();
      if (!isValidCanonicalUuid(budgetId)) {
        throw const InvalidInputFailure('ID anggaran tidak valid.');
      }

      final payload = _canonicalBudgetPayload(
        id: budgetId,
        categoryId: command.categoryId,
        periodStart: command.period.periodStartIso,
        limitAmount: command.limitAmount,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.budgets,
        entityId: budgetId,
        action: OutboxActionValues.create,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final existing = await getBudget(budgetId);
        if (existing == null) throw const EntityNotFoundFailure();
        return existing;
      }

      final category =
          await (_db.select(_db.categories)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.categoryId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (category == null) {
        throw const EntityNotFoundFailure('Kategori tidak ditemukan.');
      }
      if (category.archivedAt != null) {
        throw const ArchivedEntityFailure(
          'Kategori yang sudah diarsipkan tidak dapat dibuatkan anggaran baru.',
        );
      }
      if (category.kind != CategoryKindValues.expense) {
        throw const ConstraintViolationFailure(
          'Anggaran hanya dapat dibuat untuk kategori pengeluaran.',
        );
      }

      final duplicate =
          await (_db.select(_db.budgets)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.categoryId.equals(command.categoryId) &
                    t.periodStart.equals(command.period.periodStartIso) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (duplicate != null) {
        throw const ConstraintViolationFailure(
          'Anggaran untuk kategori dan bulan tersebut sudah ada.',
        );
      }

      final nowMs = _clock.nowEpochMs();
      await _db
          .into(_db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: budgetId,
              userId: _ownerId,
              categoryId: category.id,
              periodStart: command.period.periodStartIso,
              limitAmount: command.limitAmount,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.budgets,
        entityId: budgetId,
        action: OutboxActionValues.create,
        expectedLocalRevision: null,
        canonicalPayload: payload,
        nowMs: nowMs,
        parentEntities: [
          ParentEntityRef(
            entityType: SyncEntityTypeValues.categories,
            entityId: category.id,
          ),
        ],
      );

      final created =
          await (_db.select(_db.budgets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(budgetId),
              ))
              .getSingle();
      return _toRecord(created, recorded.localRevision);
    });
  }

  @override
  Future<BudgetRecord> updateBudget(UpdateBudgetCommand command) {
    return _writer.runAtomic(() async {
      MoneyMath.validatePositiveAmount(
        command.limitAmount,
        fieldName: 'Batas anggaran',
      );

      final existing =
          await (_db.select(_db.budgets)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.budgetId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Anggaran tidak ditemukan.');
      }

      final payload = _canonicalBudgetPayload(
        id: existing.id,
        categoryId: existing.categoryId,
        periodStart: existing.periodStart,
        limitAmount: command.limitAmount,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.budgets,
        entityId: existing.id,
        action: OutboxActionValues.update,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final current = await getBudget(existing.id);
        if (current == null) throw const EntityNotFoundFailure();
        return current;
      }

      final nowMs = _clock.nowEpochMs();
      await (_db.update(
            _db.budgets,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            BudgetsCompanion(
              limitAmount: Value(command.limitAmount),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.budgets,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.budgets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<BudgetRecord> deleteBudget(DeleteBudgetCommand command) {
    return _writer.runAtomic(() async {
      final existing =
          await (_db.select(_db.budgets)..where(
                (t) =>
                    t.userId.equals(_ownerId) & t.id.equals(command.budgetId),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Anggaran tidak ditemukan.');
      }

      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalBudgetPayload(
          id: existing.id,
          categoryId: existing.categoryId,
          periodStart: existing.periodStart,
          limitAmount: existing.limitAmount,
          deletedAt: existing.deletedAt,
        );
        final status = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.budgets,
          entityId: existing.id,
          action: OutboxActionValues.delete,
          canonicalPayload: expectedPayload,
        );
        if (status == IdempotencyCheckResult.alreadyApplied) {
          final rev =
              await _writer.getLocalRevision(
                entityType: SyncEntityTypeValues.budgets,
                entityId: existing.id,
              ) ??
              1;
          return _toRecord(existing, rev);
        }
      }

      if (existing.deletedAt != null) {
        throw const EntityNotFoundFailure('Anggaran sudah dihapus.');
      }

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalBudgetPayload(
        id: existing.id,
        categoryId: existing.categoryId,
        periodStart: existing.periodStart,
        limitAmount: existing.limitAmount,
        deletedAt: nowMs,
      );

      // Tombstones only the budget limit; never deletes transactions.
      await (_db.update(
            _db.budgets,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            BudgetsCompanion(deletedAt: Value(nowMs), updatedAt: Value(nowMs)),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.budgets,
        entityId: existing.id,
        action: OutboxActionValues.delete,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final tombstoned =
          await (_db.select(_db.budgets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(tombstoned, recorded.localRevision);
    });
  }

  @override
  Future<int> getBudgetSpending(String budgetId) async {
    final budget = await getBudget(budgetId);
    if (budget == null) {
      throw const EntityNotFoundFailure('Anggaran tidak ditemukan.');
    }
    return _queries.getCategoryMonthlySpending(
      categoryId: budget.categoryId,
      period: budget.period,
    );
  }

  @override
  Future<int> getRemainingBudget(String budgetId) async {
    final budget = await getBudget(budgetId);
    if (budget == null) {
      throw const EntityNotFoundFailure('Anggaran tidak ditemukan.');
    }
    final spent = await _queries.getCategoryMonthlySpending(
      categoryId: budget.categoryId,
      period: budget.period,
    );
    return MoneyMath.checkedSubtract(budget.limitAmount, spent);
  }

  @override
  Future<BudgetThresholdStatus> getBudgetStatus(String budgetId) async {
    final budget = await getBudget(budgetId);
    if (budget == null) {
      throw const EntityNotFoundFailure('Anggaran tidak ditemukan.');
    }
    final spent = await _queries.getCategoryMonthlySpending(
      categoryId: budget.categoryId,
      period: budget.period,
    );
    return MoneyMath.evaluateBudgetStatus(
      spent: spent,
      limit: budget.limitAmount,
    );
  }

  Future<String?> _findExistingOutboxBudget(String operationId) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == SyncEntityTypeValues.budgets
        ? row?.entityId
        : null;
  }

  BudgetProgressRecord _buildProgress(BudgetRecord budget, int spent) {
    final remaining = MoneyMath.checkedSubtract(budget.limitAmount, spent);
    final status = MoneyMath.evaluateBudgetStatus(
      spent: spent,
      limit: budget.limitAmount,
    );
    final percent = MoneyMath.budgetWholePercent(
      spent: spent,
      limit: budget.limitAmount,
    );
    return BudgetProgressRecord(
      budget: budget,
      spentAmount: spent,
      remainingAmount: remaining,
      status: status,
      displayPercent: percent,
    );
  }

  Map<String, Object?> _canonicalBudgetPayload({
    required String id,
    required String categoryId,
    required String periodStart,
    required int limitAmount,
    required int? deletedAt,
  }) => <String, Object?>{
    'category_id': categoryId,
    'deleted_at': deletedAt,
    'id': id,
    'limit_amount': limitAmount,
    'period_start': periodStart,
  };

  BudgetRecord _toRecord(Budget row, int localRevision) => BudgetRecord(
    id: row.id,
    userId: row.userId,
    categoryId: row.categoryId,
    period: MonthPeriod.fromPeriodStart(row.periodStart),
    limitAmount: row.limitAmount,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
    version: row.version,
    localRevision: localRevision,
  );
}
