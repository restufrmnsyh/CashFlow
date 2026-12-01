# Design tokens

Extracted from the native FigCraft document through its headless MCP bridge on 26 November 2026. Source: `CashFlow v1.0-design.5`. These are existing design values, not a replacement palette. See [export manifest](../design/exports/manifest.json) and [audit](../design/exports/audit.json).

## Colors and semantic modes

The file has 315 variables across six collections. CashFlow Theme contains 23 color variables and the string Nama mode (Terang/Gelap). Dimensions contains 13 number variables. The other 278 variables model prototype state and must not become Flutter theme constants. Color values are sRGB; opaque unless explicitly stated. The existing collection directly stores light/dark hex primitives under semantic names; there is no separate primitive alias collection.

| Native variable | Light primitive | Dark primitive |
|---|---|---|
| Brand | #3734A8 | #AAA7FF |
| Brand Deep | #25216F | #201C60 |
| Brand Tint | #EEF0FF | #302D50 |
| Canvas | #F7F8FC | #121420 |
| Surface | #FFFFFF | #1C2030 |
| Ink | #16192B | #F2F3FA |
| Secondary | #747A8E | #A9AFC3 |
| Border | #E8EAF1 | #34394B |
| Income | #168566 | #65D6AF |
| Expense | #D45061 | #FF98A5 |
| Muted Ink | #595F75 | #B7BDD0 |
| Positive Ink | #106D53 | #7CE0BC |
| Negative Ink | #A93749 | #FFA6B0 |
| Income Tint | #E4F5ED | #18392F |
| Expense Tint | #FCECEE | #40262F |
| Warning Ink | #855307 | #F6C979 |
| Warning Tint | #FFF1D8 | #3D3120 |
| Hero | #25216F | #25216F |
| On Hero | #FFFFFF | #FFFFFF |
| Hero Soft | #C9C8F6 | #C9C8F6 |
| Hero Line | #48458A | #48458A |
| Action | #3734A8 | #817BF1 |
| On Action | #FFFFFF | #15132D |

Use Action/On Action for filled buttons, Brand for accent ink, Canvas for the page, Surface for groups, Ink for primary text, and Muted Ink for secondary body copy. Keep Hero/On Hero/Hero Soft/Hero Line as the stable indigo balance-card family in both modes. Income/Expense express intent; Positive Ink/Negative Ink on their tints carry readable text. Warning is a functional budget/offline state, not decoration. Secondary and Border are existing primitives; do not substitute them for Muted Ink on small text. Border is a separator and is not the sole affordance or focus indicator.

Map Action/On Action to ColorScheme.primary/onPrimary, Surface/Ink to surface/onSurface, Negative Ink to error, and Border to outlineVariant. Preserve the remaining roles in a CashFlowColors ThemeExtension. Map Canvas explicitly in scaffoldBackgroundColor. Do not let a generated Material palette or default surface tint change the authored colors.

## Typography

Family: Inter. Regular = 400; SemiBold = 600. All nine native styles use zero letter spacing and original case. Store font assets and licenses in M1; do not synthesize a different font as an unnoticed fallback.

| Native style | Size | Line height | Weight | Suggested Flutter slot |
|---|---:|---:|---:|---|
| Inter/Display | 32 | 40 | 600 | displaySmall |
| Inter/Title | 24 | 32 | 600 | headlineSmall |
| Inter/Amount | 20 | 28 | 600 | titleLarge / amount extension |
| Inter/Heading | 17 | 24 | 600 | titleMedium |
| Inter/Body | 14 | 20 | 400 | bodyMedium |
| Inter/Strong | 14 | 20 | 600 | bodyMedium strong extension |
| Inter/Small | 12 | 16 | 400 | bodySmall |
| Inter/Label | 12 | 16 | 600 | labelMedium |
| Inter/Micro | 10 | 14 | 600 | labelSmall |

Flutter TextStyle.height is line-height / font-size, not the pixel line-height itself. Respect system text scaling. Micro is for compact nav/eyebrow labels, not paragraphs or financial warnings. Amounts retain full precision; use wrapping/reflow before reducing legibility.

## Dimensions

| Foundation | Existing values (logical pixels) |
|---|---|
| Space | 4, 8, 12, 16, 20, 24, 32 |
| Radius | 8, 12, 16, 20, 24 |
| Minimum interactive target | 48 ? 48 |
| Reference mobile frame | 390 ? 844 |
| Main content width / side inset | 350 / 20 |
| Primary button | 350 ? 48, radius 12 in full-width forms |
| Currency field | 350 ? 56 |
| Bottom nav hit regions | Five equal 78 ? 64 regions at reference width |
| Sheet top corners | 24; square bottom corners |

Vector paths use optical bounds, often 16 ? 16 and smaller; chevrons can be 5 ? 10. These bounds are not touch targets. Preserve native SVG aspect ratio inside a semantic icon box (typically 20?24 logical pixels in implementation) and keep its surrounding action >=48. Category icon tiles are generally 40 pixels; decorative dots, strokes, handles and avatar geometry have smaller radii outside the container scale. Do not turn those into new app radius tokens. Inspect the editable icon/component for optical alignment.

There is no authored shadow/elevation scale. Screens use opaque fills, separation and deliberate contrast rather than floating cards. Use elevation 0 and disable unwanted Material surface tint on matching surfaces; modal scrims are separate layers. Do not invent a blanket shadow or gradient token.

## Motion

| Behavior | Existing native setting |
|---|---|
| Tab navigation | Dissolve 120 ms, easeOut |
| Forward route | Push left 225 ms |
| Back / cancel | Push right 200 ms |
| Sheet opening | Bottom-center, move toward top, 220 ms |
| Sheet close | Move toward bottom, 200 ms |
| Dialog | Dissolve 160?170 ms |
| Bound value/visibility update | Instant; no animation inferred |

The inspection also contains 222 instant bindings with a stored default duration of 300 ms. Their transition type is instant: do not translate that metadata into a 300 ms animation. Timers model sample loading/feedback, not measured production latency. Motion explains navigation direction and surface entry. Disable/reduce transitions for platform accessibility preferences; keep results and focus order unchanged.

## Layout and implementation rules

The document has 458 auto-layout containers (433 horizontal, 25 vertical), native component instances and editable vector/text layers. Top-level 390 ? 844 boards provide reference geometry; they do not prove responsive behavior at other sizes. Main content uses 20-pixel side insets, section spacing usually 24/32, and 12/16 within groups. Some optical/icon gaps differ from the foundation scale and should not be globally normalized.

Use SafeArea for actual Android insets; the drawn status/home bars are references, not app widgets. Keep bottom navigation fixed below a vertically scrollable body. Make forms scroll with the keyboard and retain a reachable submit action. Home wallet preview uses a clipped horizontal rail with a wider child and no wrapping; implement horizontal scrolling, without page-wide overflow. Safe-to-Spend is one clearly tappable row/card with a disclosure chevron.

On narrower phones and at large text sizes, reflow labels, grow rows and allow vertical scroll. Do not clamp text scaling or shrink targets to preserve the exact screenshot. Tablet/iOS layouts are not designed. Test at 360 and 390 logical widths, landscape/keyboard, TalkBack and text scales up to 200% during M7; these device conditions have not yet been tested.

## Audit and rationale

All checked product text/background pairs passed the static AA contrast calculation in both modes; the minimum observed pair was dark On Action on Action, 5.19:1. This checks resolved fills and ancestor backgrounds, not device rendering, focus visibility or arbitrary future color combinations. All authored onClick layers meet 48 ? 48. Screens and component masters were reviewed across 316 light/dark PNG references; full-size spot checks include Home, Budget, Safe-to-Spend and conflict resolution.

- Indigo makes the balance and primary action recognizable; green/red distinguish income/expense and amber identifies warnings.
- Inter keeps dense names, dates and amounts readable in a compact mobile hierarchy.
- Consistent insets and restrained radii separate related records without excessive card nesting.
- Balance and allowance surfaces emphasize financial meaning; lists remain rows with separators.
- Icons depict the financial action; chevrons disclose navigation, not decorative emphasis.
- No illustration, glow, gradient or blanket shadow is necessary for these tasks.
- Antislop design read: personal-finance Android screens for Indonesian users, calm indigo surfaces; ENERGY 1 / RHYTHM 2 / MOTION 2. Motion is limited to navigation and state feedback.
