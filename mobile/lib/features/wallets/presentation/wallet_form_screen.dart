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
import '../../../core/utils/rupiah.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/wallet_controllers.dart';
import '../domain/wallet_models.dart';

class WalletFormScreen extends ConsumerStatefulWidget {
  const WalletFormScreen({super.key, this.walletId});

  final String? walletId;

  bool get isEdit => walletId != null;

  @override
  ConsumerState<WalletFormScreen> createState() => _WalletFormScreenState();
}

class _WalletFormScreenState extends ConsumerState<WalletFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _balanceController = TextEditingController();

  late String _type;
  late String _iconKey;
  late String _colorKey;
  late JakartaDate _openedOn;
  late JakartaDate _initialOpenedOn;

  WalletRecord? _loadedRecord;
  int? _loadedRevision;
  bool _initialized = false;
  bool _iconCustomized = false;
  bool _submitting = false;
  bool _allowPop = false;
  bool _confirmingLeave = false;
  String? _pendingOperationId;
  String? _submitError;
  bool _isStaleRevision = false;

  @override
  void initState() {
    super.initState();
    final today = ref.read(cashFlowClockProvider).todayJakarta();
    _type = WalletTypeValues.cash;
    _iconKey = WalletIconKeyValues.wallet;
    _colorKey = ColorKeyValues.indigo;
    _openedOn = today;
    _initialOpenedOn = today;
    if (!widget.isEdit) {
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  void _populateFromRecord(WalletRecord record) {
    _loadedRecord = record;
    _loadedRevision = record.localRevision;
    _nameController.text = record.name;
    _balanceController.text = _formatEditableDigits(record.initialBalance);
    _type = record.type;
    _iconKey = record.iconKey;
    _colorKey = record.colorKey;
    _openedOn = record.openedOn;
    _initialOpenedOn = record.openedOn;
    _iconCustomized = true;
    _initialized = true;
    _pendingOperationId = null;
    _submitError = null;
    _isStaleRevision = false;
  }

  bool get _isDirty {
    if (!_initialized) return false;
    if (!widget.isEdit) {
      return _nameController.text.trim().isNotEmpty ||
          _balanceController.text.trim().isNotEmpty ||
          _type != WalletTypeValues.cash ||
          _iconKey != WalletIconKeyValues.wallet ||
          _colorKey != ColorKeyValues.indigo ||
          _openedOn != _initialOpenedOn;
    }
    final record = _loadedRecord;
    if (record == null) return false;
    return _nameController.text.trim() != record.name ||
        _balanceController.text.trim() !=
            _formatEditableDigits(record.initialBalance) ||
        _type != record.type ||
        _iconKey != record.iconKey ||
        _colorKey != record.colorKey ||
        _openedOn != record.openedOn;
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
          context.go('/wallets');
        }
      });
    }
  }

  Future<void> _pickType() async {
    if (_submitting) return;
    final picked = await showWalletTypePicker(
      context: context,
      currentType: _type,
    );
    if (picked != null && picked != _type && mounted) {
      setState(() {
        _type = picked;
        if (!widget.isEdit && !_iconCustomized) {
          _iconKey = defaultWalletIconKeyForType(picked);
        }
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickIcon() async {
    if (_submitting) return;
    final picked = await showWalletIconPicker(
      context: context,
      currentIconKey: _iconKey,
      colorKey: _colorKey,
    );
    if (picked != null && picked != _iconKey && mounted) {
      setState(() {
        _iconKey = picked;
        _iconCustomized = true;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickColor() async {
    if (_submitting) return;
    final picked = await showColorKeyPicker(
      context: context,
      currentColorKey: _colorKey,
    );
    if (picked != null && picked != _colorKey && mounted) {
      setState(() {
        _colorKey = picked;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickOpenedOn() async {
    if (_submitting) return;
    final today = ref.read(cashFlowClockProvider).todayJakarta();
    final lastDate = jakartaDateToPickerDate(today);
    final initial = _openedOn.isAfter(today)
        ? lastDate
        : jakartaDateToPickerDate(_openedOn);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1970, 1, 1),
      lastDate: lastDate,
      helpText: 'Pilih tanggal buka dompet',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked != null && mounted) {
      final chosen = pickerDateToJakartaDate(picked);
      if (chosen != _openedOn) {
        setState(() {
          _openedOn = chosen;
          _pendingOperationId = null;
          _submitError = null;
          _isStaleRevision = false;
        });
      }
    }
  }

  Future<void> _reloadLatestRecord() async {
    if (!widget.isEdit || _submitting) return;
    try {
      final latest = await ref
          .read(walletRepositoryProvider)
          .getWallet(widget.walletId!);
      if (!mounted) return;
      if (latest == null) {
        setState(() {
          _submitError = 'Dompet ini tidak lagi tersedia.';
          _isStaleRevision = false;
        });
        return;
      }
      setState(() {
        _populateFromRecord(latest);
      });
      showCashFlowSnackbar(context, 'Data dompet terbaru dimuat ulang.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitError = userSafeFailureMessage(error);
      });
    }
  }

  String? _validateName(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Nama dompet wajib diisi.';
    }
    if (trimmed.length > kMaxNameLength) {
      return 'Nama dompet maksimal $kMaxNameLength karakter.';
    }
    return null;
  }

  String? _validateOpeningBalance(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return null;
    try {
      MoneyMath.parseIdrAmount(trimmed, allowZero: true, emptyAsZero: true);
      return null;
    } on CashFlowFailure catch (failure) {
      return failure.message;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final int openingBalance;
    try {
      openingBalance = MoneyMath.parseIdrAmount(
        _balanceController.text,
        allowZero: true,
        emptyAsZero: true,
      );
    } on CashFlowFailure catch (failure) {
      setState(() {
        _submitError = failure.message;
        _isStaleRevision = false;
      });
      return;
    }

    final today = ref.read(cashFlowClockProvider).todayJakarta();
    if (_openedOn.isAfter(today)) {
      setState(() {
        _submitError = 'Tanggal pembukaan dompet tidak boleh di masa depan.';
        _isStaleRevision = false;
      });
      return;
    }

    final name = _nameController.text.trim();
    final opId = _pendingOperationId ??= ref
        .read(idGeneratorProvider)
        .newUuid();

    if (!widget.isEdit) {
      setState(() {
        _submitting = true;
        _submitError = null;
        _isStaleRevision = false;
      });
      try {
        final created = await ref
            .read(walletMutationControllerProvider.notifier)
            .createWallet(
              operationId: opId,
              name: name,
              type: _type,
              initialBalance: openingBalance,
              openedOn: _openedOn,
              iconKey: _iconKey,
              colorKey: _colorKey,
            );
        if (!mounted) return;
        _pendingOperationId = null;
        setState(() {
          _submitting = false;
          _allowPop = true;
        });
        showCashFlowSnackbar(context, 'Dompet tersimpan di perangkat.');
        if (context.canPop()) {
          context.pop(created);
        } else {
          context.go('/wallets');
        }
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _submitError = userSafeFailureMessage(error);
          _isStaleRevision = error is StaleRevisionFailure;
        });
      }
      return;
    }

    final loaded = _loadedRecord;
    final expectedRevision = _loadedRevision;
    if (loaded == null || expectedRevision == null) return;

    final balanceChanged = openingBalance != loaded.initialBalance;
    if (balanceChanged) {
      final confirmedCorrection = await showCashFlowConfirmation(
        context: context,
        title: 'Ubah saldo awal?',
        message:
            'Mengubah saldo awal dari ${rupiah(loaded.initialBalance)} menjadi '
            '${rupiah(openingBalance)} adalah koreksi finansial dan akan '
            'memengaruhi saldo dompet saat ini.',
        confirmLabel: 'Lanjutkan koreksi',
      );
      if (!confirmedCorrection || !mounted) return;
    }

    setState(() {
      _submitting = true;
      _submitError = null;
      _isStaleRevision = false;
    });

    try {
      final updated = await ref
          .read(walletMutationControllerProvider.notifier)
          .updateWallet(
            operationId: opId,
            walletId: loaded.id,
            expectedLocalRevision: expectedRevision,
            name: name,
            type: _type,
            initialBalance: openingBalance,
            openedOn: _openedOn,
            iconKey: _iconKey,
            colorKey: _colorKey,
            initialBalanceChangeConfirmed: balanceChanged,
            negativeBalanceConfirmed: false,
          );
      if (!mounted) return;
      _onEditSaved(updated);
    } on NegativeBalanceConfirmationRequiredFailure catch (failure) {
      if (!mounted) return;
      setState(() => _submitting = false);
      final confirmedNegative = await showCashFlowConfirmation(
        context: context,
        title: 'Saldo akan menjadi negatif',
        message:
            'Perubahan saldo awal ini membuat saldo dompet menjadi '
            '${rupiah(failure.projectedBalance)}. Tetap simpan perubahan?',
        confirmLabel: 'Tetap simpan',
      );
      if (!confirmedNegative || !mounted) return;

      setState(() {
        _submitting = true;
        _submitError = null;
        _isStaleRevision = false;
      });
      try {
        final updated = await ref
            .read(walletMutationControllerProvider.notifier)
            .updateWallet(
              operationId: opId,
              walletId: loaded.id,
              expectedLocalRevision: expectedRevision,
              name: name,
              type: _type,
              initialBalance: openingBalance,
              openedOn: _openedOn,
              iconKey: _iconKey,
              colorKey: _colorKey,
              initialBalanceChangeConfirmed: balanceChanged,
              negativeBalanceConfirmed: true,
            );
        if (!mounted) return;
        _onEditSaved(updated);
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _submitError = userSafeFailureMessage(error);
          _isStaleRevision = error is StaleRevisionFailure;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = userSafeFailureMessage(error);
        _isStaleRevision = error is StaleRevisionFailure;
      });
    }
  }

  void _onEditSaved(WalletRecord updated) {
    _pendingOperationId = null;
    setState(() {
      _submitting = false;
      _allowPop = true;
    });
    showCashFlowSnackbar(context, 'Perubahan dompet tersimpan di perangkat.');
    if (context.canPop()) {
      context.pop(updated);
    } else {
      context.go('/wallets/${updated.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEdit) {
      final asyncRecord = ref.watch(walletRecordProvider(widget.walletId!));
      if (!_initialized) {
        return asyncRecord.when(
          loading: () => Scaffold(
            appBar: CashFlowAppBar(title: 'Edit dompet', onBack: _leave),
            body: const Center(
              child: CashFlowLoadingState(label: 'Memuat dompet…'),
            ),
          ),
          error: (error, _) => Scaffold(
            appBar: CashFlowAppBar(title: 'Edit dompet', onBack: _leave),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: CashFlowErrorState(
                message: userSafeFailureMessage(error),
                onRetry: () =>
                    ref.invalidate(walletRecordProvider(widget.walletId!)),
              ),
            ),
          ),
          data: (record) {
            if (record == null) {
              return Scaffold(
                appBar: CashFlowAppBar(title: 'Edit dompet', onBack: _leave),
                body: CashFlowUnavailableView(
                  title: 'Dompet tidak ditemukan',
                  message: 'Data dompet ini tidak tersedia.',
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
    ref.watch(walletMutationControllerProvider);
    final c = CashFlowColors.of(context);
    return PopScope(
      canPop: (!_isDirty && !_submitting) || _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: CashFlowAppBar(
          title: widget.isEdit ? 'Edit dompet' : 'Tambah dompet',
          onBack: _leave,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('wallet-form-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_loadedRecord?.isArchived == true) ...[
                    const CashFlowInlineNotice(
                      message: 'Dompet ini sudah diarsipkan dan tidak muncul pada pilihan transaksi baru.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  CashFlowTextInput(
                    label: 'Nama dompet',
                    hint: 'Dompet harian',
                    controller: _nameController,
                    validator: _validateName,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _markDraftChanged(),
                  ),
                  const SizedBox(height: 20),
                  SurfaceGroup(
                    children: [
                      CashFlowFormOptionRow(
                        label: 'Jenis dompet',
                        value: walletTypeLabel(_type),
                        onPressed: _submitting ? null : _pickType,
                      ),
                      CashFlowFormOptionRow(
                        label: 'Ikon',
                        value: walletIconLabel(_iconKey),
                        onPressed: _submitting ? null : _pickIcon,
                      ),
                      CashFlowFormOptionRow(
                        label: 'Warna',
                        value: colorKeyLabel(_colorKey),
                        onPressed: _submitting ? null : _pickColor,
                      ),
                      CashFlowFormOptionRow(
                        label: 'Tanggal buka',
                        value: formatIndonesianShortDate(_openedOn),
                        divider: false,
                        onPressed: _submitting ? null : _pickOpenedOn,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.brandTint,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: CashFlowCurrencyInput(
                      label: 'Saldo awal',
                      controller: _balanceController,
                      validator: _validateOpeningBalance,
                      enabled: !_submitting,
                      onChanged: (_) => _markDraftChanged(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.isEdit
                        ? 'Riwayat transaksi tetap terhubung ke dompet ini.'
                        : 'Saldo awal boleh Rp0.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.mutedInk),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CashFlowBadgeIcon(
                        glyph: walletIconGlyph(_iconKey),
                        colorKey: _colorKey,
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Pratinjau ikon',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: c.mutedInk),
                        ),
                      ),
                    ],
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
                    label: 'Simpan dompet',
                    loading: _submitting,
                    onPressed: _submit,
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
