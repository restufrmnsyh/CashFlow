import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/financial_queries.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/sync/sync_crypto.dart';
import '../../../core/sync/sync_protocol.dart';
import '../../../core/sync/sync_pull_protocol.dart';
import '../../../core/utils/jakarta_date.dart';
import 'conflict_resolution_store.dart';

/// Owner-scoped atomic journal application using the existing Drift v1 schema.
final class PullStore {
  PullStore(
    this.db, {
    required this.nextConflictId,
    this.evidenceDirectory = getApplicationSupportDirectory,
  });

  final AppDatabase db;
  final String Function() nextConflictId;
  final Future<Directory> Function() evidenceDirectory;
  String get _owner => db.owner.userId;

  Future<SyncCheckpoint?> readCheckpoint() =>
      (db.select(db.syncCheckpoints)..where(
            (t) =>
                t.userId.equals(_owner) &
                t.stream.equals(SyncStreamValues.domain),
          ))
          .getSingleOrNull();

  void _checkSession(bool Function() isCurrent) {
    if (db.isClosed || !isCurrent()) throw const SyncCancelledException();
  }

  Future<void> captureBootstrap({
    required SyncPullPage page,
    required int now,
    required bool Function() isCurrent,
  }) => db.transaction(() async {
    _checkSession(isCurrent);
    final checkpoint = await readCheckpoint();
    if (page.request.owner != db.owner ||
        checkpoint?.initialized == true ||
        (checkpoint?.cursor ?? 0) != page.request.cursor ||
        (checkpoint?.bootstrapHighWater != null &&
            checkpoint!.bootstrapHighWater != page.highWater)) {
      throw const SyncProtocolFailure('Batas pemulihan cloud berubah.');
    }
    if (checkpoint?.bootstrapHighWater == page.highWater) return;
    await _writeCheckpoint(
      checkpoint: checkpoint,
      cursor: page.request.cursor,
      now: now,
      highWater: page.highWater,
      completed: false,
      initialized: false,
    );
    _checkSession(isCurrent);
  });

  Future<void> applyPage({
    required SyncPullPage page,
    required bool bootstrap,
    required int now,
    required bool Function() isCurrent,
  }) async {
    try {
      await db.transaction(() async {
        _checkSession(isCurrent);
        final checkpoint = await readCheckpoint();
        if (page.request.owner != db.owner ||
            (checkpoint?.cursor ?? 0) != page.request.cursor ||
            (bootstrap
                ? checkpoint?.initialized != false ||
                      checkpoint?.bootstrapHighWater != page.highWater
                : checkpoint?.initialized != true)) {
          throw const SyncProtocolFailure(
            'Kursor pemulihan lokal tidak sesuai.',
          );
        }
        for (final entry in page.entries) {
          _checkSession(isCurrent);
          await _applyEntry(entry, now);
        }
        if (page.entries.isNotEmpty) {
          final finance = FinancialQueryService(db);
          await finance.getTotalBalance();
          final periods = <MonthPeriod>{
            for (final entry in page.entries)
              if (entry.snapshot['occurred_on'] case final String date)
                JakartaDate.parse(date).toMonthPeriod(),
          };
          for (final period in periods) {
            await finance.getMonthlyIncome(period);
            await finance.getMonthlyExpense(period);
          }
        }
        if (bootstrap && page.complete && page.highWater > 0) {
          final completedProfile =
              await (db.select(db.profiles)..where(
                    (t) =>
                        t.userId.equals(_owner) &
                        t.deletedAt.isNull() &
                        t.onboardingCompletedAt.isNotNull(),
                  ))
                  .getSingleOrNull();
          final wallet =
              await (db.select(db.wallets)
                    ..where(
                      (t) => t.userId.equals(_owner) & t.deletedAt.isNull(),
                    )
                    ..limit(1))
                  .getSingleOrNull();
          if (completedProfile == null || wallet == null) {
            throw const _PullStructureConflict();
          }
        }
        _checkSession(isCurrent);
        await _writeCheckpoint(
          checkpoint: checkpoint,
          cursor: page.nextCursor,
          now: now,
          highWater: checkpoint?.bootstrapHighWater,
          completed: page.complete,
          initialized: !bootstrap || page.complete,
        );
        _checkSession(isCurrent);
      });
      // Only remove structural pull-conflict evidence AFTER the blocked page
      // commits cleanly to `sync_checkpoints`.
      if (isCurrent() && !db.isClosed) {
        await PullConflictEvidenceStore(
          db,
          evidenceDirectory: evidenceDirectory,
        ).clearCommittedEvidence(
          committedCursor: page.nextCursor,
          pageStartCursor: page.request.cursor,
          pageHighWater: page.highWater,
        );
      }
    } on _PullUniqueConflict catch (collision) {
      await _recordUniqueCollisionOutsidePage(collision, now, isCurrent);
      await _blockPage(page, isCurrent);
    } on _PullStructureConflict {
      await _blockPage(page, isCurrent);
    } on SqliteException {
      await _blockPage(page, isCurrent);
    } on CashFlowFailure {
      await _blockPage(page, isCurrent);
    }
  }

  Future<Never> _blockPage(SyncPullPage page, bool Function() isCurrent) async {
    _checkSession(isCurrent);
    // Schema v1 conflicts require a real operation. Persist structural
    // collisions without one in a separate owner-private evidence file.
    File? temporary;
    try {
      final parent = await evidenceDirectory();
      _checkSession(isCurrent);
      final ownerDbPath = db.owner.resolveDatabaseFilePath(parent);
      final folder = Directory('$ownerDbPath.pull-conflicts');
      await folder.create(recursive: true);
      _checkSession(isCurrent);
      final cursor = page.request.cursor;
      final highWater = page.highWater;
      final evidence = File(
        [folder.path, '$cursor-$highWater.json'].join(Platform.pathSeparator),
      );
      if (!await evidence.exists()) {
        temporary = File('${evidence.path}.tmp');
        await temporary.writeAsString(
          encodeSyncCanonicalJson({
            'owner_id': _owner,
            'cursor': cursor,
            'high_water': highWater,
            'entries': [
              for (final entry in page.entries)
                {
                  'seq': entry.seq,
                  'entity_type': entry.entityType,
                  'entity_id': entry.entityId,
                  'version': entry.version,
                  'snapshot': entry.snapshot,
                },
            ],
          }),
          flush: true,
        );
        _checkSession(isCurrent);
        await temporary.rename(evidence.path);
        temporary = null;
      }
    } on SyncCancelledException {
      await _deleteTempQuietly(temporary);
      rethrow;
    } on Object {
      await _deleteTempQuietly(temporary);
      throw const SyncProtocolFailure(
        'Perubahan cloud berbenturan dengan data lokal dan bukti konflik tidak dapat ditulis. Antrean dan kursor lokal tetap aman.',
      );
    }
    throw const SyncProtocolFailure(
      'Perubahan cloud berbenturan dengan data lokal. Antrean dan kursor lokal tetap aman.',
    );
  }

  Future<void> _deleteTempQuietly(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Best-effort temp cleanup; never mask the conflict/cancellation error.
    }
  }

  Future<void> _writeCheckpoint({
    required SyncCheckpoint? checkpoint,
    required int cursor,
    required int now,
    required int? highWater,
    required bool completed,
    required bool initialized,
  }) async {
    await db
        .into(db.syncCheckpoints)
        .insertOnConflictUpdate(
          SyncCheckpointsCompanion.insert(
            userId: _owner,
            cursor: Value(cursor),
            bootstrapHighWater: Value(highWater),
            initialized: Value(initialized),
            lastPullAt: Value(completed ? now : checkpoint?.lastPullAt),
            lastPushAt: Value(checkpoint?.lastPushAt),
            createdAt: checkpoint?.createdAt ?? now,
            updatedAt: now,
          ),
        );
  }

  Future<void> _applyEntry(SyncJournalEntry entry, int now) async {
    final existing =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(_owner) &
                  t.entityType.equals(entry.entityType) &
                  t.entityId.equals(entry.entityId),
            ))
            .getSingleOrNull();
    final knownVersion = existing?.serverVersion ?? 0;
    final shadow = encodeSyncCanonicalJson(entry.snapshot);
    if (entry.version < knownVersion) {
      // Push may know a snapshot beyond the pull cursor. Only skip a lower
      // version when the retained outbox or conflict records explain it.
      final acknowledged =
          await (db.select(db.syncOutbox)
                ..where(
                  (t) =>
                      t.userId.equals(_owner) &
                      t.entityType.equals(entry.entityType) &
                      t.entityId.equals(entry.entityId) &
                      t.status.equals(OutboxStatusValues.acknowledged) &
                      t.baseVersion.equals(knownVersion - 1),
                )
                ..limit(1))
              .getSingleOrNull();
      final conflict =
          await (db.select(db.syncConflicts)
                ..where(
                  (t) =>
                      t.userId.equals(_owner) &
                      t.entityType.equals(entry.entityType) &
                      t.entityId.equals(entry.entityId) &
                      t.serverVersion.equals(knownVersion),
                )
                ..limit(1))
              .getSingleOrNull();
      if (acknowledged != null || conflict != null) return;
      throw const SyncProtocolFailure(
        'Jurnal cloud memuat versi yang sudah dilewati.',
      );
    }
    if (entry.version == knownVersion) {
      if (existing?.remotePayload != shadow ||
          existing?.remoteDeletedAt != entry.deletedAt) {
        throw const SyncProtocolFailure(
          'Snapshot cloud berbeda pada versi yang sama.',
        );
      }
      return;
    }
    if (entry.version != knownVersion + 1) {
      throw const SyncProtocolFailure('Versi entitas cloud meloncat.');
    }

    if ((knownVersion == 0 && entry.deletedAt != null) ||
        (existing?.remoteDeletedAt != null &&
            entry.deletedAt == null &&
            !kRestorableSyncEntityTypes.contains(entry.entityType))) {
      throw const SyncProtocolFailure('Urutan penghapusan cloud tidak valid.');
    }
    final dirty = existing?.dirty ?? false;
    // Invalidate drafts and negative-balance consent held against the old
    // visible snapshot. Dirty revisions and sealed envelopes do not move.
    final localRevision = dirty
        ? existing!.localRevision
        : (existing?.localRevision ?? 0) + 1;
    await _validateReferences(entry);
    if (dirty) {
      await _retainDirtyConflict(entry, existing!, shadow, now);
    } else {
      if (entry.deletedAt == null) {
        await _checkDistinctIdUniqueCollision(entry, shadow);
      }
      await _applyDomain(entry);
    }
    await db
        .into(db.entitySyncState)
        .insertOnConflictUpdate(
          EntitySyncStateCompanion.insert(
            userId: _owner,
            entityType: entry.entityType,
            entityId: entry.entityId,
            localRevision: localRevision,
            acknowledgedLocalRevision: Value(
              dirty ? existing!.acknowledgedLocalRevision : localRevision,
            ),
            serverVersion: Value(entry.version),
            remotePayload: Value(shadow),
            remoteDeletedAt: Value(entry.deletedAt),
            dirty: Value(dirty),
          ),
        );
  }

  Future<void> _checkDistinctIdUniqueCollision(
    SyncJournalEntry entry,
    String shadow,
  ) async {
    String? collidingLocalId;
    switch (entry.entityType) {
      case SyncEntityTypeValues.profiles:
        final row =
            await (db.select(db.profiles)..where(
                  (t) =>
                      t.userId.equals(_owner) &
                      t.id.isNotValue(entry.entityId) &
                      t.deletedAt.isNull(),
                ))
                .getSingleOrNull();
        collidingLocalId = row?.id;
      case SyncEntityTypeValues.categories:
        if (entry.snapshot['system_key'] ==
            CategorySystemKeyValues.transferFee) {
          final row =
              await (db.select(db.categories)..where(
                    (t) =>
                        t.userId.equals(_owner) &
                        t.systemKey.equals(
                          CategorySystemKeyValues.transferFee,
                        ) &
                        t.id.isNotValue(entry.entityId) &
                        t.deletedAt.isNull(),
                  ))
                  .getSingleOrNull();
          collidingLocalId = row?.id;
        }
      case SyncEntityTypeValues.budgets:
        final categoryId = entry.snapshot['category_id'] as String?;
        final periodStart = entry.snapshot['period_start'] as String?;
        if (categoryId != null && periodStart != null) {
          final row =
              await (db.select(db.budgets)..where(
                    (t) =>
                        t.userId.equals(_owner) &
                        t.categoryId.equals(categoryId) &
                        t.periodStart.equals(periodStart) &
                        t.deletedAt.isNull() &
                        t.id.isNotValue(entry.entityId),
                  ))
                  .getSingleOrNull();
          collidingLocalId = row?.id;
        }
      case SyncEntityTypeValues.safeToSpendConfigs:
        final row =
            await (db.select(db.safeToSpendConfigs)..where(
                  (t) =>
                      t.userId.equals(_owner) &
                      t.id.isNotValue(entry.entityId) &
                      t.deletedAt.isNull(),
                ))
                .getSingleOrNull();
        collidingLocalId = row?.id;
    }

    if (collidingLocalId == null) return;

    final localState =
        await (db.select(db.entitySyncState)..where(
              (t) =>
                  t.userId.equals(_owner) &
                  t.entityType.equals(entry.entityType) &
                  t.entityId.equals(collidingLocalId!),
            ))
            .getSingleOrNull();
    final chain =
        await (db.select(db.syncOutbox)
              ..where(
                (t) =>
                    t.userId.equals(_owner) &
                    t.entityType.equals(entry.entityType) &
                    t.entityId.equals(collidingLocalId!) &
                    t.status.isNotIn([
                      OutboxStatusValues.acknowledged,
                      OutboxStatusValues.superseded,
                    ]),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.localRevision)]))
            .get();
    if (localState == null || localState.serverVersion != 0 || chain.isEmpty) {
      throw const _PullStructureConflict();
    }
    throw _PullUniqueConflict(
      entityType: entry.entityType,
      localEntityId: collidingLocalId,
      blockerOperationId: chain.first.operationId,
      localRevision: localState.localRevision,
      localPayload: chain.last.payload,
      remoteEntityId: entry.entityId,
      remoteVersion: entry.version,
      remoteSnapshot: entry.snapshot,
    );
  }

  Future<void> _recordUniqueCollisionOutsidePage(
    _PullUniqueConflict collision,
    int now,
    bool Function() isCurrent,
  ) async {
    _checkSession(isCurrent);
    final enrichedServerPayload = encodeSyncCanonicalJson(<String, Object?>{
      ...collision.remoteSnapshot,
      '_existing_entity_id': collision.remoteEntityId,
    });
    await db.transaction(() async {
      _checkSession(isCurrent);
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(_owner) &
                t.operationId.equals(collision.blockerOperationId),
          ))
          .write(
            const SyncOutboxCompanion(
              status: Value(OutboxStatusValues.conflict),
              leaseUntil: Value(null),
              nextAttemptAt: Value(null),
              lastErrorCode: Value('conflict:unique'),
            ),
          );

      final existing =
          await (db.select(db.syncConflicts)..where(
                (t) =>
                    t.userId.equals(_owner) &
                    t.operationId.equals(collision.blockerOperationId),
              ))
              .getSingleOrNull();
      if (existing == null) {
        await db
            .into(db.syncConflicts)
            .insert(
              SyncConflictsCompanion.insert(
                id: nextConflictId(),
                userId: _owner,
                operationId: collision.blockerOperationId,
                entityType: collision.entityType,
                entityId: collision.localEntityId,
                reason: ConflictReasonValues.unique,
                baseVersion: 0,
                serverVersion: collision.remoteVersion,
                localRevision: collision.localRevision,
                localPayload: collision.localPayload,
                serverPayload: Value(enrichedServerPayload),
                status: ConflictStatusValues.open,
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (db.update(
              db.syncConflicts,
            )..where((t) => t.userId.equals(_owner) & t.id.equals(existing.id)))
            .write(
              SyncConflictsCompanion(
                reason: const Value(ConflictReasonValues.unique),
                serverVersion: Value(collision.remoteVersion),
                serverPayload: Value(enrichedServerPayload),
                localRevision: Value(collision.localRevision),
                localPayload: Value(collision.localPayload),
                status: const Value(ConflictStatusValues.open),
                resolution: const Value(null),
                resolutionOperationId: const Value(null),
                resolvedAt: const Value(null),
                updatedAt: Value(now),
              ),
            );
      }
    });
  }

  Future<void> _retainDirtyConflict(
    SyncJournalEntry entry,
    EntitySyncStateData existing,
    String shadow,
    int now,
  ) async {
    final chain =
        await (db.select(db.syncOutbox)
              ..where(
                (t) =>
                    t.userId.equals(_owner) &
                    t.entityType.equals(entry.entityType) &
                    t.entityId.equals(entry.entityId) &
                    t.status.isNotIn([
                      OutboxStatusValues.acknowledged,
                      OutboxStatusValues.superseded,
                    ]),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.localRevision)]))
            .get();
    if (chain.isEmpty || chain.last.localRevision != existing.localRevision) {
      throw const _PullStructureConflict();
    }
    final blocker = chain.first;
    final desiredNonAccept = chain
        .where((op) => op.action != OutboxActionValues.acceptRemote)
        .toList();
    final desired = desiredNonAccept.isNotEmpty
        ? desiredNonAccept.last
        : chain.last;
    final previous =
        await (db.select(db.syncConflicts)..where(
              (t) =>
                  t.userId.equals(_owner) &
                  t.operationId.equals(blocker.operationId),
            ))
            .getSingleOrNull();
    final nextReason = entry.deletedAt == null
        ? ConflictReasonValues.version
        : ConflictReasonValues.deleted;
    if (previous != null) {
      if ((previous.status != ConflictStatusValues.open &&
              previous.status != ConflictStatusValues.resolutionPending) ||
          previous.reason == ConflictReasonValues.unique ||
          previous.reason == ConflictReasonValues.reference) {
        throw const _PullStructureConflict();
      }
      if (previous.status == ConflictStatusValues.resolutionPending &&
          previous.resolutionOperationId != null) {
        await (db.update(db.syncOutbox)..where(
              (t) =>
                  t.userId.equals(_owner) &
                  t.operationId.equals(previous.resolutionOperationId!) &
                  t.status.isNotIn([
                    OutboxStatusValues.acknowledged,
                    OutboxStatusValues.superseded,
                  ]),
            ))
            .write(
              const SyncOutboxCompanion(
                status: Value(OutboxStatusValues.superseded),
                leaseUntil: Value(null),
                nextAttemptAt: Value(null),
              ),
            );
      }
      final preservedLocalPayload = desiredNonAccept.isNotEmpty
          ? desired.payload
          : previous.localPayload;
      await (db.update(db.syncConflicts)
            ..where((t) => t.userId.equals(_owner) & t.id.equals(previous.id)))
          .write(
            SyncConflictsCompanion(
              reason: Value(nextReason),
              serverVersion: Value(entry.version),
              serverPayload: Value(shadow),
              localRevision: Value(existing.localRevision),
              localPayload: Value(preservedLocalPayload),
              status: const Value(ConflictStatusValues.open),
              resolution: const Value(null),
              resolutionOperationId: const Value(null),
              resolvedAt: const Value(null),
              updatedAt: Value(now),
            ),
          );
    } else {
      await db
          .into(db.syncConflicts)
          .insert(
            SyncConflictsCompanion.insert(
              id: nextConflictId(),
              userId: _owner,
              operationId: blocker.operationId,
              entityType: entry.entityType,
              entityId: entry.entityId,
              reason: nextReason,
              baseVersion: blocker.baseVersion ?? existing.serverVersion,
              serverVersion: entry.version,
              localRevision: existing.localRevision,
              localPayload: desired.payload,
              serverPayload: Value(shadow),
              status: ConflictStatusValues.open,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
    if (blocker.status != OutboxStatusValues.rejected) {
      await (db.update(db.syncOutbox)..where(
            (t) =>
                t.userId.equals(_owner) &
                t.operationId.equals(blocker.operationId),
          ))
          .write(
            const SyncOutboxCompanion(
              status: Value(OutboxStatusValues.conflict),
              leaseUntil: Value(null),
              nextAttemptAt: Value(null),
            ),
          );
    }
  }

  Future<Wallet?> _wallet(Object? id) =>
      (db.select(db.wallets)
            ..where((t) => t.userId.equals(_owner) & t.id.equals(id as String)))
          .getSingleOrNull();

  Future<Category?> _category(Object? id) =>
      (db.select(db.categories)
            ..where((t) => t.userId.equals(_owner) & t.id.equals(id as String)))
          .getSingleOrNull();

  Future<void> _validateReferences(SyncJournalEntry entry) async {
    final p = entry.snapshot;
    if (entry.deletedAt != null) {
      final String? sql = switch (entry.entityType) {
        SyncEntityTypeValues.wallets =>
          'SELECT 1 FROM transactions '
              'WHERE user_id=?1 AND wallet_id=?2 AND deleted_at IS NULL '
              'UNION ALL SELECT 1 FROM transfers WHERE user_id=?1 AND '
              '(source_wallet_id=?2 OR destination_wallet_id=?2) AND deleted_at IS NULL '
              'UNION ALL SELECT 1 FROM safe_to_spend_wallets AS membership '
              'JOIN safe_to_spend_configs AS config ON config.id=membership.config_id '
              'AND config.user_id=membership.user_id WHERE membership.user_id=?1 '
              'AND membership.wallet_id=?2 AND config.deleted_at IS NULL LIMIT 1',
        SyncEntityTypeValues.categories =>
          'SELECT 1 FROM transactions '
              'WHERE user_id=?1 AND category_id=?2 AND deleted_at IS NULL '
              'UNION ALL SELECT 1 FROM transfers '
              'WHERE user_id=?1 AND fee_category_id=?2 AND deleted_at IS NULL '
              'UNION ALL SELECT 1 FROM budgets '
              'WHERE user_id=?1 AND category_id=?2 AND deleted_at IS NULL LIMIT 1',
        _ => null,
      };
      if (sql != null &&
          await db
                  .customSelect(
                    sql,
                    variables: [
                      Variable<String>(_owner),
                      Variable<String>(entry.entityId),
                    ],
                  )
                  .getSingleOrNull() !=
              null) {
        throw const _PullStructureConflict();
      }
    }
    switch (entry.entityType) {
      case SyncEntityTypeValues.transactions:
        final wallet = await _wallet(p['wallet_id']);
        final category = await _category(p['category_id']);
        if (wallet == null ||
            category?.kind != p['kind'] ||
            (p['occurred_on'] as String).compareTo(wallet.openedOn) < 0) {
          throw const _PullStructureConflict();
        }
      case SyncEntityTypeValues.transfers:
        final from = await _wallet(p['source_wallet_id']);
        final to = await _wallet(p['destination_wallet_id']);
        final date = p['occurred_on'] as String;
        final fee = p['fee_category_id'];
        if (from == null ||
            to == null ||
            date.compareTo(from.openedOn) < 0 ||
            date.compareTo(to.openedOn) < 0 ||
            (fee != null &&
                (await _category(fee))?.systemKey !=
                    CategorySystemKeyValues.transferFee)) {
          throw const _PullStructureConflict();
        }
      case SyncEntityTypeValues.budgets:
        if ((await _category(p['category_id']))?.kind !=
            CategoryKindValues.expense) {
          throw const _PullStructureConflict();
        }
      case SyncEntityTypeValues.safeToSpendConfigs:
        for (final walletId in p['wallet_ids'] as List<String>) {
          final wallet = await _wallet(walletId);
          if (wallet == null ||
              (entry.deletedAt == null && wallet.deletedAt != null)) {
            throw const _PullStructureConflict();
          }
        }
    }
  }

  Future<void> _applyDomain(SyncJournalEntry entry) async {
    final ResultSetImplementation<dynamic, dynamic> table =
        switch (entry.entityType) {
          SyncEntityTypeValues.profiles => db.profiles,
          SyncEntityTypeValues.wallets => db.wallets,
          SyncEntityTypeValues.categories => db.categories,
          SyncEntityTypeValues.transactions => db.transactions,
          SyncEntityTypeValues.transfers => db.transfers,
          SyncEntityTypeValues.budgets => db.budgets,
          SyncEntityTypeValues.safeToSpendConfigs => db.safeToSpendConfigs,
          _ => throw const _PullStructureConflict(),
        };
    // Wire parsing supplies exact allowlisted column names per root. Values
    // are bound, and an ID collision with another owner never updates it.
    final fields = {...entry.snapshot, 'user_id': _owner}..remove('wallet_ids');
    final columns = fields.keys.map((name) => '"$name"').join(', ');
    final placeholders = List.filled(fields.length, '?').join(', ');
    final updates = fields.keys
        .where((k) => k != 'id' && k != 'user_id')
        .map((k) => '"$k"=excluded."$k"')
        .join(', ');
    final name = entry.entityType;
    final affected = await db.customUpdate(
      'INSERT INTO "$name" ($columns) VALUES ($placeholders) '
      'ON CONFLICT(id) DO UPDATE SET $updates WHERE "$name".user_id=excluded.user_id',
      variables: [
        for (final value in fields.values)
          switch (value) {
            int() => Variable<int>(value),
            String() => Variable<String>(value),
            bool() => Variable<bool>(value),
            null => const Variable<String>(null),
            _ => throw const _PullStructureConflict(),
          },
      ],
      updates: {table},
    );
    if (affected != 1) throw const _PullStructureConflict();
    if (entry.entityType == SyncEntityTypeValues.safeToSpendConfigs) {
      await (db.delete(db.safeToSpendWallets)..where(
            (t) => t.userId.equals(_owner) & t.configId.equals(entry.entityId),
          ))
          .go();
      for (final walletId in entry.snapshot['wallet_ids'] as List<String>) {
        await db
            .into(db.safeToSpendWallets)
            .insert(
              SafeToSpendWalletsCompanion.insert(
                userId: _owner,
                configId: entry.entityId,
                walletId: walletId,
              ),
            );
      }
    }
  }
}

final class _PullStructureConflict implements Exception {
  const _PullStructureConflict();
}

final class _PullUniqueConflict implements Exception {
  const _PullUniqueConflict({
    required this.entityType,
    required this.localEntityId,
    required this.blockerOperationId,
    required this.localRevision,
    required this.localPayload,
    required this.remoteEntityId,
    required this.remoteVersion,
    required this.remoteSnapshot,
  });

  final String entityType;
  final String localEntityId;
  final String blockerOperationId;
  final int localRevision;
  final String localPayload;
  final String remoteEntityId;
  final int remoteVersion;
  final Map<String, Object?> remoteSnapshot;
}
