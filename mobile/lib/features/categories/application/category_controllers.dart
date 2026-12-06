import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../shared/providers/repository_providers.dart';
import '../domain/category_models.dart';

@immutable
final class CategoryListState {
  const CategoryListState({
    required this.activeCategories,
    required this.archivedCategories,
  });

  const CategoryListState.empty()
    : activeCategories = const [],
      archivedCategories = const [];

  final List<CategoryRecord> activeCategories;
  final List<CategoryRecord> archivedCategories;

  bool get isEmpty => activeCategories.isEmpty && archivedCategories.isEmpty;
}

/// Reactive stream of all non-deleted categories (active + archived) for the
/// current owner.
final allCategoriesProvider = StreamProvider.autoDispose<List<CategoryRecord>>((
  ref,
) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream.value(const []);
  }
  return ref
      .watch(categoryRepositoryProvider)
      .watchCategories(includeArchived: true);
});

/// Reactive active + archived categories filtered by canonical `kind`
/// (`'expense'` or `'income'`).
final categoriesByKindProvider = Provider.autoDispose
    .family<AsyncValue<CategoryListState>, String>((ref, kind) {
      final resolvedKind = kind == CategoryKindValues.income
          ? CategoryKindValues.income
          : CategoryKindValues.expense;
      return ref.watch(allCategoriesProvider).whenData((all) {
        final active = <CategoryRecord>[];
        final archived = <CategoryRecord>[];
        for (final category in all) {
          if (category.kind != resolvedKind) continue;
          if (category.isArchived) {
            archived.add(category);
          } else {
            active.add(category);
          }
        }
        return CategoryListState(
          activeCategories: active,
          archivedCategories: archived,
        );
      });
    });

/// Reactive single category lookup for edit screens.
///
/// Invalid UUIDs or foreign/missing records emit `AsyncData(null)`.
final categoryByIdProvider = Provider.autoDispose
    .family<AsyncValue<CategoryRecord?>, String>((ref, categoryId) {
      if (!isValidCanonicalUuid(categoryId)) {
        return const AsyncData(null);
      }
      return ref.watch(allCategoriesProvider).whenData((all) {
        for (final category in all) {
          if (category.id == categoryId) return category;
        }
        return null;
      });
    });

/// Checks whether [candidateName] matches an existing category of the same
/// [kind] for the active owner (soft UI warning only; not a DB unique constraint).
bool hasDuplicateCategoryName({
  required List<CategoryRecord> existing,
  required String kind,
  required String candidateName,
  String? excludeCategoryId,
}) {
  final normalized = candidateName.trim().toLowerCase();
  if (normalized.isEmpty) return false;
  return existing.any(
    (category) =>
        category.id != excludeCategoryId &&
        category.kind == kind &&
        category.name.trim().toLowerCase() == normalized,
  );
}

/// Re-entrancy-safe application controller for category mutations.
final categoryMutationControllerProvider =
    NotifierProvider.autoDispose<CategoryMutationController, bool>(
      CategoryMutationController.new,
    );

class CategoryMutationController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<CategoryRecord> createCategory({
    required String operationId,
    required String name,
    required String kind,
    required String iconKey,
    required String colorKey,
  }) => _runGuarded(() {
    final repo = ref.read(categoryRepositoryProvider);
    return repo.createCategory(
      CreateCategoryCommand(
        operationId: operationId,
        name: name,
        kind: kind,
        iconKey: iconKey,
        colorKey: colorKey,
      ),
    );
  });

  Future<CategoryRecord> updateCategory({
    required String operationId,
    required String categoryId,
    required int expectedLocalRevision,
    required String name,
    required String kind,
    required String iconKey,
    required String colorKey,
  }) => _runGuarded(() {
    final repo = ref.read(categoryRepositoryProvider);
    return repo.updateCategory(
      UpdateCategoryCommand(
        operationId: operationId,
        categoryId: categoryId,
        expectedLocalRevision: expectedLocalRevision,
        name: name,
        kind: kind,
        iconKey: iconKey,
        colorKey: colorKey,
      ),
    );
  });

  Future<CategoryRecord> archiveCategory({
    required String operationId,
    required String categoryId,
    required int expectedLocalRevision,
  }) => _runGuarded(() {
    final repo = ref.read(categoryRepositoryProvider);
    return repo.archiveCategory(
      ArchiveCategoryCommand(
        operationId: operationId,
        categoryId: categoryId,
        expectedLocalRevision: expectedLocalRevision,
      ),
    );
  });

  Future<T> _runGuarded<T>(Future<T> Function() action) async {
    state = true;
    try {
      return await action();
    } finally {
      if (ref.mounted) {
        state = false;
      }
    }
  }
}
