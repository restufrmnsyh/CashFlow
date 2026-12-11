import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_models.dart';
import 'auth_shared_widgets.dart';

/// 6-digit email OTP verification screen matching frozen export #1278
/// (`Verifikasi email`) and post-verification success frame #1350
/// (`Pendaftaran berhasil`).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  bool _submitting = false;
  bool _resending = false;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _scheduleCooldownTick();
  }

  void _scheduleCooldownTick() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final remaining = _remainingCooldownSeconds(
        ref.read(authControllerProvider).resendCooldownUntilUtc,
      );
      if (remaining > 0) {
        setState(() {});
      } else {
        _cooldownTimer?.cancel();
        _cooldownTimer = null;
        setState(() {});
      }
    });
  }

  int _remainingCooldownSeconds(DateTime? cooldownUntil) {
    if (cooldownUntil == null) return 0;
    final now = ref.read(cashFlowClockProvider).nowUtc();
    final diff = cooldownUntil.difference(now).inSeconds;
    return diff > 0 ? diff : 0;
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .verifyEmailOtp(code: _otpController.text);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _resend() async {
    if (_resending || _submitting) return;
    setState(() => _resending = true);
    try {
      final failure = await ref
          .read(authControllerProvider.notifier)
          .resendVerificationOtp();
      if (mounted) {
        if (failure == null) {
          _scheduleCooldownTick();
          showCashFlowFeedback(context, 'Kode verifikasi baru telah dikirim.');
        }
      }
    } finally {
      if (mounted) {
        setState(() => _resending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    // Frozen frame #1350 (`Pendaftaran berhasil`) shown right after OTP verify.
    if (auth.hasJustRegistered && auth.hasActiveOwnerSession) {
      return AuthScreenScaffold(
        bottomFooter: CashFlowButton(
          label: 'Siapkan profil saya',
          onPressed: () {
            ref
                .read(authControllerProvider.notifier)
                .acknowledgeRegistrationSuccess();
          },
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: CashFlowSpace.xxl),
            const AuthSuccessBadge(),
            const SizedBox(height: CashFlowSpace.xl),
            Semantics(
              header: true,
              child: Text(
                'Akun berhasil dibuat',
                style: textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: CashFlowSpace.sm),
            Text(
              'Email Anda sudah terverifikasi. Berikutnya, siapkan profil dan dompet pertama.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
          ],
        ),
      );
    }

    final pendingEmail = auth.pendingEmail;
    if (pendingEmail == null || pendingEmail.isEmpty) {
      return AuthScreenScaffold(
        onBack: () => context.go('/auth/welcome'),
        child: CashFlowEmptyState(
          title: 'Sesi verifikasi tidak ditemukan',
          message: 'Daftar atau masuk dengan email Anda terlebih dahulu untuk menerima kode verifikasi 6 digit.',
          actionLabel: 'Kembali ke masuk',
          onAction: () => context.go('/auth/login'),
        ),
      );
    }

    final busy = _submitting || auth.status == AuthStatus.authenticating;
    final remainingSeconds = _remainingCooldownSeconds(
      auth.resendCooldownUntilUtc,
    );
    final failure = auth.lastFailure;

    return AuthScreenScaffold(
      onBack: busy
          ? null
          : () {
              ref
                  .read(authControllerProvider.notifier)
                  .clearPendingVerification();
              context.go('/auth/register');
            },
      bottomFooter: Center(
        child: CashFlowButton(
          label: 'Gunakan email lain',
          kind: CashFlowButtonKind.text,
          expand: false,
          onPressed: busy
              ? null
              : () {
                  ref
                      .read(authControllerProvider.notifier)
                      .clearPendingVerification();
                  context.go('/auth/register');
                },
        ),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Verifikasi email', style: textTheme.headlineMedium),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              'Masukkan kode 6 digit yang dikirim ke',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 2),
            Text(
              pendingEmail,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (failure != null) ...[
              const SizedBox(height: CashFlowSpace.lg),
              AuthInlineBanner(message: failure.userMessage),
            ],
            const SizedBox(height: CashFlowSpace.xl),
            AuthOtpInput(
              label: 'Kode verifikasi',
              controller: _otpController,
              enabled: !busy,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.xl),
            CashFlowButton(
              label: 'Verifikasi email',
              loading: busy,
              onPressed: _submit,
            ),
            const SizedBox(height: CashFlowSpace.md),
            Center(
              child: CashFlowButton(
                label: remainingSeconds > 0
                    ? 'Kirim ulang kode ($remainingSeconds dtk)'
                    : 'Kirim ulang kode',
                kind: CashFlowButtonKind.text,
                expand: false,
                loading: _resending,
                onPressed: (busy || remainingSeconds > 0) ? null : _resend,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
