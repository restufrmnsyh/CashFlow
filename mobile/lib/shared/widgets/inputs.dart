import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cashflow_colors.dart';
import '../../core/theme/foundations.dart';

class CashFlowTextInput extends StatelessWidget {
  const CashFlowTextInput({
    super.key,
    required this.label,
    this.hint,
    this.controller,
    this.focusNode,
    this.validator,
    this.errorText,
    this.onChanged,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.obscureText = false,
    this.sensitive = false,
    this.suffix,
    this.prefix,
    this.enabled = true,
    this.inputFormatters,
    this.minHeight = CashFlowSize.touchTarget,
    this.showLabel = true,
  });
  final String label;
  final String? hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final bool sensitive;
  final Widget? suffix;
  final Widget? prefix;
  final bool enabled;
  final List<TextInputFormatter>? inputFormatters;
  final double minHeight;
  final bool showLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (showLabel)
        ExcludeSemantics(
          child: Text(label, style: Theme.of(context).textTheme.labelMedium),
        ),
      if (showLabel) const SizedBox(height: CashFlowSpace.sm),
      Semantics(
        label: label,
        child: TextFormField(
          controller: controller,
          focusNode: focusNode,
          validator: validator,
          onChanged: onChanged,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          obscureText: obscureText,
          autocorrect: !sensitive && !obscureText,
          enableSuggestions: !sensitive && !obscureText,
          enableIMEPersonalizedLearning: !sensitive,
          enabled: enabled,
          inputFormatters: inputFormatters,
          style: Theme.of(context).textTheme.bodyMedium,
          decoration: InputDecoration(
            hintText: hint,
            errorText: errorText,
            suffixIcon: suffix,
            prefixIcon: prefix,
            constraints: BoxConstraints(minHeight: minHeight),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
            ),
          ),
        ),
      ),
    ],
  );
}

class CashFlowPasswordInput extends StatefulWidget {
  const CashFlowPasswordInput({
    super.key,
    this.label = 'Kata sandi',
    this.hint = 'Masukkan kata sandi',
    this.controller,
    this.focusNode,
    this.validator,
    this.errorText,
    this.onChanged,
    this.textInputAction,
    this.enabled = true,
    this.newPassword = false,
  });
  final String label;
  final String hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final bool enabled;
  final bool newPassword;
  @override
  State<CashFlowPasswordInput> createState() => _CashFlowPasswordInputState();
}

class _CashFlowPasswordInputState extends State<CashFlowPasswordInput> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => CashFlowTextInput(
    label: widget.label,
    hint: widget.hint,
    controller: widget.controller,
    focusNode: widget.focusNode,
    validator: widget.validator,
    errorText: widget.errorText,
    onChanged: widget.onChanged,
    textInputAction: widget.textInputAction,
    enabled: widget.enabled,
    obscureText: _hidden,
    sensitive: true,
    autofillHints: [
      widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
    ],
    suffix: IconButton(
      tooltip: _hidden ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
      onPressed: widget.enabled
          ? () => setState(() => _hidden = !_hidden)
          : null,
      icon: Icon(
        _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
    ),
  );
}

/// UI validation only. Repositories will revalidate financial commands in M2/M3.
class CashFlowCurrencyInput extends StatelessWidget {
  const CashFlowCurrencyInput({
    super.key,
    this.label = 'Nominal',
    this.hint = '0',
    this.controller,
    this.onChanged,
    this.validator,
    this.errorText,
    this.enabled = true,
  });
  final String label;
  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final String? errorText;
  final bool enabled;

  static String? validate(String? raw) {
    final value = (raw ?? '').trim().replaceFirst(RegExp(r'^Rp\s*'), '');
    if (value.isEmpty) return 'Masukkan nominal.';
    if (!RegExp(r'^(\d+|[1-9]\d{0,2}(\.\d{3})+)$').hasMatch(value)) {
      return 'Gunakan rupiah bulat, misalnya 35.000.';
    }
    final amount = int.tryParse(value.replaceAll('.', ''));
    if (amount == null || amount > 1000000000000) {
      return 'Nominal maksimal Rp1.000.000.000.000.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => CashFlowTextInput(
    label: '$label (rupiah)',
    hint: hint,
    controller: controller,
    onChanged: onChanged,
    validator: validator ?? validate,
    errorText: errorText,
    enabled: enabled,
    minHeight: CashFlowSize.currencyField,
    keyboardType: TextInputType.number,
    prefix: const Padding(padding: EdgeInsets.all(16), child: Text('Rp')),
  );
}

class CashFlowSearchInput extends StatelessWidget {
  const CashFlowSearchInput({
    super.key,
    required this.controller,
    this.focusNode,
    this.onChanged,
    this.label = 'Cari transaksi',
    this.showLabel = true,
  });
  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final String label;
  final bool showLabel;
  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, child) => CashFlowTextInput(
          label: label,
          showLabel: showLabel,
          hint: label,
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          prefix: const Icon(Icons.search),
          suffix: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Hapus pencarian',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                ),
        ),
      );
}

class CashFlowSelectionField extends StatelessWidget {
  const CashFlowSelectionField({
    super.key,
    required this.label,
    required this.value,
    required this.onPressed,
  });
  final String label;
  final String value;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final c = CashFlowColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        Semantics(
          label: '$label, $value',
          button: true,
          enabled: onPressed != null,
          onTap: onPressed,
          excludeSemantics: true,
          child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: c.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(child: Text(value)),
                      const SizedBox(width: 8),
                      const Icon(Icons.expand_more),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
