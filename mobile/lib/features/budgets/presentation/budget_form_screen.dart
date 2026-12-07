import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/finance_widgets.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../categories/domain/category_models.dart';
import '../../transactions/presentation/transaction_pickers.dart';
import '../application/budget_controllers.dart';
import '../domain/budget_models.dart';
import 'budget_pickers.dart';

/// Create (`/budget/new`) or edit (`/budget/:id/edit`) monthly budget form
/// matching `2164-tambah-anggaran.png`, `2172-edit-anggaran.png`, and
/// `2196-anggaran-sudah-ada.png`.
class BudgetFormScreen extends ConsumerStatefulWidget {
  const BudgetFormScreen({super.key, this.budgetId, this.initialMonthParam});

  final String? budgetId;
  final String? initialMonthParam;

  bool get isEdit => budgetId != null;

  @override
  ConsumerState<BudgetFormScreen> createState() => _BudgetFormScreenState();
}

class _BudgetFormScreenState extends ConsumerState<BudgetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _limitController = TextEditingController();

  late MonthPeriod _period;
  late MonthPeriod _initialPeriod;
  String? _categoryId;

  BudgetRecord? _loadedRecord;
  int? _loadedRevision;
  bool _initialized = false;
  bool _submitting = false;
  bool _allowPop = false;
  bool _confirmingLeave = false;
  String? _pendingOperationId;
  String? _submitError;
  String? _categoryError;
  bool _isStaleRevision = false;

  @override
  void initState() {
    super.initState();
    final parsedParam = tryParseMonthQuery(widget.initialMonthParam);
    _period = parsedParam ?? ref.read(budgetSelectedPeriodProvider);
    _initialPeriod = _period;
    if (!widget.isEdit) {
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _limitController.dispose();
    super.dispose();
  }

  void _populateFromRecord(BudgetRecord record) {
    _loadedRecord = record;
    _loadedRevision = record.localRevision;
    _categoryId = record.categoryId;
    _period = record.period;
    _initialPeriod = record.period;
    _limitController.text = _formatEditableDigits(record.limitAmount);
    _initialized = true;
    _pendingOperationId = null;
    _submitError = null;
    _categoryError = null;
    _isStaleRevision = false;
  }

  bool get _isDirty {
    if (!_initialized) return false;
    if (!widget.isEdit) {
      return _limitController.text.trim().isNotEmpty ||
          _categoryId != null ||
          _period != _initialPeriod;
    }
    final record = _loadedRecord;
    if (record == null) return false;
    return _limitController.text.trim() !=
        _formatEditableDigits(record.limitAmount);
  }

  void _markDraftChanged() {
    setState(() {
      _pendingOperationId = null;
      _submitError = null;
      _categoryError = null;
      _isStaleRevision = false;
    });
  }

  Future<void> _leave() async {
    if (_confirmingLeave || _submitting) return;
    _confirmingLeave = true;
    FocusScope.of(context).unfocus();
    final discard = !_isDirty || await showDiscardDraftSheet(context);
    _confirmingLeave = false;
    if (discard && mounted) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/budget');
        }
      });
    }
  }

  String? _validateLimit(String? raw) {
    try {
      MoneyMath.parseIdrAmount(raw ?? '', allowZero: false);
      return null;
    } on CashFlowFailure catch (failure) {
      return failure.message;
    }
  }

  List<MonthPeriod> _buildFormPeriodOptions(MonthPeriod anchorToday) {
    final options = <MonthPeriod>{_period, anchorToday};
    var prev = anchorToday;
    for (var i = 0; i < 3; i++) {
      prev = previousMonthPeriod(prev);
      options.add(prev);
    }
    var next = anchorToday;
    for (var i = 0; i < 6; i++) {
      next = nextMonthPeriod(next);
      options.add(next);
    }
    final list = options.toList()..sort((a, b) => a.compareTo(b));
    return list;
  }

  Future<void> _pickCategory(BudgetFormOptions options) async {
    if (widget.isEdit || _submitting) return;
    final result = await showBudgetCategoryPicker(
      context: context,
      selectableCategories: options.selectableCategories,
      alreadyBudgetedCategoryIds: options.existingBudgetsByCategoryId.keys
          .toSet(),
      selectedCategoryId: _categoryId,
    );
    if (!mounted || result == null) return;
    switch (result) {
      case EntityPickerSelected(:final id):
        if (id != _categoryId) {
          setState(() {
            _categoryId = id;
            _pendingOperationId = null;
            _submitError = null;
            _categoryError = null;
          });
        }
      case EntityPickerAddNew():
        // Push category creation above the shell without discarding budget draft.
        await context.push('/categories/new?kind=expense');
    }
  }

  Future<void> _pickPeriod(MonthPeriod todayMonth) async {
    if (widget.isEdit || _submitting) return;
    final picked = await showBudgetPeriodPicker(
      context: context,
      periods: _buildFormPeriodOptions(todayMonth),
      selectedPeriod: _period,
      title: 'Periode anggaran',
    );
    if (picked != null && picked != _period && mounted) {
      setState(() {
        _period = picked;
        _pendingOperationId = null;
        _submitError = null;
        _categoryError = null;
      });
    }
  }

  Future<void> _reloadLatestRecord() async {
    final budgetId = widget.budgetId;
    if (budgetId == null || _submitting) return;
    try {
      final latest = await ref
          .read(budgetRepositoryProvider)
          .getBudget(budgetId);
      if (!mounted) return;
      if (latest == null) {
        setState(() {
          _submitError = 'Anggaran tidak lagi tersedia.';
          _isStaleRevision = false;
        });
        return;
      }
      setState(() {
        _loadedRecord = latest;
        _loadedRevision = latest.localRevision;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
      showCashFlowSnackbar(
        context,
        'Data anggaran diperbarui. Periksa nominal lalu simpan kembali.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitError = userSafeFailureMessage(error));
    }
  }

  Future<void> _submit({BudgetFormOptions? formOptions}) async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final formValid = _formKey.currentState?.validate() ?? false;
    String? catErr;
    if (!widget.isEdit) {
      if (_categoryId == null) {
        catErr = 'Pilih kategori pengeluaran untuk anggaran.';
      } else if (formOptions != null &&
          formOptions.hasBudgetForCategory(_categoryId!)) {
        catErr = 'Kategori ini sudah memiliki anggaran di bulan yang dipilih. Pilih bulan atau kategori lain.';
      }
    }

    if (!formValid || catErr != null) {
      setState(() {
        _categoryError = catErr;
        _submitError = null;
      });
      return;
    }

    final limitAmount = MoneyMath.parseIdrAmount(
      _limitController.text,
      allowZero: false,
    );
    final operationId =
        _pendingOperationId ?? ref.read(idGeneratorProvider).newUuid();
    _pendingOperationId = operationId;

    setState(() {
      _submitting = true;
      _submitError = null;
      _categoryError = null;
      _isStaleRevision = false;
    });

    try {
      final controller = ref.read(budgetMutationControllerProvider.notifier);
      if (widget.isEdit) {
        final existing = _loadedRecord;
        final revision = _loadedRevision;
        if (existing == null || revision == null) {
          throw const EntityNotFoundFailure('Anggaran tidak ditemukan.');
        }
        await controller.updateBudget(
          UpdateBudgetCommand(
            operationId: operationId,
            budgetId: existing.id,
            expectedLocalRevision: revision,
            limitAmount: limitAmount,
          ),
        );
      } else {
        await controller.createBudget(
          CreateBudgetCommand(
            operationId: operationId,
            categoryId: _categoryId!,
            period: _period,
            limitAmount: limitAmount,
          ),
        );
      }

      if (!mounted) return;
      ref.read(budgetSelectedPeriodProvider.notifier).selectPeriod(_period);
      showCashFlowSnackbar(
        context,
        widget.isEdit
            ? 'Perubahan anggaran tersimpan di perangkat.'
            : 'Anggaran tersimpan di perangkat.',
      );
      setState(() {
        _submitting = false;
        _allowPop = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/budget');
        }
      });
    } on StaleRevisionFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = failure.message;
        _isStaleRevision = true;
        // Generate a fresh operationId once revision is reloaded.
        _pendingOperationId = null;
      });
    } on ConstraintViolationFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _categoryError = failure.message;
        _submitError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = userSafeFailureMessage(error);
      });
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/budget');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final isMutating = ref.watch(budgetMutationControllerProvider);
    final todayMonth = ref
        .watch(cashFlowClockProvider)
        .todayJakarta()
        .toMonthPeriod();

    if (widget.isEdit) {
      final budgetId = widget.budgetId!;
      if (!isValidCanonicalUuid(budgetId)) {
        return Scaffold(
          appBar: CashFlowAppBar(title: 'Edit anggaran', onBack: _navigateBack),
          body: CashFlowUnavailableView(
            title: 'Anggaran tidak ditemukan',
            message: 'Anggaran ini tidak tersedia atau telah dihapus.',
            onBack: _navigateBack,
          ),
        );
      }

      final detailAsync = ref.watch(budgetDetailProvider(budgetId));
      return detailAsync.when(
        loading: () => Scaffold(
          appBar: CashFlowAppBar(title: 'Edit anggaran', onBack: _navigateBack),
          body: const Center(
            child: CashFlowLoadingState(label: 'Memuat anggaran…'),
          ),
        ),
        error: (error, _) => Scaffold(
          appBar: CashFlowAppBar(title: 'Edit anggaran', onBack: _navigateBack),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: CashFlowErrorState(
              message: userSafeFailureMessage(error),
              onRetry: () => ref.invalidate(budgetDetailProvider(budgetId)),
            ),
          ),
        ),
        data: (detail) {
          if (detail == null) {
            return Scaffold(
              appBar: CashFlowAppBar(
                title: 'Edit anggaran',
                onBack: _navigateBack,
              ),
              body: CashFlowUnavailableView(
                title: 'Anggaran tidak ditemukan',
                message: 'Anggaran ini tidak tersedia atau telah dihapus.',
                onBack: _navigateBack,
              ),
            );
          }
          if (!_initialized) {
            _populateFromRecord(detail.budget);
          }
          return _buildFormScaffold(
            context: context,
            colors: c,
            todayMonth: todayMonth,
            isBusy: _submitting || isMutating,
            selectedCategoryLabel: formatHistoricalCategoryName(
              detail.category,
            ),
            formOptions: null,
          );
        },
      );
    }

    final optionsAsync = ref.watch(budgetFormOptionsProvider(_period));
    return optionsAsync.when(
      loading: () => Scaffold(
        appBar: CashFlowAppBar(title: 'Tambah anggaran', onBack: _navigateBack),
        body: const Center(
          child: CashFlowLoadingState(label: 'Memuat kategori anggaran…'),
        ),
      ),
      error: (error, _) => Scaffold(
        appBar: CashFlowAppBar(title: 'Tambah anggaran', onBack: _navigateBack),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(budgetFormOptionsProvider(_period)),
          ),
        ),
      ),
      data: (options) {
        if (options == null) {
          return Scaffold(
            appBar: CashFlowAppBar(
              title: 'Tambah anggaran',
              onBack: _navigateBack,
            ),
            body: const SizedBox.shrink(),
          );
        }

        CategoryRecord? selectedCategory;
        if (_categoryId != null) {
          for (final item in options.selectableCategories) {
            if (item.id == _categoryId) {
              selectedCategory = item;
              break;
            }
          }
        }

        return _buildFormScaffold(
          context: context,
          colors: c,
          todayMonth: todayMonth,
          isBusy: _submitting || isMutating,
          selectedCategoryLabel: selectedCategory?.name ?? 'Pilih kategori',
          formOptions: options,
        );
      },
    );
  }

  Widget _buildFormScaffold({
    required BuildContext context,
    required CashFlowColors colors,
    required MonthPeriod todayMonth,
    required bool isBusy,
    required String selectedCategoryLabel,
    required BudgetFormOptions? formOptions,
  }) {
    final isDuplicateSelected =
        !widget.isEdit &&
        _categoryId != null &&
        formOptions != null &&
        formOptions.hasBudgetForCategory(_categoryId!);

    return PopScope(
      canPop: _allowPop || (!_isDirty && !isBusy),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _leave();
        }
      },
      child: Scaffold(
        appBar: CashFlowAppBar(
          title: widget.isEdit ? 'Edit anggaran' : 'Tambah anggaran',
          onBack: _leave,
        ),
        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.brandTint,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: CashFlowCurrencyInput(
                    label: 'Batas bulanan',
                    hint: '600.000',
                    controller: _limitController,
                    validator: _validateLimit,
                    enabled: !isBusy,
                    onChanged: (_) => _markDraftChanged(),
                  ),
                ),
                const SizedBox(height: 16),
                SurfaceGroup(
                  children: [
                    CashFlowFormOptionRow(
                      label: 'Kategori',
                      value: selectedCategoryLabel,
                      leading: Icon(
                        Icons.grid_view_outlined,
                        color: colors.brand,
                        size: 20,
                      ),
                      onPressed: widget.isEdit || isBusy || formOptions == null
                          ? null
                          : () => _pickCategory(formOptions),
                    ),
                    CashFlowFormOptionRow(
                      label: 'Periode',
                      value: formatIndonesianMonthYear(_period),
                      divider: false,
                      leading: Icon(
                        Icons.calendar_today_outlined,
                        color: colors.brand,
                        size: 20,
                      ),
                      onPressed: widget.isEdit || isBusy
                          ? null
                          : () => _pickPeriod(todayMonth),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  widget.isEdit
                      ? 'Kategori dan periode tetap terkunci saat mengubah batas anggaran.'
                      : 'Satu anggaran per kategori setiap bulan.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.mutedInk),
                ),
                if (isDuplicateSelected || _categoryError != null) ...[
                  const SizedBox(height: 16),
                  CashFlowInlineNotice(
                    isError: true,
                    message: _categoryError ?? 'Kategori ini sudah memiliki anggaran di bulan yang dipilih. Pilih bulan atau kategori lain.',
                  ),
                ],
                if (_submitError != null) ...[
                  const SizedBox(height: 16),
                  CashFlowInlineNotice(
                    isError: true,
                    message: _submitError!,
                    actionLabel: _isStaleRevision ? 'Muat ulang data' : null,
                    onAction: _isStaleRevision ? _reloadLatestRecord : null,
                  ),
                ],
                const SizedBox(height: 24),
                CashFlowButton(
                  label: 'Simpan anggaran',
                  loading: isBusy,
                  onPressed: isBusy
                      ? null
                      : () => _submit(formOptions: formOptions),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatEditableDigits(int amount) {
  final raw = amount.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final remaining = raw.length - i;
    if (i > 0 && remaining % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(raw[i]);
  }
  return buffer.toString();
}
