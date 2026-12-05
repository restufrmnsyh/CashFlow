/// Typed exceptions for local database infrastructure, owner scoping,
/// integrity verification, and migrations.
///
/// Messages intentionally avoid exposing raw credentials, personal notes,
/// or financial amounts.
sealed class CashFlowDatabaseException implements Exception {
  const CashFlowDatabaseException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when an owner identifier is missing or not a valid canonical UUID.
final class InvalidOwnerIdException extends CashFlowDatabaseException {
  const InvalidOwnerIdException([
    super.message =
        'Identitas pemilik harus berupa UUID lowercase kanonis yang valid.',
  ]);
}

/// Thrown when an operation attempts to access data outside the bound owner.
final class OwnerScopeViolationException extends CashFlowDatabaseException {
  const OwnerScopeViolationException([
    super.message = 'Operasi database melanggar isolasi pemilik akun.',
  ]);
}

/// Thrown when database lifecycle invariants are violated (e.g. using a closed
/// instance or attempting to open a database without an active owner).
final class DatabaseLifecycleException extends CashFlowDatabaseException {
  const DatabaseLifecycleException(super.message, [super.cause]);
}

/// Thrown when SQLite integrity or foreign-key verification detects corruption
/// or constraint violations. Never silently reset a database on this error.
final class DatabaseIntegrityException extends CashFlowDatabaseException {
  const DatabaseIntegrityException(
    String message, {
    this.violations = const [],
    Object? cause,
  }) : super(message, cause);

  final List<String> violations;
}

/// Thrown when schema migration encounters an unsupported version transition
/// or fails post-migration verification.
final class DatabaseMigrationException extends CashFlowDatabaseException {
  const DatabaseMigrationException(super.message, [super.cause]);
}
