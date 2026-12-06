import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/category_controllers.dart';
import '../domain/category_models.dart';

class CategoryListScreen extends ConsumerStatefulWidget {
  const CategoryListScreen({super.key, this.initialKind});

  final String? initialKind;

  @override
  ConsumerState<CategoryListScreen> createState() => _CategoryListScreenState();
}

class _CategoryListScreenState extends ConsumerState<CategoryListScreen> {
  late String _selectedKind;

  @override
  void initState() {
    super.initState();
    _selectedKind = widget.initialKind == CategoryKindValues.income
        ? CategoryKindValues.income
        : CategoryKindValues.expense;
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/account');
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(categoriesByKindProvider(_selectedKind));
    final c = CashFlowColors.of(context);
    final isIncome = _selectedKind == CategoryKindValues.income;
    final sectionTitle = isIncome
        ? 'Kategori pemasukan'
        : 'Kategori pengeluaran';

    return Scaffold(
      appBar: CashFlowAppBar(title: 'Kategori', onBack: _goBack),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: _KindTabButton(
                    label: 'Pengeluaran',
                    selected: !isIncome,
                    onPressed: () => setState(
                      () => _selectedKind = CategoryKindValues.expense,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _KindTabButton(
                    label: 'Pemasukan',
                    selected: isIncome,
                    onPressed: () => setState(
                      () => _selectedKind = CategoryKindValues.income,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: asyncState.when(
              loading: () => const Center(
                child: CashFlowLoadingState(label: 'Memuat kategori…'),
              ),
              error: (error, _) => SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: CashFlowErrorState(
                  message: userSafeFailureMessage(error),
                  onRetry: () => ref.invalidate(allCategoriesProvider),
                ),
              ),
              data: (state) {
                return Column(
                  children: [
                    Expanded(
                      child: ListView(
                        key: PageStorageKey('/categories/$_selectedKind'),
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        children: [
                          if (state.isEmpty)
                            CashFlowEmptyState(
                              title: isIncome
                                  ? 'Belum ada kategori pemasukan'
                                  : 'Belum ada kategori pengeluaran',
                              message: 'Tambahkan kategori untuk mengelompokkan transaksi di perangkat.',
                              actionLabel: 'Tambah kategori',
                              onAction: () => context.push(
                                '/categories/new?kind=$_selectedKind',
                              ),
                            )
                          else ...[
                            SectionHeading(title: sectionTitle),
                            const SizedBox(height: 12),
                            if (state.activeCategories.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: c.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: c.border),
                                ),
                                child: Text(
                                  'Belum ada kategori aktif pada jenis ini.',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: c.mutedInk),
                                ),
                              )
                            else
                              for (final category
                                  in state.activeCategories) ...[
                                CategoryListItemCard(
                                  category: category,
                                  onPressed: () => context.push(
                                    '/categories/${category.id}/edit',
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                            if (state.archivedCategories.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const SectionHeading(
                                title: 'Kategori diarsipkan',
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Kategori diarsipkan tidak dapat dipilih untuk transaksi baru, tetapi riwayat lama tetap tersimpan.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.mutedInk),
                              ),
                              const SizedBox(height: 12),
                              for (final category
                                  in state.archivedCategories) ...[
                                CategoryListItemCard(
                                  category: category,
                                  onPressed: () => context.push(
                                    '/categories/${category.id}/edit',
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                            ],
                          ],
                        ],
                      ),
                    ),
                    if (!state.isEmpty)
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: CashFlowButton(
                            label: 'Tambah kategori',
                            onPressed: () => context.push(
                              '/categories/new?kind=$_selectedKind',
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _KindTabButton extends StatelessWidget {
  const _KindTabButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: selected ? c.action : c.brandTint,
          foregroundColor: selected ? c.onAction : c.brand,
          minimumSize: const Size(0, CashFlowSize.touchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

class CategoryListItemCard extends StatelessWidget {
  const CategoryListItemCard({
    super.key,
    required this.category,
    required this.onPressed,
  });

  final CategoryRecord category;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final String? subtitle = category.isSystemCategory
        ? 'Kategori sistem · Dilindungi'
        : category.isArchived
        ? 'Diarsipkan'
        : null;

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              CashFlowBadgeIcon(
                glyph: categoryIconGlyph(category.iconKey),
                colorKey: category.colorKey,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.mutedInk),
                      ),
                    ],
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
