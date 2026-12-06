import 'package:drift/drift.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/atomic_mutation_writer.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/money_math.dart';
import '../domain/profile_models.dart';

abstract interface class ProfileRepository {
  Future<ProfileRecord?> getProfile();
  Stream<ProfileRecord?> watchProfile();
  Future<ProfileRecord> createProfile(CreateProfileCommand command);
  Future<ProfileRecord> updateProfile(UpdateProfileCommand command);
  Future<ProfileRecord> completeOnboarding(CompleteOnboardingCommand command);
}

class DriftProfileRepository implements ProfileRepository {
  DriftProfileRepository({
    required this._db,
    required AtomicMutationWriter mutationWriter,
    required this._clock,
    required this._idGenerator,
  }) : _writer = mutationWriter;

  final AppDatabase _db;
  final AtomicMutationWriter _writer;
  final CashFlowClock _clock;
  final IdGenerator _idGenerator;

  String get _ownerId => _db.owner.userId;

  @override
  Future<ProfileRecord?> getProfile() async {
    _writer.assertActiveOwner();
    final row =
        await (_db.select(_db.profiles)
              ..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (row == null) return null;
    final rev =
        await _writer.getLocalRevision(
          entityType: SyncEntityTypeValues.profiles,
          entityId: row.id,
        ) ??
        1;
    return _toRecord(row, rev);
  }

  @override
  Stream<ProfileRecord?> watchProfile() {
    _writer.assertActiveOwner();
    return (_db.select(_db.profiles)
          ..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull()))
        .watchSingleOrNull()
        .asyncMap((row) async {
          if (row == null) return null;
          final rev =
              await _writer.getLocalRevision(
                entityType: SyncEntityTypeValues.profiles,
                entityId: row.id,
              ) ??
              1;
          return _toRecord(row, rev);
        });
  }

  @override
  Future<ProfileRecord> createProfile(CreateProfileCommand command) {
    return _writer.runAtomic(() async {
      final displayName = _validateDisplayName(command.displayName);
      _validateProfilePreferences(
        currency: command.currency,
        accountingTimezone: command.accountingTimezone,
        appearance: command.appearance,
      );

      final existingByOp = await _findExistingOutboxProfile(
        command.operationId,
      );
      final profileId =
          command.profileId ?? existingByOp ?? _idGenerator.newUuid();
      _validateUuid(profileId, 'ID profil');

      final payload = _canonicalProfilePayload(
        id: profileId,
        displayName: displayName,
        currency: command.currency,
        accountingTimezone: command.accountingTimezone,
        appearance: command.appearance,
        onboardingCompletedAt: null,
        deletedAt: null,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.profiles,
        entityId: profileId,
        action: OutboxActionValues.create,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final existing = await getProfile();
        if (existing == null) throw const EntityNotFoundFailure();
        return existing;
      }

      final existingProfile = await (_db.select(
        _db.profiles,
      )..where((t) => t.userId.equals(_ownerId))).getSingleOrNull();
      if (existingProfile != null) {
        throw const ConstraintViolationFailure(
          'Profil untuk akun ini sudah tersedia.',
        );
      }

      final nowMs = _clock.nowEpochMs();
      await _db
          .into(_db.profiles)
          .insert(
            ProfilesCompanion.insert(
              id: profileId,
              userId: _ownerId,
              displayName: displayName,
              currency: Value(command.currency),
              accountingTimezone: Value(command.accountingTimezone),
              appearance: Value(command.appearance),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.profiles,
        entityId: profileId,
        action: OutboxActionValues.create,
        expectedLocalRevision: null,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final row =
          await (_db.select(_db.profiles)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(profileId),
              ))
              .getSingle();
      return _toRecord(row, recorded.localRevision);
    });
  }

  @override
  Future<ProfileRecord> updateProfile(UpdateProfileCommand command) {
    return _writer.runAtomic(() async {
      final displayName = _validateDisplayName(command.displayName);
      if (!ProfileAppearanceValues.all.contains(command.appearance)) {
        throw const InvalidInputFailure('Pilihan tampilan profil tidak valid.');
      }

      final existing =
          await (_db.select(
                _db.profiles,
              )..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull()))
              .getSingleOrNull();
      if (existing == null) {
        throw const EntityNotFoundFailure('Profil akun belum dibuat.');
      }

      final payload = _canonicalProfilePayload(
        id: existing.id,
        displayName: displayName,
        currency: existing.currency,
        accountingTimezone: existing.accountingTimezone,
        appearance: command.appearance,
        onboardingCompletedAt: existing.onboardingCompletedAt,
        deletedAt: existing.deletedAt,
      );

      final idempotency = await _writer.checkIdempotency(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.profiles,
        entityId: existing.id,
        action: OutboxActionValues.update,
        canonicalPayload: payload,
      );
      if (idempotency == IdempotencyCheckResult.alreadyApplied) {
        final current = await getProfile();
        if (current == null) throw const EntityNotFoundFailure();
        return current;
      }

      final nowMs = _clock.nowEpochMs();
      await (_db.update(
            _db.profiles,
          )..where((t) => t.userId.equals(_ownerId) & t.id.equals(existing.id)))
          .write(
            ProfilesCompanion(
              displayName: Value(displayName),
              appearance: Value(command.appearance),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.profiles,
        entityId: existing.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
      );

      final updated =
          await (_db.select(_db.profiles)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(existing.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  @override
  Future<ProfileRecord> completeOnboarding(CompleteOnboardingCommand command) {
    return _writer.runAtomic(() async {
      final profile =
          await (_db.select(
                _db.profiles,
              )..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull()))
              .getSingleOrNull();
      if (profile == null) {
        throw const ConstraintViolationFailure(
          'Profil wajib dibuat sebelum menyelesaikan penyiapan.',
        );
      }

      // Check idempotency early using the committed onboarding timestamp if
      // this exact operationId already completed.
      final existingOutbox =
          await (_db.select(_db.syncOutbox)..where(
                (t) =>
                    t.userId.equals(_ownerId) &
                    t.operationId.equals(command.operationId),
              ))
              .getSingleOrNull();
      if (existingOutbox != null) {
        final expectedPayload = _canonicalProfilePayload(
          id: profile.id,
          displayName: profile.displayName,
          currency: profile.currency,
          accountingTimezone: profile.accountingTimezone,
          appearance: profile.appearance,
          onboardingCompletedAt: profile.onboardingCompletedAt,
          deletedAt: profile.deletedAt,
        );
        final status = await _writer.checkIdempotency(
          operationId: command.operationId,
          entityType: SyncEntityTypeValues.profiles,
          entityId: profile.id,
          action: OutboxActionValues.update,
          canonicalPayload: expectedPayload,
        );
        if (status == IdempotencyCheckResult.alreadyApplied) {
          final current = await getProfile();
          if (current == null) throw const EntityNotFoundFailure();
          return current;
        }
      }

      final nowMs = _clock.nowEpochMs();
      final today = _clock.todayJakarta();
      final parentDeps = <ParentEntityRef>[];
      final explicitDepOpIds = <String>[];

      if (command.firstWallet != null) {
        final input = command.firstWallet!;
        final walletName = _validateWalletName(input.name);
        if (!WalletTypeValues.all.contains(input.type)) {
          throw const InvalidInputFailure('Jenis dompet tidak valid.');
        }
        if (!WalletIconKeyValues.all.contains(input.iconKey)) {
          throw const InvalidInputFailure('Ikon dompet tidak valid.');
        }
        if (!ColorKeyValues.all.contains(input.colorKey)) {
          throw const InvalidInputFailure('Warna dompet tidak valid.');
        }
        MoneyMath.validateNonNegativeAmount(
          input.initialBalance,
          fieldName: 'Saldo awal',
        );
        final openedOn = input.openedOn ?? today;
        if (openedOn.isAfter(today)) {
          throw const InvalidDateFailure(
            'Tanggal pembukaan dompet tidak boleh di masa depan.',
          );
        }

        final walletId = input.walletId ?? _idGenerator.newUuid();
        _validateUuid(walletId, 'ID dompet');

        final walletPayload = <String, Object?>{
          'archived_at': null,
          'color_key': input.colorKey,
          'deleted_at': null,
          'icon_key': input.iconKey,
          'id': walletId,
          'initial_balance': input.initialBalance,
          'name': walletName,
          'opened_on': openedOn.toIsoDate(),
          'type': input.type,
        };

        final walletIdemp = await _writer.checkIdempotency(
          operationId: input.walletOperationId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: walletId,
          action: OutboxActionValues.create,
          canonicalPayload: walletPayload,
        );
        if (walletIdemp == IdempotencyCheckResult.proceed) {
          await _db
              .into(_db.wallets)
              .insert(
                WalletsCompanion.insert(
                  id: walletId,
                  userId: _ownerId,
                  name: walletName,
                  type: input.type,
                  initialBalance: Value(input.initialBalance),
                  openedOn: openedOn.toIsoDate(),
                  iconKey: input.iconKey,
                  colorKey: input.colorKey,
                  createdAt: nowMs,
                  updatedAt: nowMs,
                ),
              );
          await _writer.recordMutation(
            operationId: input.walletOperationId,
            entityType: SyncEntityTypeValues.wallets,
            entityId: walletId,
            action: OutboxActionValues.create,
            expectedLocalRevision: null,
            canonicalPayload: walletPayload,
            nowMs: nowMs,
          );
        }
        explicitDepOpIds.add(input.walletOperationId);
      } else {
        // Verify at least one active, non-deleted wallet already exists.
        final activeWallets =
            await (_db.select(_db.wallets)
                  ..where(
                    (t) =>
                        t.userId.equals(_ownerId) &
                        t.deletedAt.isNull() &
                        t.archivedAt.isNull(),
                  )
                  ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
                  ..limit(1))
                .get();
        if (activeWallets.isEmpty) {
          throw const ConstraintViolationFailure(
            'Minimal satu dompet aktif wajib tersedia sebelum menyelesaikan penyiapan.',
          );
        }
        parentDeps.add(
          ParentEntityRef(
            entityType: SyncEntityTypeValues.wallets,
            entityId: activeWallets.first.id,
          ),
        );
      }

      final completedAt = profile.onboardingCompletedAt ?? nowMs;
      final payload = _canonicalProfilePayload(
        id: profile.id,
        displayName: profile.displayName,
        currency: profile.currency,
        accountingTimezone: profile.accountingTimezone,
        appearance: profile.appearance,
        onboardingCompletedAt: completedAt,
        deletedAt: profile.deletedAt,
      );

      await (_db.update(_db.profiles)
            ..where((t) => t.userId.equals(_ownerId) & t.id.equals(profile.id)))
          .write(
            ProfilesCompanion(
              onboardingCompletedAt: Value(completedAt),
              updatedAt: Value(nowMs),
            ),
          );

      final recorded = await _writer.recordMutation(
        operationId: command.operationId,
        entityType: SyncEntityTypeValues.profiles,
        entityId: profile.id,
        action: OutboxActionValues.update,
        expectedLocalRevision: command.expectedLocalRevision,
        canonicalPayload: payload,
        nowMs: nowMs,
        parentEntities: parentDeps,
        explicitDependencyOperationIds: explicitDepOpIds,
      );

      final updated =
          await (_db.select(_db.profiles)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(profile.id),
              ))
              .getSingle();
      return _toRecord(updated, recorded.localRevision);
    });
  }

  Future<String?> _findExistingOutboxProfile(String operationId) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == SyncEntityTypeValues.profiles
        ? row?.entityId
        : null;
  }

  String _validateDisplayName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > kMaxNameLength) {
      throw const InvalidInputFailure(
        'Nama profil wajib diisi (1–80 karakter).',
      );
    }
    return trimmed;
  }

  String _validateWalletName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > kMaxNameLength) {
      throw const InvalidInputFailure(
        'Nama dompet wajib diisi (1–80 karakter).',
      );
    }
    return trimmed;
  }

  void _validateProfilePreferences({
    required String currency,
    required String accountingTimezone,
    required String appearance,
  }) {
    if (currency != kCurrencyCodeIdr) {
      throw const InvalidInputFailure('Mata uang yang didukung hanya IDR.');
    }
    if (accountingTimezone != kAccountingTimezone) {
      throw const InvalidInputFailure(
        'Zona waktu akuntansi yang didukung hanya Asia/Jakarta.',
      );
    }
    if (!ProfileAppearanceValues.all.contains(appearance)) {
      throw const InvalidInputFailure('Pilihan tampilan profil tidak valid.');
    }
  }

  void _validateUuid(String value, String label) {
    if (!isValidCanonicalUuid(value)) {
      throw InvalidInputFailure('$label harus berupa UUID yang valid.');
    }
  }

  Map<String, Object?> _canonicalProfilePayload({
    required String id,
    required String displayName,
    required String currency,
    required String accountingTimezone,
    required String appearance,
    required int? onboardingCompletedAt,
    required int? deletedAt,
  }) => <String, Object?>{
    'accounting_timezone': accountingTimezone,
    'appearance': appearance,
    'currency': currency,
    'deleted_at': deletedAt,
    'display_name': displayName,
    'id': id,
    'onboarding_completed_at': onboardingCompletedAt,
  };

  ProfileRecord _toRecord(Profile row, int localRevision) => ProfileRecord(
    id: row.id,
    userId: row.userId,
    displayName: row.displayName,
    currency: row.currency,
    accountingTimezone: row.accountingTimezone,
    appearance: row.appearance,
    onboardingCompletedAt: row.onboardingCompletedAt,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
    version: row.version,
    localRevision: localRevision,
  );
}
