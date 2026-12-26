import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';

/// Consumer-facing application metadata kept aligned with `pubspec.yaml`.
abstract final class CashFlowAppInfo {
  static const String name = 'CashFlow';
  static const String tagline = 'Catat keuangan pribadi lebih tenang';
  static const String version = '1.0.0';
  static const String developer = 'Muhammad Restu Firmansyah';
  static const String repositoryDisplay = 'github.com/restufrmnsyh/CashFlow';
  static const String repositoryUrl =
      'https://github.com/restufrmnsyh/CashFlow';
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/account');
    }
  }

  Future<void> _copyRepositoryUrl(BuildContext context) async {
    await Clipboard.setData(
      const ClipboardData(text: CashFlowAppInfo.repositoryUrl),
    );
    if (!context.mounted) return;
    showCashFlowFeedback(context, 'Tautan repositori disalin.');
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: CashFlowAppBar(
        title: 'Tentang CashFlow',
        onBack: () => _goBack(context),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          key: const PageStorageKey('/account/about'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: c.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: c.brandTint,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Center(
                            child: CashFlowIcon(
                              CashFlowGlyph.wallet,
                              color: c.brand,
                              size: 26,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                CashFlowAppInfo.name,
                                style: textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                CashFlowAppInfo.tagline,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: c.mutedInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: c.brandTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Versi ${CashFlowAppInfo.version}',
                        style: textTheme.labelMedium?.copyWith(color: c.brand),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const SectionHeading(title: 'Tentang aplikasi'),
            const SizedBox(height: 12),
            SurfaceGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'CashFlow adalah aplikasi keuangan pribadi offline-first untuk mengelola berbagai dompet, mencatat pemasukan, pengeluaran, dan transfer beserta biaya, menyusun anggaran bulanan, memantau batas Aman Dibelanjakan, serta menyinkronkan data ke cloud secara opsional.',
                    style: textTheme.bodyMedium?.copyWith(color: c.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const SectionHeading(title: 'Privasi & penyimpanan'),
            const SizedBox(height: 12),
            SurfaceGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Catatan keuangan Anda disimpan secara lokal di perangkat agar tetap cepat dan dapat diakses tanpa koneksi internet. Saat sinkronisasi cloud aktif, data dikirim secara aman melalui HTTPS dengan isolasi penuh untuk akun Anda.',
                    style: textTheme.bodyMedium?.copyWith(color: c.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const SectionHeading(title: 'Pengembang'),
            const SizedBox(height: 12),
            SurfaceGroup(
              children: [
                const _AboutInfoRow(
                  label: 'Pengembang',
                  value: CashFlowAppInfo.developer,
                  divider: true,
                ),
                InkWell(
                  onTap: () => _copyRepositoryUrl(context),
                  child: _AboutInfoRow(
                    label: 'Repositori GitHub',
                    value: CashFlowAppInfo.repositoryDisplay,
                    trailing: Icon(
                      Icons.copy_outlined,
                      size: 18,
                      color: c.mutedInk,
                      semanticLabel: 'Salin tautan repositori',
                    ),
                    divider: false,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutInfoRow extends StatelessWidget {
  const _AboutInfoRow({
    required this.label,
    required this.value,
    required this.divider,
    this.trailing,
  });

  final String label;
  final String value;
  final bool divider;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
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
                Text(
                  label,
                  style: textTheme.bodySmall?.copyWith(color: c.mutedInk),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: textTheme.titleSmall?.copyWith(color: c.ink),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}
