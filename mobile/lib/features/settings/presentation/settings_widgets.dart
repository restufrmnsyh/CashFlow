import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../synchronization/application/sync_push_worker.dart';
import '../application/profile_controllers.dart';

class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.name,
    required this.email,
    required this.onPressed,
  });
  final String name;
  final String email;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final initials = computeDisplayInitials(name);
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: c.brandTint,
                child: initials != null
                    ? Text(
                        initials,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: c.brand),
                      )
                    : Icon(Icons.person_outline, color: c.brand, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      email,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CashFlowIcon(CashFlowGlyph.chevron, color: c.mutedInk, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class SynchronizationStatusIndicator extends StatelessWidget {
  const SynchronizationStatusIndicator({
    super.key,
    this.offline = false,
    this.pendingCount = 0,
    this.syncStatus,
  });
  final bool offline;
  final int pendingCount;
  final SyncUiStatus? syncStatus;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final (String label, Color bg, Color ink) = switch ((
      offline,
      syncStatus,
      pendingCount > 0,
    )) {
      (true, _, _) ||
      (_, SyncUiStatus.offline, _) => ('• Luring', c.warningTint, c.warningInk),
      (_, SyncUiStatus.conflict, _) => (
        '• Konflik',
        c.expenseTint,
        c.negativeInk,
      ),
      (_, SyncUiStatus.rejected, _) => (
        '• Ditolak',
        c.expenseTint,
        c.negativeInk,
      ),
      (_, SyncUiStatus.syncing, _) => ('• Menyinkronkan', c.brandTint, c.brand),
      (
        _,
        SyncUiStatus.retryAvailable ||
            SyncUiStatus.authRequired ||
            SyncUiStatus.serverUnauthorized,
        _,
      ) =>
        ('• Dijeda', c.warningTint, c.warningInk),
      (_, _, true) || (_, SyncUiStatus.pendingUpload, _) => (
        '• $pendingCount tertunda',
        c.warningTint,
        c.warningInk,
      ),
      (_, SyncUiStatus.synced, _) => (
        '• Tersinkron',
        c.incomeTint,
        c.positiveInk,
      ),
      (_, SyncUiStatus.uploadedPendingFullSync, _) => (
        '• Cloud siap',
        c.brandTint,
        c.brand,
      ),
      _ => ('• Lokal', c.incomeTint, c.positiveInk),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink),
      ),
    );
  }
}

class SettingsListItem extends StatelessWidget {
  const SettingsListItem({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.detail,
    this.trailing,
    this.divider = true,
    this.leading,
  });
  final String label;
  final CashFlowGlyph icon;
  final VoidCallback onPressed;
  final String? detail;
  final Widget? trailing;
  final bool divider;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final accessory =
        trailing ??
        (detail == null
            ? null
            : Text(
                detail!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.mutedInk),
              ));
    return InkWell(
      onTap: onPressed,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.symmetric(vertical: 14),
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          border: divider ? Border(bottom: BorderSide(color: c.border)) : null,
        ),
        child: Row(
          children: [
            leading ?? CashFlowIcon(icon, color: c.brand),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.titleSmall),
                  if (large && accessory != null) ...[
                    const SizedBox(height: 8),
                    accessory,
                  ],
                ],
              ),
            ),
            if (!large && accessory != null) ...[
              const SizedBox(width: 8),
              accessory,
            ],
            const SizedBox(width: 8),
            CashFlowIcon(CashFlowGlyph.chevron, color: c.mutedInk, size: 16),
          ],
        ),
      ),
    );
  }
}
