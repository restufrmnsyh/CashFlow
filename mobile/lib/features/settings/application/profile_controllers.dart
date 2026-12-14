import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../shared/providers/repository_providers.dart';
import '../domain/profile_models.dart';

/// Computes up to 2 uppercase initials from [displayName], or `null` if blank.
String? computeDisplayInitials(String? displayName) {
  final trimmed = displayName?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final parts = trimmed.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
  return letters.isEmpty ? null : letters;
}

/// Reactive stream of the active owner's persisted [ProfileRecord].
///
/// Automatically scopes to [ownerDatabaseProvider] so switching owners or
/// signing out never exposes another owner's profile.
final currentProfileProvider = StreamProvider.autoDispose<ProfileRecord?>((
  ref,
) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream<ProfileRecord?>.value(null);
  }
  return ref.watch(profileRepositoryProvider).watchProfile();
});

/// Application controller handling atomic profile edits with stable operation
/// IDs and typed error mapping.
final profileEditControllerProvider = Provider<ProfileEditController>(
  ProfileEditController.new,
);

final class ProfileEditController {
  ProfileEditController(this._ref);

  final Ref _ref;

  /// Validates and atomically updates the active owner's profile display name
  /// via [ProfileRepository.updateProfile], preserving currency (`IDR`),
  /// timezone (`Asia/Jakarta`), and existing appearance value.
  Future<({ProfileRecord? profile, CashFlowFailure? failure})>
  updateDisplayName({
    required String operationId,
    required int expectedLocalRevision,
    required String displayName,
    required String appearance,
  }) async {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      return (
        profile: null,
        failure: const InvalidInputFailure('Nama lengkap wajib diisi.'),
      );
    }
    if (trimmed.length > kMaxNameLength) {
      return (
        profile: null,
        failure: const InvalidInputFailure(
          'Nama lengkap maksimal 80 karakter.',
        ),
      );
    }
    try {
      final repo = _ref.read(profileRepositoryProvider);
      final updated = await repo.updateProfile(
        UpdateProfileCommand(
          operationId: operationId,
          expectedLocalRevision: expectedLocalRevision,
          displayName: trimmed,
          appearance: appearance,
        ),
      );
      return (profile: updated, failure: null);
    } on CashFlowFailure catch (failure) {
      return (profile: null, failure: failure);
    } on Object catch (error) {
      return (
        profile: null,
        failure: DatabaseWriteFailure(
          'Gagal menyimpan perubahan profil ke perangkat.',
          error,
        ),
      );
    }
  }
}
