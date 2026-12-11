import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/inputs.dart';
import '../application/auth_controllers.dart';
import '../domain/auth_models.dart';
import '../domain/auth_validators.dart';
import 'auth_shared_widgets.dart';

/// Email/password registration screen matching frozen export #1270 (`Daftar`).
///
/// Google Sign-In is deferred and intentionally omitted.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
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
      final failure = await ref
          .read(authControllerProvider.notifier)
          .register(
            email: _emailController.text,
            password: _passwordController.text,
          );
      if (failure == null && mounted) {
        final next = ref.read(authControllerProvider);
        if (next.status == AuthStatus.pendingEmailVerification) {
          context.go('/auth/verify');
        }
      }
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
          label: 'Sudah punya akun? Masuk',
          kind: CashFlowButtonKind.text,
          expand: false,
          onPressed: busy
              ? null
              : () {
                  ref.read(authControllerProvider.notifier).clearLastFailure();
                  context.go('/auth/login');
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
              child: Text('Buat akun', style: textTheme.headlineMedium),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              'Daftar dengan email untuk mulai mencatat.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            if (failure != null) ...[
              const SizedBox(height: CashFlowSpace.lg),
              AuthInlineBanner(message: failure.userMessage),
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
              hint: 'Minimal 8 karakter',
              controller: _passwordController,
              enabled: !busy,
              newPassword: true,
              textInputAction: TextInputAction.done,
              validator: AuthValidators.validateNewPassword,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.xl),
            CashFlowButton(
              label: 'Daftar dengan email',
              loading: busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
