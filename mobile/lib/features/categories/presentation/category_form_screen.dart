import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/errors/failure_message.dart';
import '../../../core/errors/financial_failure.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/models/visual_catalog.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/entity_pickers.dart';
import '../../../shared/widgets/feedback.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/screen_layout.dart';
import '../application/category_controllers.dart';
import '../domain/category_models.dart';

class CategoryFormScreen extends ConsumerStatefulWidget {
  const CategoryFormScreen({super.key, this.categoryId, this.initialKind});

  final String? categoryId;
  final String? initialKind;

  bool get isEdit => categoryId != null;

  @override
  ConsumerState<CategoryFormScreen> createState() => _CategoryFormScreenState();
}

class _CategoryFormScreenState extends ConsumerState<CategoryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  late String _kind;
  late String _initialKind;
  late String _iconKey;
  late String _initialIconKey;
  late String _colorKey;
  late String _initialColorKey;

  CategoryRecord? _loadedRecord;
  int? _loadedRevision;
  bool _initialized = false;
  bool _submitting = false;
  bool _archiving = false;
  bool _allowPop = false;
  bool _confirmingLeave = false;
  String? _pendingOperationId;
  String? _archiveOperationId;
  String? _submitError;
  bool _isStaleRevision = false;

  @override
  void initState() {
    super.initState();
    final isIncome = widget.initialKind == CategoryKindValues.income;
    _kind = isIncome ? CategoryKindValues.income : CategoryKindValues.expense;
    _initialKind = _kind;
    _iconKey = isIncome
        ? CategoryIconKeyValues.briefcase
        : CategoryIconKeyValues.food;
    _initialIconKey = _iconKey;
    _colorKey = isIncome ? ColorKeyValues.green : ColorKeyValues.amber;
    _initialColorKey = _colorKey;
    if (!widget.isEdit) {
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _populateFromRecord(CategoryRecord record) {
    _loadedRecord = record;
    _loadedRevision = record.localRevision;
    _nameController.text = record.name;
    _kind = record.kind;
    _initialKind = record.kind;
    _iconKey = record.iconKey;
    _initialIconKey = record.iconKey;
    _colorKey = record.colorKey;
    _initialColorKey = record.colorKey;
    _initialized = true;
    _pendingOperationId = null;
    _archiveOperationId = null;
    _submitError = null;
    _isStaleRevision = false;
  }

  bool get _isDirty {
    if (!_initialized) return false;
    if (!widget.isEdit) {
      return _nameController.text.trim().isNotEmpty ||
          _kind != _initialKind ||
          _iconKey != _initialIconKey ||
          _colorKey != _initialColorKey;
    }
    final record = _loadedRecord;
    if (record == null) return false;
    return _nameController.text.trim() != record.name ||
        _kind != record.kind ||
        _iconKey != record.iconKey ||
        _colorKey != record.colorKey;
  }

  bool get _busy => _submitting || _archiving;

  void _markDraftChanged() {
    setState(() {
      _pendingOperationId = null;
      _submitError = null;
      _isStaleRevision = false;
    });
  }

  Future<void> _leave() async {
    if (_confirmingLeave || _busy) return;
    _confirmingLeave = true;
    FocusScope.of(context).unfocus();
    final discard = !_isDirty || await showDiscardDraftSheet(context);
    _confirmingLeave = false;
    if (discard && mounted) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/categories?kind=$_kind');
        }
      });
    }
  }

  Future<void> _pickKind() async {
    if (_busy || _loadedRecord?.isSystemCategory == true) return;
    final picked = await showCategoryKindPicker(
      context: context,
      currentKind: _kind,
    );
    if (picked != null && picked != _kind && mounted) {
      setState(() {
        _kind = picked;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickIcon() async {
    if (_busy) return;
    final picked = await showCategoryIconPicker(
      context: context,
      currentIconKey: _iconKey,
      colorKey: _colorKey,
    );
    if (picked != null && picked != _iconKey && mounted) {
      setState(() {
        _iconKey = picked;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _pickColor() async {
    if (_busy) return;
    final picked = await showColorKeyPicker(
      context: context,
      currentColorKey: _colorKey,
    );
    if (picked != null && picked != _colorKey && mounted) {
      setState(() {
        _colorKey = picked;
        _pendingOperationId = null;
        _submitError = null;
        _isStaleRevision = false;
      });
    }
  }

  Future<void> _reloadLatestRecord() async {
    if (!widget.isEdit || _busy) return;
    try {
      final latest = await ref
          .read(categoryRepositoryProvider)
          .getCategory(widget.categoryId!);
      if (!mounted) return;
      if (latest == null) {
        setState(() {
          _submitError = 'Kategori ini tidak lagi tersedia.';
          _isStaleRevision = false;
        });
        return;
      }
      setState(() {
        _populateFromRecord(latest);
      });
      showCashFlowFeedback(context, 'Data kategori terbaru dimuat ulang.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitError = userSafeFailureMessage(error);
      });
    }
  }

  String? _validateName(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Nama kategori wajib diisi.';
    }
    if (trimmed.length > kMaxNameLength) {
      return 'Nama kategori maksimal $kMaxNameLength karakter.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final name = _nameController.text.trim();
    final opId = _pendingOperationId ??= ref
        .read(idGeneratorProvider)
        .newUuid();
    final controller = ref.read(categoryMutationControllerProvider.notifier);

    setState(() {
      _submitting = true;
      _submitError = null;
      _isStaleRevision = false;
    });

    try {
      final CategoryRecord saved;
      if (!widget.isEdit) {
        saved = await controller.createCategory(
          operationId: opId,
          name: name,
          kind: _kind,
          iconKey: _iconKey,
          colorKey: _colorKey,
        );
      } else {
        final loaded = _loadedRecord;
        final expectedRevision = _loadedRevision;
        if (loaded == null || expectedRevision == null) {
          setState(() => _submitting = false);
          return;
        }
        saved = await controller.updateCategory(
          operationId: opId,
          categoryId: loaded.id,
          expectedLocalRevision: expectedRevision,
          name: name,
          kind: _kind,
          iconKey: _iconKey,
          colorKey: _colorKey,
        );
      }

      if (!mounted) return;
      _pendingOperationId = null;
      setState(() {
        _submitting = false;
        _allowPop = true;
      });
      showCashFlowFeedback(
        context,
        widget.isEdit
            ? 'Perubahan kategori tersimpan di perangkat.'
            : 'Kategori tersimpan di perangkat.',
      );
      if (context.canPop()) {
        context.pop(saved);
      } else {
        context.go('/categories?kind=${saved.kind}');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = userSafeFailureMessage(error);
        _isStaleRevision = error is StaleRevisionFailure;
      });
    }
  }

  Future<void> _confirmArchive() async {
    final loaded = _loadedRecord;
    final expectedRevision = _loadedRevision;
    if (_busy ||
        loaded == null ||
        expectedRevision == null ||
        loaded.isSystemCategory ||
        loaded.isArchived) {
      return;
    }
    FocusScope.of(context).unfocus();
    final confirmed = await showArchiveConfirmationSheet(
      context: context,
      title: 'Arsipkan kategori ini?',
      message: 'Kategori tidak dapat dipilih untuk transaksi baru. Transaksi sebelumnya tetap menyimpan referensi kategori ini.',
      confirmLabel: 'Arsipkan kategori',
    );
    if (!confirmed || !mounted) return;

    final opId = _archiveOperationId ??= ref
        .read(idGeneratorProvider)
        .newUuid();
    setState(() {
      _archiving = true;
      _submitError = null;
      _isStaleRevision = false;
    });
    try {
      final archived = await ref
          .read(categoryMutationControllerProvider.notifier)
          .archiveCategory(
            operationId: opId,
            categoryId: loaded.id,
            expectedLocalRevision: expectedRevision,
          );
      if (!mounted) return;
      _archiveOperationId = null;
      setState(() {
        _archiving = false;
        _allowPop = true;
      });
      showCashFlowFeedback(
        context,
        'Kategori diarsipkan di perangkat. Riwayat transaksi tetap tersimpan.',
      );
      if (context.canPop()) {
        context.pop(archived);
      } else {
        context.go('/categories?kind=${archived.kind}');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _archiving = false;
        _submitError = userSafeFailureMessage(error);
        _isStaleRevision = error is StaleRevisionFailure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEdit) {
      final asyncRecord = ref.watch(categoryByIdProvider(widget.categoryId!));
      if (!_initialized) {
        return asyncRecord.when(
          loading: () => Scaffold(
            appBar: CashFlowAppBar(title: 'Edit kategori', onBack: _leave),
            body: const Center(
              child: CashFlowLoadingState(label: 'Memuat kategori…'),
            ),
          ),
          error: (error, _) => Scaffold(
            appBar: CashFlowAppBar(title: 'Edit kategori', onBack: _leave),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: CashFlowErrorState(
                message: userSafeFailureMessage(error),
                onRetry: () => ref.invalidate(allCategoriesProvider),
              ),
            ),
          ),
          data: (record) {
            if (record == null) {
              return Scaffold(
                appBar: CashFlowAppBar(title: 'Edit kategori', onBack: _leave),
                body: CashFlowUnavailableView(
                  title: 'Kategori tidak ditemukan',
                  message: 'Data kategori ini tidak tersedia.',
                  onBack: _leave,
                ),
              );
            }
            _populateFromRecord(record);
            return _buildFormScaffold(context);
          },
        );
      }
    }
    return _buildFormScaffold(context);
  }

  Widget _buildFormScaffold(BuildContext context) {
    ref.watch(categoryMutationControllerProvider);
    final c = CashFlowColors.of(context);
    final existingCategories =
        ref.watch(allCategoriesProvider).asData?.value ?? const [];
    final isDuplicateName = hasDuplicateCategoryName(
      existing: existingCategories,
      kind: _kind,
      candidateName: _nameController.text,
      excludeCategoryId: _loadedRecord?.id,
    );
    final isSystem = _loadedRecord?.isSystemCategory == true;
    final isArchived = _loadedRecord?.isArchived == true;

    return PopScope(
      canPop: (!_isDirty && !_busy) || _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: CashFlowAppBar(
          title: widget.isEdit ? 'Edit kategori' : 'Tambah kategori',
          onBack: _leave,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('category-form-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isSystem) ...[
                    const CashFlowInlineNotice(
                      message: 'Kategori sistem biaya transfer dilindungi dan tidak dapat diarsipkan atau diubah jenisnya.',
                    ),
                    const SizedBox(height: 16),
                  ] else if (isArchived) ...[
                    const CashFlowInlineNotice(
                      message: 'Kategori ini sudah diarsipkan dan tidak dapat dipilih untuk transaksi baru.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  CashFlowTextInput(
                    label: 'Nama kategori',
                    hint: 'Makanan',
                    controller: _nameController,
                    validator: _validateName,
                    enabled: !_busy,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _markDraftChanged(),
                  ),
                  if (isDuplicateName) ...[
                    const SizedBox(height: 12),
                    const CashFlowInlineNotice(
                      message: 'Nama kategori yang sama sudah ada pada jenis ini. Anda tetap dapat menyimpannya jika diperlukan.',
                    ),
                  ],
                  const SizedBox(height: 20),
                  SurfaceGroup(
                    children: [
                      CashFlowFormOptionRow(
                        label: 'Jenis transaksi',
                        value: categoryKindLabel(_kind),
                        subtitle: isSystem
                            ? 'Kategori sistem selalu bertipe pengeluaran.'
                            : null,
                        onPressed: (_busy || isSystem) ? null : _pickKind,
                      ),
                      CashFlowFormOptionRow(
                        label: 'Ikon',
                        value: categoryIconLabel(_iconKey),
                        onPressed: _busy ? null : _pickIcon,
                      ),
                      CashFlowFormOptionRow(
                        label: 'Warna',
                        value: colorKeyLabel(_colorKey),
                        divider: false,
                        onPressed: _busy ? null : _pickColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      CashFlowBadgeIcon(
                        glyph: categoryIconGlyph(_iconKey),
                        colorKey: _colorKey,
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Pratinjau ikon',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: c.mutedInk),
                        ),
                      ),
                    ],
                  ),
                  if (widget.isEdit && !isSystem && !isArchived) ...[
                    const SizedBox(height: 16),
                    CashFlowButton(
                      label: 'Arsipkan kategori',
                      kind: CashFlowButtonKind.text,
                      loading: _archiving,
                      onPressed: _busy ? null : _confirmArchive,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    widget.isEdit
                        ? 'Perubahan nama dan ikon berlaku pada kategori ini.'
                        : 'Kategori dapat dipilih saat mencatat transaksi baru.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.mutedInk),
                  ),
                  if (_submitError != null) ...[
                    const SizedBox(height: 20),
                    CashFlowInlineNotice(
                      message: _submitError!,
                      isError: true,
                      actionLabel: _isStaleRevision ? 'Muat ulang data' : null,
                      onAction: _isStaleRevision ? _reloadLatestRecord : null,
                    ),
                  ],
                  const SizedBox(height: 28),
                  CashFlowButton(
                    label: 'Simpan kategori',
                    loading: _submitting,
                    onPressed: _busy ? null : _submit,
                  ),
                  const SizedBox(height: 8),
                  CashFlowButton(
                    label: 'Batal',
                    kind: CashFlowButtonKind.text,
                    onPressed: _busy ? null : _leave,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
