import 'package:material_ui/material_ui.dart';

abstract final class CashFlowSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const inset = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class CashFlowRadius {
  static const sm = 8.0;
  static const field = 12.0;
  static const card = 16.0;
  static const large = 20.0;
  static const sheet = 24.0;
}

abstract final class CashFlowSize {
  static const touchTarget = 48.0;
  static const currencyField = 56.0;
  static const navigation = 64.0;
  static const iconSmall = 20.0;
  static const icon = 24.0;
}

abstract final class CashFlowMotion {
  static const tab = Duration(milliseconds: 120);
  static const forward = Duration(milliseconds: 225);
  static const back = Duration(milliseconds: 200);
  static const sheetOpen = Duration(milliseconds: 220);
  static const sheetClose = Duration(milliseconds: 200);
  static const dialog = Duration(milliseconds: 170);

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  static Duration resolve(BuildContext context, Duration value) =>
      reduced(context) ? Duration.zero : value;
}

abstract final class CashFlowTypography {
  static TextStyle style(double size, double lineHeight, FontWeight weight) =>
      TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        letterSpacing: 0,
      );

  static final display = style(32, 40, FontWeight.w600);
  static final title = style(24, 32, FontWeight.w600);
  static final amount = style(20, 28, FontWeight.w600);
  static final heading = style(17, 24, FontWeight.w600);
  static final body = style(14, 20, FontWeight.w400);
  static final strong = style(14, 20, FontWeight.w600);
  static final small = style(12, 16, FontWeight.w400);
  static final label = style(12, 16, FontWeight.w600);
  static final micro = style(10, 14, FontWeight.w600);

  static TextTheme textTheme(Color ink) => TextTheme(
    displayLarge: display,
    displayMedium: display,
    displaySmall: display,
    headlineLarge: title,
    headlineMedium: title,
    headlineSmall: title,
    titleLarge: amount,
    titleMedium: heading,
    titleSmall: strong,
    bodyLarge: body,
    bodyMedium: body,
    bodySmall: small,
    labelLarge: strong,
    labelMedium: label,
    labelSmall: micro,
  ).apply(bodyColor: ink, displayColor: ink);
}
