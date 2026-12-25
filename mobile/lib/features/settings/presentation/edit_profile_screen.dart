import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../core/theme/foundations.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../auth/application/auth_controllers.dart';
import '../application/profile_controllers.dart';
import '../domain/profile_models.dart';

/// Frozen design `#2368` — Edit profil (`/account/profile`).
///
/// Connects directly to [ProfileRepository] for atomic local display name
/// persistence with outbox queuing, dirty-draft PopScope guard, stale revision
/// reload, and read-only Supabase Auth email display.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  bool _hydrated = false;
  bool _saving = false;
  bool _allowPop = false;
  String _initialName = '';
  int? _loadedRevision;
  String _loadedAppearance = ProfileAppearanceValues.light;
  String? _pendingOperationId;
  String? _nameError;
  String? _submitError;
  bool _staleRevision = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _hydrateFrom(ProfileRecord profile, {bool force = false}) {
    if (_hydrated && !force) return;
    _hydrated = true;
    _initialName = profile.displayName;
    _loadedRevision = profile.localRevision;
    _loadedAppearance = profile.appearance;
    _nameController.text = profile.displayName;
    _pendingOperationId = null;
    _staleRevision = false;
    _nameError = null;
    _submitError = null;
  }

  bool get _isDirty =>
      _hydrated && _nameController.text.trim() != _initialName.trim();

  Future<void> _confirmDiscardAndPop() async {
    if (_saving) return;
    if (!_isDirty) {
      if (mounted) {
        setState(() => _allowPop = true);
        context.pop();
      }
      return;
    }
    final discard = await showCashFlowConfirmation(
      context: context,
      title: 'Buang perubahan?',
      message: 'Perubahan nama profil yang belum disimpan akan dibatalkan.',
      confirmLabel: 'Buang perubahan',
      cancelLabel: 'Lanjut mengisi',
      isDestructive: true,
    );
    if (!discard || !mounted) return;
    setState(() => _allowPop = true);
    context.pop();
  }

  Future<void> _reloadLatest() async {
    if (_saving) return;
    try {
      final latest = await ref.read(profileRepositoryProvider).getProfile();
      if (!mounted || latest == null) return;
      setState(() {
        _initialName = latest.displayName;
        _loadedRevision = latest.localRevision;
        _loadedAppearance = latest.appearance;
        _pendingOperationId = null;
        _staleRevision = false;
        _submitError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submitError = userSafeFailureMessage(error));
    }
  }

  Future<void> _handleSave() async {
    if (_saving || !_hydrated || _loadedRevision == null) return;
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _nameError = 'Nama lengkap wajib diisi.';
        _submitError = null;
      });
      return;
    }
    if (trimmed.length > kMaxNameLength) {
      setState(() {
        _nameError = 'Nama lengkap maksimal $kMaxNameLength karakter.';
        _submitError = null;
      });
      return;
    }

    _pendingOperationId ??= ref.read(idGeneratorProvider).newUuid();
    setState(() {
      _saving = true;
      _nameError = null;
      _submitError = null;
      _staleRevision = false;
    });

    try {
      final result = await ref
          .read(profileEditControllerProvider)
          .updateDisplayName(
            operationId: _pendingOperationId!,
            expectedLocalRevision: _loadedRevision!,
            displayName: trimmed,
            appearance: _loadedAppearance,
          );
      if (!mounted) return;
      if (result.failure != null) {
        final failure = result.failure!;
        final msg = userSafeFailureMessage(failure);
        setState(() {
          _submitError = msg;
          _staleRevision = failure is StaleRevisionFailure;
        });
        showCashFlowFeedback(context, msg);
        return;
      }

      if (result.profile != null) {
        _initialName = result.profile!.displayName;
        _loadedRevision = result.profile!.localRevision;
        _pendingOperationId = null;
      }
      showCashFlowFeedback(context, 'Profil tersimpan di perangkat.');
      setState(() => _allowPop = true);
      context.pop();
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authControllerProvider);
    final asyncProfile = ref.watch(currentProfileProvider);

    return PopScope(
      canPop: _allowPop || (!_saving && !_isDirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: CashFlowAppBar(
          title: 'Edit profil',
          onBack: _confirmDiscardAndPop,
        ),
        body: SafeArea(
          child: asyncProfile.when(
            loading: () => const Center(
              child: CashFlowLoadingState(label: 'Memuat profil…'),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.all(CashFlowSpace.xl),
              child: CashFlowErrorState(
                message: userSafeFailureMessage(error),
                onRetry: () => ref.invalidate(currentProfileProvider),
              ),
            ),
            data: (profile) {
              if (profile == null) {
                return Padding(
                  padding: const EdgeInsets.all(CashFlowSpace.xl),
                  child: CashFlowEmptyState(
                    title: 'Profil belum tersedia',
                    message:
                        'Profil akun lokal belum ditemukan untuk sesi ini.',
                    actionLabel: 'Kembali',
                    onAction: () => context.pop(),
                  ),
                );
              }
              _hydrateFrom(profile);
              final livePreviewName = _nameController.text.trim().isNotEmpty
                  ? _nameController.text.trim()
                  : profile.displayName;
              final initials = computeDisplayInitials(livePreviewName);
              final email = auth.user?.email ?? '';

              return LayoutBuilder(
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
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 26,
                                  backgroundColor: c.brandTint,
                                  child: initials != null
                                      ? Text(
                                          initials,
                                          style: textTheme.titleSmall?.copyWith(
                                            color: c.brand,
                                          ),
                                        )
                                      : Icon(
                                          Icons.person_outline,
                                          color: c.brand,
                                          size: 22,
                                        ),
                                ),
                                const SizedBox(width: CashFlowSpace.lg),
                                Expanded(
                                  child: Text(
                                    livePreviewName,
                                    style: textTheme.titleLarge,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: CashFlowSpace.xxl),
                            if (_submitError != null) ...[
                              CashFlowValidationBanner(message: _submitError!),
                              if (_staleRevision) ...[
                                const SizedBox(height: CashFlowSpace.sm),
                                CashFlowButton(
                                  label: 'Muat ulang data',
                                  kind: CashFlowButtonKind.secondary,
                                  onPressed: _saving ? null : _reloadLatest,
                                ),
                              ],
                              const SizedBox(height: CashFlowSpace.lg),
                            ],
                            CashFlowTextInput(
                              label: 'Nama lengkap',
                              hint: 'Masukkan nama lengkap',
                              controller: _nameController,
                              errorText: _nameError,
                              enabled: !_saving,
                              textInputAction: TextInputAction.done,
                              onChanged: (_) {
                                _pendingOperationId = null;
                                setState(() {
                                  if (_nameError != null) _nameError = null;
                                  if (_submitError != null) _submitError = null;
                                });
                              },
                            ),
                            const SizedBox(height: CashFlowSpace.xl),
                            ExcludeSemantics(
                              child: Text(
                                'Email',
                                style: textTheme.labelMedium,
                              ),
                            ),
                            const SizedBox(height: CashFlowSpace.sm),
                            Semantics(
                              label: 'Email akun $email, hanya baca',
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: CashFlowSize.touchTarget,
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
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  email.isEmpty ? '-' : email,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: c.mutedInk,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: CashFlowSpace.xs),
                            Text(
                              'Email mengikuti akun autentikasi dan tidak diubah melalui profil lokal.',
                              style: textTheme.bodySmall?.copyWith(
                                color: c.mutedInk,
                              ),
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
                              label:
                                  'Mata uang pencatatan Rupiah Indonesia IDR',
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: CashFlowSize.touchTarget,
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
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Rupiah Indonesia',
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: c.mutedInk,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      profile.currency,
                                      style: textTheme.labelLarge?.copyWith(
                                        color: c.brand,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(
                            top: CashFlowSpace.xxl,
                          ),
                          child: CashFlowButton(
                            label: 'Simpan profil',
                            loading: _saving,
                            onPressed: _saving ? null : _handleSave,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
