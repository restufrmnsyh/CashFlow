import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/sync_push_policy.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../auth/application/auth_controllers.dart';
import '../application/conflict_resolution_controller.dart';
import '../application/sync_push_worker.dart';

/// Honest Sync Center screen (`/account/sync`).
///
/// Clearly distinguishes:
/// - Durable local storage on device (`Tersimpan di perangkat`),
/// - Explicit manual M6A push and M6B pull status,
/// - Durable conflict, `resolution_pending`, and `.pull-conflicts` structural
///   evidence visibility, and
/// - Full `Tersinkron` status ONLY when M6A + M6B + M6C are all enabled and
///   `pending == 0 && conflicts == 0 && rejected == 0 && pullConflicts == 0 &&
///   initialized == true`.
class SyncCenterScreen extends ConsumerWidget {
  const SyncCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = CashFlowColors.of(context);
    final syncState = ref.watch(syncCenterControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final summary = syncState.summary;
    final pullCursor = syncState.pullProgress?.cursor;
    final pullHighWater = syncState.pullProgress?.highWater;

    final statusVisual = _resolveStatusPresentation(context, syncState);
    final firstActionableConflict =
        syncState.m6cEnabled && syncState.openConflicts.isNotEmpty
        ? syncState.openConflicts.first
        : null;
    final attentionCount =
        summary.openConflictCount +
        summary.rejectedCount +
        syncState.resolutionPendingConflictCount;
    final hasModeRow =
        syncState.pullEnabled || syncState.policyDecision.isAuthorized;

    return Scaffold(
      appBar: AppBar(title: const Text('Pusat sinkronisasi')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: c.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: statusVisual.badgeBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: CashFlowIcon(
                              CashFlowGlyph.cloud,
                              color: statusVisual.badgeInk,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                statusVisual.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                statusVisual.subtitle,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.mutedInk),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: Text(
                        statusVisual.guidance,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.ink),
                      ),
                    ),
                    if (firstActionableConflict != null) ...[
                      const SizedBox(height: 16),
                      CashFlowButton(
                        label: 'Periksa konflik',
                        onPressed: () => context.push(
                          '/account/sync/conflicts/${firstActionableConflict.id}',
                        ),
                      ),
                    ],
                    if (syncState.policyDecision.isAuthorized ||
                        (syncState.pullEnabled &&
                            syncState.isOnlineAuthenticated)) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: syncState.canManuallyPush
                              ? () => _handleManualPush(
                                  context,
                                  ref,
                                  scheduleImmediateRetry:
                                      summary.retryCount > 0,
                                )
                              : null,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: firstActionableConflict != null
                                ? c.brandTint
                                : null,
                            foregroundColor: firstActionableConflict != null
                                ? c.brand
                                : null,
                          ),
                          child: syncState.isPushing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  syncState.pullEnabled
                                      ? 'Perbarui data cloud'
                                      : summary.retryCount > 0
                                      ? 'Coba unggah ulang'
                                      : 'Unggah perubahan ke server',
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const SectionHeading(title: 'Ringkasan sinkronisasi'),
            const SizedBox(height: 12),
            SurfaceGroup(
              children: [
                _MetricRow(
                  label: 'Perubahan tertunda',
                  value: '${summary.totalPendingCount}',
                ),
                _MetricRow(
                  label: 'Perlu perhatian',
                  value: attentionCount == 0 ? 'Tidak ada' : '$attentionCount',
                  valueColor: attentionCount == 0
                      ? null
                      : (summary.openConflictCount > 0 ||
                                summary.rejectedCount > 0
                            ? c.negativeInk
                            : c.warningInk),
                  divider: syncState.pullEnabled || hasModeRow,
                ),
                if (syncState.pullEnabled)
                  _MetricRow(
                    label: 'Pemeriksaan terakhir',
                    value: summary.lastPullAtMs == null
                        ? 'Belum pernah'
                        : _formatJakartaTimestamp(summary.lastPullAtMs!),
                    divider: hasModeRow,
                  ),
                if (hasModeRow)
                  _MetricRow(
                    label: 'Mode sinkronisasi',
                    value: syncState.autoSyncEnabled
                        ? (syncState.isOnlineAuthenticated
                              ? 'Otomatis di latar depan'
                              : 'Otomatis dijeda (luring)')
                        : 'Manual saja',
                    divider: false,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: c.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: const ValueKey('sync-technical-details-tile'),
                  initiallyExpanded: false,
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  childrenPadding: EdgeInsets.zero,
                  iconColor: c.mutedInk,
                  collapsedIconColor: c.mutedInk,
                  title: Text(
                    'Detail teknis',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  children: [
                    Divider(height: 1, thickness: 1, color: c.border),
                    _MetricRow(
                      label: 'Siap diunggah / menunggu',
                      value: '${summary.readyCount + summary.waitingCount}',
                    ),
                    _MetricRow(
                      label: 'Menunggu coba ulang',
                      value: '${summary.retryCount}',
                    ),
                    _MetricRow(
                      label: 'Konflik terbuka',
                      value: '${summary.openConflictCount}',
                    ),
                    if (syncState.m6cEnabled ||
                        syncState.resolutionPendingConflictCount > 0)
                      _MetricRow(
                        label: 'Menunggu konfirmasi server',
                        value: '${syncState.resolutionPendingConflictCount}',
                      ),
                    _MetricRow(
                      label: 'Ditolak validasi server',
                      value: '${summary.rejectedCount}',
                    ),
                    _MetricRow(
                      label: 'Terkonfirmasi server (unggah)',
                      value: '${summary.acknowledgedCount}',
                    ),
                    _MetricRow(
                      label: syncState.pullEnabled
                          ? 'Kursor perubahan cloud'
                          : 'Sinkronisasi cloud dua arah',
                      value:
                          syncState.pullEnabled &&
                              summary.cloudBootstrapInitialized
                          ? (syncState.pullProgress == null
                                ? summary.lastPullCursor.toString()
                                : '$pullCursor dari $pullHighWater')
                          : 'Belum tersedia',
                      divider: false,
                    ),
                  ],
                ),
              ),
            ),
            if (syncState.openConflicts.isNotEmpty) ...[
              const SizedBox(height: 24),
              const SectionHeading(title: 'Konflik terdeteksi'),
              const SizedBox(height: 12),
              SurfaceGroup(
                children: [
                  for (var i = 0; i < syncState.openConflicts.length; i++)
                    _ConflictItemRow(
                      title: syncState.m6cEnabled
                          ? '${conflictEntityKindLabel(syncState.openConflicts[i].entityType)} · ${conflictReasonLabel(syncState.openConflicts[i].reason)}'
                          : '${syncState.openConflicts[i].entityType} (${syncState.openConflicts[i].reason})',
                      subtitle: syncState.m6cEnabled
                          ? (syncState.openConflicts[i].status ==
                                    ConflictStatusValues.resolutionPending
                                ? 'Menunggu konfirmasi server. Ketuk untuk melihat detail atau sinkronkan.'
                                : 'Menunggu pilihan Anda. Ketuk untuk membandingkan versi perangkat dan cloud.')
                          : 'Versi dasar ${syncState.openConflicts[i].baseVersion} vs server ${syncState.openConflicts[i].serverVersion}. Penyelesaian konflik belum aktif pada build ini.',
                      isResolutionPending:
                          syncState.openConflicts[i].status ==
                          ConflictStatusValues.resolutionPending,
                      onTap: syncState.m6cEnabled
                          ? () => context.push(
                              '/account/sync/conflicts/${syncState.openConflicts[i].id}',
                            )
                          : null,
                      divider: i < syncState.openConflicts.length - 1,
                    ),
                ],
              ),
            ],
            if (syncState.pullConflictEvidence.isNotEmpty) ...[
              const SizedBox(height: 24),
              const SectionHeading(title: 'Perubahan cloud tertahan'),
              const SizedBox(height: 12),
              SurfaceGroup(
                children: [
                  for (
                    var i = 0;
                    i < syncState.pullConflictEvidence.length;
                    i++
                  )
                    _IssueRow(
                      title:
                          'Pembaruan cloud tertahan (${syncState.pullConflictEvidence[i].entries.length} catatan)',
                      subtitle: _formatPullEvidenceSummary(
                        syncState.pullConflictEvidence[i].cursor,
                        syncState.pullConflictEvidence[i].highWater,
                        syncState.pullConflictEvidence[i].entries
                            .map((e) => conflictEntityKindLabel(e.entityType))
                            .toSet()
                            .toList(),
                      ),
                      divider: i < syncState.pullConflictEvidence.length - 1,
                    ),
                ],
              ),
              if (syncState.pullEnabled && syncState.isOnlineAuthenticated) ...[
                const SizedBox(height: 12),
                CashFlowButton(
                  label: 'Coba perbarui lagi',
                  kind: CashFlowButtonKind.secondary,
                  loading: syncState.isPushing,
                  onPressed: syncState.canManuallyPush
                      ? () => _handleManualPush(
                          context,
                          ref,
                          scheduleImmediateRetry: summary.retryCount > 0,
                        )
                      : null,
                ),
              ],
            ],
            if (syncState.rejectedOperations.isNotEmpty) ...[
              const SizedBox(height: 24),
              const SectionHeading(title: 'Operasi ditolak server'),
              const SizedBox(height: 12),
              SurfaceGroup(
                children: [
                  for (var i = 0; i < syncState.rejectedOperations.length; i++)
                    _IssueRow(
                      title:
                          '${conflictEntityKindLabel(syncState.rejectedOperations[i].entityType)} (${syncState.rejectedOperations[i].action})',
                      subtitle:
                          'Kode: ${syncState.rejectedOperations[i].lastErrorCode ?? 'validation_rejected'}. Data lokal tetap aman di perangkat.',
                      divider: i < syncState.rejectedOperations.length - 1,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            if (!auth.isDebugPreview)
              Text(
                syncState.autoSyncEnabled
                    ? 'Sinkronisasi berjalan otomatis saat aplikasi aktif dan terhubung ke internet. Anda tetap dapat memperbarui secara manual kapan saja, dan setiap konflik selalu membutuhkan pilihan Anda sebelum data digantikan.'
                    : syncState.m6cEnabled && syncState.pullEnabled
                    ? 'Sinkronisasi berjalan manual saat Anda menekan tombol perbarui. Setiap konflik membutuhkan pilihan Anda sebelum data digantikan.'
                    : syncState.pullEnabled
                    ? 'Perubahan cloud diambil saat Anda memperbarui data. Konflik yang membutuhkan tinjauan tetap ditampilkan di sini.'
                    : 'Catatan: CashFlow hanya menampilkan status "Tersinkron" setelah sinkronisasi cloud dua arah aktif dan seluruh antrean selesai diperiksa.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.mutedInk),
              ),
          ],
        ),
      ),
    );
  }

  String _formatPullEvidenceSummary(
    int cursor,
    int highWater,
    List<String> entityLabels,
  ) {
    final affected = entityLabels.isEmpty
        ? ''
        : ' Terkait: ${entityLabels.join(', ')}.';
    return 'Riwayat cloud kursor $cursor menuju $highWater belum diterapkan karena masih ada konflik lokal.$affected Selesaikan konflik terlebih dahulu lalu coba perbarui lagi.';
  }

  Future<void> _handleManualPush(
    BuildContext context,
    WidgetRef ref, {
    required bool scheduleImmediateRetry,
  }) async {
    final report = await ref
        .read(syncCenterControllerProvider.notifier)
        .pushNow(scheduleImmediateRetry: scheduleImmediateRetry);
    if (!context.mounted) return;
    final accepted = report.acceptedCount;
    final message = switch (report.status) {
      SyncPushPassStatus.completed =>
        report.pullProgress != null
            ? 'Perubahan cloud selesai diperiksa. Operasi diunggah: $accepted.'
            : report.acceptedCount > 0
            ? '${report.acceptedCount} perubahan berhasil diunggah ke server (sinkronisasi tarik cloud belum aktif).'
            : 'Tidak ada perubahan tertunda untuk diunggah.',
      SyncPushPassStatus.completedWithBlockedWork =>
        '${report.acceptedCount} perubahan diunggah; sebagian operasi masih tertahan oleh konflik, penolakan, atau jadwal coba ulang.',
      SyncPushPassStatus.pausedAuthRequired =>
        report.lastErrorMessage ??
            'Sesi kedaluwarsa. Masuk ulang untuk melanjutkan unggah.',
      SyncPushPassStatus.pausedServerUnauthorized => report.lastErrorMessage ?? 'Akun belum diotorisasi server untuk sinkronisasi cloud. Data lokal dan antrean tetap aman di perangkat.',
      SyncPushPassStatus.pausedRetriableError =>
        report.lastErrorMessage ??
            'Unggah gagal sementara. Perubahan tetap tersimpan di perangkat.',
      SyncPushPassStatus.pausedProtocolError =>
        report.lastErrorMessage ??
            'Respons server tidak dikenali. Unggah dihentikan secara aman.',
      SyncPushPassStatus.cancelled =>
        'Unggah dibatalkan karena perubahan sesi.',
      SyncPushPassStatus.deniedByPolicy =>
        'Unggah cloud belum diaktifkan pada build ini.',
    };
    showCashFlowFeedback(context, message);
  }

  _SyncStatusPresentation _resolveStatusPresentation(
    BuildContext context,
    SyncCenterState syncState,
  ) {
    final c = CashFlowColors.of(context);
    final pending = syncState.summary.totalPendingCount;
    if (syncState.isPulling) {
      return _SyncStatusPresentation(
        title: 'Mengambil perubahan cloud',
        subtitle: 'Memeriksa dan menyelaraskan catatan terbaru…',
        guidance: 'Perubahan yang telah disimpan tetap tersedia jika koneksi terputus.',
        badgeBg: c.brandTint,
        badgeInk: c.brand,
      );
    }
    if (syncState.isFullySynced && syncState.uiStatus == SyncUiStatus.synced) {
      final lastPullAt = syncState.summary.lastPullAtMs;
      final subtitle = lastPullAt == null
          ? 'Seluruh catatan telah selaras'
          : 'Terakhir diperiksa: ${_formatJakartaTimestamp(lastPullAt)}';
      return _SyncStatusPresentation(
        title: 'Tersinkron',
        subtitle: subtitle,
        guidance: 'Seluruh catatan perangkat dan cloud telah selaras tanpa perubahan tertunda maupun konflik.',
        badgeBg: c.incomeTint,
        badgeInk: c.positiveInk,
      );
    }
    if (syncState.pullEnabled &&
        syncState.summary.cloudBootstrapInitialized &&
        (syncState.uiStatus == SyncUiStatus.localOnly ||
            syncState.uiStatus == SyncUiStatus.uploadedPendingFullSync)) {
      final error = syncState.lastReport?.lastErrorMessage;
      final lastPullAt = syncState.summary.lastPullAtMs;
      final subtitle = lastPullAt == null
          ? 'Belum pernah diperiksa'
          : 'Terakhir diperiksa: ${_formatJakartaTimestamp(lastPullAt)}';
      return _SyncStatusPresentation(
        title: error == null
            ? 'Data cloud tersedia'
            : 'Pemeriksaan cloud dijeda',
        subtitle: subtitle,
        guidance: error ?? 'Perubahan cloud diperiksa secara manual. Penyelesaian konflik belum aktif pada build ini.',
        badgeBg: error == null ? c.brandTint : c.warningTint,
        badgeInk: error == null ? c.brand : c.warningInk,
      );
    }
    switch (syncState.uiStatus) {
      case SyncUiStatus.synced:
        // Fallback safety: never render Tersinkron unless isFullySynced held.
        return _SyncStatusPresentation(
          title: 'Data cloud tersedia',
          subtitle: 'Perubahan cloud diperiksa secara manual',
          guidance: 'Perubahan cloud diperiksa secara manual.',
          badgeBg: c.brandTint,
          badgeInk: c.brand,
        );
      case SyncUiStatus.syncing:
        return _SyncStatusPresentation(
          title: 'Sedang mengunggah…',
          subtitle: 'Mengirim operasi tertunda satu per satu secara aman',
          guidance: 'Jangan menutup aplikasi saat unggah berlangsung. Data lokal tetap menjadi sumber tampilan utama.',
          badgeBg: c.brandTint,
          badgeInk: c.brand,
        );
      case SyncUiStatus.offline:
        return _SyncStatusPresentation(
          title: 'Luring — tersimpan di perangkat',
          subtitle: '$pending perubahan tertunda di perangkat',
          guidance: 'Anda tetap dapat mencatat transaksi secara lokal. Sambungkan internet dan masuk ulang daring saat sinkronisasi tersedia.',
          badgeBg: c.warningTint,
          badgeInk: c.warningInk,
        );
      case SyncUiStatus.conflict:
        final openCount = syncState.summary.openConflictCount;
        final pendingConfirmCount = syncState.resolutionPendingConflictCount;
        final heldCount = syncState.pullConflictEvidence.length;
        final subtitleParts = <String>[
          if (openCount > 0) '$openCount konflik menunggu tinjauan',
          if (pendingConfirmCount > 0)
            '$pendingConfirmCount menunggu konfirmasi server',
          if (heldCount > 0) '$heldCount pembaruan cloud tertahan',
        ];
        return _SyncStatusPresentation(
          title: 'Konflik terdeteksi',
          subtitle: subtitleParts.isEmpty
              ? 'Ada data berbeda yang perlu ditinjau'
              : subtitleParts.join(' · '),
          guidance: syncState.m6cEnabled
              ? 'CashFlow tidak pernah menimpa catatan keuangan yang berkonflik secara diam-diam. Pilih versi yang diinginkan lalu sinkronkan untuk konfirmasi server.'
              : 'CashFlow tidak pernah menimpa catatan keuangan yang berkonflik secara diam-diam. Operasi independen tetap dapat diproses.',
          badgeBg: openCount > 0 || heldCount > 0
              ? c.expenseTint
              : c.warningTint,
          badgeInk: openCount > 0 || heldCount > 0
              ? c.negativeInk
              : c.warningInk,
        );
      case SyncUiStatus.rejected:
        return _SyncStatusPresentation(
          title: 'Perlu perbaikan data',
          subtitle:
              '${syncState.summary.rejectedCount} operasi ditolak validasi server',
          guidance: 'Operasi yang ditolak tidak diulang terus-menerus. Periksa daftar di bawah; catatan lokal tetap tersimpan.',
          badgeBg: c.expenseTint,
          badgeInk: c.negativeInk,
        );
      case SyncUiStatus.authRequired:
        return _SyncStatusPresentation(
          title: 'Sesi perlu diperbarui',
          subtitle: 'Unggah dijeda tanpa menghapus antrean lokal',
          guidance: 'Sesi autentikasi kedaluwarsa atau dicabut. Masuk kembali dengan akun yang sama untuk melanjutkan unggah.',
          badgeBg: c.warningTint,
          badgeInk: c.warningInk,
        );
      case SyncUiStatus.serverUnauthorized:
        return _SyncStatusPresentation(
          title: 'Belum diotorisasi server',
          subtitle: '$pending perubahan tetap tersimpan aman di perangkat',
          guidance: syncState.lastReport?.lastErrorMessage ?? 'Akun ini belum diotorisasi di server untuk sinkronisasi cloud. Tidak ada percobaan ulang otomatis; hubungi administrator untuk otorisasi lalu coba sinkronkan kembali secara manual.',
          badgeBg: c.warningTint,
          badgeInk: c.warningInk,
        );
      case SyncUiStatus.retryAvailable:
        return _SyncStatusPresentation(
          title: 'Sinkronisasi gagal sementara',
          subtitle:
              '${syncState.summary.retryCount} operasi menunggu coba ulang',
          guidance: syncState.lastReport?.lastErrorMessage ?? 'Koneksi ke server terganggu. Ketuk "Coba unggah ulang" saat jaringan stabil.',
          badgeBg: c.warningTint,
          badgeInk: c.warningInk,
        );
      case SyncUiStatus.pendingUpload:
        return _SyncStatusPresentation(
          title: 'Menunggu sinkronisasi',
          subtitle: syncState.autoSyncEnabled
              ? '$pending perubahan menunggu sinkronisasi otomatis atau manual'
              : '$pending perubahan siap diunggah secara manual',
          guidance: syncState.autoSyncEnabled
              ? 'Perubahan akan disinkronkan otomatis saat aplikasi aktif dan terhubung ke internet, atau Anda dapat menekan tombol di bawah kapan saja.'
              : (syncState.policyDecision.reasonLabel ??
                    'Unggah berjalan manual saat Anda menekan tombol di bawah. Tidak ada sinkronisasi latar belakang otomatis.'),
          badgeBg: c.warningTint,
          badgeInk: c.warningInk,
        );
      case SyncUiStatus.uploadedPendingFullSync:
        return _SyncStatusPresentation(
          title: 'Unggah lokal selesai',
          subtitle: 'Sinkronisasi dua arah belum aktif',
          guidance: 'Seluruh antrean lokal telah terkonfirmasi server, namun pemulihan awal dan sinkronisasi tarik dari cloud belum aktif pada build ini.',
          badgeBg: c.brandTint,
          badgeInk: c.brand,
        );
      case SyncUiStatus.localOnly:
        final reasonText = switch (syncState.policyDecision.blockReason) {
          SyncPushBlockReason.productionDisabled ||
          SyncPushBlockReason.releaseBuildDisabled =>
            'Sinkronisasi cloud dinonaktifkan pada lingkungan ini.',
          SyncPushBlockReason.debugPreviewDisabled =>
            'Mode pratinjau lokal tidak terhubung ke server Supabase.',
          _ => 'Seluruh data keuangan Anda tersimpan aman di perangkat. Unggah manual cloud belum diaktifkan pada build ini.',
        };
        return _SyncStatusPresentation(
          title: 'Lokal — tersimpan di perangkat',
          subtitle: pending > 0
              ? '$pending perubahan tersimpan di antrean lokal'
              : 'Belum ada sinkronisasi cloud penuh',
          guidance: reasonText,
          badgeBg: c.incomeTint,
          badgeInk: c.positiveInk,
        );
    }
  }
}

final class _SyncStatusPresentation {
  const _SyncStatusPresentation({
    required this.title,
    required this.subtitle,
    required this.guidance,
    required this.badgeBg,
    required this.badgeInk,
  });

  final String title;
  final String subtitle;
  final String guidance;
  final Color badgeBg;
  final Color badgeInk;
}

String _formatJakartaTimestamp(int utcEpochMs) {
  final wib = DateTime.fromMillisecondsSinceEpoch(
    utcEpochMs + const Duration(hours: 7).inMilliseconds,
    isUtc: true,
  );
  String pad2(int value) => value.toString().padLeft(2, '0');
  return '${pad2(wib.day)}/${pad2(wib.month)}/${wib.year} '
      '${pad2(wib.hour)}:${pad2(wib.minute)} WIB';
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.divider = true,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(vertical: 14),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: c.border)) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: valueColor ?? c.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConflictItemRow extends StatelessWidget {
  const _ConflictItemRow({
    required this.title,
    required this.subtitle,
    required this.isResolutionPending,
    required this.divider,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isResolutionPending;
  final bool divider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final content = Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(vertical: 14),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: c.border)) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isResolutionPending ? c.warningInk : c.mutedInk,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: c.mutedInk, size: 20),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

class _IssueRow extends StatelessWidget {
  const _IssueRow({
    required this.title,
    required this.subtitle,
    required this.divider,
  });

  final String title;
  final String subtitle;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(vertical: 14),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: c.border)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.mutedInk),
          ),
        ],
      ),
    );
  }
}
