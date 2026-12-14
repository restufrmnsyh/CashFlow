import 'package:drift/drift.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/atomic_mutation_writer.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/money_math.dart';
import '../../wallets/domain/wallet_models.dart';
import '../domain/profile_models.dart';

abstract interface class ProfileRepository {
  Future<ProfileRecord?> getProfile();
  Stream<ProfileRecord?> watchProfile();
  Future<ProfileRecord> createProfile(CreateProfileCommand command);
  Future<ProfileRecord> updateProfile(UpdateProfileCommand command);
  Future<ProfileRecord> completeOnboarding(CompleteOnboardingCommand command);
  Future<CompletedOnboardingResult> completeInitialOnboarding(
    CompleteInitialOnboardingCommand command,
  );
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

  @override
  Future<CompletedOnboardingResult> completeInitialOnboarding(
    CompleteInitialOnboardingCommand command,
  ) {
    return _writer.runAtomic(() async {
      final displayName = _validateDisplayName(command.displayName);
      _validateProfilePreferences(
        currency: command.currency,
        accountingTimezone: command.accountingTimezone,
        appearance: command.appearance,
      );
      final walletName = _validateWalletName(command.walletName);
      if (!WalletTypeValues.all.contains(command.walletType)) {
        throw const InvalidInputFailure('Jenis dompet tidak valid.');
      }
      if (!WalletIconKeyValues.all.contains(command.iconKey)) {
        throw const InvalidInputFailure('Ikon dompet tidak valid.');
      }
      if (!ColorKeyValues.all.contains(command.colorKey)) {
        throw const InvalidInputFailure('Warna dompet tidak valid.');
      }
      MoneyMath.validateNonNegativeAmount(
        command.initialBalance,
        fieldName: 'Saldo awal',
      );
      _validateUuid(command.profileOperationId, 'ID operasi profil');
      _validateUuid(command.walletOperationId, 'ID operasi dompet');
      if (command.profileOperationId == command.walletOperationId) {
        throw const InvalidInputFailure(
          'ID operasi profil dan dompet harus berbeda.',
        );
      }

      final today = _clock.todayJakarta();
      final openedOn = command.openedOn ?? today;
      if (openedOn.isAfter(today)) {
        throw const InvalidDateFailure(
          'Tanggal pembukaan dompet tidak boleh di masa depan.',
        );
      }

      final existingProfile =
          await (_db.select(
                _db.profiles,
              )..where((t) => t.userId.equals(_ownerId) & t.deletedAt.isNull()))
              .getSingleOrNull();

      // Idempotent reconciliation when onboarding already committed earlier
      // (e.g. duplicate submit, retry after metadata write failure, or restart
      // after SQLite commit before route update).
      if (existingProfile != null &&
          existingProfile.onboardingCompletedAt != null) {
        final existingProfileOutbox =
            await (_db.select(_db.syncOutbox)..where(
                  (t) =>
                      t.userId.equals(_ownerId) &
                      t.operationId.equals(command.profileOperationId),
                ))
                .getSingleOrNull();
        if (existingProfileOutbox != null) {
          final expectedPayload = _canonicalProfilePayload(
            id: existingProfile.id,
            displayName: displayName,
            currency: command.currency,
            accountingTimezone: command.accountingTimezone,
            appearance: command.appearance,
            onboardingCompletedAt: existingProfile.onboardingCompletedAt,
            deletedAt: existingProfile.deletedAt,
          );
          await _writer.checkIdempotency(
            operationId: command.profileOperationId,
            entityType: SyncEntityTypeValues.profiles,
            entityId: existingProfile.id,
            action: existingProfileOutbox.action,
            canonicalPayload: expectedPayload,
          );
        }

        final existingWallets =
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
        if (existingWallets.isEmpty) {
          throw const ConstraintViolationFailure(
            'Minimal satu dompet aktif wajib tersedia untuk profil yang sudah selesai.',
          );
        }
        final profileRev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.profiles,
              entityId: existingProfile.id,
            ) ??
            1;
        final walletRow = existingWallets.first;
        final walletRev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.wallets,
              entityId: walletRow.id,
            ) ??
            1;
        return CompletedOnboardingResult(
          profile: _toRecord(existingProfile, profileRev),
          wallet: _toWalletRecord(walletRow, walletRev),
          alreadyCompleted: true,
        );
      }

      final nowMs = _clock.nowEpochMs();
      final existingByWalletOp = await _findExistingOutboxEntity(
        command.walletOperationId,
        SyncEntityTypeValues.wallets,
      );
      final walletId =
          command.walletId ?? existingByWalletOp ?? _idGenerator.newUuid();
      _validateUuid(walletId, 'ID dompet');

      final walletPayload = <String, Object?>{
        'archived_at': null,
        'color_key': command.colorKey,
        'deleted_at': null,
        'icon_key': command.iconKey,
        'id': walletId,
        'initial_balance': command.initialBalance,
        'name': walletName,
        'opened_on': openedOn.toIsoDate(),
        'type': command.walletType,
      };

      final walletIdemp = await _writer.checkIdempotency(
        operationId: command.walletOperationId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: walletId,
        action: OutboxActionValues.create,
        canonicalPayload: walletPayload,
      );

      int walletRevision;
      if (walletIdemp == IdempotencyCheckResult.proceed) {
        await _db
            .into(_db.wallets)
            .insert(
              WalletsCompanion.insert(
                id: walletId,
                userId: _ownerId,
                name: walletName,
                type: command.walletType,
                initialBalance: Value(command.initialBalance),
                openedOn: openedOn.toIsoDate(),
                iconKey: command.iconKey,
                colorKey: command.colorKey,
                createdAt: nowMs,
                updatedAt: nowMs,
              ),
            );
        final recordedWallet = await _writer.recordMutation(
          operationId: command.walletOperationId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: walletId,
          action: OutboxActionValues.create,
          expectedLocalRevision: null,
          canonicalPayload: walletPayload,
          nowMs: nowMs,
        );
        walletRevision = recordedWallet.localRevision;
      } else {
        walletRevision =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.wallets,
              entityId: walletId,
            ) ??
            1;
      }

      final existingByProfileOp = await _findExistingOutboxProfile(
        command.profileOperationId,
      );
      final profileId =
          existingProfile?.id ??
          command.profileId ??
          existingByProfileOp ??
          _idGenerator.newUuid();
      _validateUuid(profileId, 'ID profil');

      final profilePayload = _canonicalProfilePayload(
        id: profileId,
        displayName: displayName,
        currency: command.currency,
        accountingTimezone: command.accountingTimezone,
        appearance: command.appearance,
        onboardingCompletedAt: nowMs,
        deletedAt: null,
      );

      final RecordedMutation recordedProfile;
      if (existingProfile == null) {
        final profileIdemp = await _writer.checkIdempotency(
          operationId: command.profileOperationId,
          entityType: SyncEntityTypeValues.profiles,
          entityId: profileId,
          action: OutboxActionValues.create,
          canonicalPayload: profilePayload,
        );
        if (profileIdemp == IdempotencyCheckResult.proceed) {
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
                  onboardingCompletedAt: Value(nowMs),
                  createdAt: nowMs,
                  updatedAt: nowMs,
                ),
              );
          recordedProfile = await _writer.recordMutation(
            operationId: command.profileOperationId,
            entityType: SyncEntityTypeValues.profiles,
            entityId: profileId,
            action: OutboxActionValues.create,
            expectedLocalRevision: null,
            canonicalPayload: profilePayload,
            nowMs: nowMs,
            explicitDependencyOperationIds: [command.walletOperationId],
          );
        } else {
          final rev =
              await _writer.getLocalRevision(
                entityType: SyncEntityTypeValues.profiles,
                entityId: profileId,
              ) ??
              1;
          recordedProfile = RecordedMutation(
            operationId: command.profileOperationId,
            localRevision: rev,
            serverVersion: 0,
            status: OutboxStatusValues.waiting,
          );
        }
      } else {
        final currentRev =
            await _writer.getLocalRevision(
              entityType: SyncEntityTypeValues.profiles,
              entityId: existingProfile.id,
            ) ??
            1;
        await (_db.update(_db.profiles)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.id.equals(existingProfile.id),
            ))
            .write(
              ProfilesCompanion(
                displayName: Value(displayName),
                appearance: Value(command.appearance),
                onboardingCompletedAt: Value(nowMs),
                updatedAt: Value(nowMs),
              ),
            );
        recordedProfile = await _writer.recordMutation(
          operationId: command.profileOperationId,
          entityType: SyncEntityTypeValues.profiles,
          entityId: existingProfile.id,
          action: OutboxActionValues.update,
          expectedLocalRevision: currentRev,
          canonicalPayload: profilePayload,
          nowMs: nowMs,
          explicitDependencyOperationIds: [command.walletOperationId],
        );
      }

      final committedProfile =
          await (_db.select(_db.profiles)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(profileId),
              ))
              .getSingle();
      final committedWallet =
          await (_db.select(_db.wallets)..where(
                (t) => t.userId.equals(_ownerId) & t.id.equals(walletId),
              ))
              .getSingle();

      return CompletedOnboardingResult(
        profile: _toRecord(committedProfile, recordedProfile.localRevision),
        wallet: _toWalletRecord(committedWallet, walletRevision),
      );
    });
  }

  Future<String?> _findExistingOutboxProfile(String operationId) =>
      _findExistingOutboxEntity(operationId, SyncEntityTypeValues.profiles);

  Future<String?> _findExistingOutboxEntity(
    String operationId,
    String entityType,
  ) async {
    if (!isValidCanonicalUuid(operationId)) return null;
    final row =
        await (_db.select(_db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_ownerId) & t.operationId.equals(operationId),
            ))
            .getSingleOrNull();
    return row?.entityType == entityType ? row?.entityId : null;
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

  WalletRecord _toWalletRecord(Wallet row, int localRevision) => WalletRecord(
    id: row.id,
    userId: row.userId,
    name: row.name,
    type: row.type,
    initialBalance: row.initialBalance,
    openedOn: JakartaDate.parse(row.openedOn),
    iconKey: row.iconKey,
    colorKey: row.colorKey,
    archivedAt: row.archivedAt,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
    version: row.version,
    localRevision: localRevision,
  );
}
