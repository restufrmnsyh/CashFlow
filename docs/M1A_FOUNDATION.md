# M1A foundation

Historical M1A checkpoint, completed before M1B. The placeholder/form-feedback descriptions below record that milestone; [M1B implementation](M1B_IMPLEMENTATION.md) now supersedes them with real main compositions and guarded form previews. M1A acceptance remains complete.

Scope: the frozen design system and navigation foundation. Complete main screens and financial widgets belong to M1B. No database, authentication, transactions or synchronization are implemented here.

## Files and components

| Location under mobile/lib | Responsibility |
|---|---|
| `core/theme/cashflow_colors.dart` | All 23 authored semantic roles in light/dark, ThemeExtension copy/interpolation |
| `core/theme/cashflow_theme.dart` | Explicit ColorScheme, ThemeData, component themes, zero elevation/surface tint |
| `core/theme/foundations.dart` | Nine Inter styles, spacing, radius, touch/icon sizes and motion constants |
| `shared/widgets/buttons.dart` | Primary, secondary and text variants; disabled/loading states |
| `shared/widgets/app_bar.dart` | Indonesian labelled Back control and application title |
| `shared/widgets/inputs.dart` | Text, password, integer currency, search and selection fields |
| `shared/widgets/bottom_navigation.dart` | Five equal visual targets and explicit accessibility actions |
| `shared/widgets/overlays.dart` | Scrollable keyboard-aware sheet and safe confirmation dialog |
| `shared/widgets/feedback.dart` | Snackbar, empty/loading/error states and offline banner |
| `shared/widgets/quick_add.dart` | Typed expense/income/transfer choice returned by a root modal |
| `features/settings/application/appearance.dart` | Device preference storage, ordered writes, appearance and ThemeMode providers |
| `app/bootstrap.dart`, `app/debug_preview.dart` | Bootstrap boundary and compile-time gated debug fixtures |
| `core/routing/` | GoRouter lifetime, four independent navigators, guards, page transitions |
| `app/navigation_shell.dart`, `app/foundation_screens.dart` | Shell, branch placeholders and unavailable/loading/retry views |

Inter is bundled under `mobile/assets/fonts/` with its OFL license, source and checksums. Both authored weights use the variable font locally. No `google_fonts` runtime request is used. The M0 dependency remains installed for now.

Buttons/fields/actions retain minimum 48-pixel targets. Labels grow with system text size. Components use Indonesian copy and Material localization. Password visibility never enables keyboard suggestions or personalized learning. Currency input validates integer syntax/range without floating point; it is UI validation only and does not replace future repository validation or decide whether zero is permitted for a particular financial command.

Reduced motion removes page/sheet/dialog transitions, tab fades and indeterminate loading motion. Theme changes are instant. Native vector exports remain the icon reference for M1B; M1A uses outlined Material icons inside the documented semantic boxes.

## Routes and guards

| Path | M1A behavior |
|---|---|
| `/boot` | Preference/bootstrap loading; recoverable read-error state |
| `/auth/welcome` | Authentication-unavailable placeholder; default in release/profile |
| `/onboarding` | Setup-unavailable placeholder when the debug setup gate is incomplete |
| `/home` | Beranda placeholder; branch 0 |
| `/budget` | Anggaran placeholder; branch 1 |
| `/budget/manage` | Nested placeholder for branch-stack verification |
| `/activity` | Aktivitas placeholder; branch 2 |
| `/account` | Akun placeholder with functioning appearance selection; branch 3 |
| `/account/about` | Nested placeholder for branch-stack verification |
| Unknown path | Neutral unavailable view with safe return; raw URI is never displayed |

`StatefulShellRoute.indexedStack` owns four navigator keys. Visual indices 0/1/3/4 map to branches 0/1/2/3. Index 2 opens Quick Add through the root navigator; it has no route, branch or FAB. Re-selecting a tab returns to its branch root. Switching tabs preserves stacks and scroll positions. Back dismisses the modal first, then the active nested route; a branch root delegates exit to Android.

Quick Add supports close, scrim, downward drag and Back. Choices return a typed result and truthful “form not available” feedback without changing the originating tab. Focused forms are M1B work. The two nested placeholder routes exercise navigation only and do not imply implemented budget/account features.

While bootstrap loads, only implemented allowlisted paths may be deferred, without query payloads. Ready preview can resume that destination. Guard transitions replace protected navigation. There is no owner, authentication token, database initialization or cloud replay; M5/M6 must replace this boundary with real ownership and storage gates. `kDebugMode` plus the build-mode policy prevent fixtures from being enabled in profile/release, even by overriding the build-mode provider in such artifacts. Tests exercise restrictive release/profile policies in a debug test process; they are not release APK acceptance tests.

## Appearance and dependencies

`shared_preferences` 2.5.6 became a direct dependency at the already-locked version; all other resolved versions remain unchanged. `SharedPreferencesAsync` stores only `cashflow.appearance` (`system`, `light`, `dark`) using the platform preference backend. No environment variables or credentials are required. Failed writes retain the saved theme; serialized writes prevent an older choice from winning. Bootstrap waits for the initial read, and subsequent theme changes do not reset navigation.

M1A's system/light/dark choice is device-local. The proposed future `profiles.appearance` schema currently allows light/dark only. That field is not created or written here; reconcile its product/sync semantics before M2/M5 integration rather than silently changing the schema. Preference storage is unsuitable for financial records or secrets. [Plugin documentation](https://pub.dev/packages/shared_preferences)

## Verification and remaining work

Actual command/device results are recorded in [TASKS](TASKS.md). The frozen design checksum must remain `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`. No FigCraft document session was connected; implementation inspection used the frozen component exports (buttons, inputs, navigation and Quick Add) and token/navigation documentation.

Tests cover all 23 colors in both themes, nine text styles, system/explicit theme behavior, preference restart/order/failure, exactly four branches/five targets, independent stacks and scroll, modal dismissal and active-tab preservation, Back, unknown routes, bootstrap retry/deferred paths, fixture restrictions, accessible actions/password visibility, integer input, disabled submission, 360/390 widths at 200% text and keyboard/reduced-motion behavior. Preference unit tests use an injected store; Android restart verification separately checks native persistence.

M1B remains responsible for four complete compositions, balance/wallet/transaction/category/budget widgets, detailed forms and comparison against full-screen exports. Full TalkBack traversal, predictive Back on a newer Android API, physical-device testing, release signing and all finance/auth/sync checks remain later gates. These placeholders are not production-ready finance screens. No commit or push is part of M1A.
