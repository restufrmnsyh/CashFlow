# M5C Flutter Implementation Screenshots (Headless Widget Captures)

Captured and visually inspected on 14 December 2026 from the real Flutter widget tree (`CashFlowApp` + GoRouter + Riverpod + Drift in-memory owner store) rendered headlessly on Linux using Flutter's rasterizer at `390 × 844` logical pixels (`2.0x` pixel ratio = `780 × 1688` PNG) with bundled `Inter-Variable.ttf` and SDK `MaterialIcons-Regular.otf`.

> **Evidence boundary:** These are real rendered Flutter implementation captures (not FigCraft exports or generated mockups), **not** native Android emulator/device `adb screencap` captures. Native Android runtime verification on a real device/emulator with hosted staging remains a separate post-M5C gate.

## Capture Inventory

| Capture | Theme | Route | Frozen FigCraft Reference |
|---|---|---|---|
| [01 Onboarding Welcome (light)](01-onboarding-welcome-light.png) | Light | `/onboarding` | `../../exports/onboarding/light/1406-selamat-datang-di-cashflow.png` (`#1406`) |
| [02 Onboarding Welcome (dark)](02-onboarding-welcome-dark.png) | Dark | `/onboarding` | `../../exports/onboarding/dark/1406-selamat-datang-di-cashflow.png` (`#1406`) |
| [03 Onboarding Profile (light)](03-onboarding-profile-light.png) | Light | `/onboarding/profile` | `../../exports/onboarding/light/1414-profil-pribadi.png` (`#1414`) |
| [04 Onboarding Profile Validation (light)](04-onboarding-profile-validation-light.png) | Light | `/onboarding/profile` | `../../exports/onboarding/light/1438-profil-nama-kosong.png` (`#1438`) |
| [05 First Wallet Setup (light)](05-onboarding-wallet-light.png) | Light | `/onboarding/wallet` | `../../exports/onboarding/light/1422-dompet-pertama.png` (`#1422`) |
| [06 First Wallet Setup (dark)](06-onboarding-wallet-dark.png) | Dark | `/onboarding/wallet` | `../../exports/onboarding/dark/1422-dompet-pertama.png` (`#1422`) |
| [07 Onboarding Completion (light)](07-onboarding-complete-light.png) | Light | `/onboarding/complete` | `../../exports/onboarding/light/1430-penyiapan-selesai.png` (`#1430`) |
| [08 Edit Profile (light)](08-edit-profile-light.png) | Light | `/account/profile` | `../../exports/account/light/2368-edit-profil.png` (`#2368`) |
| [09 Account Security (light)](09-account-security-light.png) | Light | `/account/security` | `../../exports/account/light/2384-keamanan-akun.png` (`#2384`) |
| [10 Account Security (dark)](10-account-security-dark.png) | Dark | `/account/security` | `../../exports/account/dark/2384-keamanan-akun.png` (`#2384`) |
| [11 Change Password (light)](11-change-password-light.png) | Light | `/account/security/password` | `../../exports/account/light/2376-ubah-kata-sandi.png` (`#2376`) |

## Visual Review Notes

- **Typography & tokens:** Inter typography, indigo brand tokens, dark/light semantic surface/border/ink roles, and hero card colors (`hero`/`onHero`/`heroSoft`/`heroLine` on `#1430`) match `docs/DESIGN_TOKENS.md` and the frozen PNG exports.
- **Honest local-only disclosures:** `#1406` and `#1430` include concise local-only / pending cloud sync disclosures so users are never misled into assuming M6 cloud synchronization is active.
- **No dead CTAs:** `#2384` shows only the active sign-in method (`Email dan kata sandi`) and working `Kata sandi -> Ubah` action; deferred Google Sign-In, email change, MFA, and account deletion are intentionally omitted.
- **Accessibility & responsiveness:** Automated widget tests (`mobile/test/features/onboarding/m5c_onboarding_profile_security_ui_test.dart`) separately verify all M5C screens across `360 dp` and `390 dp` widths, `1.0x` and `2.0x` text scale, light and dark themes, keyboard insets, and `>= 48 dp` touch targets with zero overflow.
