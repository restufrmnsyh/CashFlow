import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/preview/financial_fixture.dart';
import '../../../core/theme/cashflow_colors.dart';
import '../../../shared/widgets/app_bar.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/inputs.dart';
import '../../../shared/widgets/overlays.dart';
import '../../../shared/widgets/quick_add.dart';

class DraftPreviewScreen extends ConsumerStatefulWidget {
  const DraftPreviewScreen({super.key, required this.action, this.origin});
  final QuickAddAction action;
  final QuickAddOrigin? origin;
  @override
  ConsumerState<DraftPreviewScreen> createState() => _DraftPreviewScreenState();
}

class _DraftPreviewScreenState extends ConsumerState<DraftPreviewScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _fee = TextEditingController();
  String? _wallet;
  String? _destination;
  bool _allowPop = false;
  bool _confirming = false;
  bool get _dirty =>
      _amount.text.isNotEmpty ||
      _note.text.isNotEmpty ||
      _fee.text.isNotEmpty ||
      _wallet != null ||
      _destination != null;
  @override
  void initState() {
    super.initState();
    for (final controller in [_amount, _note, _fee]) {
      controller.addListener(_changed);
    }
  }

  void _changed() => setState(() {});
  @override
  void dispose() {
    for (final controller in [_amount, _note, _fee]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _leave() async {
    if (_confirming) return;
    _confirming = true;
    FocusScope.of(context).unfocus();
    final discard =
        !_dirty ||
        await showCashFlowConfirmation(
          context: context,
          title: 'Buang perubahan?',
          message: 'Isian pratinjau ini belum disimpan.',
          cancelLabel: 'Lanjut mengisi',
          confirmLabel: 'Buang perubahan',
          isDestructive: true,
        );
    _confirming = false;
    if (discard && mounted) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(widget.origin?.path ?? '/home');
        }
      });
    }
  }

  Future<void> _pickWallet(bool destination) async {
    final data = ref.read(financialFixtureProvider);
    if (data == null) return;
    final wallet = await showCashFlowSheet<String>(
      context: context,
      title: destination ? 'Dompet tujuan' : 'Pilih dompet',
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final wallet in data.wallets)
            ListTile(
              title: Text(wallet.name),
              onTap: () => Navigator.of(context).pop(wallet.id),
            ),
        ],
      ),
    );
    if (wallet != null && mounted) {
      setState(() {
        if (destination) {
          _destination = wallet;
        } else {
          _wallet = wallet;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(financialFixtureProvider);
    if (data == null) return const SizedBox.shrink();
    final transfer = widget.action == QuickAddAction.transfer;
    final c = CashFlowColors.of(context);
    return PopScope(
      canPop: !_dirty || _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: CashFlowAppBar(
          title: transfer
              ? 'Transfer antardompet'
              : 'Tambah ${widget.action.label.toLowerCase()}',
          onBack: _leave,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('draft-scroll'),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: transfer
                        ? c.brandTint
                        : widget.action == QuickAddAction.expense
                        ? c.expenseTint
                        : c.incomeTint,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: CashFlowCurrencyInput(
                    label: transfer ? 'Nominal transfer' : 'Nominal transaksi',
                    controller: _amount,
                  ),
                ),
                const SizedBox(height: 24),
                CashFlowSelectionField(
                  label: transfer ? 'Dari dompet' : 'Dompet',
                  value: _wallet == null
                      ? 'Pilih dompet'
                      : data.walletName(_wallet!),
                  onPressed: () => _pickWallet(false),
                ),
                if (transfer) ...[
                  const SizedBox(height: 16),
                  CashFlowSelectionField(
                    label: 'Ke dompet',
                    value: _destination == null
                        ? 'Pilih dompet'
                        : data.walletName(_destination!),
                    onPressed: () => _pickWallet(true),
                  ),
                  const SizedBox(height: 16),
                  CashFlowCurrencyInput(label: 'Biaya admin', controller: _fee),
                ],
                const SizedBox(height: 24),
                CashFlowTextInput(
                  label: 'Catatan (opsional)',
                  hint: 'Tambahkan catatan',
                  controller: _note,
                ),
                const SizedBox(height: 24),
                Text(
                  'Pratinjau formulir · penyimpanan belum tersedia.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.mutedInk),
                ),
                const SizedBox(height: 24),
                const CashFlowButton(
                  label: 'Simpan belum tersedia',
                  onPressed: null,
                ),
                const SizedBox(height: 8),
                CashFlowButton(
                  label: 'Batal',
                  kind: CashFlowButtonKind.text,
                  onPressed: _leave,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
