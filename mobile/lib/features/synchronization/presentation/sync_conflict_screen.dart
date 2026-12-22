import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/conflict_resolution_controller.dart';
import '../application/sync_push_worker.dart';
import '../data/conflict_resolution_store.dart';

/// Manual conflict comparison and resolution screen (`/account/sync/conflicts/:id`),
/// aligned with frozen FigCraft `#2359` (`Selesaikan konflik`).
///
/// Guarantees:
/// - Never selects a default choice (`Pilihan: Belum dipilih`; CTA disabled until
///   the user explicitly chooses `Versi perangkat` or `Versi cloud`).
/// - Validates canonical UUID and owner scope; missing, foreign, invalid, or
///   policy-disabled conflicts display a neutral unavailable state.
/// - Captures the reviewed `(localRevision, serverVersion)` baseline at load
///   time so underlying edits or newer remote pulls fail closed with a stale
///   review notice instead of silently overwriting data.
/// - Transitions conflicts to honest `Menunggu konfirmasi server` (`resolution_pending`)
///   and never claims completion before server acknowledgement.
class SyncConflictScreen extends ConsumerStatefulWidget {
  const SyncConflictScreen({super.key, required this.conflictId});

  final String conflictId;

  @override
  ConsumerState<SyncConflictScreen> createState() => _SyncConflictScreenState();
}

class _SyncConflictScreenState extends ConsumerState<SyncConflictScreen> {
  ConflictResolutionChoice? _selectedChoice;
  String? _capturedConflictId;
  int? _reviewedLocalRevision;
  int? _reviewedServerVersion;
  bool _syncingAfterResolve = false;

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/account/sync');
    }
  }

  void _captureReviewedBaselineIfNeeded(ConflictDetailView detail) {
    if (_capturedConflictId == detail.conflict.id &&
        _reviewedLocalRevision != null &&
        _reviewedServerVersion != null) {
      return;
    }
    _capturedConflictId = detail.conflict.id;
    _reviewedLocalRevision = detail.reviewedLocalRevision;
    _reviewedServerVersion = detail.reviewedServerVersion;
  }

  void _reloadComparison() {
    setState(() {
      _selectedChoice = null;
      _capturedConflictId = null;
      _reviewedLocalRevision = null;
      _reviewedServerVersion = null;
    });
    ref.read(conflictResolutionControllerProvider.notifier).clearError();
    ref.invalidate(conflictDetailProvider(widget.conflictId));
  }

  Future<void> _handleConfirm(ConflictDetailView detail) async {
    final choice = _selectedChoice;
    if (choice == null) return;

    var confirmedTombstoneRestore = false;
    var allowReferenceRemap = false;

    if (choice == ConflictResolutionChoice.keepLocal &&
        detail.requiresTombstoneConfirmation) {
      final confirmed = await showCashFlowConfirmation(
        context: context,
        title: 'Pulihkan catatan dari perangkat?',
        message: 'Catatan ini telah dihapus di cloud. Memilih versi perangkat akan memulihkan catatan ini kembali setelah sinkronisasi berhasil.',
        confirmLabel: 'Tetap pulihkan',
      );
      if (!mounted || !confirmed) return;
      confirmedTombstoneRestore = true;
    }

    if (detail.requiresDuplicateRetirementConfirmation) {
      final depCount = detail.dependentLocalReferenceCount;
      final baseMessage = choice == ConflictResolutionChoice.keepLocal
          ? 'Pilihan ini akan menggabungkan perubahan perangkat ke catatan cloud yang sudah ada dan menarik draf duplikat lokal setelah sinkronisasi berhasil.'
          : 'Pilihan ini akan memakai catatan cloud yang sudah ada dan menarik draf duplikat lokal setelah sinkronisasi berhasil.';
      final remapNote = depCount > 0
          ? ' $depCount transfer lokal yang merujuk ke kategori duplikat akan dipetakan ulang secara otomatis saat konfirmasi server diterima.'
          : '';
      final confirmed = await showCashFlowConfirmation(
        context: context,
        title: 'Gabungkan data duplikat?',
        message: '$baseMessage$remapNote',
        confirmLabel: 'Lanjutkan',
      );
      if (!mounted || !confirmed) return;
      allowReferenceRemap = true;
    }

    final reviewedLocalRev =
        _reviewedLocalRevision ?? detail.reviewedLocalRevision;
    final reviewedServerVer =
        _reviewedServerVersion ?? detail.reviewedServerVersion;

    var result = await ref
        .read(conflictResolutionControllerProvider.notifier)
        .submitResolution(
          conflictId: detail.conflict.id,
          choice: choice,
          reviewedLocalRevision: reviewedLocalRev,
          reviewedServerVersion: reviewedServerVer,
          confirmedTombstoneRestore: confirmedTombstoneRestore,
          allowReferenceRemap: allowReferenceRemap,
        );
    if (!mounted) return;

    // If dependent local references appeared after the screen loaded, ask for
    // explicit confirmation before retrying with reference remapping.
    if (!result.isSuccess &&
        result.blockedDependentCount != null &&
        !allowReferenceRemap) {
      final count = result.blockedDependentCount!;
      final confirmedRemap = await showCashFlowConfirmation(
        context: context,
        title: 'Petakan ulang referensi lokal?',
        message:
            'Masih ada $count catatan transfer lokal yang merujuk ke draf duplikat ini. Lanjutkan agar referensi dipetakan ulang ke catatan cloud saat sinkronisasi berhasil?',
        confirmLabel: 'Lanjutkan',
      );
      if (!mounted || !confirmedRemap) return;
      result = await ref
          .read(conflictResolutionControllerProvider.notifier)
          .submitResolution(
            conflictId: detail.conflict.id,
            choice: choice,
            reviewedLocalRevision: reviewedLocalRev,
            reviewedServerVersion: reviewedServerVer,
            confirmedTombstoneRestore: confirmedTombstoneRestore,
            allowReferenceRemap: true,
          );
      if (!mounted) return;
    }

    if (result.isSuccess) {
      setState(() => _selectedChoice = null);
      showCashFlowFeedback(
        context,
        'Pilihan disimpan di perangkat dan menunggu konfirmasi server.',
      );
    }
  }

  Future<void> _handleManualSync(ConflictDetailView detail) async {
    if (_syncingAfterResolve) return;
    setState(() => _syncingAfterResolve = true);
    try {
      final report = await ref
          .read(conflictResolutionControllerProvider.notifier)
          .syncNowIfOnline(conflictId: detail.conflict.id);
      if (!mounted) return;
      if (report == null) {
        showCashFlowFeedback(
          context,
          'Perangkat sedang luring. Sambungkan internet untuk mengirim pilihan ke server.',
        );
        return;
      }
      final message = switch (report.status) {
        SyncPushPassStatus.completed => 'Sinkronisasi selesai diperiksa.',
        SyncPushPassStatus.completedWithBlockedWork =>
          'Sebagian data masih membutuhkan tinjauan atau konfirmasi server.',
        SyncPushPassStatus.pausedAuthRequired =>
          report.lastErrorMessage ??
              'Sesi perlu diperbarui. Masuk kembali untuk melanjutkan.',
        SyncPushPassStatus.pausedServerUnauthorized =>
          report.lastErrorMessage ??
              'Akun belum diotorisasi server untuk sinkronisasi.',
        SyncPushPassStatus.pausedRetriableError => report.lastErrorMessage ?? 'Sinkronisasi gagal sementara. Pilihan Anda tetap tersimpan aman.',
        SyncPushPassStatus.pausedProtocolError =>
          report.lastErrorMessage ??
              'Respons server tidak dikenali. Sinkronisasi dijeda dengan aman.',
        SyncPushPassStatus.cancelled =>
          'Sinkronisasi dibatalkan karena perubahan sesi.',
        SyncPushPassStatus.deniedByPolicy =>
          'Sinkronisasi cloud belum diaktifkan pada build ini.',
      };
      showCashFlowFeedback(context, message);
    } finally {
      if (mounted) {
        setState(() => _syncingAfterResolve = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m6cEnabled = ref.watch(syncConflictResolutionEnabledProvider);
    if (!m6cEnabled || !isValidCanonicalUuid(widget.conflictId)) {
      return _buildUnavailableScaffold(context);
    }

    final asyncDetail = ref.watch(conflictDetailProvider(widget.conflictId));
    final uiState = ref.watch(conflictResolutionControllerProvider);
    final syncState = ref.watch(syncCenterControllerProvider);

    return Scaffold(
      appBar: CashFlowAppBar(title: 'Selesaikan konflik', onBack: _goBack),
      body: SafeArea(
        child: asyncDetail.when(
          loading: () => const Center(
            child: CashFlowLoadingState(label: 'Memuat perbandingan konflik…'),
          ),
          error: (error, stackTrace) => Padding(
            padding: const EdgeInsets.all(20),
            child: CashFlowErrorState(
              message: 'Gagal memuat detail konflik. Coba muat ulang.',
              onRetry: _reloadComparison,
            ),
          ),
          data: (detail) {
            if (detail == null) {
              return _buildUnavailableBody(context);
            }
            if (detail.isOpen) {
              _captureReviewedBaselineIfNeeded(detail);
            }
            return _buildDetailBody(
              context: context,
              detail: detail,
              uiState: uiState,
              syncState: syncState,
            );
          },
        ),
      ),
    );
  }

  Widget _buildUnavailableScaffold(BuildContext context) => Scaffold(
    appBar: CashFlowAppBar(title: 'Selesaikan konflik', onBack: _goBack),
    body: SafeArea(child: _buildUnavailableBody(context)),
  );

  Widget _buildUnavailableBody(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
    children: [
      CashFlowEmptyState(
        title: 'Konflik tidak tersedia',
        message: 'Catatan konflik tidak ditemukan untuk akun ini atau fitur penyelesaian konflik belum diaktifkan.',
        actionLabel: 'Kembali',
        onAction: _goBack,
      ),
    ],
  );

  Widget _buildDetailBody({
    required BuildContext context,
    required ConflictDetailView detail,
    required ConflictResolutionUiState uiState,
    required SyncCenterState syncState,
  }) {
    final c = CashFlowColors.of(context);
    final showControllerError =
        uiState.activeConflictId == detail.conflict.id &&
        uiState.errorMessage != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              detail.entityTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            detail.explanation,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.mutedInk),
          ),
          if (detail.isResolutionPending) ...[
            const SizedBox(height: 16),
            _PendingConfirmationBanner(
              resolution: detail.conflict.resolution,
              isOnlineAuthenticated: syncState.isOnlineAuthenticated,
              canSync: syncState.canManuallyPush && !_syncingAfterResolve,
              isSyncing: syncState.isPushing || _syncingAfterResolve,
              onSyncNow: () => _handleManualSync(detail),
            ),
          ] else if (detail.isResolved) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.incomeTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Konflik telah diselesaikan',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: c.positiveInk),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Pilihan Anda telah dikonfirmasi oleh server dan data perangkat sudah selaras.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 12),
                  CashFlowButton(
                    label: 'Kembali ke Pusat sinkronisasi',
                    kind: CashFlowButtonKind.secondary,
                    onPressed: _goBack,
                  ),
                ],
              ),
            ),
          ],
          if (showControllerError) ...[
            const SizedBox(height: 16),
            CashFlowValidationBanner(message: uiState.errorMessage!),
            if (uiState.isStaleReviewError) ...[
              const SizedBox(height: 12),
              CashFlowButton(
                label: 'Muat ulang perbandingan',
                kind: CashFlowButtonKind.secondary,
                onPressed: _reloadComparison,
              ),
            ],
          ],
          const SizedBox(height: 20),
          _ComparisonVersionCard(
            key: const ValueKey('conflict-card-local'),
            title: 'Versi perangkat',
            snapshot: detail.localVersion,
            selected: _selectedChoice == ConflictResolutionChoice.keepLocal,
            selectable: detail.canKeepLocal && !uiState.isSubmitting,
            disabledNote:
                detail.isOpen &&
                    detail.isDeletedConflict &&
                    !detail.isRestorableEntity
                ? 'Catatan ini telah dihapus di cloud dan tidak dapat dipulihkan.'
                : null,
            onTap: detail.canKeepLocal && !uiState.isSubmitting
                ? () {
                    ref
                        .read(conflictResolutionControllerProvider.notifier)
                        .clearError();
                    setState(
                      () =>
                          _selectedChoice = ConflictResolutionChoice.keepLocal,
                    );
                  }
                : null,
          ),
          const SizedBox(height: 12),
          if (detail.remoteVersion != null)
            _ComparisonVersionCard(
              key: const ValueKey('conflict-card-remote'),
              title: 'Versi cloud',
              snapshot: detail.remoteVersion!,
              selected:
                  _selectedChoice == ConflictResolutionChoice.acceptRemote,
              selectable: detail.canAcceptRemote && !uiState.isSubmitting,
              onTap: detail.canAcceptRemote && !uiState.isSubmitting
                  ? () {
                      ref
                          .read(conflictResolutionControllerProvider.notifier)
                          .clearError();
                      setState(
                        () => _selectedChoice =
                            ConflictResolutionChoice.acceptRemote,
                      );
                    }
                  : null,
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Versi cloud',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Salinan detail dari cloud belum tersedia untuk catatan ini.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.mutedInk),
                  ),
                ],
              ),
            ),
          if (detail.isOpen) ...[
            const SizedBox(height: 20),
            SurfaceGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          'Pilihan',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          switch (_selectedChoice) {
                            null => 'Belum dipilih',
                            ConflictResolutionChoice.keepLocal =>
                              'Versi perangkat',
                            ConflictResolutionChoice.acceptRemote =>
                              'Versi cloud',
                          },
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: _selectedChoice == null
                                    ? c.mutedInk
                                    : c.brand,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Versi yang dipilih menggantikan versi lain setelah sinkronisasi berhasil.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 20),
            CashFlowButton(
              label: 'Gunakan versi ini',
              loading: uiState.isSubmitting,
              onPressed: _selectedChoice == null || uiState.isSubmitting
                  ? null
                  : () => _handleConfirm(detail),
            ),
          ],
        ],
      ),
    );
  }
}

class _PendingConfirmationBanner extends StatelessWidget {
  const _PendingConfirmationBanner({
    required this.resolution,
    required this.isOnlineAuthenticated,
    required this.canSync,
    required this.isSyncing,
    required this.onSyncNow,
  });

  final String? resolution;
  final bool isOnlineAuthenticated;
  final bool canSync;
  final bool isSyncing;
  final VoidCallback onSyncNow;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final chosenLabel = switch (resolution) {
      ConflictResolutionValues.local => 'Versi perangkat',
      ConflictResolutionValues.server => 'Versi cloud',
      _ => 'Pilihan tersimpan',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.warningTint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule, color: c.warningInk, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Menunggu konfirmasi server',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: c.warningInk),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Pilihan Anda ($chosenLabel) sudah masuk antrean sinkronisasi. Perubahan baru dinyatakan selesai setelah server mengonfirmasi.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.ink),
          ),
          if (!isOnlineAuthenticated) ...[
            const SizedBox(height: 8),
            Text(
              'Perangkat sedang luring. Sambungkan internet dan masuk daring untuk mengirim pilihan ini.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.warningInk),
            ),
          ],
          const SizedBox(height: 14),
          CashFlowButton(
            label: 'Sinkronkan sekarang',
            loading: isSyncing,
            onPressed: canSync ? onSyncNow : null,
          ),
        ],
      ),
    );
  }
}

class _ComparisonVersionCard extends StatelessWidget {
  const _ComparisonVersionCard({
    super.key,
    required this.title,
    required this.snapshot,
    required this.selected,
    required this.selectable,
    this.disabledNote,
    this.onTap,
  });

  final String title;
  final ConflictVersionSnapshot snapshot;
  final bool selected;
  final bool selectable;
  final String? disabledNote;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final headlineColor = switch (snapshot.headlineTone) {
      ConflictValueTone.income => c.positiveInk,
      ConflictValueTone.expense => c.negativeInk,
      ConflictValueTone.deleted => c.mutedInk,
      ConflictValueTone.neutral => c.ink,
    };

    return Semantics(
      button: selectable,
      selected: selected,
      enabled: selectable,
      label: '$title, ${snapshot.headlineValue}',
      child: Material(
        color: selected ? c.brandTint.withValues(alpha: 0.35) : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? c.brand : c.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(color: selected ? c.brand : c.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (selectable || selected)
                        Icon(
                          selected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: selected ? c.brand : c.mutedInk,
                          size: 20,
                        ),
                    ],
                  ),
                  if (snapshot.statusBadges.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final badge in snapshot.statusBadges)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: badge.contains('Dihapus')
                                  ? c.expenseTint
                                  : c.warningTint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              badge,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: badge.contains('Dihapus')
                                        ? c.negativeInk
                                        : c.warningInk,
                                  ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        snapshot.headlineValue,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: headlineColor,
                          decoration:
                              snapshot.headlineTone == ConflictValueTone.deleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (snapshot.timestampLabel != null)
                        Text(
                          snapshot.timestampLabel!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.mutedInk),
                        ),
                    ],
                  ),
                  if (snapshot.details.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Divider(height: 1, color: c.border),
                    const SizedBox(height: 10),
                    for (var i = 0; i < snapshot.details.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              snapshot.details[i].label,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.mutedInk),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: Text(
                              snapshot.details[i].value,
                              textAlign: TextAlign.end,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.ink),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (disabledNote != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      disabledNote!,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.negativeInk),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
