import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../auth/application/auth_controllers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/domain/auth_validators.dart';

/// Frozen design `#2376` — Ubah kata sandi (`/account/security/password`).
///
/// Uses Supabase Auth's provider-supported `updateUser(currentPassword,
/// password, nonce)` and `reauthenticate()` flow without bypassing Secure
/// Password Change policy. Passwords are never persisted to Drift, preferences,
/// logs, or route URLs and are cleared on dispose.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _newController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  final TextEditingController _nonceController = TextEditingController();

  String? _currentError;
  String? _newError;
  String? _confirmError;
  String? _nonceError;
  String? _bannerError;
  bool _reauthRequired = false;
  bool _submitting = false;
  bool _resending = false;
  bool _allowPop = false;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _ensureCooldownTicker();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _currentController.clear();
    _newController.clear();
    _confirmController.clear();
    _nonceController.clear();
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    _nonceController.dispose();
    super.dispose();
  }

  void _ensureCooldownTicker() {
    if (_cooldownSecondsRemaining() <= 0) {
      _cooldownTimer?.cancel();
      _cooldownTimer = null;
      return;
    }
    if (_cooldownTimer != null) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldownSecondsRemaining() <= 0) {
        timer.cancel();
        _cooldownTimer = null;
        if (mounted) setState(() {});
        return;
      }
      setState(() {});
    });
  }

  int _cooldownSecondsRemaining() {
    final until = ref.read(authControllerProvider).resendCooldownUntilUtc;
    if (until == null) return 0;
    final now = ref.read(cashFlowClockProvider).nowUtc();
    final diff = until.difference(now).inSeconds;
    return diff > 0 ? diff : 0;
  }

  bool get _hasDraft =>
      _currentController.text.isNotEmpty ||
      _newController.text.isNotEmpty ||
      _confirmController.text.isNotEmpty ||
      _nonceController.text.isNotEmpty;

  Future<void> _confirmDiscardAndPop() async {
    if (_submitting || _resending) return;
    if (!_hasDraft) {
      if (mounted) {
        setState(() => _allowPop = true);
        context.pop();
      }
      return;
    }
    final discard = await showCashFlowConfirmation(
      context: context,
      title: 'Batalkan perubahan?',
      message: 'Input kata sandi yang belum disimpan akan dihapus.',
      confirmLabel: 'Buang perubahan',
      cancelLabel: 'Lanjut mengisi',
      isDestructive: true,
    );
    if (!discard || !mounted) return;
    _currentController.clear();
    _newController.clear();
    _confirmController.clear();
    _nonceController.clear();
    setState(() => _allowPop = true);
    context.pop();
  }

  Future<void> _handleResendReauthCode() async {
    if (_resending || _submitting || _cooldownSecondsRemaining() > 0) return;
    setState(() {
      _resending = true;
      _bannerError = null;
      _nonceError = null;
    });
    try {
      final failure = await ref
          .read(authControllerProvider.notifier)
          .requestReauthentication();
      if (!mounted) return;
      if (failure != null) {
        setState(() => _bannerError = failure.userMessage);
        return;
      }
      showCashFlowFeedback(
        context,
        'Kode verifikasi 6 digit telah dikirim ke email akun Anda.',
      );
      _ensureCooldownTicker();
      setState(() {});
    } finally {
      if (mounted) {
        setState(() => _resending = false);
      }
    }
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    final currentPw = _currentController.text;
    final newPw = _newController.text;
    final confirmPw = _confirmController.text;
    final nonce = _nonceController.text.trim();

    String? currentErr;
    if (currentPw.isEmpty) {
      currentErr = 'Masukkan kata sandi saat ini.';
    }
    String? newErr = AuthValidators.validateNewPassword(newPw);
    if (newErr == null && currentPw.isNotEmpty && currentPw == newPw) {
      newErr = 'Kata sandi baru harus berbeda dari kata sandi saat ini.';
    }
    final confirmErr = AuthValidators.validatePasswordConfirmation(
      newPw,
      confirmPw,
    );
    final nonceErr = _reauthRequired ? AuthValidators.validateOtp(nonce) : null;

    if (currentErr != null ||
        newErr != null ||
        confirmErr != null ||
        nonceErr != null) {
      setState(() {
        _currentError = currentErr;
        _newError = newErr;
        _confirmError = confirmErr;
        _nonceError = nonceErr;
        _bannerError = null;
      });
      return;
    }

    setState(() {
      _currentError = null;
      _newError = null;
      _confirmError = null;
      _nonceError = null;
      _bannerError = null;
      _submitting = true;
    });

    try {
      final failure = await ref
          .read(authControllerProvider.notifier)
          .changePassword(
            currentPassword: currentPw,
            newPassword: newPw,
            nonce: _reauthRequired ? nonce : null,
          );
      if (!mounted) return;
      if (failure != null) {
        if (failure is ReauthenticationRequiredFailure) {
          _ensureCooldownTicker();
          setState(() {
            _reauthRequired = true;
            _bannerError = failure.userMessage;
          });
          return;
        }
        if (failure is CurrentPasswordIncorrectFailure) {
          setState(() => _currentError = failure.userMessage);
          return;
        }
        if (failure is PasswordPolicyFailure) {
          setState(() => _newError = failure.userMessage);
          return;
        }
        if (failure is InvalidOrExpiredOtpFailure && _reauthRequired) {
          setState(() => _nonceError = failure.userMessage);
          return;
        }
        setState(() => _bannerError = failure.userMessage);
        showCashFlowFeedback(context, failure.userMessage);
        return;
      }

      _currentController.clear();
      _newController.clear();
      _confirmController.clear();
      _nonceController.clear();
      showCashFlowFeedback(context, 'Kata sandi berhasil diperbarui.');
      setState(() => _allowPop = true);
      context.pop();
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
    final auth = ref.watch(authControllerProvider);
    final isOffline = auth.status == AuthStatus.offlineReturningOwner;
    final cooldown = _cooldownSecondsRemaining();

    return PopScope(
      canPop: _allowPop || (!_submitting && !_resending && !_hasDraft),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: CashFlowAppBar(
          title: 'Ubah kata sandi',
          onBack: _confirmDiscardAndPop,
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                CashFlowSpace.xl,
                CashFlowSpace.md,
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
                        Semantics(
                          header: true,
                          child: Text(
                            'Kata sandi baru',
                            style: textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xs),
                        Text(
                          'Gunakan minimal 8 karakter.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: c.mutedInk,
                          ),
                        ),
                        const SizedBox(height: CashFlowSpace.xl),
                        if (isOffline) ...[
                          const CashFlowOfflineBanner(
                            message: 'Koneksi internet diperlukan untuk memperbarui kata sandi akun.',
                          ),
                          const SizedBox(height: CashFlowSpace.md),
                        ],
                        if (_bannerError != null) ...[
                          CashFlowValidationBanner(message: _bannerError!),
                          const SizedBox(height: CashFlowSpace.md),
                        ],
                        CashFlowPasswordInput(
                          label: 'Kata sandi saat ini',
                          hint: 'Masukkan kata sandi',
                          controller: _currentController,
                          errorText: _currentError,
                          enabled: !_submitting,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) {
                            if (_currentError != null || _bannerError != null) {
                              setState(() {
                                _currentError = null;
                                _bannerError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: CashFlowSpace.lg),
                        CashFlowPasswordInput(
                          label: 'Kata sandi baru',
                          hint: 'Minimal 8 karakter',
                          controller: _newController,
                          errorText: _newError,
                          enabled: !_submitting,
                          newPassword: true,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) {
                            if (_newError != null || _bannerError != null) {
                              setState(() {
                                _newError = null;
                                _bannerError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: CashFlowSpace.lg),
                        CashFlowPasswordInput(
                          label: 'Ulangi kata sandi baru',
                          hint: 'Ulangi kata sandi baru',
                          controller: _confirmController,
                          errorText: _confirmError,
                          enabled: !_submitting,
                          newPassword: true,
                          textInputAction: _reauthRequired
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onChanged: (_) {
                            if (_confirmError != null || _bannerError != null) {
                              setState(() {
                                _confirmError = null;
                                _bannerError = null;
                              });
                            }
                          },
                        ),
                        if (_reauthRequired) ...[
                          const SizedBox(height: CashFlowSpace.xl),
                          CashFlowTextInput(
                            label: 'Kode verifikasi reautentikasi (6 digit)',
                            hint: '123456',
                            controller: _nonceController,
                            errorText: _nonceError,
                            enabled: !_submitting,
                            sensitive: true,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            onChanged: (_) {
                              if (_nonceError != null || _bannerError != null) {
                                setState(() {
                                  _nonceError = null;
                                  _bannerError = null;
                                });
                              }
                            },
                          ),
                          const SizedBox(height: CashFlowSpace.sm),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed:
                                  (_resending || _submitting || cooldown > 0)
                                  ? null
                                  : _handleResendReauthCode,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(
                                  CashFlowSize.touchTarget,
                                  CashFlowSize.touchTarget,
                                ),
                              ),
                              child: Text(
                                cooldown > 0
                                    ? 'Kirim ulang kode ($cooldown dtk)'
                                    : 'Kirim ulang kode verifikasi',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: CashFlowSpace.xxl),
                      child: CashFlowButton(
                        label: 'Simpan kata sandi',
                        loading: _submitting,
                        onPressed: (_submitting || isOffline)
                            ? null
                            : _handleSubmit,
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
