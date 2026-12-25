import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../application/onboarding_controllers.dart';
import 'onboarding_welcome_screen.dart';

/// Frozen design `#1414` (Profile setup) & `#1438` (Profile validation).
class OnboardingProfileScreen extends ConsumerStatefulWidget {
  const OnboardingProfileScreen({super.key});

  @override
  ConsumerState<OnboardingProfileScreen> createState() =>
      _OnboardingProfileScreenState();
}

class _OnboardingProfileScreenState
    extends ConsumerState<OnboardingProfileScreen> {
  late final TextEditingController _nameController;
  String? _nameError;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(onboardingDraftProvider);
    final incompleteProfile = ref
        .read(ownerBootstrapControllerProvider)
        .existingIncompleteProfile;
    final initial = draft.displayName.isNotEmpty
        ? draft.displayName
        : (incompleteProfile?.displayName ?? '');
    _nameController = TextEditingController(text: initial);
    if (draft.displayName.isEmpty && initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(onboardingDraftProvider.notifier).setDisplayName(initial);
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String? _validateName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Isi nama panggilan Anda.';
    }
    if (trimmed.length > kMaxNameLength) {
      return 'Nama panggilan maksimal $kMaxNameLength karakter.';
    }
    return null;
  }

  void _handleContinue() {
    final error = _validateName(_nameController.text);
    if (error != null) {
      setState(() => _nameError = error);
      return;
    }
    setState(() => _nameError = null);
    ref
        .read(onboardingDraftProvider.notifier)
        .setDisplayName(_nameController.text.trim());
    context.push('/onboarding/wallet');
  }

  Future<void> _confirmDiscardAndPop() async {
    final hasInput = _nameController.text.trim().isNotEmpty;
    if (!hasInput) {
      if (mounted) {
        setState(() => _allowPop = true);
        context.pop();
      }
      return;
    }
    final discard = await showCashFlowConfirmation(
      context: context,
      title: 'Buang perubahan?',
      message: 'Nama panggilan yang belum disimpan akan dihapus.',
      confirmLabel: 'Buang perubahan',
      cancelLabel: 'Lanjut mengisi',
      isDestructive: true,
    );
    if (!discard || !mounted) return;
    ref.read(onboardingDraftProvider.notifier).reset();
    setState(() => _allowPop = true);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: _allowPop || _nameController.text.trim().isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: CashFlowAppBar(title: '', onBack: _confirmDiscardAndPop),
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
                        const OnboardingStepProgressBar(currentStep: 1),
                        const SizedBox(height: CashFlowSpace.md),
                        Semantics(
                          header: true,
                          child: Text(
                            'Profil pribadi',
                            style: textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xs),
                        Text(
                          'Nama ini akan digunakan untuk menyapa Anda di beranda.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: c.mutedInk,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xxl),
                        CashFlowTextInput(
                          label: 'Nama panggilan',
                          hint: 'Nama panggilan',
                          controller: _nameController,
                          errorText: _nameError,
                          textInputAction: TextInputAction.done,
                          onChanged: (value) {
                            ref
                                .read(onboardingDraftProvider.notifier)
                                .setDisplayName(value);
                            if (_nameError != null) {
                              setState(() => _nameError = null);
                            }
                          },
                        ),
                        const SizedBox(height: CashFlowSpace.xl),
                        ExcludeSemantics(
                          child: Text(
                            'Mata uang pencatatan',
                            style: textTheme.labelMedium,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.sm),
                        Semantics(
                          label: 'Mata uang pencatatan Rupiah Indonesia IDR',
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: CashFlowSize.currencyField,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: CashFlowSpace.lg,
                              vertical: CashFlowSpace.md,
                            ),
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius: BorderRadius.circular(
                                CashFlowRadius.field,
                              ),
                              border: Border.all(color: c.border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Rupiah Indonesia',
                                    style: textTheme.titleSmall,
                                  ),
                                ),
                                const SizedBox(width: CashFlowSpace.sm),
                                Text(
                                  kCurrencyCodeIdr,
                                  style: textTheme.titleSmall?.copyWith(
                                    color: c.brand,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: CashFlowSpace.xxl),
                      child: CashFlowButton(
                        label: 'Lanjut ke dompet',
                        onPressed: _handleContinue,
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
