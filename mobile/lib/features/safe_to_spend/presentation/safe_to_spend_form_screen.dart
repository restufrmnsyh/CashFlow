import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/safe_to_spend_controllers.dart';
import '../domain/safe_to_spend_models.dart';
import 'safe_to_spend_pickers.dart';

/// Safe-to-Spend configuration screen (`/safe-to-spend/edit`) matching
/// `2229-atur-batas-harian.png`.
class SafeToSpendFormScreen extends ConsumerStatefulWidget {
  const SafeToSpendFormScreen({super.key});

  @override
  ConsumerState<SafeToSpendFormScreen> createState() =>
      _SafeToSpendFormScreenState();
}

class _SafeToSpendFormScreenState extends ConsumerState<SafeToSpendFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _obligationsController = TextEditingController();
  final _reserveController = TextEditingController();

  String _selectionMode = SafeToSpendSelectionModeValues.allActive;
  List<String> _selectedWalletIds = const [];
  late JakartaDate _nextIncomeOn;

  SafeToSpendConfigRecord? _loadedConfig;
  int? _loadedRevision;
  String _initialMode = SafeToSpendSelectionModeValues.allActive;
  List<String> _initialWalletIds = const [];
  String _initialObligationsText = '';
  String _initialReserveText = '';
  late JakartaDate _initialNextIncomeOn;

  bool _initialized = false;
  bool _submitting = false;
  bool _allowPop = false;
  bool _confirmingLeave = false;
  String? _pendingOperationId;
  String? _submitError;
  String? _walletError;
  bool _isStaleRevision = false;

  @override
  void initState() {
    super.initState();
    final today = ref.read(jakartaTodayProvider);
    final defaultNext = _addCalendarDays(today, 10);
    _nextIncomeOn = defaultNext;
    _initialNextIncomeOn = defaultNext;
  }

  @override
  void dispose() {
    _obligationsController.dispose();
    _reserveController.dispose();
    super.dispose();
  }

  void _initializeFromState(SafeToSpendScreenState state) {
    final config = state.config;
    if (config == null) {
      _loadedConfig = null;
      _loadedRevision = null;
      _selectionMode = SafeToSpendSelectionModeValues.allActive;
      _selectedWalletIds = const [];
      _obligationsController.text = '';
      _reserveController.text = '';
      _initialMode = _selectionMode;
      _initialWalletIds = const [];
      _initialObligationsText = '';
      _initialReserveText = '';
      _initialNextIncomeOn = _nextIncomeOn;
    } else {
      final activeIds = {
        for (final item in state.activeWallets) item.wallet.id,
      };
      final activeSelected = [
        for (final id in config.selectedWalletIds)
          if (activeIds.contains(id)) id,
      ]..sort();
      final obText = config.plannedObligations > 0
          ? _formatEditableDigits(config.plannedObligations)
          : '0';
      final resText = config.emergencyReserve > 0
          ? _formatEditableDigits(config.emergencyReserve)
          : '0';

      _loadedConfig = config;
      _loadedRevision = config.localRevision;
      _selectionMode = config.selectionMode;
      _selectedWalletIds = activeSelected;
      _nextIncomeOn = config.nextIncomeOn;
      _obligationsController.text = obText;
      _reserveController.text = resText;

      _initialMode = _selectionMode;
      _initialWalletIds = List<String>.unmodifiable(activeSelected);
      _initialObligationsText = obText;
      _initialReserveText = resText;
      _initialNextIncomeOn = config.nextIncomeOn;
    }
    _initialized = true;
  }

  bool get _isDirty {
    if (!_initialized) return false;
    return _selectionMode != _initialMode ||
        !_sameStringList(_selectedWalletIds, _initialWalletIds) ||
        _obligationsController.text.trim() != _initialObligationsText ||
        _reserveController.text.trim() != _initialReserveText ||
        _nextIncomeOn != _initialNextIncomeOn;
  }

  void _markDraftChanged() {
    setState(() {
      _pendingOperationId = null;
      _submitError = null;
      _walletError = null;
      _isStaleRevision = false;
    });
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/safe-to-spend');
    }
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
        _navigateBack();
      });
    }
  }

  String? _validateOptionalNonNegativeAmount(String? raw) {
    try {
      MoneyMath.parseIdrAmount(raw ?? '', allowZero: true, emptyAsZero: true);
      return null;
    } on CashFlowFailure catch (failure) {
      return failure.message;
    }
  }

  Future<void> _pickWallets(SafeToSpendScreenState state) async {
    if (_submitting) return;
    final owner = ref.read(activeOwnerIdentityProvider);
    if (owner == null) return;
    final result = await showSafeToSpendWalletPicker(
      context: context,
      owner: owner,
      activeWallets: state.activeWallets,
      currentMode: _selectionMode,
      currentSelectedWalletIds: _selectedWalletIds,
    );
    if (!mounted ||
        result == null ||
        ref.read(activeOwnerIdentityProvider) != owner) {
      return;
    }
    switch (result) {
      case SafeToSpendSelectAllActive():
        setState(() {
          _selectionMode = SafeToSpendSelectionModeValues.allActive;
          _selectedWalletIds = const [];
          _pendingOperationId = null;
          _submitError = null;
          _walletError = null;
        });
      case SafeToSpendSelectSpecific(:final walletIds):
        setState(() {
          _selectionMode = SafeToSpendSelectionModeValues.selected;
          _selectedWalletIds = walletIds;
          _pendingOperationId = null;
          _submitError = null;
          _walletError = null;
        });
      case SafeToSpendAddNewWallet():
        // Push wallet creation without discarding Safe-to-Spend form draft.
        await context.push('/wallets/new');
    }
  }

  Future<void> _pickNextIncomeDate(JakartaDate today) async {
    if (_submitting) return;
    final first = DateTime(today.year - 1, 1, 1);
    final last = DateTime(today.year + 5, 12, 31);
    final initial = jakartaDateToPickerDate(_nextIncomeOn);
    final clampedInitial = initial.isBefore(first)
        ? first
        : initial.isAfter(last)
        ? last
        : initial;

    final picked = await showDatePicker(
      context: context,
      initialDate: clampedInitial,
      firstDate: first,
      lastDate: last,
      helpText: 'Pilih tanggal pemasukan berikutnya',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked != null && mounted) {
      final chosen = pickerDateToJakartaDate(picked);
      if (chosen != _nextIncomeOn) {
        setState(() {
          _nextIncomeOn = chosen;
          _pendingOperationId = null;
          _submitError = null;
          _isStaleRevision = false;
        });
      }
    }
  }

  Future<void> _reloadLatestConfig() async {
    if (_submitting) return;
    try {
      final latest = await ref
          .read(safeToSpendRepositoryProvider)
          .getConfiguration();
      if (!mounted) return;
      setState(() {
        _loadedConfig = latest;
        _loadedRevision = latest?.localRevision;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
      showCashFlowFeedback(
        context,
        'Data konfigurasi diperbarui. Periksa isian lalu simpan kembali.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitError = userSafeFailureMessage(error));
    }
  }

  Future<void> _submit(SafeToSpendScreenState state) async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final formValid = _formKey.currentState?.validate() ?? false;
    final activeIdSet = {
      for (final item in state.activeWallets) item.wallet.id,
    };
    final validSelectedIds = [
      for (final id in _selectedWalletIds)
        if (activeIdSet.contains(id)) id,
    ]..sort();

    String? walletErr;
    if (_selectionMode == SafeToSpendSelectionModeValues.selected &&
        validSelectedIds.isEmpty) {
      walletErr = 'Pilih minimal satu dompet aktif untuk perhitungan Aman dibelanjakan.';
    }

    if (!formValid || walletErr != null) {
      setState(() {
        _walletError = walletErr;
        _submitError = null;
      });
      return;
    }

    final obligations = MoneyMath.parseIdrAmount(
      _obligationsController.text,
      allowZero: true,
      emptyAsZero: true,
    );
    final reserve = MoneyMath.parseIdrAmount(
      _reserveController.text,
      allowZero: true,
      emptyAsZero: true,
    );
    final operationId =
        _pendingOperationId ?? ref.read(idGeneratorProvider).newUuid();
    _pendingOperationId = operationId;

    setState(() {
      _submitting = true;
      _submitError = null;
      _walletError = null;
      _isStaleRevision = false;
    });

    try {
      await ref
          .read(safeToSpendMutationControllerProvider.notifier)
          .saveConfiguration(
            SaveSafeToSpendConfigCommand(
              operationId: operationId,
              configId: _loadedConfig?.id,
              expectedLocalRevision: _loadedRevision,
              selectionMode: _selectionMode,
              selectedWalletIds:
                  _selectionMode == SafeToSpendSelectionModeValues.allActive
                  ? const []
                  : validSelectedIds,
              plannedObligations: obligations,
              emergencyReserve: reserve,
              nextIncomeOn: _nextIncomeOn,
            ),
          );

      if (!mounted) return;
      showCashFlowFeedback(
        context,
        'Pengaturan batas harian tersimpan di perangkat.',
      );
      setState(() {
        _submitting = false;
        _allowPop = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _navigateBack();
      });
    } on StaleRevisionFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = failure.message;
        _isStaleRevision = true;
        _pendingOperationId = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = userSafeFailureMessage(error);
      });
    }
  }

  String _walletSelectionSummary(SafeToSpendScreenState state) {
    if (_selectionMode == SafeToSpendSelectionModeValues.allActive) {
      return state.activeWallets.isEmpty
          ? 'Belum ada dompet aktif'
          : 'Semua dompet';
    }
    final activeById = {
      for (final item in state.activeWallets) item.wallet.id: item.wallet,
    };
    final chosenNames = [
      for (final id in _selectedWalletIds)
        if (activeById[id] != null) activeById[id]!.name,
    ];
    if (chosenNames.isEmpty) return 'Pilih dompet';
    if (chosenNames.length == 1) return chosenNames.single;
    return '${chosenNames.length} dompet dipilih';
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final stsAsync = ref.watch(safeToSpendStateProvider);
    final today = ref.watch(jakartaTodayProvider);
    final isMutating = ref.watch(safeToSpendMutationControllerProvider);

    return stsAsync.when(
      loading: () => Scaffold(
        appBar: CashFlowAppBar(
          title: 'Atur batas harian',
          onBack: _navigateBack,
        ),
        body: const Center(
          child: CashFlowLoadingState(label: 'Memuat konfigurasi…'),
        ),
      ),
      error: (error, _) => Scaffold(
        appBar: CashFlowAppBar(
          title: 'Atur batas harian',
          onBack: _navigateBack,
        ),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: CashFlowErrorState(
            message: userSafeFailureMessage(error),
            onRetry: () => ref.invalidate(safeToSpendStateProvider),
          ),
        ),
      ),
      data: (state) {
        if (state == null) {
          return Scaffold(
            appBar: CashFlowAppBar(
              title: 'Atur batas harian',
              onBack: _navigateBack,
            ),
            body: const SizedBox.shrink(),
          );
        }

        if (!_initialized) {
          _initializeFromState(state);
        }

        final isBusy = _submitting || isMutating;
        final isExpiredSelection = _nextIncomeOn.isOnOrBefore(today);
        final archivedNames = state.excludedArchivedWallets
            .map((w) => w.name)
            .join(', ');

        return PopScope(
          canPop: _allowPop || (!_isDirty && !isBusy),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _leave();
            }
          },
          child: Scaffold(
            appBar: CashFlowAppBar(title: 'Atur batas harian', onBack: _leave),
            body: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SurfaceGroup(
                      children: [
                        CashFlowFormOptionRow(
                          label: 'Saldo dompet',
                          value: _walletSelectionSummary(state),
                          divider: false,
                          leading: CashFlowIcon(
                            CashFlowGlyph.wallet,
                            color: c.brand,
                          ),
                          onPressed: isBusy ? null : () => _pickWallets(state),
                        ),
                      ],
                    ),
                    if (state.calculation.hasArchivedSelectionWarning) ...[
                      const SizedBox(height: 12),
                      CashFlowInlineNotice(
                        message:
                            'Dompet terarsip${archivedNames.isNotEmpty ? ' ($archivedNames)' : ''} telah dikeluarkan dari pilihan baru. Simpan untuk memperbarui pilihan dompet aktif.',
                      ),
                    ],
                    if (_walletError != null) ...[
                      const SizedBox(height: 12),
                      CashFlowInlineNotice(
                        isError: true,
                        message: _walletError!,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: c.brandTint,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: CashFlowCurrencyInput(
                        label: 'Kewajiban terencana',
                        hint: '0',
                        controller: _obligationsController,
                        validator: _validateOptionalNonNegativeAmount,
                        enabled: !isBusy,
                        onChanged: (_) => _markDraftChanged(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: c.brandTint,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: CashFlowCurrencyInput(
                        label: 'Dana darurat',
                        hint: '0',
                        controller: _reserveController,
                        validator: _validateOptionalNonNegativeAmount,
                        enabled: !isBusy,
                        onChanged: (_) => _markDraftChanged(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SurfaceGroup(
                      children: [
                        CashFlowFormOptionRow(
                          label: 'Pemasukan berikutnya',
                          value: formatIndonesianDate(_nextIncomeOn),
                          divider: false,
                          leading: Icon(
                            Icons.calendar_today_outlined,
                            color: c.brand,
                            size: 20,
                          ),
                          onPressed: isBusy
                              ? null
                              : () => _pickNextIncomeDate(today),
                        ),
                      ],
                    ),
                    if (isExpiredSelection) ...[
                      const SizedBox(height: 12),
                      const CashFlowInlineNotice(
                        message: 'Tanggal pemasukan hari ini atau sudah terlewati akan menampilkan batas harian Rp0.',
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'Dana tersedia adalah saldo terpilih setelah dikurangi kewajiban dan dana darurat.',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.mutedInk),
                    ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 16),
                      CashFlowInlineNotice(
                        isError: true,
                        message: _submitError!,
                        actionLabel: _isStaleRevision
                            ? 'Muat ulang data'
                            : null,
                        onAction: _isStaleRevision ? _reloadLatestConfig : null,
                      ),
                    ],
                    const SizedBox(height: 24),
                    CashFlowButton(
                      label: 'Simpan perhitungan',
                      loading: isBusy,
                      onPressed: isBusy ? null : () => _submit(state),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

JakartaDate _addCalendarDays(JakartaDate date, int days) {
  final shifted = DateTime.utc(date.year, date.month, date.day + days);
  return JakartaDate(shifted.year, shifted.month, shifted.day);
}

bool _sameStringList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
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
