import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../core/utils/money_math.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/cashflow_icon.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../application/onboarding_controllers.dart';
import 'onboarding_welcome_screen.dart';

/// Frozen design `#1422` (First wallet setup) & `#1446` (Wallet validation).
class OnboardingWalletScreen extends ConsumerStatefulWidget {
  const OnboardingWalletScreen({super.key});

  @override
  ConsumerState<OnboardingWalletScreen> createState() =>
      _OnboardingWalletScreenState();
}

class _OnboardingWalletScreenState
    extends ConsumerState<OnboardingWalletScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  String? _nameError;
  String? _balanceError;
  String? _submitError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(onboardingDraftProvider);
    _nameController = TextEditingController(text: draft.walletName);
    _balanceController = TextEditingController(
      text: draft.initialBalanceInput.isEmpty ? '0' : draft.initialBalanceInput,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  String? _validateWalletName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Isi nama untuk membedakan dompet Anda.';
    }
    if (trimmed.length > kMaxNameLength) {
      return 'Nama dompet maksimal $kMaxNameLength karakter.';
    }
    return null;
  }

  ({int? amount, String? error}) _parseOptionalOpeningBalance(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (amount: 0, error: null);
    }
    try {
      final parsed = MoneyMath.parseIdrAmount(
        trimmed,
        allowZero: true,
        emptyAsZero: true,
      );
      return (amount: parsed, error: null);
    } on Object catch (error) {
      return (amount: null, error: userSafeFailureMessage(error));
    }
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    final draft = ref.read(onboardingDraftProvider);
    if (draft.displayName.trim().isEmpty) {
      setState(() {
        _submitError =
            'Nama panggilan profil belum diisi. Kembali ke langkah sebelumnya.';
      });
      return;
    }

    final nameErr = _validateWalletName(_nameController.text);
    final balanceParsed = _parseOptionalOpeningBalance(_balanceController.text);
    if (nameErr != null || balanceParsed.error != null) {
      setState(() {
        _nameError = nameErr;
        _balanceError = balanceParsed.error;
        _submitError = null;
      });
      return;
    }

    setState(() {
      _nameError = null;
      _balanceError = null;
      _submitError = null;
      _submitting = true;
    });

    final notifier = ref.read(onboardingDraftProvider.notifier);
    notifier.setWalletName(_nameController.text.trim());
    notifier.setInitialBalanceInput(_balanceController.text.trim());
    final latestDraft = ref.read(onboardingDraftProvider);

    try {
      final result = await ref
          .read(ownerBootstrapControllerProvider.notifier)
          .completeOnboarding(
            draft: latestDraft,
            initialBalance: balanceParsed.amount!,
          );
      if (!mounted) return;
      if (result.failure != null) {
        final msg = userSafeFailureMessage(result.failure!);
        setState(() => _submitError = msg);
        showCashFlowFeedback(context, msg);
        return;
      }
      if (result.summary != null) {
        context.go('/onboarding/complete');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final draft = ref.watch(onboardingDraftProvider);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;

    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: CashFlowAppBar(
          title: '',
          onBack: _submitting ? null : () => context.pop(),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                CashFlowSpace.xl,
                CashFlowSpace.sm,
                CashFlowSpace.xl,
                CashFlowSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - CashFlowSpace.xl,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const OnboardingStepProgressBar(currentStep: 2),
                        const SizedBox(height: CashFlowSpace.md),
                        Semantics(
                          header: true,
                          child: Text(
                            'Dompet pertama',
                            style: textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xs),
                        Text(
                          'Pilih tempat Anda menyimpan uang.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: c.mutedInk,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xl),
                        if (_submitError != null) ...[
                          CashFlowValidationBanner(message: _submitError!),
                          const SizedBox(height: CashFlowSpace.md),
                        ],
                        ExcludeSemantics(
                          child: Text(
                            'Jenis dompet',
                            style: textTheme.labelMedium,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.sm),
                        _WalletTypeSelector(
                          selectedType: draft.walletType,
                          stacked: largeText,
                          enabled: !_submitting,
                          onSelected: (type) {
                            ref
                                .read(onboardingDraftProvider.notifier)
                                .setWalletType(type);
                          },
                        ),
                        const SizedBox(height: CashFlowSpace.xl),
                        CashFlowTextInput(
                          label: 'Nama dompet',
                          hint: 'Misalnya, Dompet harian',
                          controller: _nameController,
                          errorText: _nameError,
                          enabled: !_submitting,
                          textInputAction: TextInputAction.next,
                          onChanged: (value) {
                            ref
                                .read(onboardingDraftProvider.notifier)
                                .setWalletName(value);
                            if (_nameError != null || _submitError != null) {
                              setState(() {
                                _nameError = null;
                                _submitError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: CashFlowSpace.xl),
                        CashFlowCurrencyInput(
                          label: 'Saldo awal',
                          hint: '0',
                          controller: _balanceController,
                          errorText: _balanceError,
                          enabled: !_submitting,
                          onChanged: (value) {
                            ref
                                .read(onboardingDraftProvider.notifier)
                                .setInitialBalanceInput(value);
                            if (_balanceError != null || _submitError != null) {
                              setState(() {
                                _balanceError = null;
                                _submitError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: CashFlowSpace.sm),
                        Text(
                          'Boleh Rp0 jika belum ada saldo.',
                          style: textTheme.bodySmall?.copyWith(
                            color: c.mutedInk,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: CashFlowSpace.xxl),
                      child: CashFlowButton(
                        label: 'Buat dompet',
                        loading: _submitting,
                        onPressed: _submitting ? null : _handleSubmit,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletTypeSelector extends StatelessWidget {
  const _WalletTypeSelector({
    required this.selectedType,
    required this.stacked,
    required this.enabled,
    required this.onSelected,
  });

  final String selectedType;
  final bool stacked;
  final bool enabled;
  final ValueChanged<String> onSelected;

  static const _options = [
    (type: WalletTypeValues.cash, label: 'Tunai', glyph: CashFlowGlyph.cash),
    (
      type: WalletTypeValues.bank,
      label: 'Rekening bank',
      glyph: CashFlowGlyph.bank,
    ),
    (
      type: WalletTypeValues.ewallet,
      label: 'E-wallet',
      glyph: CashFlowGlyph.wallet,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _options.length; i++) ...[
            if (i > 0) const SizedBox(height: CashFlowSpace.sm),
            _WalletTypeCard(
              label: _options[i].label,
              glyph: _options[i].glyph,
              selected: selectedType == _options[i].type,
              enabled: enabled,
              horizontal: true,
              onTap: () => onSelected(_options[i].type),
            ),
          ],
        ],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _options.length; i++) ...[
            if (i > 0) const SizedBox(width: CashFlowSpace.sm),
            Expanded(
              child: _WalletTypeCard(
                label: _options[i].label,
                glyph: _options[i].glyph,
                selected: selectedType == _options[i].type,
                enabled: enabled,
                horizontal: false,
                onTap: () => onSelected(_options[i].type),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WalletTypeCard extends StatelessWidget {
  const _WalletTypeCard({
    required this.label,
    required this.glyph,
    required this.selected,
    required this.enabled,
    required this.horizontal,
    required this.onTap,
  });

  final String label;
  final CashFlowGlyph glyph;
  final bool selected;
  final bool enabled;
  final bool horizontal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Jenis dompet $label',
      child: Material(
        color: selected ? c.brandTint : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CashFlowRadius.field),
          side: BorderSide(
            color: selected ? c.brand : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(CashFlowRadius.field),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: 72,
              minWidth: CashFlowSize.touchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: CashFlowSpace.sm,
              vertical: CashFlowSpace.md,
            ),
            child: horizontal
                ? Row(
                    children: [
                      CashFlowIcon(
                        glyph,
                        color: selected ? c.brand : c.mutedInk,
                        size: 20,
                      ),
                      const SizedBox(width: CashFlowSpace.md),
                      Expanded(
                        child: Text(
                          label,
                          style: textTheme.labelLarge?.copyWith(color: c.ink),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CashFlowIcon(
                        glyph,
                        color: selected ? c.brand : c.mutedInk,
                        size: 20,
                      ),
                      const SizedBox(height: CashFlowSpace.sm),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: textTheme.labelMedium?.copyWith(color: c.ink),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
