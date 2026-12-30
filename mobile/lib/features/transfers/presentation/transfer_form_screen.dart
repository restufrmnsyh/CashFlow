import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../core/utils/rupiah.dart';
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
import '../../receipt_scan/domain/receipt_scan_models.dart';
import '../../transactions/presentation/transaction_pickers.dart';
import '../../wallets/application/wallet_controllers.dart';
import '../../wallets/domain/wallet_models.dart';
import '../application/transfer_controllers.dart';
import '../domain/transfer_models.dart';

class TransferFormScreen extends ConsumerStatefulWidget {
  const TransferFormScreen({super.key, this.origin, this.prefill});

  final QuickAddOrigin? origin;
  final TransferPrefillDraft? prefill;

  @override
  ConsumerState<TransferFormScreen> createState() => _TransferFormScreenState();
}

class _TransferFormScreenState extends ConsumerState<TransferFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _feeController = TextEditingController();
  final _noteController = TextEditingController();

  String? _sourceWalletId;
  String? _destinationWalletId;
  late JakartaDate _occurredOn;
  late JakartaDate _initialOccurredOn;
  late int _hour;
  late int _minute;
  late int _initialHour;
  late int _initialMinute;

  bool _allowPop = false;
  bool _confirmingLeave = false;
  String? _pendingOperationId;
  String? _pendingFeeProvisionOperationId;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final clock = ref.read(cashFlowClockProvider);
    final nowMs = clock.nowEpochMs();
    final today = clock.todayJakarta();
    final time = jakartaTimeOfDayFromUtcEpochMs(nowMs);
    _occurredOn = today;
    _initialOccurredOn = today;
    _hour = time.hour;
    _minute = time.minute;
    _initialHour = time.hour;
    _initialMinute = time.minute;

    final prefill = widget.prefill;
    if (prefill != null) {
      if (prefill.amount != null && prefill.amount! > 0) {
        _amountController.text = rupiah(prefill.amount!).replaceFirst('Rp', '');
      }
      if (prefill.fee != null && prefill.fee! > 0) {
        _feeController.text = rupiah(prefill.fee!).replaceFirst('Rp', '');
      }
      if (prefill.note != null && prefill.note!.trim().isNotEmpty) {
        _noteController.text = prefill.note!.trim();
      }
      if (prefill.sourceWalletId != null) {
        _sourceWalletId = prefill.sourceWalletId;
      }
      if (prefill.destinationWalletId != null &&
          prefill.destinationWalletId != prefill.sourceWalletId) {
        _destinationWalletId = prefill.destinationWalletId;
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
  }

  @override
  void dispose() {
    _amountController.dispose();
    _feeController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _resolvedOccurredAt =>
      jakartaDateTimeToUtcEpochMs(_occurredOn, hour: _hour, minute: _minute);

  bool get _isDirty =>
      _amountController.text.trim().isNotEmpty ||
      _feeController.text.trim().isNotEmpty ||
      _noteController.text.isNotEmpty ||
      _sourceWalletId != null ||
      _destinationWalletId != null ||
      _occurredOn != _initialOccurredOn ||
      _hour != _initialHour ||
      _minute != _initialMinute;

  void _markDraftChanged() {
    setState(() {
      _pendingOperationId = null;
      _pendingFeeProvisionOperationId = null;
      _validationError = null;
    });
  }

  Future<void> _leave() async {
    if (_confirmingLeave) return;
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

  Future<void> _pickWallet({
    required bool isDestination,
    required List<WalletWithBalance> activeWallets,
  }) async {
    final result = await showTransactionWalletPicker(
      context: context,
      activeWallets: activeWallets,
      selectedWalletId: isDestination ? _destinationWalletId : _sourceWalletId,
    );
    if (!mounted || result == null) return;
    switch (result) {
      case EntityPickerSelected(:final id):
        final otherId = isDestination ? _sourceWalletId : _destinationWalletId;
        if (otherId != null && id == otherId) {
          setState(() {
            _validationError = 'Dompet asal dan tujuan tidak boleh sama.';
          });
          return;
        }
        setState(() {
          if (isDestination) {
            _destinationWalletId = id;
          } else {
            _sourceWalletId = id;
          }
          _pendingOperationId = null;
          _pendingFeeProvisionOperationId = null;
          _validationError = null;
        });
      case EntityPickerAddNew():
        await _openAddWallet(preferDestination: isDestination);
    }
  }

  Future<void> _openAddWallet({bool preferDestination = false}) async {
    final created = await context.push<WalletRecord>('/wallets/new');
    if (created != null && mounted) {
      setState(() {
        if (preferDestination && _sourceWalletId != created.id) {
          _destinationWalletId = created.id;
        } else if (_sourceWalletId == null) {
          _sourceWalletId = created.id;
        } else if (_destinationWalletId == null &&
            _sourceWalletId != created.id) {
          _destinationWalletId = created.id;
        }
        _pendingOperationId = null;
        _pendingFeeProvisionOperationId = null;
        _validationError = null;
      });
    }
  }

  void _swapWallets() {
    if (_sourceWalletId == null && _destinationWalletId == null) return;
    setState(() {
      final prevSource = _sourceWalletId;
      _sourceWalletId = _destinationWalletId;
      _destinationWalletId = prevSource;
      _pendingOperationId = null;
      _pendingFeeProvisionOperationId = null;
      _validationError = null;
    });
  }

  Future<void> _pickDateTime() async {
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
        _pendingFeeProvisionOperationId = null;
        _validationError = null;
      });
    }
  }

  String? _validatePrincipal(String? raw) {
    try {
      MoneyMath.parseIdrAmount(raw ?? '', allowZero: false);
      return null;
    } on CashFlowFailure catch (failure) {
      return failure.message;
    }
  }

  String? _validateFee(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return null;
    try {
      MoneyMath.parseIdrAmount(trimmed, allowZero: true, emptyAsZero: true);
      return null;
    } on CashFlowFailure catch (failure) {
      return failure.message;
    }
  }

  String? _validateNote(String? raw) {
    if ((raw ?? '').length > kMaxNoteLength) {
      return 'Catatan maksimal $kMaxNoteLength karakter.';
    }
    return null;
  }

  Future<void> _continueToReview(List<WalletWithBalance> activeWallets) async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final int principal;
    final int feeAmount;
    try {
      principal = MoneyMath.parseIdrAmount(
        _amountController.text,
        allowZero: false,
      );
      feeAmount = MoneyMath.parseIdrAmount(
        _feeController.text,
        allowZero: true,
        emptyAsZero: true,
      );
      // Verify checked integer sum (principal + fee) within aggregate bounds.
      MoneyMath.checkedAdd(principal, feeAmount);
    } on CashFlowFailure catch (failure) {
      setState(() => _validationError = failure.message);
      return;
    }

    final sourceId = _sourceWalletId;
    if (sourceId == null) {
      setState(() => _validationError = 'Pilih dompet asal terlebih dahulu.');
      return;
    }
    final destId = _destinationWalletId;
    if (destId == null) {
      setState(() => _validationError = 'Pilih dompet tujuan terlebih dahulu.');
      return;
    }
    if (sourceId == destId) {
      setState(
        () => _validationError = 'Dompet asal dan tujuan tidak boleh sama.',
      );
      return;
    }

    final sourceWallet = activeWallets
        .where((w) => w.wallet.id == sourceId)
        .firstOrNull;
    final destWallet = activeWallets
        .where((w) => w.wallet.id == destId)
        .firstOrNull;
    if (sourceWallet == null || destWallet == null) {
      setState(
        () => _validationError = 'Dompet yang dipilih sudah tidak aktif. Pilih dompet aktif lainnya.',
      );
      return;
    }

    final clock = ref.read(cashFlowClockProvider);
    final occurredAt = _resolvedOccurredAt;
    if (occurredAt > clock.nowEpochMs() ||
        _occurredOn.isAfter(clock.todayJakarta())) {
      setState(
        () => _validationError =
            'Tanggal transfer tidak boleh berada di masa depan.',
      );
      return;
    }
    if (_occurredOn.isBefore(sourceWallet.wallet.openedOn) ||
        _occurredOn.isBefore(destWallet.wallet.openedOn)) {
      setState(
        () => _validationError =
            'Tanggal transfer tidak boleh mendahului tanggal pembukaan dompet.',
      );
      return;
    }

    final ids = ref.read(idGeneratorProvider);
    final opId = _pendingOperationId ??= ids.newUuid();
    final feeOpId = _pendingFeeProvisionOperationId ??= ids.newUuid();

    final draft = TransferDraft(
      operationId: opId,
      feeCategoryProvisionOperationId: feeOpId,
      sourceWalletId: sourceId,
      destinationWalletId: destId,
      amount: principal,
      feeAmount: feeAmount,
      occurredAt: occurredAt,
      occurredOn: _occurredOn,
      note: _noteController.text,
      origin: widget.origin,
    );

    final created = await context.push<TransferRecord>(
      '/transfers/review',
      extra: draft,
    );
    if (created != null && mounted) {
      _pendingOperationId = null;
      _pendingFeeProvisionOperationId = null;
      setState(() => _allowPop = true);
      showCashFlowFeedback(context, 'Transfer tersimpan di perangkat.');
      context.pushReplacement('/transfers/${created.id}', extra: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final walletAsync = ref.watch(walletListProvider);
    final activeWallets =
        walletAsync.asData?.value.activeWallets ?? const <WalletWithBalance>[];

    final sourceWallet = _sourceWalletId == null
        ? null
        : activeWallets
              .where((w) => w.wallet.id == _sourceWalletId)
              .firstOrNull;
    final destWallet = _destinationWalletId == null
        ? null
        : activeWallets
              .where((w) => w.wallet.id == _destinationWalletId)
              .firstOrNull;

    final insufficientWallets =
        walletAsync.hasValue && activeWallets.length < 2;

    return PopScope(
      canPop: !_isDirty || _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: CashFlowAppBar(title: 'Transfer antardompet', onBack: _leave),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('transfer-form-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.brandTint,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: CashFlowCurrencyInput(
                      label: 'Nominal transfer',
                      controller: _amountController,
                      validator: _validatePrincipal,
                      onChanged: (_) => _markDraftChanged(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (insufficientWallets) ...[
                    CashFlowInlineNotice(
                      message: activeWallets.isEmpty
                          ? 'Belum ada dompet aktif. Tambahkan minimal dua dompet aktif untuk melakukan transfer.'
                          : 'Dibutuhkan minimal dua dompet aktif untuk transfer. Tambahkan satu dompet lagi tanpa kehilangan isian formulir.',
                      actionLabel: 'Tambah dompet',
                      onAction: () => _openAddWallet(
                        preferDestination: _sourceWalletId != null,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  SurfaceGroup(
                    children: [
                      CashFlowFormOptionRow(
                        label: 'Dari dompet',
                        value: sourceWallet?.wallet.name ?? 'Pilih dompet',
                        leading: CashFlowIcon(
                          CashFlowGlyph.wallet,
                          color: c.brand,
                          size: 20,
                        ),
                        onPressed: () => _pickWallet(
                          isDestination: false,
                          activeWallets: activeWallets,
                        ),
                      ),
                      CashFlowFormOptionRow(
                        label: 'Ke dompet',
                        value: destWallet?.wallet.name ?? 'Pilih dompet',
                        leading: CashFlowIcon(
                          CashFlowGlyph.wallet,
                          color: c.brand,
                          size: 20,
                        ),
                        divider: false,
                        onPressed: () => _pickWallet(
                          isDestination: true,
                          activeWallets: activeWallets,
                        ),
                      ),
                    ],
                  ),
                  if (_sourceWalletId != null ||
                      _destinationWalletId != null) ...[
                    const SizedBox(height: 8),
                    CashFlowButton(
                      label: 'Tukar dompet asal dan tujuan',
                      kind: CashFlowButtonKind.text,
                      onPressed: _swapWallets,
                    ),
                  ],
                  const SizedBox(height: 16),
                  CashFlowCurrencyInput(
                    label: 'Biaya administrasi (opsional)',
                    hint: '0',
                    controller: _feeController,
                    validator: _validateFee,
                    onChanged: (_) => _markDraftChanged(),
                  ),
                  const SizedBox(height: 16),
                  SurfaceGroup(
                    children: [
                      CashFlowFormOptionRow(
                        label: 'Tanggal & waktu',
                        value: formatIndonesianDateTime(_resolvedOccurredAt),
                        leading: Icon(
                          Icons.calendar_today_outlined,
                          color: c.brand,
                          size: 20,
                        ),
                        divider: false,
                        onPressed: _pickDateTime,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  CashFlowTextInput(
                    label: 'Catatan (opsional)',
                    hint: 'Tambahkan catatan',
                    controller: _noteController,
                    validator: _validateNote,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _markDraftChanged(),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Hanya biaya administrasi yang dihitung sebagai pengeluaran.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.mutedInk),
                  ),
                  if (_validationError != null) ...[
                    const SizedBox(height: 16),
                    CashFlowInlineNotice(
                      message: _validationError!,
                      isError: true,
                    ),
                  ],
                  const SizedBox(height: 28),
                  CashFlowButton(
                    label: 'Lanjutkan',
                    onPressed: () => _continueToReview(activeWallets),
                  ),
                  const SizedBox(height: 8),
                  CashFlowButton(
                    label: 'Batal',
                    kind: CashFlowButtonKind.text,
                    onPressed: _leave,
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
