import 'package:material_ui/material_ui.dart';

/// The 23 authored roles from docs/DESIGN_TOKENS.md, without palette generation.
@immutable
class CashFlowColors extends ThemeExtension<CashFlowColors> {
  const CashFlowColors({
    required this.brand,
    required this.brandDeep,
    required this.brandTint,
    required this.canvas,
    required this.surface,
    required this.ink,
    required this.secondary,
    required this.border,
    required this.income,
    required this.expense,
    required this.mutedInk,
    required this.positiveInk,
    required this.negativeInk,
    required this.incomeTint,
    required this.expenseTint,
    required this.warningInk,
    required this.warningTint,
    required this.hero,
    required this.onHero,
    required this.heroSoft,
    required this.heroLine,
    required this.action,
    required this.onAction,
  });
  final Color brand;
  final Color brandDeep;
  final Color brandTint;
  final Color canvas;
  final Color surface;
  final Color ink;
  final Color secondary;
  final Color border;
  final Color income;
  final Color expense;
  final Color mutedInk;
  final Color positiveInk;
  final Color negativeInk;
  final Color incomeTint;
  final Color expenseTint;
  final Color warningInk;
  final Color warningTint;
  final Color hero;
  final Color onHero;
  final Color heroSoft;
  final Color heroLine;
  final Color action;
  final Color onAction;
  static const light = CashFlowColors(
    brand: Color(0xFF3734A8),
    brandDeep: Color(0xFF25216F),
    brandTint: Color(0xFFEEF0FF),
    canvas: Color(0xFFF7F8FC),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF16192B),
    secondary: Color(0xFF747A8E),
    border: Color(0xFFE8EAF1),
    income: Color(0xFF168566),
    expense: Color(0xFFD45061),
    mutedInk: Color(0xFF595F75),
    positiveInk: Color(0xFF106D53),
    negativeInk: Color(0xFFA93749),
    incomeTint: Color(0xFFE4F5ED),
    expenseTint: Color(0xFFFCECEE),
    warningInk: Color(0xFF855307),
    warningTint: Color(0xFFFFF1D8),
    hero: Color(0xFF25216F),
    onHero: Color(0xFFFFFFFF),
    heroSoft: Color(0xFFC9C8F6),
    heroLine: Color(0xFF48458A),
    action: Color(0xFF3734A8),
    onAction: Color(0xFFFFFFFF),
  );
  static const dark = CashFlowColors(
    brand: Color(0xFFAAA7FF),
    brandDeep: Color(0xFF201C60),
    brandTint: Color(0xFF302D50),
    canvas: Color(0xFF121420),
    surface: Color(0xFF1C2030),
    ink: Color(0xFFF2F3FA),
    secondary: Color(0xFFA9AFC3),
    border: Color(0xFF34394B),
    income: Color(0xFF65D6AF),
    expense: Color(0xFFFF98A5),
    mutedInk: Color(0xFFB7BDD0),
    positiveInk: Color(0xFF7CE0BC),
    negativeInk: Color(0xFFFFA6B0),
    incomeTint: Color(0xFF18392F),
    expenseTint: Color(0xFF40262F),
    warningInk: Color(0xFFF6C979),
    warningTint: Color(0xFF3D3120),
    hero: Color(0xFF25216F),
    onHero: Color(0xFFFFFFFF),
    heroSoft: Color(0xFFC9C8F6),
    heroLine: Color(0xFF48458A),
    action: Color(0xFF817BF1),
    onAction: Color(0xFF15132D),
  );
  static CashFlowColors of(BuildContext context) =>
      Theme.of(context).extension<CashFlowColors>()!;

  @override
  CashFlowColors copyWith({
    Color? brand,
    Color? brandDeep,
    Color? brandTint,
    Color? canvas,
    Color? surface,
    Color? ink,
    Color? secondary,
    Color? border,
    Color? income,
    Color? expense,
    Color? mutedInk,
    Color? positiveInk,
    Color? negativeInk,
    Color? incomeTint,
    Color? expenseTint,
    Color? warningInk,
    Color? warningTint,
    Color? hero,
    Color? onHero,
    Color? heroSoft,
    Color? heroLine,
    Color? action,
    Color? onAction,
  }) => CashFlowColors(
    brand: brand ?? this.brand,
    brandDeep: brandDeep ?? this.brandDeep,
    brandTint: brandTint ?? this.brandTint,
    canvas: canvas ?? this.canvas,
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    secondary: secondary ?? this.secondary,
    border: border ?? this.border,
    income: income ?? this.income,
    expense: expense ?? this.expense,
    mutedInk: mutedInk ?? this.mutedInk,
    positiveInk: positiveInk ?? this.positiveInk,
    negativeInk: negativeInk ?? this.negativeInk,
    incomeTint: incomeTint ?? this.incomeTint,
    expenseTint: expenseTint ?? this.expenseTint,
    warningInk: warningInk ?? this.warningInk,
    warningTint: warningTint ?? this.warningTint,
    hero: hero ?? this.hero,
    onHero: onHero ?? this.onHero,
    heroSoft: heroSoft ?? this.heroSoft,
    heroLine: heroLine ?? this.heroLine,
    action: action ?? this.action,
    onAction: onAction ?? this.onAction,
  );

  @override
  CashFlowColors lerp(covariant CashFlowColors? other, double t) {
    if (other == null) return this;
    return CashFlowColors(
      brand: Color.lerp(brand, other.brand, t)!,
      brandDeep: Color.lerp(brandDeep, other.brandDeep, t)!,
      brandTint: Color.lerp(brandTint, other.brandTint, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      mutedInk: Color.lerp(mutedInk, other.mutedInk, t)!,
      positiveInk: Color.lerp(positiveInk, other.positiveInk, t)!,
      negativeInk: Color.lerp(negativeInk, other.negativeInk, t)!,
      incomeTint: Color.lerp(incomeTint, other.incomeTint, t)!,
      expenseTint: Color.lerp(expenseTint, other.expenseTint, t)!,
      warningInk: Color.lerp(warningInk, other.warningInk, t)!,
      warningTint: Color.lerp(warningTint, other.warningTint, t)!,
      hero: Color.lerp(hero, other.hero, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
      heroSoft: Color.lerp(heroSoft, other.heroSoft, t)!,
      heroLine: Color.lerp(heroLine, other.heroLine, t)!,
      action: Color.lerp(action, other.action, t)!,
      onAction: Color.lerp(onAction, other.onAction, t)!,
    );
  }
}
