# M7 Release Readiness & Physical Android Acceptance

**Status:** **M7 complete — `v1.0.0+1` staging Release Candidate verified on physical Android 16 (25 December 2026).** Production environment (`CASHFLOW_ENV=production`) remains fail-closed pending dedicated production Supabase provisioning and Google Play release rollout.

---

## 1. Release Candidate Artifact & Signing Summary

| Field | Value |
| --- | --- |
| Application ID | `com.restufrmnsyh.cashflow` |
| Version | `1.0.0+1` (`versionName=1.0.0`, `versionCode=1`) |
| Hardening baseline commit | `dd078ce6e1b50125aed78cb325101b3416738104` (`dd078ce`) |
| Pre-close UI polish commit | `69a5a3fa127836626012a347b93ca9d240846c64` (`69a5a3f`) |
| Initial RC APK (`dd078ce`) | `69,064,061` bytes (`65.9 MB`), SHA-256 `c2031dae255cd3439a75a535257f272b47d5fb8e6f5156e58387ccae9ab4847f` |
| Final post-polish RC APK (`69a5a3f`) | `69,096,829` bytes (`65.9 MB`), SHA-256 `ee972ede9e98e8a34563b7650b07b4da1df248220f263a98a169236a224e923e` |
| Build mode | Signed R8 release APK (`flutter build apk --release --no-pub`, `0` missing-class errors) |
| Signing scheme & key | APK Signature Scheme v2, RSA 2048-bit upload keystore (stored outside Git) |
| Signing certificate DN | `CN=Muhammad Restu Firmansyah, OU=CashFlow, O=Personal, L=Cilacap, ST=Central Java, C=ID` |
| Signing certificate SHA-256 | `efec2a2e5f51c2e48e5c5f405d56c71808b3ffb9cd6e4afe56318eb173f0b329` |
| Target staging backend | `cashflow-staging` (`ccbskebmstxblwzcgaua`), read-only verification |
| Offline Flutter gate (`69a5a3f`) | `dart format`: `200 files, 0 changed`; `flutter analyze --no-pub`: `0 issues`; `flutter test --no-pub`: **`389 passed, 0 failed, 15 skipped`** |

---

## 2. Manifest, Binary & Permission Audit

Verified via `apksigner verify --verbose` and `aapt2 dump` on `app-release.apk`:

| Audit Check | Expected | Observed | Status |
| --- | --- | --- | :---: |
| Package ID | `com.restufrmnsyh.cashflow` | `com.restufrmnsyh.cashflow` | **PASS** |
| Version | `versionName=1.0.0`, `versionCode=1` | `1.0.0` / `1` | **PASS** |
| APK Signature | Non-debug upload key, v2 valid | v2 RSA 2048-bit (`efec2a2e...329`) | **PASS** |
| `android:debuggable` | `false` / absent | Absent (`false`) | **PASS** |
| `android:allowBackup` | `false` | `false` | **PASS** |
| `android:usesCleartextTraffic` | `false` | `false` | **PASS** |
| Permissions | Single `INTERNET` permission | Only `android.permission.INTERNET` | **PASS** |
| R8 shrinking & obfuscation | Zero missing-class errors | Clean R8 build (`65.9 MB`) | **PASS** |
| Keystore & secrets hygiene | Outside Git (`key.properties`, `*.jks`) | Gitignored; `0` secrets committed | **PASS** |

---

## 3. Physical Device Acceptance Checklist — iQOO Z10R 5G

- **Device:** iQOO Z10R 5G (`I2505`), Android 16 (API 36), `1080 × 2392`.
- **Execution mode:** Read-only acceptance against `cashflow-staging` QA fixture, followed by in-place `adb install -r` re-verification of commit `69a5a3f`.

| Scenario | Status | Verified Evidence & Notes |
| --- | :---: | --- |
| Cold-start dark splash | **PASS** | Dark `#121420` native launch background with zero bright white flash ([m7-06-dark-splash.png](../design/implementation/m7-runtime/m7-06-dark-splash.png)). |
| Sign-in & Keystore persistence | **PASS** | Authenticated session survived force-stop, cold relaunch, and `adb install -r` upgrade (validates `flutter_secure_storage` R8 rules). |
| Initial cloud replay & financial totals | **PASS** | Replayed `12` root entities cleanly through initial cursor `13 / 13` onto **Beranda**: `Total saldo Rp3.322.500`, `Tunai QA Rp525.000`, `Bank QA Rp2.797.500`, `Pemasukan Rp2.000.000`, `Pengeluaran Rp177.500`, `Budget Makan QA Rp175.000 / Rp300.000 (58,3%)`, `Transfer Rp200.000 (Biaya Rp2.500)`, `0` duplicates, `0` pending outbox, `0` open conflicts ([m7-01](../design/implementation/m7-runtime/m7-01-beranda-dark.png), [m7-02](../design/implementation/m7-runtime/m7-02-anggaran-dark.png), [m7-03](../design/implementation/m7-runtime/m7-03-aktivitas-dark.png)). |
| Zero milestone jargon & Sync Center copy | **PASS** | Zero visible `M5*`/`M6*`/`M7` jargon; Sync Center displays `"Tersinkron"`, `"Mode sinkronisasi: Otomatis di latar depan"`, and the updated auto-sync footnote ([m7-04](../design/implementation/m7-runtime/m7-04-sync-center-dark.png), [m7-05](../design/implementation/m7-runtime/m7-05-sync-center-details-dark.png)). |
| Offline honesty & `>30s` foreground resume recovery | **PASS** | Airplane mode failed honestly without claiming `"Tersinkron"`; restoring network and resuming after `>35s` auto-recovered back to `"Tersinkron"` with updated `WIB` timestamp without manual tap. |
| Light/Dark theme switching & `200%` font scale | **PASS** | Clean live switching between Dark and Light themes and `200%` system font scale with zero `RenderFlex` overflow or clipping ([m7-07](../design/implementation/m7-runtime/m7-07-sync-center-font200.png), [m7-08](../design/implementation/m7-runtime/m7-08-sync-center-light.png), [m7-09](../design/implementation/m7-runtime/m7-09-sync-center-details-light.png), [m7-10](../design/implementation/m7-runtime/m7-10-beranda-light.png)). |
| Predictive Back navigation | **PASS** | Smooth system Back handling across sub-screens and confirmation guards with zero crashes. |
| UI polish 1 — Account `Sinkronisasi` pill (`69a5a3f`) | **PASS** | Account menu row displays green `• Tersinkron` pill matching live sync state rather than hardcoded `• Lokal` ([m7-11](../design/implementation/m7-runtime/m7-11-akun-sync-subtitle-dark.png)). |
| UI polish 2 — Floating SnackBar (`69a5a3f`) | **PASS** | Read-only `"Perbarui data cloud"` (`Operasi diunggah: 0.`) renders elevated dark `#252A3F` floating SnackBar at bottom with `3s` auto-dismiss and zero `AppBar` shift ([m7-12](../design/implementation/m7-runtime/m7-12-floating-snackbar-dark.png)). |
| UI polish 3 — `"Buang perubahan?"` dialog (`69a5a3f`) | **PASS** | Edit profil back-confirm renders full-width destructive `FilledButton` (`"Buang perubahan"`) + `TextButton` (`"Lanjut mengisi"`) with `10dp` gap and `48dp` targets; discarding returns cleanly with `0` mutations ([m7-13](../design/implementation/m7-runtime/m7-13-dialog-buang-perubahan-dark.png)). |
| Logcat runtime & R8 stability | **PASS** | `0` `FATAL EXCEPTION`, `ClassNotFoundException`, `NoSuchMethodError`, `RenderFlex overflowed`, or Flutter/CashFlow exceptions across acceptance and post-polish runs. |
| TalkBack live audio traversal | **MANUAL / SKIPPED** | Deferred from this physical pass per user scope; structural accessibility labels, semantic descriptions, and `>= 48dp` touch targets were verified via `uiautomator` dumps and widget tests (`360dp × 200%`). |

---

## 4. Option A Release-Gating Statement

CashFlow ships with **Option A fail-closed release gating** in `mobile/lib/core/config/sync_push_policy.dart`:
- Release staging verification required explicit `--dart-define` opt-in (`CASHFLOW_ENV=staging` + owner allowlist + M6A–M6D staging flags) enforced independently at both Flutter and PostgreSQL layers.
- **`CASHFLOW_ENV=production` remains fail-closed** (zero fallback to staging credentials or endpoints) until a dedicated production Supabase project, production migrations, and production rollout policy are formally provisioned.

---

## 5. Post-RC Production Rollout Backlog

1. Provision dedicated production Supabase project (isolated PostgreSQL 17, GoTrue SMTP/OTP templates, RLS migrations, and production backup policy).
2. Prepare Google Play Store listing assets, privacy policy URL, Play App Signing enrollment, and signed Android App Bundle (`.aab`) upload.
3. Run a dedicated full TalkBack audio traversal pass on a physical Android device prior to public Play Store promotion.
4. Optional future roadmap (post-MVP): Supabase Realtime WebSockets, OS WorkManager background sync, server journal/receipt pruning, and Google Sign-In.

---

## 6. Archived Evidence & References

- [M7 runtime screenshots README (13 captures)](../design/implementation/m7-runtime/README.md)
- [M7 runtime screenshots JSON manifest](../design/implementation/m7-runtime/manifest.json)
- [CHANGELOG (v1.0.0+1)](../CHANGELOG.md)
- [Testing & Verification Ledger](TESTING.md)
- [Milestone Record](TASKS.md)
