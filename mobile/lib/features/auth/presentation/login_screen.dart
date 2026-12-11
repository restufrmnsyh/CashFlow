import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/inputs.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_models.dart';
import '../domain/auth_validators.dart';
import 'auth_shared_widgets.dart';

/// Email/password login screen matching frozen export #1262 (`Masuk`).
///
/// Google Sign-In is deferred and intentionally omitted so no nonfunctional
/// auth CTA is exposed.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(
            email: _emailController.text,
            password: _passwordController.text,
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
    final busy = _submitting || auth.status == AuthStatus.authenticating;
    final failure = auth.lastFailure;

    return AuthScreenScaffold(
      onBack: busy ? null : () => context.go('/auth/welcome'),
      bottomFooter: Center(
        child: CashFlowButton(
          label: 'Buat akun baru',
          kind: CashFlowButtonKind.text,
          expand: false,
          onPressed: busy
              ? null
              : () {
                  ref.read(authControllerProvider.notifier).clearLastFailure();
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
              child: Text('Masuk', style: textTheme.headlineMedium),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              'Gunakan akun CashFlow Anda.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            if (auth.remoteLogoutIncomplete) ...[
              const SizedBox(height: CashFlowSpace.lg),
              const AuthInlineBanner(
                isWarning: true,
                message: 'Anda telah keluar dari perangkat ini. Pembatalan sesi di server belum dapat dipastikan karena tidak ada koneksi. Data lokal Anda tetap tersimpan aman.',
              ),
            ],
            if (auth.status == AuthStatus.sessionRevoked ||
                failure != null) ...[
              const SizedBox(height: CashFlowSpace.lg),
              AuthInlineBanner(
                isWarning: auth.status == AuthStatus.sessionRevoked,
                message:
                    failure?.userMessage ??
                    const SessionRevokedFailure().userMessage,
                actionLabel: failure is EmailNotConfirmedFailure
                    ? 'Masukkan kode verifikasi'
                    : null,
                onAction: failure is EmailNotConfirmedFailure
                    ? () => context.go('/auth/verify')
                    : null,
              ),
            ],
            const SizedBox(height: CashFlowSpace.xl),
            CashFlowTextInput(
              label: 'Email',
              hint: 'nama@contoh.id',
              controller: _emailController,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: AuthValidators.validateEmail,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.lg),
            CashFlowPasswordInput(
              label: 'Kata sandi',
              hint: 'Masukkan kata sandi',
              controller: _passwordController,
              enabled: !busy,
              textInputAction: TextInputAction.done,
              validator: AuthValidators.validateLoginPassword,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Align(
              alignment: Alignment.centerRight,
              child: CashFlowButton(
                label: 'Lupa kata sandi?',
                kind: CashFlowButtonKind.text,
                expand: false,
                onPressed: busy
                    ? null
                    : () {
                        ref
                            .read(authControllerProvider.notifier)
                            .clearLastFailure();
                        context.go('/auth/forgot');
                      },
              ),
            ),
            const SizedBox(height: CashFlowSpace.lg),
            CashFlowButton(label: 'Masuk', loading: busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
