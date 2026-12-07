import 'negative_balance_consent.dart';

export 'negative_balance_consent.dart';

/// Typed financial, validation, concurrency, ownership, and storage failures.
///
/// Messages are Indonesian, user-safe, and intentionally omit raw payloads,
/// tokens, foreign owner identifiers, or sensitive notes.
sealed class CashFlowFailure implements Exception {
  const CashFlowFailure(this.message, {this.code, this.cause});

  final String message;
  final String? code;
  final Object? cause;

  @override
  String toString() => '$runtimeType(${code ?? 'error'}): $message';
}

/// Invalid user or command input (empty name, malformed amount, invalid enum).
final class InvalidInputFailure extends CashFlowFailure {
  const InvalidInputFailure(
    super.message, {
    super.code = 'invalid_input',
    super.cause,
  });
}

/// Invalid calendar date, future financial date, or date before wallet opening.
final class InvalidDateFailure extends CashFlowFailure {
  const InvalidDateFailure(
    super.message, {
    super.code = 'invalid_date',
    super.cause,
  });
}

/// Referenced entity does not exist, is tombstoned, or is unavailable to owner.
final class EntityNotFoundFailure extends CashFlowFailure {
  const EntityNotFoundFailure([
    super.message = 'Data yang diminta tidak ditemukan.',
  ]) : super(code: 'entity_not_found');
}

/// Operation attempted to read or write outside the bound account owner scope.
final class OwnerMismatchFailure extends CashFlowFailure {
  const OwnerMismatchFailure([
    super.message = 'Akses data ditolak karena identitas akun tidak sesuai.',
  ]) : super(code: 'owner_mismatch');
}

/// Archived wallet/category cannot be selected for a new financial record.
final class ArchivedEntityFailure extends CashFlowFailure {
  const ArchivedEntityFailure([
    super.message =
        'Dompet atau kategori yang sudah diarsipkan tidak dapat dipilih.',
  ]) : super(code: 'archived_entity');
}

/// Business or database uniqueness/referential rule violation.
final class ConstraintViolationFailure extends CashFlowFailure {
  const ConstraintViolationFailure(
    super.message, {
    super.code = 'constraint_violation',
    super.cause,
  });
}

/// An existing operation UUID was reused with a different command or payload.
final class DuplicateCommandConflictFailure extends CashFlowFailure {
  const DuplicateCommandConflictFailure([
    super.message =
        'ID operasi sudah digunakan oleh perintah lain yang berbeda.',
  ]) : super(code: 'duplicate_command_conflict');
}

/// Expected local revision does not match the current persisted local revision.
final class StaleRevisionFailure extends CashFlowFailure {
  const StaleRevisionFailure({
    required this.expectedRevision,
    required this.actualRevision,
  }) : super(
         'Data telah diperbarui sebelumnya. Muat ulang sebelum menyimpan perubahan.',
         code: 'stale_revision',
       );

  final int expectedRevision;
  final int actualRevision;
}

/// Projected wallet balance would become negative and requires fresh consent.
final class NegativeBalanceConfirmationRequiredFailure extends CashFlowFailure {
  const NegativeBalanceConfirmationRequiredFailure(this.consent)
    : super(
        'Saldo dompet akan menjadi negatif. Konfirmasi ulang diperlukan sebelum menyimpan.',
        code: 'negative_balance_confirmation_required',
      );

  final NegativeBalanceConsent consent;
  String get walletId => consent.projections.first.walletId;
  int get projectedBalance => consent.projections.first.projectedBalance;
}

/// Checked integer addition, subtraction, or aggregation exceeded bounds.
final class ArithmeticOverflowFailure extends CashFlowFailure {
  const ArithmeticOverflowFailure([
    super.message =
        'Perhitungan nominal melebihi batas maksimum yang diizinkan.',
  ]) : super(code: 'arithmetic_overflow');
}

/// Database handle is closed, switching owners, or unavailable.
final class DatabaseLifecycleFailure extends CashFlowFailure {
  const DatabaseLifecycleFailure([
    super.message = 'Penyimpanan lokal tidak tersedia atau sudah ditutup.',
    Object? cause,
  ]) : super(code: 'database_lifecycle', cause: cause);
}

/// Unexpected local SQLite write or transaction failure (never resets DB).
final class DatabaseWriteFailure extends CashFlowFailure {
  const DatabaseWriteFailure([
    super.message = 'Gagal menyimpan perubahan ke penyimpanan lokal.',
    Object? cause,
  ]) : super(code: 'database_write_failed', cause: cause);
}
