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

/// Password recovery request screen matching frozen exports #1286
/// (`Lupa kata sandi`) and #1358 (`Kode pemulihan terkirim`).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _submitting = false;
  bool _sent = false;
  String? _sentEmail;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final normalized = AuthValidators.normalizeEmail(_emailController.text);
    setState(() => _submitting = true);
    try {
      final failure = await ref
          .read(authControllerProvider.notifier)
          .requestPasswordRecovery(email: normalized);
      if (failure == null && mounted) {
        setState(() {
          _sent = true;
          _sentEmail = normalized;
        });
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

    // Frozen frame #1358 (`Kode pemulihan terkirim`) with anti-enumeration copy.
    if (_sent && _sentEmail != null) {
      return AuthScreenScaffold(
        onBack: () => context.go('/auth/login'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: CashFlowSpace.xl),
            const AuthSuccessBadge(),
            const SizedBox(height: CashFlowSpace.xl),
            Semantics(
              header: true,
              child: Text(
                'Periksa email Anda',
                style: textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              'Jika email terdaftar, kode pemulihan 6 digit telah dikirim ke',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            const SizedBox(height: 2),
            Text(
              _sentEmail!,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: CashFlowSpace.xxl),
            CashFlowButton(
              label: 'Masukkan kode',
              onPressed: () => context.go('/auth/reset'),
            ),
            const SizedBox(height: CashFlowSpace.md),
            Center(
              child: CashFlowButton(
                label: 'Ganti alamat email',
                kind: CashFlowButtonKind.text,
                expand: false,
                onPressed: () {
                  setState(() {
                    _sent = false;
                    _sentEmail = null;
                  });
                },
              ),
            ),
          ],
        ),
      );
    }

    final failure = auth.lastFailure;
    return AuthScreenScaffold(
      onBack: busy ? null : () => context.go('/auth/login'),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Lupa kata sandi?', style: textTheme.headlineMedium),
            ),
            const SizedBox(height: CashFlowSpace.xs),
            Text(
              'Kami akan mengirimkan kode pemulihan ke email akun Anda.',
              style: textTheme.bodyMedium?.copyWith(color: c.mutedInk),
            ),
            if (failure != null) ...[
              const SizedBox(height: CashFlowSpace.lg),
              AuthInlineBanner(message: failure.userMessage),
            ],
            const SizedBox(height: CashFlowSpace.xl),
            CashFlowTextInput(
              label: 'Email akun',
              hint: 'nama@contoh.id',
              controller: _emailController,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              validator: AuthValidators.validateEmail,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearLastFailure(),
            ),
            const SizedBox(height: CashFlowSpace.xl),
            CashFlowButton(
              label: 'Kirim kode pemulihan',
              loading: busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
