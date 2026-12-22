import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_exceptions.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/sync/sync_protocol.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_models.dart';
import '../data/conflict_resolution_store.dart';
import 'sync_push_worker.dart';

/// Plain-Indonesian display label for each synced financial entity root.
String conflictEntityKindLabel(String entityType) => switch (entityType) {
  SyncEntityTypeValues.transactions => 'Transaksi',
  SyncEntityTypeValues.transfers => 'Transfer',
  SyncEntityTypeValues.wallets => 'Dompet',
  SyncEntityTypeValues.categories => 'Kategori',
  SyncEntityTypeValues.budgets => 'Anggaran',
  SyncEntityTypeValues.safeToSpendConfigs => 'Aman Dibelanjakan',
  SyncEntityTypeValues.profiles => 'Profil',
  _ => 'Catatan',
};

/// Plain-Indonesian reason label for a conflict row (zero DB/RPC jargon).
String conflictReasonLabel(String reason) => switch (reason) {
  ConflictReasonValues.version => 'Diubah di perangkat dan cloud',
  ConflictReasonValues.deleted => 'Dihapus di cloud',
  ConflictReasonValues.unique => 'Data duplikat terdeteksi',
  _ => 'Perlu tinjauan',
};

enum ConflictValueTone { neutral, income, expense, deleted }

@immutable
final class ConflictComparisonField {
  const ConflictComparisonField({required this.label, required this.value});

  final String label;
  final String value;
}

@immutable
final class ConflictVersionSnapshot {
  const ConflictVersionSnapshot({
    required this.headlineValue,
    required this.headlineTone,
    this.timestampLabel,
    this.statusBadges = const <String>[],
    this.details = const <ConflictComparisonField>[],
  });

  final String headlineValue;
  final ConflictValueTone headlineTone;
  final String? timestampLabel;
  final List<String> statusBadges;
  final List<ConflictComparisonField> details;
}

/// Resolved, human-readable comparison model for `/account/sync/conflicts/:id`.
@immutable
final class ConflictDetailView {
  const ConflictDetailView({
    required this.conflict,
    required this.entityTitle,
    required this.entityKindLabel,
    required this.explanation,
    required this.localVersion,
    required this.remoteVersion,
    required this.reviewedLocalRevision,
    required this.reviewedServerVersion,
    required this.dependentLocalReferenceCount,
  });

  final SyncConflict conflict;
  final String entityTitle;
  final String entityKindLabel;
  final String explanation;
  final ConflictVersionSnapshot localVersion;
  final ConflictVersionSnapshot? remoteVersion;
  final int reviewedLocalRevision;
  final int reviewedServerVersion;
  final int dependentLocalReferenceCount;

  bool get isOpen => conflict.status == ConflictStatusValues.open;
  bool get isResolutionPending =>
      conflict.status == ConflictStatusValues.resolutionPending;
  bool get isResolved => conflict.status == ConflictStatusValues.resolved;

  bool get isDeletedConflict => conflict.reason == ConflictReasonValues.deleted;
  bool get isUniqueConflict => conflict.reason == ConflictReasonValues.unique;
  bool get isRestorableEntity =>
      kRestorableSyncEntityTypes.contains(conflict.entityType);

  bool get canKeepLocal => isOpen && (!isDeletedConflict || isRestorableEntity);
  bool get canAcceptRemote => isOpen && remoteVersion != null;

  bool get requiresTombstoneConfirmation =>
      isDeletedConflict && isRestorableEntity;
  bool get requiresDuplicateRetirementConfirmation => isUniqueConflict;
}

@immutable
final class ConflictResolutionUiState {
  const ConflictResolutionUiState({
    this.isSubmitting = false,
    this.activeConflictId,
    this.errorMessage,
    this.isStaleReviewError = false,
    this.blockedDependentCount,
    this.lastOutcome,
  });

  final bool isSubmitting;
  final String? activeConflictId;
  final String? errorMessage;
  final bool isStaleReviewError;
  final int? blockedDependentCount;
  final ConflictResolutionOutcome? lastOutcome;
}

@immutable
final class ConflictResolutionActionResult {
  const ConflictResolutionActionResult.success(this.outcome)
    : errorMessage = null,
      isStaleReview = false,
      blockedDependentCount = null;

  const ConflictResolutionActionResult.failure(
    this.errorMessage, {
    this.isStaleReview = false,
    this.blockedDependentCount,
  }) : outcome = null;

  final ConflictResolutionOutcome? outcome;
  final String? errorMessage;
  final bool isStaleReview;
  final int? blockedDependentCount;

  bool get isSuccess => outcome != null;
}

/// Owner-scoped loader for `/account/sync/conflicts/:id`.
///
/// Returns `null` when the UUID is invalid, no active owner database is open,
/// M6C is disabled, or the conflict does not exist for the active owner
/// (never leaks existence across accounts).
final conflictDetailProvider = FutureProvider.autoDispose
    .family<ConflictDetailView?, String>((ref, conflictId) async {
      final m6cEnabled = ref.watch(syncConflictResolutionEnabledProvider);
      if (!m6cEnabled || !isValidCanonicalUuid(conflictId)) {
        return null;
      }
      final db = ref.watch(ownerDatabaseProvider);
      if (db == null || db.isClosed) {
        return null;
      }
      // React to outbox/conflict status changes for this owner.
      ref.watch(outboxSummaryProvider);

      final store = ConflictResolutionStore(db);
      final conflict = await store.getConflictById(conflictId);
      if (conflict == null || db.isClosed) {
        return null;
      }

      final ownerId = db.owner.userId;
      final wallets = await (db.select(
        db.wallets,
      )..where((t) => t.userId.equals(ownerId))).get();
      final categories = await (db.select(
        db.categories,
      )..where((t) => t.userId.equals(ownerId))).get();
      if (db.isClosed) return null;

      final walletById = <String, Wallet>{for (final w in wallets) w.id: w};
      final categoryById = <String, Category>{
        for (final cat in categories) cat.id: cat,
      };

      final localMap = _safeDecodePayload(conflict.localPayload);
      final remoteMap = conflict.serverPayload == null
          ? null
          : _safeDecodePayload(conflict.serverPayload!);

      final localVersion = _buildVersionSnapshot(
        entityType: conflict.entityType,
        payload: localMap,
        isRemote: false,
        reason: conflict.reason,
        walletById: walletById,
        categoryById: categoryById,
      );
      final remoteVersion = remoteMap == null
          ? null
          : _buildVersionSnapshot(
              entityType: conflict.entityType,
              payload: remoteMap,
              isRemote: true,
              reason: conflict.reason,
              walletById: walletById,
              categoryById: categoryById,
            );

      final dependentCount = conflict.reason == ConflictReasonValues.unique
          ? await store.countDependentLocalReferences(
              entityType: conflict.entityType,
              duplicateEntityId: conflict.entityId,
            )
          : 0;

      final kindLabel = conflictEntityKindLabel(conflict.entityType);
      return ConflictDetailView(
        conflict: conflict,
        entityTitle: _resolveEntityTitle(
          entityType: conflict.entityType,
          localMap: localMap,
          remoteMap: remoteMap,
          categoryById: categoryById,
        ),
        entityKindLabel: kindLabel,
        explanation: _buildExplanation(
          entityType: conflict.entityType,
          kindLabel: kindLabel,
          reason: conflict.reason,
        ),
        localVersion: localVersion,
        remoteVersion: remoteVersion,
        reviewedLocalRevision: conflict.localRevision,
        reviewedServerVersion: conflict.serverVersion,
        dependentLocalReferenceCount: dependentCount,
      );
    });

/// Controller coordinating manual conflict resolution (`keep_local` and
/// `accept_remote`) and optional serialized foreground sync through
/// [SyncCenterController].
final conflictResolutionControllerProvider =
    NotifierProvider<ConflictResolutionController, ConflictResolutionUiState>(
      ConflictResolutionController.new,
    );

final class ConflictResolutionController
    extends Notifier<ConflictResolutionUiState> {
  AppDatabase? _boundDb;

  @override
  ConflictResolutionUiState build() {
    final db = ref.watch(ownerDatabaseProvider);
    if (!identical(db, _boundDb)) {
      _boundDb = db;
    }
    return const ConflictResolutionUiState();
  }

  void clearError() {
    if (state.errorMessage == null && !state.isStaleReviewError) return;
    state = ConflictResolutionUiState(
      isSubmitting: state.isSubmitting,
      activeConflictId: state.activeConflictId,
      lastOutcome: state.lastOutcome,
    );
  }

  /// Atomically queues a user-selected conflict resolution via
  /// [ConflictResolutionStore], transitioning the conflict from `open` to
  /// `resolution_pending` (never immediately `resolved`).
  Future<ConflictResolutionActionResult> submitResolution({
    required String conflictId,
    required ConflictResolutionChoice choice,
    required int reviewedLocalRevision,
    required int reviewedServerVersion,
    bool confirmedTombstoneRestore = false,
    bool allowReferenceRemap = false,
  }) async {
    if (state.isSubmitting) {
      return const ConflictResolutionActionResult.failure(
        'Pilihan sedang diproses. Mohon tunggu sebentar.',
      );
    }

    if (!ref.read(syncConflictResolutionEnabledProvider)) {
      const msg =
          'Penyelesaian konflik manual belum diaktifkan pada build ini.';
      state = ConflictResolutionUiState(
        activeConflictId: conflictId,
        errorMessage: msg,
      );
      return const ConflictResolutionActionResult.failure(msg);
    }

    final db = ref.read(ownerDatabaseProvider);
    if (db == null || db.isClosed) {
      const msg = 'Penyimpanan akun tidak tersedia. Coba masuk kembali.';
      state = ConflictResolutionUiState(
        activeConflictId: conflictId,
        errorMessage: msg,
      );
      return const ConflictResolutionActionResult.failure(msg);
    }

    state = ConflictResolutionUiState(
      isSubmitting: true,
      activeConflictId: conflictId,
    );

    try {
      final store = ConflictResolutionStore(db);
      final nowMs = ref.read(cashFlowClockProvider).nowEpochMs();
      final nextOpId = ref.read(idGeneratorProvider).newUuid;

      final ConflictResolutionOutcome outcome;
      switch (choice) {
        case ConflictResolutionChoice.keepLocal:
          outcome = await store.resolveKeepLocal(
            conflictId: conflictId,
            reviewedLocalRevision: reviewedLocalRevision,
            reviewedServerVersion: reviewedServerVersion,
            nowMs: nowMs,
            nextOperationId: nextOpId,
            confirmedTombstoneRestore: confirmedTombstoneRestore,
            allowReferenceRemap: allowReferenceRemap,
          );
        case ConflictResolutionChoice.acceptRemote:
          outcome = await store.resolveAcceptRemote(
            conflictId: conflictId,
            reviewedLocalRevision: reviewedLocalRevision,
            reviewedServerVersion: reviewedServerVersion,
            nowMs: nowMs,
            nextOperationId: nextOpId,
            allowReferenceRemap: allowReferenceRemap,
          );
      }

      if (!ref.mounted || !identical(ref.read(ownerDatabaseProvider), db)) {
        return const ConflictResolutionActionResult.failure(
          'Sesi akun berubah sebelum penyimpanan selesai.',
        );
      }

      state = ConflictResolutionUiState(
        activeConflictId: conflictId,
        lastOutcome: outcome,
      );
      ref.invalidate(conflictDetailProvider(conflictId));
      unawaited(
        ref.read(syncCenterControllerProvider.notifier).refreshDiagnostics(),
      );
      return ConflictResolutionActionResult.success(outcome);
    } on ConflictStaleReviewFailure catch (error) {
      if (ref.mounted) {
        state = ConflictResolutionUiState(
          activeConflictId: conflictId,
          errorMessage: error.message,
          isStaleReviewError: true,
        );
      }
      return ConflictResolutionActionResult.failure(
        error.message,
        isStaleReview: true,
      );
    } on ConflictReferenceBlockedFailure catch (error) {
      if (ref.mounted) {
        state = ConflictResolutionUiState(
          activeConflictId: conflictId,
          errorMessage: error.message,
          blockedDependentCount: error.dependentCount,
        );
      }
      return ConflictResolutionActionResult.failure(
        error.message,
        blockedDependentCount: error.dependentCount,
      );
    } on ConflictResolutionException catch (error) {
      if (ref.mounted) {
        state = ConflictResolutionUiState(
          activeConflictId: conflictId,
          errorMessage: error.message,
        );
      }
      return ConflictResolutionActionResult.failure(error.message);
    } on SyncProtocolFailure catch (error) {
      if (ref.mounted) {
        state = ConflictResolutionUiState(
          activeConflictId: conflictId,
          errorMessage: error.message,
        );
      }
      return ConflictResolutionActionResult.failure(error.message);
    } on DatabaseLifecycleException {
      const msg = 'Penyimpanan akun sedang ditutup. Coba lagi setelah masuk.';
      if (ref.mounted) {
        state = ConflictResolutionUiState(
          activeConflictId: conflictId,
          errorMessage: msg,
        );
      }
      return const ConflictResolutionActionResult.failure(msg);
    } on Object {
      const msg =
          'Gagal menyiapkan pilihan konflik. Data perangkat Anda tetap aman.';
      if (ref.mounted) {
        state = ConflictResolutionUiState(
          activeConflictId: conflictId,
          errorMessage: msg,
        );
      }
      return const ConflictResolutionActionResult.failure(msg);
    }
  }

  /// Coordinates an optional follow-up manual push/pull pass strictly through
  /// the existing serialized [SyncCenterController], honoring
  /// `isOnlineAuthenticated` and never launching overlapping workers.
  Future<SyncPushPassReport?> syncNowIfOnline({String? conflictId}) async {
    final auth = ref.read(authControllerProvider);
    if (auth.status != AuthStatus.authenticated) {
      return null;
    }
    final report = await ref
        .read(syncCenterControllerProvider.notifier)
        .pushNow();
    if (!ref.mounted) return report;
    if (conflictId != null) {
      ref.invalidate(conflictDetailProvider(conflictId));
    }
    await ref.read(syncCenterControllerProvider.notifier).refreshDiagnostics();
    return report;
  }
}

Map<String, Object?> _safeDecodePayload(String rawJson) {
  try {
    return decodeCleanConflictPayload(rawJson);
  } on Object {
    return const <String, Object?>{};
  }
}

String _resolveEntityTitle({
  required String entityType,
  required Map<String, Object?> localMap,
  required Map<String, Object?>? remoteMap,
  required Map<String, Category> categoryById,
}) {
  String? pickString(String key) {
    final localVal = localMap[key];
    if (localVal is String && localVal.trim().isNotEmpty) {
      return localVal.trim();
    }
    final remoteVal = remoteMap?[key];
    if (remoteVal is String && remoteVal.trim().isNotEmpty) {
      return remoteVal.trim();
    }
    return null;
  }

  switch (entityType) {
    case SyncEntityTypeValues.transactions:
      final note = pickString('note');
      if (note != null) return note;
      final catId = pickString('category_id');
      if (catId != null && categoryById[catId] != null) {
        return categoryById[catId]!.name;
      }
      final kind = pickString('kind');
      return kind == TransactionKindValues.income ? 'Pemasukan' : 'Pengeluaran';
    case SyncEntityTypeValues.transfers:
      return pickString('note') ?? 'Transfer antar dompet';
    case SyncEntityTypeValues.wallets:
      return pickString('name') ?? 'Dompet';
    case SyncEntityTypeValues.categories:
      return pickString('name') ?? 'Kategori';
    case SyncEntityTypeValues.budgets:
      final catId = pickString('category_id');
      final catName = catId == null ? null : categoryById[catId]?.name;
      return catName == null ? 'Anggaran bulanan' : 'Anggaran $catName';
    case SyncEntityTypeValues.safeToSpendConfigs:
      return 'Aman Dibelanjakan';
    case SyncEntityTypeValues.profiles:
      return pickString('display_name') ?? 'Profil akun';
    default:
      return 'Catatan keuangan';
  }
}

String _buildExplanation({
  required String entityType,
  required String kindLabel,
  required String reason,
}) {
  final lower = kindLabel.toLowerCase();
  switch (reason) {
    case ConflictReasonValues.deleted:
      if (kRestorableSyncEntityTypes.contains(entityType)) {
        return 'Catatan $lower ini dihapus di cloud, sementara perangkat masih menyimpan perubahan Anda. Pilih versi yang ingin disimpan.';
      }
      return 'Catatan $lower ini telah dihapus di cloud dan tidak dapat dipulihkan. Pilih versi cloud untuk menyelaraskan perangkat.';
    case ConflictReasonValues.unique:
      return 'Catatan $lower serupa sudah ada di cloud. Pilih versi data yang ingin dipertahankan agar tidak terjadi duplikasi.';
    default:
      return 'Pilih versi $lower yang akan disimpan dan disinkronkan.';
  }
}

ConflictVersionSnapshot _buildVersionSnapshot({
  required String entityType,
  required Map<String, Object?> payload,
  required bool isRemote,
  required String reason,
  required Map<String, Wallet> walletById,
  required Map<String, Category> categoryById,
}) {
  final deletedAt = payload['deleted_at'];
  final archivedAt = payload['archived_at'];
  final badges = <String>[
    if (deletedAt != null)
      isRemote ? 'Dihapus di cloud' : 'Dihapus di perangkat',
    if (archivedAt != null) 'Diarsipkan',
    if (reason == ConflictReasonValues.unique && !isRemote) 'Draf duplikat',
  ];

  String resolveWalletName(Object? rawId) {
    if (rawId is! String || rawId.isEmpty) return 'Dompet tidak tersedia';
    final wallet = walletById[rawId];
    if (wallet == null) return 'Dompet tidak tersedia';
    return wallet.archivedAt != null
        ? '${wallet.name} (Diarsipkan)'
        : wallet.name;
  }

  String resolveCategoryName(Object? rawId) {
    if (rawId is! String || rawId.isEmpty) return 'Kategori tidak tersedia';
    final category = categoryById[rawId];
    if (category == null) return 'Kategori tidak tersedia';
    return category.archivedAt != null
        ? '${category.name} (Diarsipkan)'
        : category.name;
  }

  String? formatDateField(Object? rawDate) {
    if (rawDate is! String || rawDate.isEmpty) return null;
    try {
      return formatIndonesianShortDate(JakartaDate.parse(rawDate));
    } on Object {
      return rawDate;
    }
  }

  String? formatMonthField(Object? rawDate) {
    if (rawDate is! String || rawDate.isEmpty) return null;
    try {
      return formatIndonesianMonthYear(
        JakartaDate.parse(rawDate).toMonthPeriod(),
      );
    } on Object {
      return rawDate;
    }
  }

  String? formatDateTimeOrDate(Object? occurredAt, Object? occurredOn) {
    if (occurredAt is int) {
      return formatIndonesianDateTime(occurredAt);
    }
    return formatDateField(occurredOn);
  }

  switch (entityType) {
    case SyncEntityTypeValues.transactions:
      final amount = payload['amount'] is int ? payload['amount'] as int : 0;
      final isIncome = payload['kind'] == TransactionKindValues.income;
      final headline = isIncome ? rupiahIncome(amount) : rupiahExpense(amount);
      final note = (payload['note'] as String?)?.trim() ?? '';
      return ConflictVersionSnapshot(
        headlineValue: headline,
        headlineTone: deletedAt != null
            ? ConflictValueTone.deleted
            : (isIncome ? ConflictValueTone.income : ConflictValueTone.expense),
        timestampLabel: formatDateTimeOrDate(
          payload['occurred_at'],
          payload['occurred_on'],
        ),
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Dompet',
            value: resolveWalletName(payload['wallet_id']),
          ),
          ConflictComparisonField(
            label: 'Kategori',
            value: resolveCategoryName(payload['category_id']),
          ),
          if (note.isNotEmpty)
            ConflictComparisonField(label: 'Catatan', value: note),
        ],
      );

    case SyncEntityTypeValues.transfers:
      final amount = payload['amount'] is int ? payload['amount'] as int : 0;
      final feeAmount = payload['fee_amount'] is int
          ? payload['fee_amount'] as int
          : 0;
      final note = (payload['note'] as String?)?.trim() ?? '';
      return ConflictVersionSnapshot(
        headlineValue: rupiah(amount),
        headlineTone: deletedAt != null
            ? ConflictValueTone.deleted
            : ConflictValueTone.neutral,
        timestampLabel: formatDateTimeOrDate(
          payload['occurred_at'],
          payload['occurred_on'],
        ),
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Dari dompet',
            value: resolveWalletName(payload['source_wallet_id']),
          ),
          ConflictComparisonField(
            label: 'Ke dompet',
            value: resolveWalletName(payload['destination_wallet_id']),
          ),
          ConflictComparisonField(
            label: 'Biaya transfer',
            value: feeAmount > 0 ? rupiah(feeAmount) : 'Tanpa biaya',
          ),
          if (note.isNotEmpty)
            ConflictComparisonField(label: 'Catatan', value: note),
        ],
      );

    case SyncEntityTypeValues.wallets:
      final name = (payload['name'] as String?)?.trim();
      final initialBalance = payload['initial_balance'] is int
          ? payload['initial_balance'] as int
          : 0;
      final openedOn = formatDateField(payload['opened_on']);
      return ConflictVersionSnapshot(
        headlineValue: (name != null && name.isNotEmpty) ? name : 'Dompet',
        headlineTone: deletedAt != null
            ? ConflictValueTone.deleted
            : ConflictValueTone.neutral,
        timestampLabel: openedOn == null ? null : 'Dibuka $openedOn',
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Jenis',
            value: _walletTypeLabel(payload['type']),
          ),
          ConflictComparisonField(
            label: 'Saldo awal',
            value: rupiah(initialBalance),
          ),
          ConflictComparisonField(
            label: 'Status',
            value: archivedAt != null ? 'Diarsipkan' : 'Aktif',
          ),
        ],
      );

    case SyncEntityTypeValues.categories:
      final name = (payload['name'] as String?)?.trim();
      final isIncome = payload['kind'] == CategoryKindValues.income;
      return ConflictVersionSnapshot(
        headlineValue: (name != null && name.isNotEmpty) ? name : 'Kategori',
        headlineTone: deletedAt != null
            ? ConflictValueTone.deleted
            : ConflictValueTone.neutral,
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Jenis',
            value: isIncome ? 'Pemasukan' : 'Pengeluaran',
          ),
          if (payload['system_key'] == CategorySystemKeyValues.transferFee)
            const ConflictComparisonField(
              label: 'Peran',
              value: 'Kategori biaya transfer',
            ),
          ConflictComparisonField(
            label: 'Status',
            value: archivedAt != null ? 'Diarsipkan' : 'Aktif',
          ),
        ],
      );

    case SyncEntityTypeValues.budgets:
      final limitAmount = payload['limit_amount'] is int
          ? payload['limit_amount'] as int
          : 0;
      final periodLabel = formatMonthField(payload['period_start']);
      return ConflictVersionSnapshot(
        headlineValue: rupiah(limitAmount),
        headlineTone: deletedAt != null
            ? ConflictValueTone.deleted
            : ConflictValueTone.neutral,
        timestampLabel: periodLabel == null ? null : 'Periode $periodLabel',
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Kategori',
            value: resolveCategoryName(payload['category_id']),
          ),
          if (periodLabel != null)
            ConflictComparisonField(label: 'Periode', value: periodLabel),
        ],
      );

    case SyncEntityTypeValues.safeToSpendConfigs:
      final selectionMode = payload['selection_mode'];
      final planned = payload['planned_obligations'] is int
          ? payload['planned_obligations'] as int
          : 0;
      final reserve = payload['emergency_reserve'] is int
          ? payload['emergency_reserve'] as int
          : 0;
      final nextIncomeOn = formatDateField(payload['next_income_on']);
      final rawWalletIds = payload['wallet_ids'];
      final selectedNames = <String>[
        if (rawWalletIds is List)
          for (final item in rawWalletIds) resolveWalletName(item),
      ];
      return ConflictVersionSnapshot(
        headlineValue: selectionMode == SafeToSpendSelectionModeValues.selected
            ? 'Dompet pilihan'
            : 'Semua dompet aktif',
        headlineTone: deletedAt != null
            ? ConflictValueTone.deleted
            : ConflictValueTone.neutral,
        timestampLabel: nextIncomeOn == null
            ? null
            : 'Pemasukan berikut $nextIncomeOn',
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Kewajiban terencana',
            value: rupiah(planned),
          ),
          ConflictComparisonField(
            label: 'Dana cadangan',
            value: rupiah(reserve),
          ),
          if (selectionMode == SafeToSpendSelectionModeValues.selected)
            ConflictComparisonField(
              label: 'Dompet dipilih',
              value: selectedNames.isEmpty
                  ? 'Belum dipilih'
                  : selectedNames.join(', '),
            ),
        ],
      );

    case SyncEntityTypeValues.profiles:
      final displayName = (payload['display_name'] as String?)?.trim();
      return ConflictVersionSnapshot(
        headlineValue: (displayName != null && displayName.isNotEmpty)
            ? displayName
            : 'Profil akun',
        headlineTone: ConflictValueTone.neutral,
        statusBadges: badges,
        details: [
          ConflictComparisonField(
            label: 'Tampilan',
            value: _appearanceLabel(payload['appearance']),
          ),
          ConflictComparisonField(
            label: 'Mata uang',
            value: (payload['currency'] as String?) ?? 'IDR',
          ),
        ],
      );

    default:
      return ConflictVersionSnapshot(
        headlineValue: 'Catatan keuangan',
        headlineTone: ConflictValueTone.neutral,
        statusBadges: badges,
      );
  }
}

String _walletTypeLabel(Object? raw) => switch (raw) {
  WalletTypeValues.cash => 'Tunai',
  WalletTypeValues.bank => 'Rekening bank',
  WalletTypeValues.ewallet => 'Dompet digital',
  _ => 'Dompet',
};

String _appearanceLabel(Object? raw) => switch (raw) {
  ProfileAppearanceValues.light => 'Terang',
  ProfileAppearanceValues.dark => 'Gelap',
  _ => 'Ikuti sistem',
};
