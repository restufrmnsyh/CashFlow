import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart'
    show PreviewScenario, previewScenarioProvider;
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../shared/models/finance_view_data.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../reports/presentation/excel_export_sheet.dart';
import '../application/activity_controllers.dart';

/// Pure helper retained for M1 financial fixture unit tests.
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
  late final TextEditingController _search;
  final _searchFocus = FocusNode(debugLabel: 'Cari transaksi');

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: ref.read(activityFilterProvider).query,
    );
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _dateFilter(ActivityScreenData data) async {
    final current = ref.read(activityFilterProvider).dateFilter;
    final currentMonth = data.today.toMonthPeriod();
    final prevMonth = previousMonthPeriod(currentMonth);

    await showCashFlowSheet<void>(
      context: context,
      title: 'Filter tanggal',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('Semua tanggal'),
            selected: current is ActivityDateAll,
            trailing: current is ActivityDateAll
                ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                : null,
            onTap: () {
              ref
                  .read(activityFilterProvider.notifier)
                  .setDateFilter(const ActivityDateAll());
              Navigator.of(sheetContext).pop();
            },
          ),
          ListTile(
            title: const Text('Hari ini'),
            selected: current is ActivityDateToday,
            trailing: current is ActivityDateToday
                ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                : null,
            onTap: () {
              ref
                  .read(activityFilterProvider.notifier)
                  .setDateFilter(const ActivityDateToday());
              Navigator.of(sheetContext).pop();
            },
          ),
          for (final period in data.availablePeriods)
            ListTile(
              title: Text(
                period == currentMonth
                    ? 'Bulan ini (${formatIndonesianShortMonthYear(period)})'
                    : period == prevMonth
                    ? 'Bulan lalu (${formatIndonesianShortMonthYear(period)})'
                    : formatIndonesianMonthYear(period),
              ),
              selected:
                  current is ActivityDateMonth && current.period == period,
              trailing: current is ActivityDateMonth && current.period == period
                  ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                  : null,
              onTap: () {
                ref
                    .read(activityFilterProvider.notifier)
                    .setDateFilter(ActivityDateMonth(period));
                Navigator.of(sheetContext).pop();
              },
            ),
        ],
      ),
    );
  }

  Future<void> _walletFilter(ActivityScreenData data) async {
    final selectedWalletId = ref.read(activityFilterProvider).walletId;
    await showCashFlowSheet<void>(
      context: context,
      title: 'Filter dompet',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('Semua dompet'),
            selected: selectedWalletId == null,
            trailing: selectedWalletId == null
                ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                : null,
            onTap: () {
              ref.read(activityFilterProvider.notifier).setWalletId(null);
              Navigator.of(sheetContext).pop();
            },
          ),
          for (final wallet in data.wallets)
            ListTile(
              title: Text(formatHistoricalWalletName(wallet)),
              selected: selectedWalletId == wallet.id,
              trailing: selectedWalletId == wallet.id
                  ? const Icon(Icons.check, semanticLabel: 'Dipilih')
                  : null,
              onTap: () {
                ref
                    .read(activityFilterProvider.notifier)
                    .setWalletId(wallet.id);
                Navigator.of(sheetContext).pop();
              },
            ),
        ],
      ),
    );
  }

  Future<void> _categoryAndTypeFilter(ActivityScreenData data) async {
    await showCashFlowSheet<void>(
      context: context,
      title: 'Filter transaksi',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) {
          final filter = ref.read(activityFilterProvider);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Jenis transaksi',
                style: Theme.of(sheetContext).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in const <String?, String>{
                    null: 'Semua jenis',
                    TransactionKindValues.expense: 'Pengeluaran',
                    TransactionKindValues.income: 'Pemasukan',
                    'transfer': 'Transfer',
                  }.entries)
                    CashFlowFilterChip(
                      label: item.value,
                      selected: filter.eventKind == item.key,
                      onPressed: () {
                        ref
                            .read(activityFilterProvider.notifier)
                            .setEventKind(item.key);
                        updateSheet(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                'Kategori',
                style: Theme.of(sheetContext).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  CashFlowFilterChip(
                    label: 'Semua kategori',
                    selected: filter.categoryId == null,
                    onPressed: () {
                      ref
                          .read(activityFilterProvider.notifier)
                          .setCategoryId(null);
                      updateSheet(() {});
                    },
                  ),
                  for (final category in data.categories)
                    CashFlowFilterChip(
                      label: formatHistoricalCategoryName(category),
                      selected: filter.categoryId == category.id,
                      onPressed: () {
                        ref
                            .read(activityFilterProvider.notifier)
                            .setCategoryId(category.id);
                        updateSheet(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 24),
              CashFlowButton(
                label: 'Terapkan',
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          );
        },
      ),
    );
  }

  void _resetFilters() {
    _search.clear();
    ref.read(activityFilterProvider.notifier).reset();
  }

  String _dateChipLabel(ActivityDateFilter filter) => switch (filter) {
    ActivityDateAll() => 'Tanggal',
    ActivityDateToday() => 'Hari ini',
    ActivityDateMonth(:final period) => formatIndonesianShortMonthYear(period),
  };

  @override
  Widget build(BuildContext context) {
    ref.listen<ActivityFilterState>(activityFilterProvider, (previous, next) {
      if (_search.text != next.query) {
        _search.value = TextEditingValue(
          text: next.query,
          selection: TextSelection.collapsed(offset: next.query.length),
        );
      }
    });

    final filter = ref.watch(activityFilterProvider);
    final asyncActivity = ref.watch(activitySearchResultsProvider);
    final c = CashFlowColors.of(context);
    final offline =
        ref.watch(previewScenarioProvider) == PreviewScenario.offline;

    return MainScreenBody(
      storageKey: '/activity',
      children: [
        ScreenHeading(
          eyebrow: 'CATATAN KEUANGAN',
          title: 'Aktivitas',
          trailing: SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              tooltip: 'Ekspor rekap Excel',
              onPressed: () => showExcelExportSheet(context, ref),
              icon: Icon(Icons.download_outlined, color: c.brand, size: 22),
            ),
          ),
        ),
        const SizedBox(height: 16),
        CashFlowSearchInput(
          controller: _search,
          focusNode: _searchFocus,
          showLabel: false,
          onChanged: ref.read(activityFilterProvider.notifier).setQuery,
        ),
        const SizedBox(height: 8),
        if (offline) ...[
          const SizedBox(height: 16),
          const CashFlowOfflineBanner(),
        ],
        ...asyncActivity.when<List<Widget>>(
          skipLoadingOnRefresh: false,
          loading: () => const [
            SizedBox(height: 24),
            Center(child: CashFlowLoadingState(label: 'Memuat aktivitas…')),
          ],
          error: (error, _) => [
            const SizedBox(height: 24),
            CashFlowErrorState(
              message: userSafeFailureMessage(error),
              onRetry: () => ref.invalidate(activityHistoryProvider),
            ),
          ],
          data: (data) {
            if (data == null) return const [];
            final selectedWallet = data.walletsById[filter.walletId];
            return [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  CashFlowFilterChip(
                    label: _dateChipLabel(filter.dateFilter),
                    selected: filter.dateFilter is! ActivityDateAll,
                    dropdown: true,
                    onPressed: () => _dateFilter(data),
                  ),
                  CashFlowFilterChip(
                    label: selectedWallet == null
                        ? 'Dompet'
                        : selectedWallet.name,
                    selected: filter.walletId != null,
                    dropdown: true,
                    onPressed: () => _walletFilter(data),
                  ),
                  CashFlowFilterChip(
                    label: 'Kategori',
                    selected:
                        filter.eventKind != null || filter.categoryId != null,
                    dropdown: true,
                    onPressed: () => _categoryAndTypeFilter(data),
                  ),
                  if (filter.hasActiveFilters)
                    CashFlowFilterChip(
                      label: 'Hapus filter',
                      onPressed: _resetFilters,
                    ),
                ],
              ),
              if (!data.hasAnyLedgerActivity && !filter.hasActiveFilters) ...[
                const SizedBox(height: 16),
                const CashFlowEmptyState(
                  title: 'Belum ada transaksi',
                  message: 'Riwayat transaksi dan transfer Anda akan muncul di sini.',
                ),
              ] else if (data.groups.isEmpty) ...[
                const SizedBox(height: 16),
                CashFlowEmptyState(
                  title: 'Transaksi tidak ditemukan',
                  message: 'Coba kata kunci atau filter lain.',
                  actionLabel: 'Hapus filter',
                  onAction: _resetFilters,
                ),
              ] else
                for (final group in data.groups) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          formatIndonesianActivityDateGroupHeader(
                            group.date,
                            today: data.today,
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        formatIndonesianDayMonthUpper(
                          group.date,
                          referenceYear: data.today.year,
                        ),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: c.brand),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SurfaceGroup(
                    children: [
                      for (var i = 0; i < group.events.length; i++)
                        CanonicalActivityRow(
                          event: group.events[i],
                          walletsById: data.walletsById,
                          categoriesById: data.categoriesById,
                          divider: i < group.events.length - 1,
                          onPressed: () {
                            final event = group.events[i];
                            context.push(
                              event.eventKind == 'transfer'
                                  ? '/transfers/${event.sourceId}'
                                  : '/transactions/${event.sourceId}',
                            );
                          },
                        ),
                    ],
                  ),
                ],
            ];
          },
        ),
      ],
    );
  }
}
