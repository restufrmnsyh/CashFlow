import 'package:cashflow/core/theme/cashflow_colors.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/core/theme/foundations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final expected = [
    [
      0xFF3734A8,
      0xFF25216F,
      0xFFEEF0FF,
      0xFFF7F8FC,
      0xFFFFFFFF,
      0xFF16192B,
      0xFF747A8E,
      0xFFE8EAF1,
      0xFF168566,
      0xFFD45061,
      0xFF595F75,
      0xFF106D53,
      0xFFA93749,
      0xFFE4F5ED,
      0xFFFCECEE,
      0xFF855307,
      0xFFFFF1D8,
      0xFF25216F,
      0xFFFFFFFF,
      0xFFC9C8F6,
      0xFF48458A,
      0xFF3734A8,
      0xFFFFFFFF,
    ],
    [
      0xFFAAA7FF,
      0xFF201C60,
      0xFF302D50,
      0xFF121420,
      0xFF1C2030,
      0xFFF2F3FA,
      0xFFA9AFC3,
      0xFF34394B,
      0xFF65D6AF,
      0xFFFF98A5,
      0xFFB7BDD0,
      0xFF7CE0BC,
      0xFFFFA6B0,
      0xFF18392F,
      0xFF40262F,
      0xFFF6C979,
      0xFF3D3120,
      0xFF25216F,
      0xFFFFFFFF,
      0xFFC9C8F6,
      0xFF48458A,
      0xFF817BF1,
      0xFF15132D,
    ],
  ];
  for (var mode = 0; mode < 2; mode++) {
    test(
      'all 23 semantic roles and Material mappings match the frozen mode $mode',
      () {
        final theme = mode == 0 ? CashFlowTheme.light : CashFlowTheme.dark;
        final c = theme.extension<CashFlowColors>()!;
        expect(
          [
            c.brand,
            c.brandDeep,
            c.brandTint,
            c.canvas,
            c.surface,
            c.ink,
            c.secondary,
            c.border,
            c.income,
            c.expense,
            c.mutedInk,
            c.positiveInk,
            c.negativeInk,
            c.incomeTint,
            c.expenseTint,
            c.warningInk,
            c.warningTint,
            c.hero,
            c.onHero,
            c.heroSoft,
            c.heroLine,
            c.action,
            c.onAction,
          ].map((color) => color.toARGB32()),
          expected[mode],
        );
        expect(theme.colorScheme.primary, c.action);
        expect(theme.colorScheme.onPrimary, c.onAction);
        expect(theme.colorScheme.surface, c.surface);
        expect(theme.colorScheme.onSurface, c.ink);
        expect(theme.colorScheme.error, c.negativeInk);
        expect(theme.colorScheme.outlineVariant, c.border);
        expect(theme.scaffoldBackgroundColor, c.canvas);
        expect(theme.colorScheme.surfaceTint, Colors.transparent);
        expect(theme.appBarTheme.scrolledUnderElevation, 0);
        expect(theme.cardTheme.elevation, 0);
        expect(theme.dialogTheme.elevation, 0);
        expect(theme.bottomSheetTheme.modalElevation, 0);
      },
    );
  }
  test('nine Inter styles preserve authored size, line height and weight', () {
    final styles = [
      CashFlowTypography.display,
      CashFlowTypography.title,
      CashFlowTypography.amount,
      CashFlowTypography.heading,
      CashFlowTypography.body,
      CashFlowTypography.strong,
      CashFlowTypography.small,
      CashFlowTypography.label,
      CashFlowTypography.micro,
    ];
    final sizes = [32, 24, 20, 17, 14, 14, 12, 12, 10];
    final heights = [40, 32, 28, 24, 20, 20, 16, 16, 14];
    for (var i = 0; i < styles.length; i++) {
      expect(styles[i].fontFamily, 'Inter');
      expect(styles[i].fontSize, sizes[i]);
      expect(
        styles[i].height! * styles[i].fontSize!,
        closeTo(heights[i], 0.001),
      );
      expect(styles[i].letterSpacing, 0);
      expect(
        styles[i].fontWeight,
        [4, 6].contains(i) ? FontWeight.w400 : FontWeight.w600,
      );
    }
  });
}
