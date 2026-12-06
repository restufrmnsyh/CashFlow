import 'package:drift/drift.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/atomic_mutation_writer.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../domain/category_models.dart';

abstract interface class CategoryRepository {
  Future<CategoryRecord?> getCategory(String categoryId);
  Future<CategoryRecord?> getTransferFeeCategory();
  Stream<List<CategoryRecord>> watchCategories({
    String? kind,
    bool includeArchived = false,
  });
  Future<CategoryRecord> createCategory(CreateCategoryCommand command);
  Future<CategoryRecord> updateCategory(UpdateCategoryCommand command);
  Future<CategoryRecord> archiveCategory(ArchiveCategoryCommand command);
  Future<CategoryRecord> provisionTransferFeeCategory(
    ProvisionTransferFeeCategoryCommand command,
  );
}

class DriftCategoryRepository implements CategoryRepository {
  DriftCategoryRepository({
    required this._db,
    required AtomicMutationWriter mutationWriter,
    required this._clock,
    required this._idGenerator,
  }) : _writer = mutationWriter;

  static const String defaultTransferFeeCategoryName = 'Biaya transfer';

  final AppDatabase _db;
  final AtomicMutationWriter _writer;
  final CashFlowClock _clock;
  final IdGenerator _idGenerator;

  String get _ownerId => _db.owner.userId;

  @override
  Future<CategoryRecord?> getCategory(String categoryId) async {
    _writer.assertActiveOwner();
    if (!isValidCanonicalUuid(categoryId)) return null;
    final row =
        await (_db.select(_db.categories)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.id.equals(categoryId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.categories,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Future<CategoryRecord?> getTransferFeeCategory() async {
    _writer.assertActiveOwner();
    final row =
        await (_db.select(_db.categories)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.systemKey.equals(CategorySystemKeyValues.transferFee) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.categories,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Stream<List<CategoryRecord>> watchCategories({
    String? kind,
    bool includeArchived = false,
  }) {
    _writer.assertActiveOwner();
    if (kind != null && !CategoryKindValues.all.contains(kind)) {
      throw const InvalidInputFailure('Jenis kategori tidak valid.');
    }
    final query = _db.select(_db.categories)
      ..where((t) {
        var predicate = t.userId.equals(_ownerId) & t.deletedAt.isNull();
        if (kind != null) {
          predicate = predicate & t.kind.equals(kind);
        }
        if (!includeArchived) {
          predicate = predicate & t.archivedAt.isNull();
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ]);

    return query.watch().asyncMap((rows) async {
      final result = <CategoryRecord>[];
      for (final row in rows) {
        final rev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.categories,
              entityId: row.id,
            ) ??
            1;
        result.add(_toRecord(row, rev));
      }
      return result;
    });
  }

  @override
  Future<CategoryRecord> createCategory(CreateCategoryCommand command) {
    return _writer.runAtomic(() async {
      final name = _validateName(command.name);
      _validateCategoryEnums(
        kind: command.kind,
        iconKey: command.iconKey,
        colorKey: command.colorKey,
      );

      final existingByOp = await _findExistingOutboxCategory(
        command.operationId,
      );
      final categoryId =
          command.categoryId ?? existingByOp ?? _idGenerator.newUuid();
      if (!isValidCanonicalUuid(categoryId)) {
        throw const InvalidInputFailure('ID kategori tidak valid.');
      }

      final payload = _canonicalCategoryPayload(
        id: categoryId,
        name: name,
        kind: command.kind,
        iconKey: command.iconKey,
        colorKey: command.colorKey,
        systemKey: null,
        archivedAt: null,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.categories,
        entityId: categoryId,
        action: OutboxActionValues.create,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final existing = await getCategory(categoryId);
        if (existing == null) throw const EntityNotFoundFailure();
        return existing;
      }

      final nowMs = _clock.nowEpochMs();
      await _db
          .into(_db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: categoryId,
              userId: _ownerId,
              name: name,
              kind: command.kind,
              iconKey: command.iconKey,
              colorKey: command.colorKey,
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.categories,
        entityId: categoryId,
        action: OutboxActionValues.create,
        expectedLocalRevision: null,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final row =
          await (_db.select(_db.categories)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(categoryId),
              ))
              .getSingle();
      return _toRecord(row, recorded.localRevision);
    });
  }

  @override
  Future<CategoryRecord> updateCategory(UpdateCategoryCommand command) {
    return _writer.runAtomic(() async {
      final name = _validateName(command.name);
      _validateCategoryEnums(
        kind: command.kind,
        iconKey: command.iconKey,
        colorKey: command.colorKey,
      );

      final existing =
          await (_db.select(_db.categories)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.categoryId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Kategori tidak ditemukan.');
      }

      if (existing.systemKey != null &&
          command.kind != CategoryKindValues.expense) {
        throw const ConstraintViolationFailure(
          'Kategori sistem biaya transfer harus tetap bertipe pengeluaran.',
        );
      }

      final payload = _canonicalCategoryPayload(
        id: existing.id,
        name: name,
        kind: command.kind,
        iconKey: command.iconKey,
        colorKey: command.colorKey,
        systemKey: existing.systemKey,
        archivedAt: existing.archivedAt,
        deletedAt: existing.deletedAt,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.categories,
        entityId: existing.id,
        action: OutboxActionValues.update,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final current = await getCategory(existing.id);
        if (current == null) throw const EntityNotFoundFailure();
        return current;
      }

      // Category kind becomes immutable once referenced by any transaction,
      // transfer fee, or budget.
      if (command.kind != existing.kind) {
        if (await _isCategoryReferenced(existing.id)) {
          throw const ConstraintViolationFailure(
            'Jenis kategori tidak dapat diubah karena sudah digunakan pada riwayat keuangan.',
          );
        }
      }

      final nowMs = _clock.nowEpochMs();
      await (_db.update(
            _db.categories,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            CategoriesCompanion(
              name: Value(name),
              kind: Value(command.kind),
              iconKey: Value(command.iconKey),
              colorKey: Value(command.colorKey),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.categories,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.categories)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<CategoryRecord> archiveCategory(ArchiveCategoryCommand command) {
    return _writer.runAtomic(() async {
      final existing =
          await (_db.select(_db.categories)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.id.equals(command.categoryId) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Kategori tidak ditemukan.');
      }

      if (existing.systemKey != null) {
        throw const ConstraintViolationFailure(
          'Kategori sistem biaya transfer tidak dapat diarsipkan.',
        );
      }

      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalCategoryPayload(
          id: existing.id,
          name: existing.name,
          kind: existing.kind,
          iconKey: existing.iconKey,
          colorKey: existing.colorKey,
          systemKey: existing.systemKey,
          archivedAt: existing.archivedAt,
          deletedAt: existing.deletedAt,
        );
        final idempotency = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.categories,
          entityId: existing.id,
          action: OutboxActionValues.update,
          canonicalPayload: expectedPayload,
        );
        if (idempotency == IdempotencyCheckResult.alreadyApplied) {
          final current = await getCategory(existing.id);
          if (current == null) throw const EntityNotFoundFailure();
          return current;
        }
      }

      if (existing.archivedAt != null) {
        throw const ArchivedEntityFailure('Kategori sudah diarsipkan.');
      }

      final nowMs = _clock.nowEpochMs();
      final payload = _canonicalCategoryPayload(
        id: existing.id,
        name: existing.name,
        kind: existing.kind,
        iconKey: existing.iconKey,
        colorKey: existing.colorKey,
        systemKey: existing.systemKey,
        archivedAt: nowMs,
        deletedAt: existing.deletedAt,
      );

      await (_db.update(
            _db.categories,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            CategoriesCompanion(
              archivedAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.categories,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.categories)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<CategoryRecord> provisionTransferFeeCategory(
    ProvisionTransferFeeCategoryCommand command,
  ) {
    return _writer.runAtomic(
      () => ensureTransferFeeCategoryInTransaction(
        operationId: command.operationId,
        categoryId: command.categoryId,
      ),
    );
  }

  /// Idempotently ensures the owner's reserved `transfer_fee` system category
  /// exists inside an already-active Drift transaction.
  ///
  /// Shared with `DriftTransferRepository` so fee-bearing transfers provision
  /// the system category and chain `outbox_dependencies` atomically.
  Future<CategoryRecord> ensureTransferFeeCategoryInTransaction({
    required String operationId,
    String? categoryId,
  }) async {
    _writer.assertActiveOwner();
    final existing =
        await (_db.select(_db.categories)..where(
              (t) =>
                  t.userId.equals(_ownerId) &
                  t.systemKey.equals(CategorySystemKeyValues.transferFee) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (existing != null) {
      final rev =
          await _writer.getLocalRevision(
            entityType: SyncEntityTypeValues.categories,
            entityId: existing.id,
          ) ??
          1;
      return _toRecord(existing, rev);
    }

    final resolvedId = categoryId ?? _idGenerator.newUuid();
    if (!isValidCanonicalUuid(resolvedId)) {
      throw const InvalidInputFailure(
        'ID kategori biaya transfer tidak valid.',
      );
    }

    final payload = _canonicalCategoryPayload(
      id: resolvedId,
      name: defaultTransferFeeCategoryName,
      kind: CategoryKindValues.expense,
      iconKey: CategoryIconKeyValues.transfer,
      colorKey: ColorKeyValues.indigo,
      systemKey: CategorySystemKeyValues.transferFee,
      archivedAt: null,
      deletedAt: null,
    );

    final idempotency = await _writer.checkIdempotency(
      operationId: operationId,
      entityType: SyncEntityTypeValues.categories,
      entityId: resolvedId,
      action: OutboxActionValues.create,
      canonicalPayload: payload,
    );
    if (idempotency == IdempotencyCheckResult.alreadyApplied) {
      final current = await getTransferFeeCategory();
      if (current == null) throw const EntityNotFoundFailure();
      return current;
    }

    final nowMs = _clock.nowEpochMs();
    await _db
        .into(_db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: resolvedId,
            userId: _ownerId,
            name: defaultTransferFeeCategoryName,
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.transfer,
            colorKey: ColorKeyValues.indigo,
            systemKey: const Value(CategorySystemKeyValues.transferFee),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );

    final recorded = await _writer.recordMutation(
      operationId: operationId,
      entityType: SyncEntityTypeValues.categories,
      entityId: resolvedId,
      action: OutboxActionValues.create,
      expectedLocalRevision: null,
      canonicalPayload: payload,
      nowMs: nowMs,
    );

    final created =
        await (_db.select(_db.categories)..where(
              (t) => t.userId.equals(_ownerId) & t.id.equals(resolvedId),
            ))
            .getSingle();
    return _toRecord(created, recorded.localRevision);
  }

  Future<bool> _isCategoryReferenced(String categoryId) async {
    final txRef =
        await (_db.select(_db.transactions)
              ..where(
                (t) =>
                    t.userId.equals(_ownerId) & t.categoryId.equals(categoryId),
              )
              ..limit(1))
            .getSingleOrNull();
    if (txRef != null) return true;

    final transferRef =
        await (_db.select(_db.transfers)
              ..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.feeCategoryId.equals(categoryId),
              )
              ..limit(1))
            .getSingleOrNull();
    if (transferRef != null) return true;

    final budgetRef =
        await (_db.select(_db.budgets)
              ..where(
                (t) =>
                    t.userId.equals(_ownerId) & t.categoryId.equals(categoryId),
              )
              ..limit(1))
            .getSingleOrNull();
    return budgetRef != null;
  }

  Future<String?> _findExistingOutboxCategory(String operationId) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == SyncEntityTypeValues.categories
        ? row?.entityId
        : null;
  }

  String _validateName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > kMaxNameLength) {
      throw const InvalidInputFailure(
        'Nama kategori wajib diisi (1–80 karakter).',
      );
    }
    return trimmed;
  }

  void _validateCategoryEnums({
    required String kind,
    required String iconKey,
    required String colorKey,
  }) {
    if (!CategoryKindValues.all.contains(kind)) {
      throw const InvalidInputFailure('Jenis kategori tidak valid.');
    }
    if (!CategoryIconKeyValues.all.contains(iconKey)) {
      throw const InvalidInputFailure('Ikon kategori tidak valid.');
    }
    if (!ColorKeyValues.all.contains(colorKey)) {
      throw const InvalidInputFailure('Warna kategori tidak valid.');
    }
  }

  Map<String, Object?> _canonicalCategoryPayload({
    required String id,
    required String name,
    required String kind,
    required String iconKey,
    required String colorKey,
    required String? systemKey,
    required int? archivedAt,
    required int? deletedAt,
  }) => <String, Object?>{
    'archived_at': archivedAt,
    'color_key': colorKey,
    'deleted_at': deletedAt,
    'icon_key': iconKey,
    'id': id,
    'kind': kind,
    'name': name,
    'system_key': systemKey,
  };

  CategoryRecord _toRecord(Category row, int localRevision) => CategoryRecord(
    id: row.id,
    userId: row.userId,
    name: row.name,
    kind: row.kind,
    iconKey: row.iconKey,
    colorKey: row.colorKey,
    systemKey: row.systemKey,
    archivedAt: row.archivedAt,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
    version: row.version,
    localRevision: localRevision,
  );
}
