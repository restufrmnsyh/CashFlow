import 'package:flutter/foundation.dart';

/// Immutable domain representation of a category row with its local revision.
@immutable
final class CategoryRecord {
  const CategoryRecord({
    required this.id,
    required this.userId,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorKey,
    required this.systemKey,
    required this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.version,
    required this.localRevision,
  });

  final String id;
  final String userId;
  final String name;
  final String kind;
  final String iconKey;
  final String colorKey;
  final String? systemKey;
  final int? archivedAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get isArchived => archivedAt != null;
  bool get isSystemCategory => systemKey != null;
}

@immutable
final class CreateCategoryCommand {
  const CreateCategoryCommand({
    required this.operationId,
    this.categoryId,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorKey,
  });

  final String operationId;
  final String? categoryId;
  final String name;
  final String kind;
  final String iconKey;
  final String colorKey;
}

@immutable
final class UpdateCategoryCommand {
  const UpdateCategoryCommand({
    required this.operationId,
    required this.categoryId,
    required this.expectedLocalRevision,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorKey,
  });

  final String operationId;
  final String categoryId;
  final int expectedLocalRevision;
  final String name;
  final String kind;
  final String iconKey;
  final String colorKey;
}

@immutable
final class ArchiveCategoryCommand {
  const ArchiveCategoryCommand({
    required this.operationId,
    required this.categoryId,
    required this.expectedLocalRevision,
  });

  final String operationId;
  final String categoryId;
  final int expectedLocalRevision;
}

@immutable
final class ProvisionTransferFeeCategoryCommand {
  const ProvisionTransferFeeCategoryCommand({
    required this.operationId,
    this.categoryId,
  });

  final String operationId;
  final String? categoryId;
}
