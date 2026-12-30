<div align="center">

<img src="branding/readme/cashflow-logo-readme.png" alt="Logo Resmi CashFlow — Flow Rupiah" width="144" height="144" />

# CashFlow

### *Kendalikan arus, tentukan arah.*

Aplikasi keuangan pribadi Android untuk pengguna Indonesia: multi-dompet, pencatatan pemasukan & pengeluaran, transfer berbiaya kanonik, anggaran bulanan, dan *Safe-to-Spend* harian dengan arsitektur *offline-first* berbasis Rupiah integer.

[![Platform Android 7.0+](https://img.shields.io/badge/Platform-Android%207.0%2B-168566?style=flat-square&logo=android&logoColor=white)](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.3)
[![Flutter 3.50](https://img.shields.io/badge/Flutter-3.50-02569B?style=flat-square&logo=flutter&logoColor=white)](mobile/pubspec.yaml)
[![Release v1.0.3](https://img.shields.io/badge/Release-v1.0.3-3734A8?style=flat-square&logo=github&logoColor=white)](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.3)

[**Unduh CashFlow v1.0.3 (Android APK)**](https://github.com/restufrmnsyh/CashFlow/releases/download/v1.0.3/CashFlow-v1.0.3-android-release.apk) &nbsp;·&nbsp; [Halaman GitHub Releases](https://github.com/restufrmnsyh/CashFlow/releases/latest) &nbsp;·&nbsp; [Verifikasi SHA-256](#petunjuk-instalasi--verifikasi-sha-256)

</div>

---

**M0, M1 (M1A + M1B), M2 (M2A + M2B), M3 (M3A + M3B + M3C + [M3 Stabilization](docs/M3_STABILIZATION.md)), and M4 (M4A + M4B + M4C + [M4 Stabilization](docs/M4_STABILIZATION.md)) are complete and verified on Android API 30. M5 (Authentication & Supabase Integration) development is complete: M5A (Supabase Database Foundation & Row-Level Security) is complete and verified on local PostgreSQL 17 and hosted `cashflow-staging`; M5B (Flutter Email Authentication, Session Lifecycle & Owner Isolation) passed its development gate on Android API 30 (`be4cb2a`); and M5C (Onboarding Ownership, Profile Management & Account Security) implementation is complete and verified on Linux/Docker (`320 passed / 11 skipped` offline, `9/9` M5B + `2/2` M5C real local GoTrue/PostgreSQL/PostgREST/Mailpit E2E, `101/101` live auth+onboarding, `0` analysis issues, `11` headless Flutter widget captures). Android staging onboarding, finance, profile, and offline persistence have passed. Hosted password change, recovery, and final session verification passed after the current-password setting correction. The documented hosted limitations and physical-device release checks remain open.** M1B implements the four main screens, integer debug fixtures, reusable financial widgets, search/filter flows, persistent appearance and guarded Quick Add form previews (`ccd362a`). M2A implements the owner-scoped Drift/SQLite schema v1 (`7f83bc6`), and M2B adds financial domain utilities, typed errors, the shared `AtomicMutationWriter`, reactive `FinancialQueryService`, all seven owner-scoped repositories, and Riverpod DI providers (`b961ff7`). M3A–M3C wire real offline-first Wallets, Categories, Income/Expense Transactions, and Canonical Transfers (`11c9d73`, `78ccc9c`, `c82c2e0`), stabilized and verified on Android API 30 (`d9cec45`). M4A replaces M1 preview fixtures on Beranda and Aktivitas (`d5c0b7e`), M4B implements live Monthly Budget Management (`8190aa2`), M4C implements live Safe-to-Spend (`27b8d1a`), and M4 Stabilization completes the Post-M4 Android Quality Gate (`a2c090e`). M5A deploys and verifies the cloud PostgreSQL 17 schema (8 domain tables + 3 cloud sync metadata tables), forced RLS policies, least-privilege grants, pgTAP/SQL integrity suites, and hosted PostgREST/GoTrue security verification (`9264bce`, `8f1b8c6`). M5B migrates the Android Application ID to `com.restufrmnsyh.cashflow`, replaces plaintext SharedPreferences session storage with Android Keystore-backed `flutter_secure_storage`, implements full email/OTP/recovery/logout flows (`lib/features/auth/`), enforces fail-closed password recovery, monotonic session-generation guards, 5s transport-cancelled remote logout, unified revocation barriers, and deterministic owner-DB teardown. M5C adds the fail-closed ownership/bootstrap guard (`lib/core/config/onboarding_bootstrap_policy.dart`, `lib/features/onboarding/`), RLS-enforced 11-table remote cloud footprint probe, single-transaction atomic onboarding (`profiles` + first active wallet + `outbox_dependencies`), live Profile Management (`/account/profile`), and provider-supported Account Security / Change Password (`/account/security`, `/account/security/password`), while keeping cloud financial sync disabled until M6. [M1B inventory](docs/M1B_IMPLEMENTATION.md) · [Reviewed screenshots](design/implementation/m1/README.md) · [M2A database](docs/M2A_DATABASE.md) · [M2B repositories](docs/M2B_REPOSITORIES.md) · [M3A wallets & categories](docs/M3A_WALLETS_CATEGORIES.md) · [M3B transactions](docs/M3B_TRANSACTIONS.md) · [M3C transfers](docs/M3C_TRANSFERS.md) · [M3 Stabilization](docs/M3_STABILIZATION.md) · [M4A dashboard & activity](docs/M4A_DASHBOARD_ACTIVITY.md) · [M4B budgets](docs/M4B_BUDGETS.md) · [M4C Safe-to-Spend](docs/M4C_SAFE_TO_SPEND.md) · [M4 Stabilization](docs/M4_STABILIZATION.md) · [M5A Supabase foundation](docs/M5A_SUPABASE_FOUNDATION.md) · [M5A hosted verification](docs/M5A_HOSTED_VERIFICATION.md) · [M5B authentication](docs/M5B_AUTHENTICATION.md) · [M5B Stabilization and hosted QA](docs/M5B_STABILIZATION.md) · [M5B Final Verification](docs/M5B_FINAL_VERIFICATION.md) · [M5B Final Hardening](docs/M5B_FINAL_HARDENING.md) · [M5C onboarding & account security](docs/M5C_ONBOARDING_ACCOUNT_SECURITY.md) · [M5C widget captures](design/implementation/m5c/README.md) · [Milestone record](docs/TASKS.md)

The M5 development milestone is complete (`a2ac562`). **M6 (M6A–M6D) development sign-off: PASS** (`843e9d5`) — **M6A** (`cf8eeeb`, 18 December 2026), **M6B** (`163bef6`, 21 December 2026), **M6C** (`a0590f5`, 23 December 2026), and **M6D Option A — Foreground Auto-Sync Orchestration** (`18540ad` / `843e9d5`, 24 December 2026). **M7 complete — `v1.0.0+1` staging Release Candidate verified on physical Android 16 (25 December 2026).** **M8 (M8A + M8B) COMPLETED & CLOSED (29 December 2026) — Production Infrastructure (`cashflow-production` / `nmxgucwxxyvhghxwdmou`, PostgreSQL `17.12`, Atomic All-5 `5/5` migrations / `215/215` statements parity, `14/14` post-cleanup SQL PASS) and Signed Production Android Release `v1.0.0` (`1.0.0+2`, Option C controlled server-allowlisted rollout, `405 passed / 0 failed / 15 skipped` offline Flutter tests, physical Android 16 QA PASS, TalkBack live audio traversal skipped by user scope) published via GitHub Releases.** Production sync allowlist ships empty (`0` rows, deny-by-default — controlled rollout, not open cloud sync for all public accounts); interim Gmail SMTP, TalkBack live audio traversal, Google Sign-In, Supabase Realtime WebSockets, journal/receipt pruning, and OS WorkManager remain documented limitations / deferred post-MVP. [M8B production release](docs/M8B_PRODUCTION_RELEASE.md) · [M8A production deployment](docs/M8A_PRODUCTION_DEPLOYMENT.md) · [M7 release readiness](docs/M7_RELEASE_READINESS.md) · [CHANGELOG](CHANGELOG.md) · [M7 physical Android captures](design/implementation/m7-runtime/README.md) · [M5B Android reverification](docs/M5B_FINAL_ANDROID_VERIFICATION.md) · [M5C Android and hosted QA](docs/M5C_ANDROID_HOSTED_VERIFICATION.md) · [M6A protocol and local tests](docs/M6A_SERVER_PROTOCOL_PUSH_SYNC.md) · [M6A Android and hosted verification](docs/M6A_ANDROID_HOSTED_VERIFICATION.md) · [M6B initial replay & incremental pull](docs/M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md) · [M6B Android and hosted verification](docs/M6B_ANDROID_HOSTED_VERIFICATION.md) · [M6C conflict resolution](docs/M6C_CONFLICT_RESOLUTION.md) · [M6C Android and hosted verification](docs/M6C_ANDROID_HOSTED_VERIFICATION.md) · [M6D foreground auto-sync](docs/M6D_AUTO_SYNC.md)

## Download (Android APK)

Unduh rilis production resmi CashFlow untuk Android melalui **GitHub Releases**:

- **Halaman rilis terbaru:** [GitHub Releases — Latest](https://github.com/restufrmnsyh/CashFlow/releases/latest) ([`v1.0.3`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.3) · rilis sebelumnya: [`v1.0.2`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.2), [`v1.0.1`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.1), [`v1.0.0`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.0))
- **Unduh langsung APK (`v1.0.3` / `1.0.3+5`, `96.70 MB`):** [CashFlow-v1.0.3-android-release.apk](https://github.com/restufrmnsyh/CashFlow/releases/download/v1.0.3/CashFlow-v1.0.3-android-release.apk)
- **Berkas checksum SHA-256:** [CashFlow-v1.0.3-android-release.apk.sha256](https://github.com/restufrmnsyh/CashFlow/releases/download/v1.0.3/CashFlow-v1.0.3-android-release.apk.sha256)

| Detail Rilis | Nilai |
|---|---|
| Versi | `v1.0.3` (`versionName: 1.0.3`, `versionCode: 5`) |
| Application ID | `com.restufrmnsyh.cashflow` |
| Minimum Android | Android 7.0 (API 24) atau lebih baru (teruji pada Android 16 / API 36) |
| Ukuran APK | `101,396,167` bytes (`96.70 MB`, signed R8 APK v2 termasuk model OCR ML Kit offline & ekspor rekap `.xlsx` native) |
| SHA-256 APK | `1fb03f952c1dee387b6f6b4e9595d7f1eaeb6df7ec33523006284dbb775c6005` |
| Kompatibilitas Upgrade | Upgrade *in-place* langsung dari `v1.0.0+2` / `v1.0.1+3` / `v1.0.2+4` (Application ID & upload signing certificate identik; tidak perlu uninstall) |
| Kebijakan Sinkronisasi | **Option C (Controlled Rollout)** — allowlist server default kosong (`0` baris, *deny-by-default*); sinkronisasi cloud bukan akses terbuka untuk semua akun publik dan memerlukan otorisasi administrator server |

### Petunjuk Instalasi & Verifikasi SHA-256

1. Unduh `CashFlow-v1.0.3-android-release.apk` (dan opsional `.sha256`) dari tautan di atas.
2. Verifikasi integritas berkas APK sebelum memasang (pastikan hash cocok 100% dengan `1fb03f952c1dee387b6f6b4e9595d7f1eaeb6df7ec33523006284dbb775c6005`):
   - **Windows (PowerShell):**
     ```powershell
     (Get-FileHash .\CashFlow-v1.0.3-android-release.apk -Algorithm SHA256).Hash.ToLower()
     ```
   - **Linux:**
     ```bash
     sha256sum -c CashFlow-v1.0.3-android-release.apk.sha256
     ```
   - **macOS:**
     ```bash
     shasum -a 256 CashFlow-v1.0.3-android-release.apk
     ```
3. Pindahkan/buka berkas APK di perangkat Android, izinkan instalasi dari sumber tidak dikenal (*Install unknown apps*) untuk browser/file manager Anda bila diminta, lalu pasang (atau perbarui langsung di atas versi sebelumnya tanpa uninstall).

> **Catatan rilis:** Email OTP/autentikasi saat ini menggunakan konfigurasi Gmail SMTP sementara. Pengujian traversal audio TalkBack dilewati atas ruang lingkup pengguna pada rilis ini (label semantik struktural & target sentuh `>= 48dp` telah diverifikasi).

## Filosofi Logo

Logo resmi **Flow Rupiah** (*"Kendalikan arus, tentukan arah."*) merangkum identitas produk CashFlow:

- **Huruf F** melambangkan *Flow* atau arus keuangan harian.
- **Simbol Rp** mempertegas identitas pengelolaan keuangan Rupiah bagi pengguna Indonesia.
- **Dua aliran** merepresentasikan keseimbangan antara pemasukan dan pengeluaran.
- **Hijau mint (`#65D6AF`)** melambangkan pertumbuhan finansial yang sehat.
- **Indigo (`#3734A8`)** melambangkan stabilitas dan kepercayaan.

Master aset vector SVG, PNG resolusi tinggi, varian monokrom, dan panduan *safe zone* tersedia di [branding/README.md](branding/README.md).

## Start here

- [Design freeze and review evidence](docs/DESIGN_FREEZE.md)
- [Project context and MVP scope](docs/PROJECT_CONTEXT.md)
- [Implementation milestones M0–M8](docs/TASKS.md)
- [M8A production infrastructure & deployment](docs/M8A_PRODUCTION_DEPLOYMENT.md)
- [M8B production release & physical Android QA](docs/M8B_PRODUCTION_RELEASE.md)
- [Rules for future coding agents](AGENTS.md)

## Design

Editable source: [design/CashFlow.figcraft](design/CashFlow.figcraft), version `v1.0-design.5`. Open with FigCraft; use named starting points in [PROTOTYPE_FLOW](docs/PROTOTYPE_FLOW.md). Screenshots are references, not flattened replacements for editable layers.

[PNG/SVG exports](design/exports/) include both themes, component references and native vectors. The [manifest](design/exports/manifest.json) maps every PNG to its source node, feature and mode. [Audit metadata](design/exports/audit.json) records counts, arithmetic, static graph and contrast checks. Prior presenter captures remain in `design/previews/phase-4/`.

## Product and stack

MVP: authentication, short onboarding, wallet/category management, income and expenses, transfers with fees, dashboard, monthly budgeting, Safe-to-Spend, transaction history, settings/dark mode, local persistence and a safe cloud synchronization foundation. Navigation: Beranda | Anggaran | Tambah | Aktivitas | Akun; Tambah is a centered modal action.

Planned stack: Flutter/Dart, Riverpod, GoRouter, Drift/SQLite, Supabase Auth/PostgreSQL/RLS, atomic outbox and incremental sync, Git. Amounts are integer rupiah. Google Sign-In and advanced cloud automation may be deferred; no integration is claimed to exist yet.

## Repository

```text
branding/                 Master brand assets Flow Rupiah (SVG, PNG resolusi tinggi, monokrom, badge README; tidak dibundel ke APK)
design/CashFlow.figcraft   Editable source
design/exports/           Light/dark references, SVG icons, manifest and audit
design/previews/          Existing design/presenter evidence
design/implementation/    Reviewed M1, M3, M4, M5B, M6A, M6B, M6C, M6D, M7 runtime & M5C widget implementation screenshots
CHANGELOG.md              Release notes covering M0–M9C (`v1.0.3` / `1.0.3+5`)
docs/                     Design and implementation contracts
AGENTS.md                 Future-agent working rules
.env.example              Public Supabase client placeholder template (no secrets)
supabase/                 Supabase CLI config, OTP templates, PostgreSQL migrations, RLS, M6A push, M6B pull & M6C conflict RPCs, pgTAP, HTTP & concurrency tests
mobile/                   Android Flutter app, Drift schema v1, repositories, M3/M4 financial UI, M5B auth, M5C onboarding/profile/security, M6A–M6D sync, conflict resolution & foreground auto-sync, and test suites
```

`mobile/lib/main.dart` starts Riverpod and `CashFlowApp`. `lib/core/config/` owns explicit `--dart-define` Supabase client environment resolution (`local`/`staging`/`production`, zero production fallback to staging), fail-closed M5C local-onboarding authorization policy (`onboarding_bootstrap_policy.dart`), and fail-closed M6A push / M6B pull / M6C conflict-resolution / M6D foreground auto-sync rollout policies (`sync_push_policy.dart`); `lib/core/sync/` owns cross-runtime canonical JSON/SHA-256 (`sync_crypto.dart`), `protocol_version = 1` push & `accept_remote` envelope/receipt contracts (`sync_protocol.dart`), and strict pull page/snapshot validation (`sync_pull_protocol.dart`); `lib/core/theme/` and `lib/core/routing/` own tokens and navigation (including owner-scoped `/account/sync/conflicts/:id`); `lib/core/constants/`, `lib/core/errors/`, `lib/core/utils/`, and `lib/core/database/` own financial limits, typed failures, `NegativeBalanceConsent`, safe error messages, integer/Jakarta date utilities, owner-scoped Drift/SQLite schema v1, `AtomicMutationWriter`, and `FinancialQueryService`; `lib/shared/providers/repository_providers.dart` exposes all seven owner-scoped feature repositories (`settings`, `wallets`, `categories`, `transactions`, `transfers`, `budgets`, `safe_to_spend`) and reactive `pendingSyncCountProvider`; `lib/shared/widgets/` and `lib/shared/models/` own shared controls, visual catalogs, entity pickers, and canonical financial rows; `lib/features/auth/` owns email/password & 6-digit OTP authentication, fail-closed recovery, Android Keystore-backed session storage, active sync cancellation before DB teardown, observed sync-revocation escalation, and deterministic owner-DB teardown (M5B + M6A/M6B hooks); `lib/features/onboarding/` owns the fail-closed ownership/bootstrap guard (M5C local onboarding + M6B initial cloud replay gate) and 4-step local onboarding UI (`#1406`/`#1414`/`#1422`/`#1430`); `lib/features/settings/` owns live Profile Management (`#2368`), Account Security (`#2384`), and Change Password (`#2376`) with reauthentication nonce support (M5C); `lib/features/synchronization/` owns `OutboxStore`, `PullStore`, `ConflictResolutionStore`, `PullConflictEvidenceStore`, socket-cancellable `SupabaseSyncPushTransport` (push + pull), serialized `SyncPushWorker`, `SyncAutoCoordinator`, `ActiveSyncWorkerTracker`, `SyncCenterController`, `ConflictResolutionController`, honest `/account/sync` status UI, and FigCraft `#2351`/`#2359` `/account/sync/conflicts/:id` conflict comparison UI (M6A–M6D); `lib/features/dashboard/`, `lib/features/budgets/`, `lib/features/activity/`, `lib/features/safe_to_spend/`, `lib/features/wallets/`, `lib/features/categories/`, `lib/features/transactions/`, and `lib/features/transfers/` provide live repository-backed Beranda, Anggaran, Aktivitas, Safe-to-Spend, wallet/category management, income/expense CRUD, and canonical transfer flows (M3 + M4). Release/profile policies disable preview financial data and debug owner identity. Under Option C controlled rollout, production builds require explicit `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` opt-in (default `false`, fail-closed) to enable M6A–M6D atomically, while PostgreSQL `cashflow_sync.sync_authorized_owners` enforces server-side per-owner authorization (`0` rows deny-by-default). Staging sync features require explicit staging opt-in and owner authorization at both the Flutter and PostgreSQL boundaries.

The Android display name is **CashFlow**, the Dart package is `cashflow`, and the permanent Android application ID is **`com.restufrmnsyh.cashflow`** (with PKCE callback URI `com.restufrmnsyh.cashflow://auth-callback`). Git uses `main`, with `origin` configured as `https://github.com/restufrmnsyh/CashFlow.git`.

## Specifications

| Document | Purpose |
|---|---|
| [DESIGN_TOKENS](docs/DESIGN_TOKENS.md) | Actual colors, type, dimensions, motion and Flutter mappings |
| [ARCHITECTURE](docs/ARCHITECTURE.md) | Feature structure, providers, repositories and data flow |
| [DATABASE_SCHEMA](docs/DATABASE_SCHEMA.md) | Local/cloud entities, ownership, constraints and migrations |
| [BUSINESS_RULES](docs/BUSINESS_RULES.md) | Canonical posting, integer rounding, archive and test examples |
| [SYNC_SPECIFICATION](docs/SYNC_SPECIFICATION.md) | Idempotency, reliable cursor, conflicts and lifecycle |
| [NAVIGATION](docs/NAVIGATION.md) | Routes, guards, four branch stacks and modals |
| [TESTING](docs/TESTING.md) | Executed foundation checks and future financial/device requirements |

## Android development

M0 environment -> M1A themes/navigation -> M1B main screens/visual verification -> M2A local database schema & infrastructure -> M2B repositories & financial integrity -> M3 financial entry -> M4 summaries/budgets -> M5 real authentication -> M6 safe synchronization -> M7 device testing/release. Finish local financial correctness before enabling cloud mutation.

From the repository root in PowerShell, select the project-local SDKs if using the original Windows workstation. On another machine (including Linux/Antigravity), install a compatible Flutter stable / Dart 3.14.0 SDK and run checks from `mobile/`.

| Workstation tool | Verified version |
|---|---|
| Flutter stable / Dart | 3.50.1 (Windows M0/M1) / 3.50.0 (Linux M2A–M5B) — Dart 3.14.0 |
| Android compile platform / build-tools / command-line tools | API 36 / 36.0.0 / 22.0 (Windows M0/M1) |
| Android platform-tools / emulator / NDK / CMake / Gradle wrapper | 37.0.3 / 37.3.10 / 28.2.13676358 / 3.22.1 / 9.5.0 (Windows M0/M1) |
| JDK / Git | Oracle JDK 22.0.2 (Windows) / OpenJDK 21.0.13 (Linux) |

| Direct dependencies | Versions resolved in the application lockfile |
|---|---|
| Flutter UI and state | material_ui 1.12.0, flutter_riverpod 3.5.0, go_router 18.1.5 |
| Storage, preferences and cloud SDK | drift 2.35.4, drift_flutter 0.3.1, sqlite3 3.9.2, path 1.9.1, path_provider 2.1.6, shared_preferences 2.5.6, flutter_secure_storage 11.2.0, supabase_flutter 2.18.3, http 1.6.0 |
| Formatting and presentation | intl 0.20.3, uuid 4.6.0, google_fonts 9.0.0, fl_chart 1.3.2 |
| Development | drift_dev 2.35.3, build_runner 2.17.1, flutter_lints 6.0.0, flutter_test from Flutter 3.50.x |

```powershell
$cashFlowRoot = (Get-Location).Path
$env:Path = "$cashFlowRoot\.tooling\flutter\bin;$env:Path"
$env:ANDROID_HOME = "$cashFlowRoot\.tooling\android-sdk"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:ANDROID_AVD_HOME = "$cashFlowRoot\.tooling\avd"
$env:JAVA_HOME = 'C:\Program Files\Java\jdk-22'
$env:PUB_CACHE = "$cashFlowRoot\.tooling\pub-cache"
Set-Location mobile
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
flutter devices
# Replace DEVICE_ID with the Android device ID printed above.
flutter run -d DEVICE_ID --dart-define=CASHFLOW_ENV=local --dart-define=CASHFLOW_DEBUG_PREVIEW=true
```

On this workstation the verified device is the AOSP x86_64 AVD `CashFlow_M0_API_30`. To start it after setting the environment above, run the following in PowerShell, wait for Android to boot, then run `flutter run -d emulator-5584 --dart-define=CASHFLOW_ENV=local --dart-define=CASHFLOW_DEBUG_PREVIEW=true` from `mobile/`.

```powershell
Start-Process -FilePath "$env:ANDROID_HOME\emulator\emulator.exe" -ArgumentList '-avd CashFlow_M0_API_30 -port 5584 -gpu host -cores 2 -memory 1536 -no-audio -no-metrics -no-snapshot -no-boot-anim' -WindowStyle Hidden
```

The standard Android SDK license was accepted. Doctor lists seven further SDK package licenses and the Windows desktop Visual Studio workload as outstanding. The Android build and emulator launch passed with this configuration.

Keep the app's `pubspec.lock` in version control. M0 needs no environment file. When public backend configuration is introduced, separate each deployment's public URL and publishable key from privileged server credentials. Keep signing material, local configuration, SQLite data and generated build output outside Git.

Set `PUB_CACHE` before running Flutter on Windows. On this workstation CashFlow is on `D:` and the default user Pub cache is on `C:`. Keeping both the package sources and project build directory on `D:` avoids the cross-volume Kotlin incremental-cache failure observed during M0. Gradle uses a 2 GiB heap and up to two workers for this build.

Verified for M1B on 3 December 2026: locked dependency resolution, formatting (45 Dart files, zero pending changes), static analysis (zero issues), 51 tests, debug APK build and API 30 launch. The APK is generated at `mobile/build/app/outputs/flutter-apk/app-debug.apk`. [Reviewed M1 screenshots and visual differences](design/implementation/m1/README.md) cover all four screens, Quick Add and appearance in both themes. [Historical M1A screenshots](docs/verification/m1a/README.md) remain preserved. The frozen FigCraft checksum, exports, font asset, dependency versions and Android/Gradle configuration are unchanged. [Verification record](docs/TASKS.md)

During M5, configure a disposable Supabase environment and provider redirects. Keep credentials out of source; never put a service-role key in the mobile app. No production database, migrations or deployment were performed in the design phase.
