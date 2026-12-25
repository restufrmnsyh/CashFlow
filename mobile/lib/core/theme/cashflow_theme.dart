import 'package:material_ui/material_ui.dart';

import 'cashflow_colors.dart';
import 'foundations.dart';

abstract final class CashFlowTheme {
  static final light = build(Brightness.light);
  static final dark = build(Brightness.dark);

  static ThemeData build(Brightness brightness) {
    final c = brightness == Brightness.light
        ? CashFlowColors.light
        : CashFlowColors.dark;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.action,
      onPrimary: c.onAction,
      primaryContainer: c.brandTint,
      onPrimaryContainer: c.brand,
      secondary: c.brand,
      onSecondary: c.canvas,
      secondaryContainer: c.brandTint,
      onSecondaryContainer: c.brand,
      tertiary: c.positiveInk,
      onTertiary: c.incomeTint,
      tertiaryContainer: c.incomeTint,
      onTertiaryContainer: c.positiveInk,
      error: c.negativeInk,
      onError: c.surface,
      errorContainer: c.expenseTint,
      onErrorContainer: c.negativeInk,
      surface: c.surface,
      onSurface: c.ink,
      onSurfaceVariant: c.mutedInk,
      surfaceDim: c.canvas,
      surfaceBright: c.surface,
      surfaceContainerLowest: c.surface,
      surfaceContainerLow: c.surface,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.surface,
      surfaceContainerHighest: c.surface,
      outline: c.mutedInk,
      outlineVariant: c.border,
      inverseSurface: c.ink,
      onInverseSurface: c.surface,
      inversePrimary: c.brandTint,
      shadow: Colors.transparent,
      scrim: Colors.black54,
      surfaceTint: Colors.transparent,
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(CashFlowRadius.field),
      borderSide: BorderSide(color: c.border),
    );
    final button = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
      textStyle: WidgetStatePropertyAll(CashFlowTypography.strong),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      elevation: const WidgetStatePropertyAll(0),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.surface,
      dividerColor: c.border,
      fontFamily: 'Inter',
      textTheme: CashFlowTypography.textTheme(c.ink),
      extensions: [c],
      applyElevationOverlayColor: false,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      iconTheme: IconThemeData(size: CashFlowSize.icon, color: c.mutedInk),
      appBarTheme: AppBarThemeData(
        backgroundColor: c.canvas,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: CashFlowTypography.heading.copyWith(color: c.ink),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        modalBackgroundColor: c.surface,
        elevation: 0,
        modalElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: CashFlowTypography.heading.copyWith(color: c.ink),
        contentTextStyle: CashFlowTypography.body.copyWith(color: c.mutedInk),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: button.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? c.border : c.action,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? c.mutedInk : c.onAction,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: button.copyWith(
          foregroundColor: WidgetStatePropertyAll(c.brand),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          foregroundColor: WidgetStatePropertyAll(c.mutedInk),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        constraints: const BoxConstraints(minHeight: 48),
        hintStyle: CashFlowTypography.body.copyWith(color: c.mutedInk),
        errorStyle: CashFlowTypography.small.copyWith(color: c.negativeInk),
        errorMaxLines: 3,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: c.brand, width: 2),
        ),
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: c.negativeInk),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: BorderSide(color: c.negativeInk, width: 2),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: brightness == Brightness.dark
            ? const Color(0xFF252A3F)
            : c.surface,
        contentTextStyle: CashFlowTypography.body.copyWith(color: c.ink),
        actionTextColor: c.brand,
        behavior: SnackBarBehavior.floating,
        elevation: brightness == Brightness.dark ? 4 : 3,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        dismissDirection: DismissDirection.horizontal,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.border),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.brand),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    );
  }
}
