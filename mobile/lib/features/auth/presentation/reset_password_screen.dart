import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_models.dart';
import '../domain/auth_validators.dart';
import 'auth_shared_widgets.dart';

/// Password reset screen matching frozen exports #1294 (`Atur ulang kata sandi`)
/// and #1366 (`Kata sandi diperbarui`).
///
/// Enforces fail-closed recovery context:
/// - Cannot be used without an active recovery context.
/// - If recovery OTP was already verified (e.g., before an app restart), keeps
///   the user locked here until a new password is saved or recovery is cancelled.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _otpController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final auth = ref.read(authControllerProvider);
    final isVerified =
        auth.status == AuthStatus.passwordRecoveryVerified ||
        (auth.recoveryContext?.verified ?? false);

    setState(() => _submitting = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .submitPasswordReset(
            otpCode: isVerified ? null : _otpController.text,
            newPassword: _passwordController.text,
          );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    // Frozen frame #1366 (`Kata sandi diperbarui`).
    if (auth.hasJustResetPassword) {
      return AuthScreenScaffold(
        bottomFooter: CashFlowButton(
          label: 'Kembali ke masuk',
          onPressed: () {
            ref
                .read(authControllerProvider.notifier)
                .acknowledgePasswordResetSuccess();
            context.go('/auth/login');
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
                'Kata sandi diperbarui',
                style: textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: CashFlowSpace.sm),
            Text(
              'Masuk kembali menggunakan kata sandi baru.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
          ],
        ),
      );
    }

    final recovery = auth.recoveryContext;
    if (recovery == null) {
      return AuthScreenScaffold(
        onBack: () => context.go('/auth/login'),
        child: CashFlowEmptyState(
          title: 'Sesi pemulihan tidak tersedia',
          message: 'Minta kode pemulihan kata sandi terlebih dahulu untuk mengatur ulang kata sandi Anda.',
          actionLabel: 'Minta kode pemulihan',
          onAction: () => context.go('/auth/forgot'),
        ),
      );
    }

    final busy = _submitting || auth.status == AuthStatus.authenticating;
    final alreadyVerified = recovery.verified;
    final failure = auth.lastFailure;

    return AuthScreenScaffold(
      onBack: busy || alreadyVerified ? null : () => context.go('/auth/forgot'),
      bottomFooter: Center(
        child: CashFlowButton(
          label: 'Batalkan pemulihan',
          kind: CashFlowButtonKind.text,
          expand: false,
          onPressed: busy
              ? null
              : () async {
                  await ref
                      .read(authControllerProvider.notifier)
                      .cancelPasswordRecovery();
                  if (context.mounted) {
                    context.go('/auth/login');
                  }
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
              child: Text(
                'Atur ulang kata sandi',
                style: textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              alreadyVerified
                  ? 'Kode pemulihan telah diverifikasi. Pilih kata sandi baru untuk menyelesaikan pemulihan.'
                  : 'Gunakan kode dari email dan pilih kata sandi baru.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            if (recovery.email.isNotEmpty) ...[
              const SizedBox(height: CashFlowSpace.xs),
              Text(
                recovery.email,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (failure != null) ...[
              const SizedBox(height: CashFlowSpace.lg),
              AuthInlineBanner(message: failure.userMessage),
            ],
            const SizedBox(height: CashFlowSpace.xl),
            if (!alreadyVerified) ...[
              AuthOtpInput(
                label: 'Kode pemulihan',
                controller: _otpController,
                enabled: !busy,
                textInputAction: TextInputAction.next,
                onChanged: (_) => ref
                    .read(authControllerProvider.notifier)
                    .clearLastFailure(),
              ),
              const SizedBox(height: CashFlowSpace.lg),
            ],
            CashFlowPasswordInput(
              label: 'Kata sandi baru',
              hint: 'Minimal 8 karakter',
              controller: _passwordController,
              enabled: !busy,
              newPassword: true,
              textInputAction: TextInputAction.next,
              validator: AuthValidators.validateNewPassword,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.lg),
            CashFlowPasswordInput(
              label: 'Konfirmasi kata sandi baru',
              hint: 'Ulangi kata sandi baru',
              controller: _confirmController,
              enabled: !busy,
              newPassword: true,
              textInputAction: TextInputAction.done,
              validator: (value) => AuthValidators.validatePasswordConfirmation(
                value,
                _passwordController.text,
              ),
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.xl),
            CashFlowButton(
              label: 'Simpan kata sandi',
              loading: busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
