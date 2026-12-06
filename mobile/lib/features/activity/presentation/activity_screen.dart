import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart';
import '../../../app/preview/preview_states.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';

List<PreviewEntry> filterPreviewEntries(
  List<PreviewEntry> entries, {
  String query = '',
  EntryKind? kind,
  String? walletId,
  FinanceCategory? category,
  int? day,
}) => entries
    .where(
      (entry) =>
          (query.trim().isEmpty ||
              entry.title.toLowerCase().contains(query.trim().toLowerCase())) &&
          (kind == null || entry.kind == kind) &&
          (walletId == null ||
              entry.walletId == walletId ||
              entry.destinationId == walletId) &&
          (category == null || entry.category == category) &&
          (day == null || entry.day == day),
    )
    .toList();

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});
  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  final _search = TextEditingController();
  EntryKind? _kind;
  String? _wallet;
  FinanceCategory? _category;
  int? _day;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _dateFilter() => showCashFlowSheet<void>(
    context: context,
    title: 'Filter tanggal',
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in <int?, String>{
          null: 'Semua tanggal',
          24: '24 November 2026',
          23: '23 November 2026',
        }.entries)
          ListTile(
            title: Text(item.value),
            selected: _day == item.key,
            onTap: () {
              setState(() => _day = item.key);
              Navigator.of(context).pop();
            },
          ),
      ],
    ),
  );

  Future<void> _walletFilter(FinancialFixture data) => showCashFlowSheet<void>(
    context: context,
    title: 'Filter dompet',
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in <String?, String>{
          null: 'Semua dompet',
          for (final wallet in data.wallets) wallet.id: wallet.name,
        }.entries)
          ListTile(
            title: Text(item.value),
            selected: _wallet == item.key,
            onTap: () {
              setState(() => _wallet = item.key);
              Navigator.of(context).pop();
            },
          ),
      ],
    ),
  );

  Future<void> _categoryFilter() => showCashFlowSheet<void>(
    context: context,
    title: 'Filter transaksi',
    builder: (context) => StatefulBuilder(
      builder: (context, updateSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Jenis transaksi',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in <EntryKind?, String>{
                null: 'Semua jenis',
                EntryKind.expense: 'Pengeluaran',
                EntryKind.income: 'Pemasukan',
                EntryKind.transfer: 'Transfer',
              }.entries)
                CashFlowFilterChip(
                  label: item.value,
                  selected: _kind == item.key,
                  onPressed: () {
                    setState(() => _kind = item.key);
                    updateSheet(() {});
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Kategori', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in <FinanceCategory?, String>{
                null: 'Semua kategori',
                for (final category in FinanceCategory.values)
                  category: categoryName(category),
              }.entries)
                CashFlowFilterChip(
                  label: item.value,
                  selected: _category == item.key,
                  onPressed: () {
                    setState(() => _category = item.key);
                    updateSheet(() {});
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          CashFlowButton(
            label: 'Terapkan',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  void _reset() => setState(() {
    _search.clear();
    _kind = null;
    _wallet = null;
    _category = null;
    _day = null;
  });

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(financialFixtureProvider);
    if (data == null) return const SizedBox.shrink();
    final c = CashFlowColors.of(context);
    final entries = filterPreviewEntries(
      data.visibleEntries,
      query: _search.text,
      kind: _kind,
      walletId: _wallet,
      category: _category,
      day: _day,
    );
    final state = previewStatePanel(
      ref,
      emptyTitle: 'Belum ada transaksi',
      emptyMessage: 'Riwayat transaksi Anda akan muncul di sini.',
    );
    final groups = <int, List<PreviewEntry>>{};
    for (final entry in entries) {
      groups.putIfAbsent(entry.day, () => []).add(entry);
    }
    return MainScreenBody(
      storageKey: '/activity',
      children: [
        const ScreenHeading(eyebrow: 'CATATAN KEUANGAN', title: 'Aktivitas'),
        const SizedBox(height: 16),
        CashFlowSearchInput(
          controller: _search,
          showLabel: false,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            CashFlowFilterChip(
              label: _day == null ? 'Tanggal' : '$_day Nov',
              selected: _day != null,
              dropdown: true,
              onPressed: _dateFilter,
            ),
            CashFlowFilterChip(
              label: _wallet == null ? 'Dompet' : data.walletName(_wallet!),
              selected: _wallet != null,
              dropdown: true,
              onPressed: () => _walletFilter(data),
            ),
            CashFlowFilterChip(
              label: 'Kategori',
              selected: _kind != null || _category != null,
              dropdown: true,
              onPressed: _categoryFilter,
            ),
          ],
        ),
        if (ref.watch(previewScenarioProvider) == PreviewScenario.offline) ...[
          const SizedBox(height: 16),
          const CashFlowOfflineBanner(),
        ],
        if (state != null)
          state
        else if (entries.isEmpty)
          CashFlowEmptyState(
            title: 'Transaksi tidak ditemukan',
            message: 'Coba kata kunci atau filter lain.',
            actionLabel: 'Hapus filter',
            onAction: _reset,
          )
        else
          for (final group in groups.entries) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(switch (group.key) {
                    24 => 'Hari ini',
                    23 => 'Kemarin',
                    _ => 'Minggu',
                  }, style: Theme.of(context).textTheme.titleMedium),
                ),
                Text(
                  '${group.key} NOV',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: c.brand),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SurfaceGroup(
              children: [
                for (final entry in group.value)
                  TransactionRow(
                    entry: entry,
                    divider: entry != group.value.last,
                    walletLabel: entry.kind == EntryKind.transfer
                        ? '${data.walletName(entry.walletId)} → ${data.walletName(entry.destinationId!)}'
                        : '${data.walletName(entry.walletId)} · ${categoryName(entry.category)}',
                    onPressed: () {
                      if (entry.kind == EntryKind.transfer) {
                        context.push('/transfers/${entry.id}');
                      } else {
                        showCashFlowSnackbar(
                          context,
                          'Data contoh pratinjau — catat transaksi nyata melalui tombol Tambah.',
                        );
                      }
                    },
                  ),
              ],
            ),
          ],
      ],
    );
  }
}
