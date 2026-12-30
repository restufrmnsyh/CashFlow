import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/quick_add.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../../categories/application/category_controllers.dart';
import '../../categories/domain/category_models.dart';
import '../../receipt_scan/domain/receipt_scan_models.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../../wallets/domain/wallet_models.dart';
import '../application/transaction_controllers.dart';
import '../domain/transaction_models.dart';
import 'transaction_pickers.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.transactionId,
    this.initialKind,
    this.origin,
    this.prefill,
  });

  final String? transactionId;
  final String? initialKind;
  final QuickAddOrigin? origin;
  final TransactionPrefillDraft? prefill;

  bool get isEdit => transactionId != null;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  late String _kind;
  late String _initialKind;
  String? _walletId;
  String? _categoryId;
  late JakartaDate _occurredOn;
  late JakartaDate _initialOccurredOn;
  late int _hour;
  late int _minute;
  late int _initialHour;
  late int _initialMinute;

  TransactionRecord? _loadedRecord;
  int? _loadedRevision;
  bool _initialized = false;
  bool _submitting = false;
  bool _awaitingConsent = false;
  bool _allowPop = false;
  bool _confirmingLeave = false;
  String? _pendingOperationId;
  String? _submitError;
  bool _isStaleRevision = false;

  @override
  void initState() {
    super.initState();
    final clock = ref.read(cashFlowClockProvider);
    final nowMs = clock.nowEpochMs();
    final today = clock.todayJakarta();
    final time = jakartaTimeOfDayFromUtcEpochMs(nowMs);

    _kind = widget.initialKind == TransactionKindValues.income
        ? TransactionKindValues.income
        : TransactionKindValues.expense;
    _initialKind = _kind;
    _occurredOn = today;
    _initialOccurredOn = today;
    _hour = time.hour;
    _minute = time.minute;
    _initialHour = time.hour;
    _initialMinute = time.minute;

    if (!widget.isEdit) {
      final prefill = widget.prefill;
      if (prefill != null) {
        if (prefill.amount != null && prefill.amount! > 0) {
          _amountController.text = _formatEditableDigits(prefill.amount!);
        }
        if (prefill.note != null && prefill.note!.trim().isNotEmpty) {
          _noteController.text = prefill.note!.trim();
        }
        if (prefill.walletId != null) {
          _walletId = prefill.walletId;
        }
        if (prefill.categoryId != null) {
          _categoryId = prefill.categoryId;
        }
        if (prefill.occurredOn != null && !prefill.occurredOn!.isAfter(today)) {
          _occurredOn = prefill.occurredOn!;
          if (prefill.hour != null && prefill.minute != null) {
            final isFutureClock =
                _occurredOn == today &&
                (prefill.hour! > time.hour ||
                    (prefill.hour! == time.hour &&
                        prefill.minute! > time.minute));
            if (!isFutureClock) {
              _hour = prefill.hour!;
              _minute = prefill.minute!;
            }
          }
        }
      }
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _populateFromRecord(TransactionRecord record) {
    final time = jakartaTimeOfDayFromUtcEpochMs(record.occurredAt);
    _loadedRecord = record;
    _loadedRevision = record.localRevision;
    _kind = record.kind;
    _initialKind = record.kind;
    _walletId = record.walletId;
    _categoryId = record.categoryId;
    _amountController.text = _formatEditableDigits(record.amount);
    _noteController.text = record.note;
    _occurredOn = record.occurredOn;
    _initialOccurredOn = record.occurredOn;
    _hour = time.hour;
    _minute = time.minute;
    _initialHour = time.hour;
    _initialMinute = time.minute;
    _initialized = true;
    _pendingOperationId = null;
    _submitError = null;
    _isStaleRevision = false;
  }

  int get _resolvedOccurredAt =>
      jakartaDateTimeToUtcEpochMs(_occurredOn, hour: _hour, minute: _minute);

  bool get _isDirty {
    if (!_initialized) return false;
    if (!widget.isEdit) {
      return _amountController.text.trim().isNotEmpty ||
          _noteController.text.isNotEmpty ||
          _walletId != null ||
          _categoryId != null ||
          _kind != _initialKind ||
          _occurredOn != _initialOccurredOn ||
          _hour != _initialHour ||
          _minute != _initialMinute;
    }
    final record = _loadedRecord;
    if (record == null) return false;
    return _amountController.text.trim() !=
            _formatEditableDigits(record.amount) ||
        _noteController.text != record.note ||
        _walletId != record.walletId ||
        _categoryId != record.categoryId ||
        _occurredOn != record.occurredOn ||
        _hour != _initialHour ||
        _minute != _initialMinute;
  }

  void _markDraftChanged() {
    setState(() {
      _pendingOperationId = null;
      _submitError = null;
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
          context.go(widget.origin?.path ?? '/home');
        }
      });
    }
  }

  Future<void> _pickKind() async {
    if (_submitting || widget.isEdit) return;
    final picked = await showCategoryKindPicker(
      context: context,
      currentKind: _kind,
    );
    if (picked != null && picked != _kind && mounted) {
      setState(() {
        _kind = picked;
        _categoryId = null;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickWallet(List<WalletWithBalance> activeWallets) async {
    if (_submitting) return;
    final result = await showTransactionWalletPicker(
      context: context,
      activeWallets: activeWallets,
      selectedWalletId: _walletId,
    );
    if (!mounted || result == null) return;
    switch (result) {
      case EntityPickerSelected(:final id):
        if (id != _walletId) {
          setState(() {
            _walletId = id;
            _pendingOperationId = null;
            _submitError = null;
            _isStaleRevision = false;
          });
        }
      case EntityPickerAddNew():
        await _openAddWallet();
    }
  }

  Future<void> _openAddWallet() async {
    if (_submitting) return;
    final created = await context.push<WalletRecord>('/wallets/new');
    if (created != null && mounted) {
      setState(() {
        _walletId = created.id;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickCategory(List<CategoryRecord> activeCategories) async {
    if (_submitting) return;
    final result = await showTransactionCategoryPicker(
      context: context,
      kind: _kind,
      activeCategories: activeCategories,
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
            _isStaleRevision = false;
          });
        }
      case EntityPickerAddNew():
        await _openAddCategory();
    }
  }

  Future<void> _openAddCategory() async {
    if (_submitting) return;
    final created = await context.push<CategoryRecord>(
      '/categories/new?kind=$_kind',
    );
    if (created != null && created.kind == _kind && mounted) {
      setState(() {
        _categoryId = created.id;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickDateTime() async {
    if (_submitting) return;
    final clock = ref.read(cashFlowClockProvider);
    final today = clock.todayJakarta();
    final nowTime = jakartaTimeOfDayFromUtcEpochMs(clock.nowEpochMs());

    var selectedDate = _occurredOn.isAfter(today) ? today : _occurredOn;
    var selectedHour = _hour;
    var selectedMinute = _minute;

    final confirmed = await showCashFlowSheet<bool>(
      context: context,
      title: 'Tanggal dan waktu',
      builder: (sheetContext) {
        final c = CashFlowColors.of(sheetContext);
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CalendarDatePicker(
                  initialDate: jakartaDateToPickerDate(selectedDate),
                  firstDate: DateTime(1970, 1, 1),
                  lastDate: jakartaDateToPickerDate(today),
                  onDateChanged: (picked) {
                    setSheetState(() {
                      selectedDate = pickerDateToJakartaDate(picked);
                      if (selectedDate == today &&
                          (selectedHour > nowTime.hour ||
                              (selectedHour == nowTime.hour &&
                                  selectedMinute > nowTime.minute))) {
                        selectedHour = nowTime.hour;
                        selectedMinute = nowTime.minute;
                      }
                    });
                  },
                ),
                const SizedBox(height: 8),
                Material(
                  color: c.canvas,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final pickedTime = await showTimePicker(
                        context: sheetContext,
                        initialTime: TimeOfDay(
                          hour: selectedHour,
                          minute: selectedMinute,
                        ),
                        helpText: 'Pilih waktu (WIB)',
                        cancelText: 'Batal',
                        confirmText: 'Pilih',
                      );
                      if (pickedTime != null) {
                        setSheetState(() {
                          selectedHour = pickedTime.hour;
                          selectedMinute = pickedTime.minute;
                        });
                      }
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              formatIndonesianShortDate(selectedDate),
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                          ),
                          Text(
                            formatIndonesianTime(selectedHour, selectedMinute),
                            style: Theme.of(sheetContext).textTheme.titleSmall
                                ?.copyWith(color: c.brand),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                CashFlowButton(
                  label: 'Gunakan tanggal',
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true && mounted) {
      setState(() {
        _occurredOn = selectedDate;
        _hour = selectedHour;
        _minute = selectedMinute;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _reloadLatestRecord() async {
    if (!widget.isEdit || _submitting) return;
    try {
      final latest = await ref
          .read(transactionRepositoryProvider)
          .getTransaction(widget.transactionId!);
      if (!mounted) return;
      if (latest == null) {
        setState(() {
          _submitError = 'Transaksi ini tidak lagi tersedia.';
          _isStaleRevision = false;
        });
        return;
      }
      setState(() {
        _populateFromRecord(latest);
      });
      showCashFlowFeedback(context, 'Data transaksi terbaru dimuat ulang.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitError = userSafeFailureMessage(error);
      });
    }
  }

  String? _validateAmount(String? raw) {
    try {
      MoneyMath.parseIdrAmount(raw ?? '', allowZero: false);
      return null;
    } on CashFlowFailure catch (failure) {
      return failure.message;
    }
  }

  String? _validateNote(String? raw) {
    final text = raw ?? '';
    if (text.length > kMaxNoteLength) {
      return 'Catatan maksimal $kMaxNoteLength karakter.';
    }
    return null;
  }

  Future<void> _submit(WalletListState walletState) async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final int amount;
    try {
      amount = MoneyMath.parseIdrAmount(
        _amountController.text,
        allowZero: false,
      );
    } on CashFlowFailure catch (failure) {
      setState(() {
        _submitError = failure.message;
        _isStaleRevision = false;
      });
      return;
    }

    final walletId = _walletId;
    if (walletId == null) {
      setState(() {
        _submitError = 'Pilih dompet terlebih dahulu.';
        _isStaleRevision = false;
      });
      return;
    }

    final categoryId = _categoryId;
    if (categoryId == null) {
      setState(() {
        _submitError = 'Pilih kategori terlebih dahulu.';
        _isStaleRevision = false;
      });
      return;
    }

    final clock = ref.read(cashFlowClockProvider);
    final occurredAt = _resolvedOccurredAt;
    if (occurredAt > clock.nowEpochMs() ||
        _occurredOn.isAfter(clock.todayJakarta())) {
      setState(() {
        _submitError = 'Tanggal transaksi tidak boleh berada di masa depan.';
        _isStaleRevision = false;
      });
      return;
    }

    final allWallets = [
      ...walletState.activeWallets,
      ...walletState.archivedWallets,
    ];
    final selectedWalletItem = allWallets
        .where((item) => item.wallet.id == walletId)
        .firstOrNull;
    if (selectedWalletItem != null &&
        _occurredOn.isBefore(selectedWalletItem.wallet.openedOn)) {
      setState(() {
        _submitError =
            'Tanggal transaksi tidak boleh mendahului tanggal pembukaan dompet '
            '(${formatIndonesianShortDate(selectedWalletItem.wallet.openedOn)}).';
        _isStaleRevision = false;
      });
      return;
    }

    final note = _noteController.text;
    final opId = _pendingOperationId ??= ref
        .read(idGeneratorProvider)
        .newUuid();

    await _executeSave(
      operationId: opId,
      walletId: walletId,
      categoryId: categoryId,
      amount: amount,
      occurredAt: occurredAt,
      occurredOn: _occurredOn,
      note: note,
    );
  }

  Future<void> _executeSave({
    required String operationId,
    required String walletId,
    required String categoryId,
    required int amount,
    required int occurredAt,
    required JakartaDate occurredOn,
    required String note,
  }) async {
    setState(() {
      _submitting = true;
      _submitError = null;
      _isStaleRevision = false;
    });

    final database = ref.read(ownerDatabaseProvider);
    final loaded = _loadedRecord;
    final expectedRevision = _loadedRevision;
    final kind = _kind;
    try {
      final saved = await saveWithNegativeBalanceConsent<TransactionRecord>(
        context: context,
        onAwaitingConsent: (value) => setState(() => _awaitingConsent = value),
        isOwnerActive: () =>
            database != null &&
            !database.isClosed &&
            identical(database, ref.read(ownerDatabaseProvider)),
        message: widget.isEdit
            ? 'Perubahan transaksi ini membuat saldo dompet negatif.'
            : 'Nominal transaksi melebihi saldo tersedia.',
        submit: (consent) {
          final controller = ref.read(
            transactionMutationControllerProvider.notifier,
          );
          if (!widget.isEdit) {
            return controller.createTransaction(
              operationId: operationId,
              walletId: walletId,
              categoryId: categoryId,
              kind: kind,
              amount: amount,
              occurredAt: occurredAt,
              occurredOn: occurredOn,
              note: note,
              negativeBalanceConsent: consent,
            );
          }
          if (loaded == null || expectedRevision == null) {
            throw const EntityNotFoundFailure();
          }
          return controller.updateTransaction(
            operationId: operationId,
            transactionId: loaded.id,
            expectedLocalRevision: expectedRevision,
            walletId: walletId,
            categoryId: categoryId,
            kind: kind,
            amount: amount,
            occurredAt: occurredAt,
            occurredOn: occurredOn,
            note: note,
            negativeBalanceConsent: consent,
          );
        },
      );
      if (!mounted) return;
      if (saved == null) {
        setState(() => _submitting = false);
        return;
      }
      _onSaved(saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = userSafeFailureMessage(error);
        _isStaleRevision = error is StaleRevisionFailure;
      });
    }
  }

  void _onSaved(TransactionRecord saved) {
    _pendingOperationId = null;
    setState(() {
      _submitting = false;
      _allowPop = true;
    });
    showCashFlowFeedback(
      context,
      widget.isEdit
          ? 'Perubahan transaksi tersimpan di perangkat.'
          : 'Transaksi tersimpan di perangkat.',
    );
    if (widget.isEdit) {
      if (context.canPop()) {
        context.pop(saved);
      } else {
        context.go('/transactions/${saved.id}');
      }
    } else {
      context.pushReplacement('/transactions/${saved.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEdit) {
      final asyncRecord = ref.watch(
        transactionRecordProvider(widget.transactionId!),
      );
      if (!_initialized) {
        return asyncRecord.when(
          loading: () => Scaffold(
            appBar: CashFlowAppBar(title: 'Edit transaksi', onBack: _leave),
            body: const Center(
              child: CashFlowLoadingState(label: 'Memuat transaksi…'),
            ),
          ),
          error: (error, _) => Scaffold(
            appBar: CashFlowAppBar(title: 'Edit transaksi', onBack: _leave),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: CashFlowErrorState(
                message: userSafeFailureMessage(error),
                onRetry: () => ref.invalidate(
                  transactionRecordProvider(widget.transactionId!),
                ),
              ),
            ),
          ),
          data: (record) {
            if (record == null) {
              return Scaffold(
                appBar: CashFlowAppBar(title: 'Edit transaksi', onBack: _leave),
                body: CashFlowUnavailableView(
                  title: 'Transaksi tidak ditemukan',
                  message: 'Data transaksi ini tidak tersedia.',
                  onBack: _leave,
                ),
              );
            }
            _populateFromRecord(record);
            return _buildFormScaffold(context);
          },
        );
      }
    }
    return _buildFormScaffold(context);
  }

  Widget _buildFormScaffold(BuildContext context) {
    // Keep mutation controller mounted throughout async confirmation flows.
    ref.watch(transactionMutationControllerProvider);

    final c = CashFlowColors.of(context);
    final walletAsync = ref.watch(walletListProvider);
    final selectableCategoriesAsync = ref.watch(
      selectableTransactionCategoriesProvider(_kind),
    );
    final allCategories =
        ref.watch(allCategoriesProvider).asData?.value ?? const [];

    final walletState =
        walletAsync.asData?.value ?? const WalletListState.empty();
    final activeWallets = walletState.activeWallets;
    final allWallets = [...activeWallets, ...walletState.archivedWallets];
    final activeCategories =
        selectableCategoriesAsync.asData?.value ?? const <CategoryRecord>[];

    final selectedWallet = _walletId == null
        ? null
        : allWallets.where((w) => w.wallet.id == _walletId).firstOrNull;
    final selectedCategory = _categoryId == null
        ? null
        : allCategories.where((cat) => cat.id == _categoryId).firstOrNull;

    final walletLabel = selectedWallet == null
        ? 'Pilih dompet'
        : selectedWallet.wallet.isArchived
        ? '${selectedWallet.wallet.name} (Diarsipkan)'
        : selectedWallet.wallet.name;
    final categoryLabel = selectedCategory == null
        ? 'Pilih kategori'
        : selectedCategory.isArchived
        ? '${selectedCategory.name} (Diarsipkan)'
        : selectedCategory.name;

    final isIncome = _kind == TransactionKindValues.income;
    final amountCardBg = widget.isEdit
        ? c.brandTint
        : isIncome
        ? c.incomeTint
        : c.expenseTint;

    final walletsLoadedEmpty =
        walletAsync.hasValue && activeWallets.isEmpty && selectedWallet == null;
    final categoriesLoadedEmpty =
        selectableCategoriesAsync.hasValue &&
        activeCategories.isEmpty &&
        selectedCategory == null;

    return PopScope(
      canPop: (!_isDirty && !_submitting) || _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: CashFlowAppBar(
          title: widget.isEdit
              ? 'Edit transaksi'
              : isIncome
              ? 'Tambah pemasukan'
              : 'Tambah pengeluaran',
          onBack: _leave,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('transaction-form-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: amountCardBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: CashFlowCurrencyInput(
                      label: 'Nominal transaksi',
                      controller: _amountController,
                      validator: _validateAmount,
                      enabled: !_submitting,
                      onChanged: (_) => _markDraftChanged(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (walletsLoadedEmpty) ...[
                    CashFlowInlineNotice(
                      message: 'Belum ada dompet aktif. Tambahkan dompet agar transaksi dapat disimpan.',
                      actionLabel: 'Tambah dompet',
                      onAction: _openAddWallet,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (categoriesLoadedEmpty) ...[
                    CashFlowInlineNotice(
                      message: isIncome
                          ? 'Belum ada kategori pemasukan aktif. Tambahkan kategori agar transaksi dapat disimpan.'
                          : 'Belum ada kategori pengeluaran aktif. Tambahkan kategori agar transaksi dapat disimpan.',
                      actionLabel: 'Tambah kategori',
                      onAction: _openAddCategory,
                    ),
                    const SizedBox(height: 12),
                  ],
                  SurfaceGroup(
                    children: [
                      CashFlowFormOptionRow(
                        label: 'Jenis transaksi',
                        value: categoryKindLabel(_kind),
                        onPressed: (_submitting || widget.isEdit)
                            ? null
                            : _pickKind,
                      ),
                      CashFlowFormOptionRow(
                        label: 'Dompet',
                        value: walletLabel,
                        leading: CashFlowIcon(
                          CashFlowGlyph.wallet,
                          color: c.brand,
                          size: 20,
                        ),
                        onPressed: _submitting
                            ? null
                            : () => _pickWallet(activeWallets),
                      ),
                      CashFlowFormOptionRow(
                        label: 'Kategori',
                        value: categoryLabel,
                        leading: Icon(
                          Icons.grid_view_outlined,
                          color: c.brand,
                          size: 20,
                        ),
                        onPressed: _submitting
                            ? null
                            : () => _pickCategory(activeCategories),
                      ),
                      CashFlowFormOptionRow(
                        label: 'Tanggal & waktu',
                        value: formatIndonesianDateTime(_resolvedOccurredAt),
                        leading: Icon(
                          Icons.calendar_today_outlined,
                          color: c.brand,
                          size: 20,
                        ),
                        divider: false,
                        onPressed: _submitting ? null : _pickDateTime,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  CashFlowTextInput(
                    label: 'Catatan (opsional)',
                    hint: 'Tambahkan catatan',
                    controller: _noteController,
                    validator: _validateNote,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _markDraftChanged(),
                  ),
                  if (_submitError != null) ...[
                    const SizedBox(height: 20),
                    CashFlowInlineNotice(
                      message: _submitError!,
                      isError: true,
                      actionLabel: _isStaleRevision ? 'Muat ulang data' : null,
                      onAction: _isStaleRevision ? _reloadLatestRecord : null,
                    ),
                  ],
                  const SizedBox(height: 28),
                  CashFlowButton(
                    label: 'Simpan transaksi',
                    loading: _submitting && !_awaitingConsent,
                    onPressed: () => _submit(walletState),
                  ),
                  const SizedBox(height: 8),
                  CashFlowButton(
                    label: 'Batal',
                    kind: CashFlowButtonKind.text,
                    onPressed: _submitting ? null : _leave,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatEditableDigits(int amount) {
  final digits = amount.abs().toString();
  return digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
}
