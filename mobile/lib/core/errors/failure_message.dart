import '../database/database_exceptions.dart';
import 'financial_failure.dart';

/// Maps domain, repository, and storage errors into safe Indonesian UI copy.
///
/// Never exposes raw SQL statements, table/column names, foreign owner IDs,
/// stack traces, or authentication tokens.
String userSafeFailureMessage(Object error) {
  if (error is CashFlowFailure) {
    return switch (error) {
      OwnerMismatchFailure() => 'Data tidak tersedia untuk akun ini.',
      DuplicateCommandConflictFailure() => 'Perintah sebelumnya sudah diproses. Muat ulang data sebelum mencoba lagi.',
      DatabaseLifecycleFailure() =>
        'Penyimpanan lokal sedang tidak tersedia. Coba lagi sebentar.',
      DatabaseWriteFailure() => 'Gagal menyimpan perubahan ke perangkat. Data formulir tetap dipertahankan.',
      InvalidInputFailure() ||
      InvalidDateFailure() ||
      EntityNotFoundFailure() ||
      ArchivedEntityFailure() ||
      ConstraintViolationFailure() ||
      StaleRevisionFailure() ||
      NegativeBalanceConfirmationRequiredFailure() ||
      ArithmeticOverflowFailure() => error.message,
    };
  }
  if (error is CashFlowDatabaseException) {
    return 'Penyimpanan lokal belum siap untuk akun aktif.';
  }
  return 'Terjadi kesalahan pada penyimpanan lokal. Data tidak diubah.';
}
