import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../app/debug_preview.dart';
import '../constants/cashflow_constants.dart';
import 'database_exceptions.dart';

/// Validated owner scope bound immutably to a single local SQLite database.
///
/// Owner identifiers must be canonical lowercase UUIDs so they are safe for
/// owner-scoped queries and deterministic app-private file naming without any
/// risk of path traversal or cross-owner collisions.
@immutable
final class OwnerIdentity {
  const OwnerIdentity._(this.userId);

  /// Validates and constructs an [OwnerIdentity] from [rawUserId].
  ///
  /// Throws [InvalidOwnerIdException] if [rawUserId] is empty, contains
  /// whitespace/uppercase/path characters, or is not a canonical UUID.
  factory OwnerIdentity.parse(String rawUserId) {
    if (!isValidCanonicalUuid(rawUserId)) {
      throw const InvalidOwnerIdException();
    }
    return OwnerIdentity._(rawUserId);
  }

  /// Subdirectory under application-private storage holding owner databases.
  static const String ownersSubdirectory = 'cashflow_owners';

  /// Canonical lowercase UUID identifying the authenticated account owner.
  final String userId;

  /// Deterministic safe database stem for this owner (no extension).
  String get databaseName => 'owner_$userId';

  /// Deterministic safe filename for this owner's SQLite database.
  String get databaseFileName => '$databaseName.sqlite';

  /// Resolves the isolated SQLite file path for this owner beneath [rootDir].
  ///
  /// Defensively verifies the normalized file stays inside [ownersSubdirectory].
  String resolveDatabaseFilePath(Directory rootDir) {
    final ownersDirPath = p.normalize(p.join(rootDir.path, ownersSubdirectory));
    final resolvedPath = p.normalize(p.join(ownersDirPath, databaseFileName));
    if (!p.isWithin(ownersDirPath, resolvedPath) ||
        p.basename(resolvedPath) != databaseFileName) {
      throw const InvalidOwnerIdException(
        'Path database pemilik gagal diverifikasi.',
      );
    }
    return resolvedPath;
  }

  /// Asserts that [candidateUserId] matches this bound owner scope.
  void assertMatches(String candidateUserId) {
    if (candidateUserId != userId) {
      throw const OwnerScopeViolationException();
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OwnerIdentity && other.userId == userId;

  @override
  int get hashCode => userId.hashCode;

  @override
  String toString() => 'OwnerIdentity($userId)';
}

/// Deterministic debug-only owner identity for local development before M5.
///
/// Compile-time gated by [kDebugMode] and runtime-checked against
/// [AppBuildMode.debug] so profile/release builds can never obtain it.
/// Cloud RPCs (M5/M6) must reject debug fixture identities.
abstract final class DebugOwnerIdentity {
  /// Fixed RFC 4122-shaped UUID reserved exclusively for local debug mode.
  static const String debugFixtureUserId =
      '00000000-0000-4000-8000-000000000001';

  /// Returns the debug fixture [OwnerIdentity] only in debug builds; returns
  /// `null` in profile and release builds.
  static OwnerIdentity? resolve(AppBuildMode buildMode) {
    if (!kDebugMode || buildMode != AppBuildMode.debug) {
      return null;
    }
    return OwnerIdentity.parse(debugFixtureUserId);
  }
}
