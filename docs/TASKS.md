# Implementation roadmap

M0–M5 development gates are complete and verified on Android API 30. **M6 (M6A–M6D) development sign-off: PASS** — **M6A** (`cf8eeeb`, 18 December 2026), **M6B** (`163bef6`, 21 December 2026), **M6C** (`a0590f5`, 23 December 2026), and **M6D Option A** (`18540ad` + Android API 30 smoke check `M6D_SMOKE_PASS`, 24 December 2026). **M7 production release sign-off is pending.** [M3 Stabilization](M3_STABILIZATION.md) · [M4 Stabilization](M4_STABILIZATION.md) · [M5A Supabase Foundation](M5A_SUPABASE_FOUNDATION.md) · [M5A Hosted Verification](M5A_HOSTED_VERIFICATION.md) · [M5C Onboarding & Account Security](M5C_ONBOARDING_ACCOUNT_SECURITY.md) · [M6A Android and hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md) · [M6B Android and hosted verification](M6B_ANDROID_HOSTED_VERIFICATION.md) · [M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md) · [M6D foreground auto-sync](M6D_AUTO_SYNC.md)

## M0: Flutter environment and project setup

**Objective:** establish a reproducible Android development environment. **Dependencies:** approved [design freeze](DESIGN_FREEZE.md) and project documentation.

Tasks: inspect existing repository before scaffolding `mobile/`; install/verify a supported Flutter stable/Dart toolchain and Android SDK; run doctor; select compatible package versions; record them; initialize Git only if absent; ignore build output, local environment secrets and signing files; create an empty Android app and basic CI/check commands. Choose an application identifier before external OAuth configuration. Do not create Supabase production resources.

**Expected output:** app shell launches on an emulator/device, pinned dependency lockfile, documented toolchain and run commands. **Acceptance:** another developer can reproduce the build without private credentials. **Tests:** stock smoke test, format, analyze, debug Android build and launch.

- [x] Toolchain and Android license status verified and recorded.
- [x] Android scaffold, app package lockfile and Git ignore rules reviewed.
- [x] Smoke checks and device launch verified on the Android 11 emulator.

M0 uses Flutter stable 3.50.1, Dart 3.14.0, JDK 22.0.2 and Git 2.47.1.windows.1. The Android SDK uses API 36, build-tools 36.0.0 and command-line tools 22.0. `mobile/lib/app/` owns the baseline widget, with `core/`, `shared/` and `features/` reserved for the documented modules. The root Git repository ignores SDKs, credentials, machine configuration, signing files, databases and generated output. The provisional application ID is `com.example.cashflow`.

All nine requested runtime packages and three named development packages resolved with stable versions. The [root setup instructions](../README.md#android-development) list each resolved version and command. The [application lockfile](../mobile/pubspec.lock) includes transitive versions. The app starts with a single CashFlow label. Its smoke test pumps that same widget.

The machine initially had Java and Git. Flutter and the Android SDK were installed under the ignored `.tooling/` directory. Git trusts this project path in the current user's configuration because sandbox initialization assigned a different owner to `.git`. The freeze checksum still matches. Git now uses `main` and `origin=https://github.com/restufrmnsyh/CashFlow.git`; the initial local commit is `7596f50`. All requested project documents were present. The design-only status in the freeze record describes Phase 5.

The requested format, analysis and widget checks passed. The first cold debug build failed while closing Kotlin incremental caches for two plugins. The retry uses a same-volume Pub cache, a 2 GiB Gradle heap and two workers. Android SDK Manager recorded acceptance of the standard Android SDK license. Doctor also reports seven other package licenses outstanding and a missing Visual Studio desktop workload.

Verification on 2 December 2026 used `flutter pub get --enforce-lockfile`, `dart format --output=none --set-exit-if-changed lib test` (three files, zero changes), `flutter analyze` (zero issues) and `flutter test` (one smoke test passed). The final `flutter build apk --debug --no-pub` exited successfully in 35.6 seconds. An earlier retry produced the APK but was interrupted before Gradle exited. The final artifact is 168,964,853 bytes with SHA-256 `1eb47dfac51be3a2941418fce38c7cfd7a79bc52d192912b48eba5f8cb128a2a`. Android's packaging tool confirmed the CashFlow label and `com.example.cashflow.MainActivity` launcher.

Device verification used the standard emulator with host graphics, AOSP Android 11 (API 30), x86_64. The headless API 35 guest failed to complete boot, and headless API 30 did not respond reliably to ADB. On the standard API 30 guest, `flutter devices` listed `emulator-5584`, `flutter run` installed the built debug APK, and Android reported `com.example.cashflow/.MainActivity` resumed. UI Automator found the CashFlow label. The emulator was stopped after verification. Testing on physical hardware remains part of the later device checklist. M1 can proceed.

## M1A — Design System & Navigation Foundation

**Status: complete, 3 December 2026. Dependencies:** M0. [Implementation inventory](M1A_FOUNDATION.md)

- [x] All 23 semantic colors, nine Inter styles, ThemeData/ColorScheme/ThemeExtension, spacing/radius/icon/motion foundations and local licensed font assets.
- [x] Shared primary/secondary/text buttons, app bar, text/password/currency/search/selection fields, five-item navigation, sheet, dialog, snackbar and empty/loading/error/offline states.
- [x] Riverpod bootstrap, system/light/dark device preference, serialized persistence and compile-time gated debug session/onboarding providers.
- [x] Four GoRouter indexed-stack branches; centered modal Tambah; basic guards, safe unavailable routes, Back and retained stack/scroll state.
- [x] Focused automated checks, Android debug build/launch, native theme restart check and reviewed screenshots.

Implemented routes are `/boot`, `/auth/welcome`, `/onboarding`, `/home`, `/budget`, `/budget/manage`, `/activity`, `/account` and `/account/about`. Main and nested routes contain labelled placeholders. The nested budget/account routes prove independent histories. Quick Add returns Pengeluaran/Pemasukan/Transfer choices and honest unavailable-form feedback; complete destinations wait for M1B. Release/profile builds cannot enter through debug fixtures.

Dependency change: `shared_preferences` 2.5.6 was promoted from transitive to direct without changing its locked version or any other resolved version. Inter is bundled with its OFL license; runtime font loading is not used. Flutter/Dart, same-volume Pub cache, Gradle memory/worker configuration and Android host are preserved. The device preference supports system/light/dark; the future profile schema's light/dark field remains unimplemented and needs an explicit integration decision.

Verification on 3 December 2026:

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Passed; no package versions changed |
| `dart format --output=none --set-exit-if-changed lib test` | 24 files, zero changes |
| `flutter analyze --no-pub` | Zero issues |
| `flutter test --no-pub` | 27 passed |
| `flutter build apk --debug --no-pub` | Exit 0; Gradle completed in 73.5 seconds |
| `flutter run --no-pub --debug --no-resident -d emulator-5584 --use-application-binary=...` | Exit 0; installed and launched on AOSP Android 11/API 30 x86_64 |
| Android runtime | CashFlow MainActivity resumed; five labelled clickable targets; four branches and Quick Add exercised |
| Native preference persistence | Selected Gelap, force-stopped/relaunched, verified Gelap retained; restored Ikuti sistem afterward |
| Screenshot review | Eight captures reviewed; no observed overflow/alignment issue in the tested placeholder/modal views |
| Frozen design | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |

APK: `mobile/build/app/outputs/flutter-apk/app-debug.apk`, 198,785,169 bytes, SHA-256 `37a052f4b0fc23c2008f38414faf7f76293ab50c9085687b1ceaf1546b9b28da`. [Screenshots and limits](verification/m1a/README.md)

Tests cover theme roles/type, appearance restart/write order/failure, five controls/four branches, stack/scroll preservation, tab/theme changes, Quick Add close/Back/scrim/drag, nested Back, unknown routes, bootstrap retry/deferred destinations, release/profile fixture policy, accessible actions, password visibility, integer input, disabled loading submission, 360/390 widths at 200% text and keyboard/reduced motion. An initial write-order defect and test-harness assertions were corrected before the final passing run.

The emulator logged EGL “Success” diagnostics and skipped frames during debug startup; it rendered and passed the interaction checks. This is not a performance benchmark. Portrait was temporarily locked for deterministic captures and restored. Physical-device TalkBack and newer-API predictive Back remain later gates. There is no real identity, account store, ledger or cloud success. No commit/push or frozen-design edit was performed during M1A.

## M1B — Main Screens & Visual Verification

**Status: complete, 3 December 2026. Dependencies:** M1A complete. **Overall M1: complete.** [Implementation inventory](M1B_IMPLEMENTATION.md) · [Screenshots and visual differences](../design/implementation/m1/README.md)

- [x] Beranda, Anggaran, Aktivitas and Akun composed from the frozen references using the existing foundation.
- [x] Reusable balance/summary/wallet/Safe-to-Spend/category/transaction/budget/filter/profile/settings/sync widgets and native vector icons.
- [x] Deterministic debug-only integer fixtures, balance masking, retained horizontal wallet scrolling, grouped search/filter history and representative content/budget states.
- [x] Four branch histories and five navigation items preserved; Quick Add closes before focused previews; dirty Back/Cancel and keyboard behavior verified without writes.
- [x] Both themes reviewed against frozen exports; 360/390 widths, 100%/200% text and scrolling checked; accessible labels and Android 48-pixel target guidelines passed for the default-scale main views.
- [x] Existing M1A tests retained and adapted to real screen actions; locked dependencies, formatter, analysis, tests, APK and API 30 launch passed.
- [x] Design/export/font/dependency/toolchain preservation verified; documentation updated; M1B committed and pushed to `main` (`ccd362a`).

| Check | Actual final result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; no dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | 45 files, zero changes |
| `flutter analyze --no-pub` | Zero issues |
| `flutter test --no-pub` | 51 passed, including expanded main-screen target/label checks |
| `flutter build apk --debug --no-pub` | Exit 0; final Gradle build completed in 20.6 seconds |
| `flutter run --no-pub --debug --no-resident -d emulator-5584 --use-application-binary=...` | Exit 0; final APK installed and launched on AOSP Android 11/API 30 x86_64 |
| Android interaction | Four tabs, Quick Add, appearance selection, Gelap persistence after restart and native keyboard/dirty Back/continue/Cancel/discard to Activity verified |
| Visual comparison | Twelve primary screenshots plus three keyboard/draft captures reviewed; native system insets and remaining stylistic differences documented |
| Frozen design | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |

Final APK: `mobile/build/app/outputs/flutter-apk/app-debug.apk`, 198,862,521 bytes, SHA-256 `320501986adf442dc274636d5443ad1cf1b21dcb31be7539583fd2393a688a0e`. Tests were rerun after the final test-only accessibility additions; application code and this APK did not change afterward.

During verification, wallet text wrapping, test navigation into cached/offscreen rows, vector sizing, budget alignment and spacing were corrected. Accessibility checks initially failed because a test semantics handle was disposed after the framework's end-of-test verification; cleanup now happens within the test and all checks pass. The first Android install attempt failed after the emulator shut down. Restarting the existing AVD resolved it; final installation/launch exited successfully. The emulator still logs EGL “Success” startup diagnostics, so this is not performance acceptance.

Visible transaction rows are the design's representative subset, with separate tested reconciliation entries. This is not a persisted ledger. Future management/detail routes are labelled scaffolds, Save is disabled, preview logout only changes the debug guard, and local/offline status never claims successful cloud synchronization. Physical-device TalkBack, newer-API predictive Back and release tests remain later gates. M2 may proceed with the documented owner-scoped schema and atomic outbox foundation; no M2 implementation is included here.

## M2A — Local Database Schema & Infrastructure

**Status: complete, 5 December 2026. Dependencies:** M1 complete and [schema](DATABASE_SCHEMA.md). [Database inventory and limits](M2A_DATABASE.md)

- [x] `AppDatabase` (schema v1), app-private / in-memory / file-backed connection factories, `OwnerIdentity` UUID validation, `OwnerDatabaseManager`, and Riverpod providers with debug-only fixture gating and safe disposal.
- [x] All 8 domain tables (`profiles`, `wallets`, `categories`, `transactions`, `transfers`, `budgets`, `safe_to_spend_configs`, `safe_to_spend_wallets`) and 5 local sync metadata tables (`entity_sync_state`, `sync_outbox`, `outbox_dependencies`, `sync_checkpoints`, `sync_conflicts`) implemented in `.drift` schemas.
- [x] Strict SQLite `CHECK` constraints (`typeof`, monetary bounds, calendar dates, UUID `GLOB`, JSON validity, canonical wallet/category `icon_key` allowlists, transfer consistency, system-category guards), 13 composite same-owner `RESTRICT` FKs, and 24 indexes including partial unique indexes.
- [x] Three derived financial views (`wallet_movements`, `expense_events`, `activity_events`) with tombstone exclusion, archive preservation, canonical single-row transfer activity, single-count fee expense, and reactive stream invalidation.
- [x] Official Drift code generation (`app_database.g.dart`), schema v1 snapshot (`drift_schemas/drift_schema_v1.json`), migration harness (`schema_versions.dart`, `test/generated_migrations/`), `PRAGMA integrity_check` / `foreign_key_check`, and fail-closed non-destructive `onUpgrade`.
- [x] Automated database tests (18 tests) and full M1 regression suite (51 tests) passing; documentation updated; M2A committed and pushed to `main` (`7f83bc6`).

Dependency classification change: already-locked transitive packages `path` (`1.9.1`), `path_provider` (`2.1.6`), and `sqlite3` (`3.9.2`) were promoted to direct dependencies in `mobile/pubspec.yaml` with zero package version changes.

Verification on 5 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero package version changes |
| `dart run build_runner build` | Exit 0; `app_database.g.dart` generated with `fatal_warnings: true` |
| `dart run drift_dev schema dump / generate / steps` | Exit 0; v1 snapshot, `SchemaVerifier` harness, and `schema_versions.dart` generated |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 61 files, zero changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/database/` | Exit 0; 18 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 69 passed (51 M1 + 18 M2A), 0 failed |
| Frozen design | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Android debug APK & emulator launch | Deferred to local workstation (no Android emulator or NDK/build-tools 36.0.0 in Linux VM) |

## M2B — Repositories & Financial Integrity

**Status: complete, 5 December 2026. Dependencies:** M2A complete (`7f83bc6`), [BUSINESS_RULES](BUSINESS_RULES.md), and [DATABASE_SCHEMA](DATABASE_SCHEMA.md). **Overall M2: complete.** [Repository inventory and integration guide](M2B_REPOSITORIES.md)

- [x] Integer IDR parsing/formatting, `BigInt`-backed checked integer arithmetic (`±1_000_000_000_000_000` cap), timezone-independent `Asia/Jakarta` dates & half-open `MonthPeriod`, injectable `CashFlowClock` and `IdGenerator`, and 12 typed `CashFlowFailure` classes implemented.
- [x] Shared `AtomicMutationWriter` (single Drift transaction for domain + `entity_sync_state` + append-only `sync_outbox` + `outbox_dependencies`, operation-ID idempotency, expected local revision checks, sealing protection, fault-injection rollback) and `FinancialQueryService` implemented.
- [x] All seven owner-scoped repositories (`ProfileRepository`, `WalletRepository`, `CategoryRepository`, `TransactionRepository`, `TransferRepository`, `BudgetRepository`, `SafeToSpendRepository`) and Riverpod providers (`lib/shared/providers/repository_providers.dart`) implemented; `OwnerDatabaseManager` lifecycle transitions serialized against concurrent switch races.
- [x] Automated M2B tests (25 tests covering financial utilities, reconciled `BUSINESS_RULES.md` vectors, fault-injection rollbacks across all 4 stages + multi-root fee transfer, idempotency, sealing preservation, cross-owner isolation, reactive streams, and file-backed reopen) and full regression suite (94 tests total) passing. M2B is on `main` (`b961ff7`).

Verification on 5 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| Drift code generation | Not required (schema v1 `.drift` files unchanged) |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 89 files, zero changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/repositories/` | Exit 0; 25 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 94 passed (51 M1 + 18 M2A + 25 M2B), 0 failed |
| Frozen design | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Android debug APK & emulator launch | Deferred to local workstation (no Android emulator or NDK/build-tools 36.0.0 in Linux VM) |

Windows merge verification on 6 December 2026 used Flutter 3.50.1 and Dart 3.14.0. Locked dependency resolution passed. Formatting checked 89 Dart files with zero changes, static analysis reported zero issues, and all 94 tests passed. The Android debug APK built successfully. Emulator launch was skipped for this merge.

## M3: Wallets, categories, transactions and transfers

**Status: complete (M3A, M3B, and M3C complete; 6 December 2026).** **Dependencies:** M2 complete (`b961ff7` / `6200553`).

M3 was split into three sub-milestones so local financial correctness was verified incrementally:
- **M3A — Wallet & Category Management** (complete, 6 December 2026; `11c9d73`)
- **M3B — Income & Expense Transactions** (complete, 6 December 2026; `78ccc9c`)
- **M3C — Transfer & Financial Integration** (complete, 6 December 2026)

### M3A — Wallet & Category Management

**Status: complete, 6 December 2026 (`11c9d73`). Dependencies:** M2B complete. [M3A inventory and verification](M3A_WALLETS_CATEGORIES.md)

- [x] Owner-scoped reactive wallet & category Riverpod providers and mutation controllers (`wallet_controllers.dart`, `category_controllers.dart`).
- [x] Wallet list (`/wallets`), create/edit form (`/wallets/new`, `/wallets/:id/edit`), detail (`/wallets/:id`), and archive confirmation modal backed by real M2B repositories (`WalletRepository`, `FinancialQueryService`).
- [x] Category list (`/categories?kind=expense|income`), create/edit form (`/categories/new`, `/categories/:id/edit`), soft duplicate-name warning, `transfer_fee` system protection, referenced kind-immutability enforcement, and archive confirmation modal backed by `CategoryRepository`.
- [x] Separated canonical wallet/category icon pickers, semantic color picker, integer IDR validation, opening-balance & negative-balance confirmations, stable `operationId` idempotency, stale-revision reload, and dirty-draft `PopScope` guards.
- [x] Automated M3A widget, integration, file-backed reopen, owner-isolation, release-gating, responsive (360/390, 1x/2x, light/dark, keyboard), and accessibility (48px target & label guidelines) tests passing alongside all 94 M1/M2 tests.

Verification on 6 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6; baseline commit `6200553`):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 103 files, zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/` | Exit 0; 24 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 118 passed (51 M1 + 18 M2A + 25 M2B + 24 M3A), 0 failed |
| Frozen design & schema v1 | Unchanged (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |
| Android debug APK & emulator launch | Deferred to local workstation (no Android emulator or NDK/build-tools 36.0.0 in Linux VM) |

### M3B — Income & Expense Transactions

**Status: complete, 6 December 2026 (`78ccc9c`). Dependencies:** M3A complete (`11c9d73`). [M3B inventory and verification](M3B_TRANSACTIONS.md)

- [x] Owner-scoped reactive transaction Riverpod providers and mutation controller (`transaction_controllers.dart`) wired to `TransactionRepository` and `FinancialQueryService`.
- [x] Quick Add **Pengeluaran** & **Pemasukan** connected to real `TransactionFormScreen` (`/transactions/new?kind=expense|income`) above the four navigation branches; **Transfer** remained honest non-saving preview until M3C.
- [x] Transaction detail (`/transactions/:id`), pre-populated edit (`/transactions/:id/edit`), and tombstone delete confirmation (`showDeleteTransactionConfirmationSheet`) preserving historical archived wallet/category references and reversing balances reactively.
- [x] Integer IDR validation, `Asia/Jakarta` calendar date & WIB time selection (`<= now`, `>= wallet.opened_on`), archived & `transfer_fee` exclusion, empty wallet/category add-entity CTA preserving draft, authoritative negative-balance confirmation (`create`, `edit`, and `delete` income), stale revision reload, duplicate submit guard, and dirty-draft `PopScope`.
- [x] Wallet Detail real activity rows linked directly to Transaction Detail; preview rows on Beranda/Aktivitas never pass M1 fixture IDs into repository detail.
- [x] Automated M3B tests (19 tests covering create/edit/tombstone delete, wallet switch reversal, negative balance consent/cancel, fault-injection rollback, operationId reuse/regeneration, file-backed persistence, owner isolation, release/profile gating, responsive 360/390 × 1x/2x × light/dark, keyboard scroll, and 48px accessibility guidelines) passing alongside all 118 prior tests.

Verification on 6 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6; baseline commit `11c9d73`):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/transactions/` | Exit 0; 19 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 137 passed (51 M1 + 18 M2A + 25 M2B + 24 M3A + 19 M3B), 0 failed |
| Frozen design & schema v1 | Unchanged (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |
| Android debug APK & emulator launch | Deferred to local workstation (no Android emulator or NDK/build-tools 36.0.0 in Linux VM) |

### M3C — Transfer & Financial Integration

**Status: complete, 6 December 2026. Dependencies:** M3B complete (`78ccc9c`). [M3C inventory and verification](M3C_TRANSFERS.md)

- [x] Transfer create (`/transfers/new`), review (`/transfers/review`), detail (`/transfers/:id`), and canonical fee posting wired to `TransferRepository` and `AtomicMutationWriter` (transfer edit/delete kept out of MVP UI per contract).
- [x] Quick Add **Transfer** connected to real `TransferFormScreen` above the four navigation branches; Back from saved Transfer Detail returns directly to the originating branch without reopening review/form.
- [x] Wallet Detail transfer activity rows in both source and destination wallets linked directly to the canonical `/transfers/:id` detail screen; archived wallet names preserved as `'(Diarsipkan)'`.
- [x] End-to-end offline recording (wallets -> categories -> income -> expense -> transfer with fee -> file-backed SQLite reopen), transfer fee single-count & idempotent `transfer_fee` reuse verification, fault-injection rollback of both transfer and auto-provisioned fee category, and durable pending outbox count integration (`pendingSyncCountProvider` -> `AccountScreen`).
- [x] Automated M3C tests (19 tests including end-to-end file-backed SQLite journey, accounting invariants, negative balance confirmation/cancellation, duplicate submit & operationId lifecycle, owner isolation, release/profile gating, responsive 360/390 × 1x/2x × light/dark, keyboard scroll, and 48px accessibility guidelines) passing alongside all 137 prior tests.

Verification on 6 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6; baseline commit `78ccc9c`):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/transfers/` | Exit 0; 19 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 156 passed (51 M1 + 18 M2A + 25 M2B + 24 M3A + 19 M3B + 19 M3C), 0 failed |
| Frozen design & schema v1 | Unchanged (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |
| Android debug APK & emulator launch | Deferred to local workstation (no Android emulator or NDK/build-tools 36.0.0 in Linux VM) |

### M3S — Stabilization and Android quality gate

- [x] Negative balance consent bound to owner, wallet ledger and operation inside the atomic mutation.
- [x] Concurrent SQLite close calls share completion, including provider disposal and owner switch.
- [x] 167 Windows tests pass and the focused file-backed E2E passed three consecutive runs.
- [x] API 30 debug APK built and launched. Isolated native reconciliation and restart persistence passed.
- [x] Separate API 30 safety checks passed for main financial flows. Repository and widget tests cover the stale consent race. [Verification record](M3_STABILIZATION.md)

## M4: Dashboard, budget, activity and Safe-to-Spend

**Status: implementation complete (M4A, M4B, and M4C complete; Post-M4 Android Quality Gate pending on local Android workstation).** **Dependencies:** M3 + M3 Stabilization (`d9cec45`).

M4 was split into three sub-milestones:
- **M4A — Live Dashboard & Activity** (complete, 7 December 2026; `d5c0b7e`)
- **M4B — Monthly Budget Management** (complete, 7 December 2026; `8190aa2`)
- **M4C — Safe-to-Spend & Final Local Integration** (complete, 8 December 2026)
- **Post-M4 Android Quality Gate.** Initial findings preserved. [Initial Android verification](M4_ANDROID_VERIFICATION.md) · [M4 Stabilization](M4_STABILIZATION.md)

### M4A — Live Dashboard & Activity

**Status: complete, 7 December 2026 (`d5c0b7e`). Dependencies:** M3 Stabilization (`d9cec45`). [M4A inventory and verification](M4A_DASHBOARD_ACTIVITY.md)

- [x] Owner-scoped reactive dashboard controllers (`dashboard_controllers.dart`) and live Beranda (`HomeScreen`, `BalanceCard`, `WalletCard`, `SafeToSpendCard`) wired to `FinancialQueryService`, `WalletRepository`, `CategoryRepository`, `SafeToSpendRepository`, and `ProfileRepository`.
- [x] Total saldo includes all non-deleted wallets (including archived wallets with explicit notice), monthly income/expense respects half-open `Asia/Jakarta` month periods with period selector, opening balances excluded from income, transfer principal excluded from income/expense, and transfer fees counted once.
- [x] Balance visibility toggle masks total, monthly income/expense, wallet balances, and Safe-to-Spend without leaking monetary values into accessibility labels; active wallet carousel links to real `/wallets/:id` UUIDs; recent activity links to real `/transactions/:id` and `/transfers/:id` UUIDs.
- [x] Owner-scoped reactive activity controllers (`activity_controllers.dart`) and live Aktivitas (`ActivityScreen`, `CanonicalActivityRow`) backed by canonical `activity_events` with Jakarta date grouping, search (note/category/source & destination wallet), period/wallet/type/category combined filters, filter & scroll persistence, archived reference preservation, tombstone exclusion, and empty vs filtered-empty distinction.
- [x] Removed financial preview fixture dependency from live Beranda & Aktivitas; marked `BudgetScreen` explicitly as `PRATINJAU` until M4B; read-only Safe-to-Spend summary on Beranda without configuration UI (M4C).
- [x] Disambiguated Drift `StreamQueryStore` trigger SQL keys (`SELECT 1 AS ...`) and synchronous subscription cancellation on `onCancel` so concurrent dashboard/activity/Safe-to-Spend streams update reactively and dispose cleanly alongside M3 Stabilization's `AppDatabase.close()`.
- [x] Automated M4A tests (21 new tests covering empty DB, Section 13 reconciliation scenario, archived wallets, Jakarta month boundaries, cross-month edit/delete/transfer reactivity, hidden-balance semantics, Safe-to-Spend read-only states, activity search/combined filters/scroll preservation, owner isolation, loading/error honesty, file-backed close lifecycle, release/profile gating, and 360/390 × 1x/2x × light/dark + keyboard + 48px a11y matrix) passing alongside all 167 M1–M3S tests.

Verification on 7 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6; baseline commit `d9cec45`):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/dashboard/ test/features/activity/` | Exit 0; 21 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 188 passed (167 M1–M3S baseline + 21 M4A), 0 failed |
| Frozen design & schema v1 | Unchanged (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |
| Android debug APK & emulator launch (M4A) | Deferred to local workstation (prior M3 Android runtime verification does not cover M4A UI) |

### M4B — Monthly Budget Management

**Status: complete, 7 December 2026 (`8190aa2`). Dependencies:** M4A complete (`d5c0b7e`). [M4B inventory and verification](M4B_BUDGETS.md)

- [x] Owner-scoped reactive budget controllers (`budget_controllers.dart`) and live Anggaran branch routes (`/budget`, `/budget?month=YYYY-MM`, `/budget/manage`, `/budget/new`, `/budget/:id`, `/budget/:id/edit`) wired to `BudgetRepository`, `CategoryRepository`, `WalletRepository`, `FinancialQueryService`, `MoneyMath`, and `AtomicMutationWriter`.
- [x] Removed M1 preview fixture dependency and `PRATINJAU` marker from `BudgetScreen`; honest loading, retryable error, empty, offline, and local-save feedback states with zero synthetic `Rp0` or preview fallback.
- [x] Exact unrounded rational threshold states (`<80%` `Aman`, `80%–99%` `Mendekati batas`, `100%` `Batas tercapai`, `>100%` `Melebihi batas` with signed negative remaining), half-up whole category percents, half-up tenths overview percent with Indonesian comma, and explicit `Pengeluaran belum dianggarkan` separation vs total monthly expenses.
- [x] Active expense category selection (including `transfer_fee` when present; excluding income and archived categories; empty-category CTA to `/categories/new?kind=expense` preserving draft), duplicate category-month prevention, locked category/period on edit per `UpdateBudgetCommand`, stale-revision reload retaining draft, delete tombstone confirmation preserving transactions & wallet balances, recreatability with new UUID, and archived historical category preservation (`(Diarsipkan)`).
- [x] Automated M4B tests (21 new tests covering UI CRUD, Section 20 exact reconciliation scenario, exact rational thresholds, cross-feature reactivity, atomic fault rollback, duplicate submit lock, stable `operationId` reuse/regeneration, stale revision, dirty `PopScope`, owner isolation, file-backed SQLite reopen, loading/error honesty, release/profile gating, and 360/390 × 1x/2x × light/dark + keyboard + 48px a11y matrix) passing alongside all 188 prior tests.

Verification on 7 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6; baseline commit `d5c0b7e`):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/budgets/` | Exit 0; 21 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 209 passed (188 M1–M4A baseline + 21 M4B), 0 failed |
| Frozen design & schema v1 | Unchanged (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |
| Android debug APK & emulator launch (M4B) | Deferred to local workstation (prior M3 Android runtime verification does not cover M4B UI) |

### M4C — Safe-to-Spend & Final Local Integration

**Status: complete, 8 December 2026. Dependencies:** M4B complete (`8190aa2`). [M4C inventory and verification](M4C_SAFE_TO_SPEND.md)

- [x] Owner-scoped reactive Safe-to-Spend controllers (`safe_to_spend_controllers.dart`) and live routes (`/safe-to-spend`, `/safe-to-spend/edit`) wired to `SafeToSpendRepository`, `WalletRepository`, `FinancialQueryService`, and `MoneyMath` (replacing the final financial `DevelopmentDestination` placeholder).
- [x] Deterministic `Asia/Jakarta` midnight rollover (`jakartaTodayProvider` + `durationUntilNextJakartaMidnight`) and `AppLifecycleListener.onResume` refresh in `CashFlowApp` wired into both Beranda (`SafeToSpendCard`) and `/safe-to-spend`.
- [x] `all_active` and explicit active-only `selected` wallet picker (`showSafeToSpendWalletPicker`) with empty-wallet CTA retaining draft, archived-wallet exclusion warning (including transition to `unconfigured` without silently deleting historical config), integer IDR obligations/reserve validation, Jakarta date picker, exact integer-floor daily allowance & remainder visibility, deficit, and expired-date states (preserving deficit visibility even when expired).
- [x] Atomic aggregate root + selected-wallet membership + outbox mutations, stable root identity reuse across reset/recreate, `expectedLocalRevision` / `StaleRevisionFailure` reload retaining draft, duplicate submit guard, stable `operationId` reuse/regeneration, dirty-draft `PopScope`, and zero ledger mutation when saving planning configs.
- [x] Final local integration audit and end-to-end file-backed SQLite journey (`e2e_m4_final_local_integration_test.dart`) reconciling empty DB -> wallets/categories -> income/expense/transfer+fee -> Dashboard -> Activity -> Budgets -> Safe-to-Spend -> reactive edit -> durable outbox -> close/reopen.
- [x] Automated M4C tests (16 new tests covering Section 15 deterministic vectors A–G, midnight timer & app resume rollover, reactive updates, atomic fault rollback, stale revision, dirty `PopScope`, owner isolation, loading/error honesty, release/profile gating, responsive 360/390 × 1x/2x × light/dark + keyboard + 48px a11y matrix, and Section 17 full E2E file-backed journey) passing alongside all 209 prior tests.
- [x] Post-M4 Android Quality Gate passed after M4 Stabilization. [Verification and evidence](M4_STABILIZATION.md)

Verification on 8 December 2026 (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6; baseline commit `8190aa2`):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/safe_to_spend/` | Exit 0; 16 passed, 0 failed |
| `flutter test --no-pub` | Exit 0; 225 passed (209 M1–M4B baseline + 16 M4C), 0 failed |
| Frozen design & schema v1 | Unchanged (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |
| Post-M4 Android Quality Gate | Deferred to local Android workstation (Codex) after M4C checkpoint |

### M4S — Stabilization and Android quality gate

- [x] M4S.1 Activity search keeps focus, keyboard and current owner-scoped results while typing.
- [x] M4S.2 Local feedback remains readable and dismissible without covering CTAs or Back.
- [x] M4S.3 Safe-to-Spend retains selection across rebuilt sheets and saves the selected membership.
- [x] M4S.4 Windows and Android quality gate passed. 230 tests, three consecutive file-backed E2E passes, debug APK, and verified API 30 reconciliation and persistence. [M4 Stabilization report](M4_STABILIZATION.md)

M5 is pending and ready to start as a separate milestone. Physical TalkBack and newer Android predictive Back remain deferred.

## M5: Authentication and Supabase integration

**Status: development milestone COMPLETE, 15 December 2026.** M5A, M5B and M5C development gates passed. M6A passed its subsequent development gate on 18 December 2026. Hosted limitations and physical-device release checks remain open. **Objective:** replace debug identity with real owner-scoped accounts. **Dependencies:** stable M0–M4 (`a2c090e`).

M5 is split into three sub-milestones:
- **M5A — Supabase Database Foundation & Row-Level Security** (complete, 8 December 2026 — local & hosted `cashflow-staging` verified)
- **M5B — Authentication & Session Management** (development gate passed, 13 December 2026. Production release sign-off remains open.)
- **M5C — Onboarding Ownership, Profile Management & Account Security** (development gate passed, 15 December 2026)

### M5A — Supabase Database Foundation & Row-Level Security

**Status: complete, 8 December 2026 (`9264bce`, `8f1b8c6`). Dependencies:** M4 Stabilization complete (`a2c090e`). [M5A inventory & staging guide](M5A_SUPABASE_FOUNDATION.md) · [M5A hosted verification](M5A_HOSTED_VERIFICATION.md)

- [x] Standard Supabase CLI configuration (`supabase/config.toml`, CLI `3.5.0`, PostgreSQL `17`), `.env.example` public placeholders, and `.gitignore` updates (`supabase/.temp/`, `supabase/.branches/`).
- [x] Reviewed PostgreSQL migrations (`20261208000001_m5a_cloud_schema.sql`, `20261208000002_m5a_rls_and_grants.sql`) creating the 8 cloud domain tables + 3 cloud-only sync metadata tables (`sync_counters`, `sync_changes`, `sync_operation_receipts`) with `bigint` IDR bounds, `timestamptz(3)`, fixed UTC+7 Jakarta `occurred_on` checks, composite same-owner `RESTRICT` FKs, partial unique indexes, forced RLS, `REVOKE ALL` from `PUBLIC`/`anon`/`authenticated`, and `SELECT`-only owner-scoped policies for `authenticated`.
- [x] Local disposable PostgreSQL 17 + GoTrue + PostgREST + Kong verification: reproducible `db reset`, 217/217 pgTAP assertions (`01_schema_structure_test.sql`, `02_schema_integrity_test.sql`, `03_rls_security_test.sql`), and 46/46 real HTTP REST API security assertions (`rest_api_security_test.mjs`) passing; Flutter 230/230 regression suite untouched and passing.
- [x] Hosted Supabase staging (`cashflow-staging` / `ccbskebmstxblwzcgaua`, `ap-southeast-1`, PostgreSQL `17.12.0.002`) migration deployment (`Remote database is up to date`), **256/256** hosted HTTPS PostgREST/GoTrue security checks (`supabase/tests/hosted_security_test.mjs`), **25/25** rolled-back SQL constraint assertions (`supabase/tests/hosted_constraints_check.sql`), and verified exact-ID cleanup (`0` `auth.users`, `0` rows across all 11 `public` tables, `11` forced-RLS tables, `11` `SELECT` policies, `0` grant violations).

### M5B — Authentication & Session Management

**Status: M5B development gate passed on `673f176` (13 December 2026).** Hosted release observations and physical-device checks remain open. **Dependency:** M5A complete (`8f1b8c6`). [M5B authentication inventory & verification](M5B_AUTHENTICATION.md)

- [x] Explicit build-time Supabase client configuration (`CASHFLOW_ENV`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`) separating `local`, `staging`, and `production` with zero production fallback to staging and client-side secret-key rejection.
- [x] Permanent Android Application ID migrated from `com.example.cashflow` to **`com.restufrmnsyh.cashflow`**, `INTERNET` permission + `allowBackup="false"` configured, exact PKCE callback URI `com.restufrmnsyh.cashflow://auth-callback` registered in `AndroidManifest.xml` and `supabase/config.toml`, and strict `AuthCallbackValidator` blocking arbitrary URLs / implicit token injection.
- [x] Audited `supabase_flutter 2.18.3` plaintext `SharedPreferencesLocalStorage` and replaced with Android Keystore-backed `flutter_secure_storage 11.2.0` (`SecureSupabaseLocalStorage`, `SecureGotrueAsyncStorage`, `AuthMetadataStore`) with zero upgrades to existing locked dependencies.
- [x] Feature-first auth module (`lib/features/auth/{domain,data,application,presentation}/`) with 11 `AuthStatus` states, serialized `AuthController`, fail-closed `RecoveryContext` across restarts & auth events, offline returning owner vs server revocation, deterministic `ActiveDatabaseTracker` SQLite teardown, honest M5B authenticated handoff (`/onboarding`), `#2392` logout confirmation sheet, and hidden deferred Google Sign-In CTA.
- [x] Local verification passed: **20/20** M5B fake-adapter/file-backed/a11y tests + **1/1** real local Docker Supabase GoTrue + Mailpit full OTP/recovery/reset/Owner-A-B SQLite integration test (`supabase_local_auth_integration_test.dart`), alongside all **230/230** M1–M4S regression tests (**250 passed, 1 skipped offline**; **21/21** live in `test/features/auth/` with local Docker Supabase + Mailpit), zero static analysis issues.
The initial M5B handoff deferred hosted SMTP and Android runtime checks to the local workstation. The quality gate below records the subsequent results.

### Post-M5B Authentication Quality Gate

- [x] Windows baseline and focused regressions verified. 250 passed, 1 Docker test skipped, 31 focused tests passed, and zero analysis issues. M4 file-backed E2E and cleanup passed 3/3.
- [x] M5BS.1–M5BS.5. Both configuration defects fixed, durable recovery/termination checks added, and credential cleanup results verified. Windows passed 284 tests with 1 skipped, 77 focused cases, zero analysis issues, and 3/3 E2E cleanup runs. [M5B Stabilization](M5B_STABILIZATION.md)
- [x] M5BS.6 partial gate. The staging APK builds and starts in the real auth flow on Android API 30. Missing/invalid staging blocks the shell, explicit local preview works in the isolated QA user, and bare cold-start callback checks pass.
- [x] Hosted registration and correct OTP verification, Gmail delivery for signup and password recovery, rejection of an incorrect login password, successful login and password reset, rejection of the old password and login with the new password. Read-only Android secure storage and local cleanup checks completed.
- [x] Final M5B local real GoTrue/Mailpit rerun (13 December 2026, baseline `b042283`, `mobile/lib/` untouched): **6/6** real GoTrue `v2.199.0` + Mailpit `v1.31.3` integration tests passed (**60/60** live in `test/features/auth/`, **284 passed / 6 skipped** offline, zero analysis issues). Three low/operational hardening notes (`M5B-FIN-01..03`) recorded. [M5B Final Verification](M5B_FINAL_VERIFICATION.md)
- [x] M5B Final Hardening (`M5B-FIN-01`, `M5B-FIN-02`, `M5B-FIN-03`, 13 December 2026, baseline `c118baa`): monotonic `_sessionGeneration` + `AuthRefreshStale`, 5s transport-cancelled `_BoundedLogoutHttpClient` (`http 1.6.0` classification-only promotion, 0 version changes), and unified `_terminateRevokedSession` durable barrier + strict `NetworkAuthFailure` offline classification. Local verification passed **9/9** real GoTrue/Mailpit integration tests (**70/70** live auth suite), **291 passed / 9 skipped** offline full suite, and 0 analysis issues. [M5B Final Hardening](M5B_FINAL_HARDENING.md)
- [x] Targeted Android reverification on `673f176` passed Windows regression (291 passed, 9 skipped, 0 analysis issues), 3/3 Windows E2E cleanup, staging APK update, online session restore, and offline logout with local credential cleanup, cold restart and Android Back. [Targeted Android results](M5B_FINAL_ANDROID_VERIFICATION.md)
- [x] QA reauthentication after network recovery, background/resume, and session restore after two online cold starts. Secure session and lifecycle remained available, and the old PKCE and termination barrier markers remained absent. Startup latency on the API 30 emulator and debug APK size growth are recorded in the [targeted Android results](M5B_FINAL_ANDROID_VERIFICATION.md).
- [ ] Remaining hosted and native observations include wrong signup OTP, Gmail sender display name, Gmail `password_changed` delivery, controlled hosted Android refresh and explicit revocation, and native restart between recovery OTP verification and password update. Physical TalkBack and newer Android predictive Back remain deferred.

M5C is ready to start with user approval. The native initialized returning-owner financial journey remains in M5C. [Post-M5B Android verification](M5B_ANDROID_VERIFICATION.md) · [M5B Final Verification](M5B_FINAL_VERIFICATION.md) · [M5B Final Hardening](M5B_FINAL_HARDENING.md)

### M5C — Onboarding Ownership, Profile Management & Account Security

**Status: M5C development gate PASSED, 15 December 2026.** M5 development milestone COMPLETE. M6A passed its separate development gate on 18 December 2026. Production release sign-off remains PENDING. **Dependency:** M5B development gate (`be4cb2a`). [M5C inventory & verification](M5C_ONBOARDING_ACCOUNT_SECURITY.md) · [Android and hosted results](M5C_ANDROID_HOSTED_VERIFICATION.md) · [Headless widget captures](../design/implementation/m5c/README.md)

- [x] **M5C.1 Ownership & Bootstrap Guard:** Explicit fail-closed `LocalOnboardingAuthorizationPolicy` (`CASHFLOW_M5C_ALLOW_LOCAL_FIXTURES`, `CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS`, unconditionally denied in `production`/`AppBuildMode.release`), `OwnerBootstrapController` separating auth, owner DB, local onboarding, cloud bootstrap (`sync_checkpoints.initialized` untouched), and staging fixture authorization, plus RLS-enforced read-only 11-table remote cloud footprint probe (including tombstones & sync metadata) with retryable `AuthHandoffScreen` diagnostics.
- [x] **M5C.2 Onboarding UI:** Production onboarding routes (`/onboarding` `#1406`, `/onboarding/profile` `#1414`/`#1438`, `/onboarding/wallet` `#1422`/`#1446`, `/onboarding/complete` `#1430`) with honest local-only / M6-pending disclosures, `OnboardingDraftController` auto-reset on owner change, integer IDR validation (`Rp0` allowed), duplicate-submit lock, and Android Back replacement guard (`PopScope`).
- [x] **M5C.3 Atomic Multi-Root Onboarding Persistence:** `DriftProfileRepository.completeInitialOnboarding(...)` commits first active wallet, profile with `onboarding_completed_at`, `entity_sync_state`, `sync_outbox`, and `outbox_dependencies` (`profileOp -> walletOp`) in one SQLite transaction with idempotent retry, fault rollback, zero synthetic income rows, and zero arbitrary default user categories.
- [x] **M5C.4 Profile Management:** Live `currentProfileProvider` wired into `AccountScreen`, `HomeScreen`, and `/account/profile` (`#2368`), replacing hardcoded `'NP'` / `'Pengguna CashFlow'` with live display name and dynamic initials (`computeDisplayInitials`), read-only Supabase Auth email, fixed `IDR`, dirty-draft `PopScope`, and `StaleRevisionFailure` inline reload.
- [x] **M5C.5 Account Security:** `#2384` (`/account/security`) and `#2376` (`/account/security/password`) using Supabase `updateUser(password, currentPassword, nonce)` + on-demand `reauthenticate()` 6-digit nonce flow without bypassing `secure_password_change`; email change, Google Sign-In, MFA, and account deletion explicitly deferred with zero dead CTAs.
- [x] **M5C.6 Authenticated Financial Journey & Lifecycle Hardening:** Completed real owners enter all four GoRouter branches and M0–M4 local financial features; `ActiveDatabaseTracker.closeActive()` invalidates `ownerDatabaseProvider` deterministically so same-owner logout -> re-login never reuses a closed SQLite handle.
- [x] **M5C.7 Local Verification & Visual Captures:** **320 passed, 0 failed, 11 skipped** offline full suite (`291` M0–M5B + `29` offline M5C tests, including `17/17` ownership/bootstrap & pre-commit security audit regressions and `12/12` UI/a11y tests), **9/9** M5B + **2/2** M5C live local Docker Supabase GoTrue/PostgreSQL 17/PostgREST/Mailpit E2E tests (**101/101** combined live auth + onboarding suite), `0` static analysis issues, `11` headless Flutter widget PNG captures (`390 × 844 @2x`, light/dark), and frozen design / Drift v1 / migrations / `pubspec.lock` SHA-256 unchanged.
- [x] Windows regression and Android staging APK update. One approved hosted owner passed the footprint check, atomic onboarding, native financial reconciliation, profile update, and an initialized returning-owner offline write and cold start.
- [x] Hosted current-password enforcement passed after the user enabled the setting. The legitimate password change succeeded and the user confirmed the Gmail notification. The earlier failure with the setting OFF remains recorded.
- [x] Previous password rejected, latest password accepted, hosted recovery passed with the current-password policy enabled, and reset-password login and final same-owner cold start restored the intact ledger and 13 pending operations.
- [ ] Production checks retain the documented limits for the combined current-password/aged-session challenge, native hosted cross-owner QA, Gmail sender display name, controlled hosted refresh and explicit revocation, physical TalkBack and newer predictive Back.

M5 is an integration milestone, not a claim that M6 bootstrap already works. While cloud financial replication is disabled, test identity against isolated staging fixtures. Before enabling accounts with existing remote financial data, implement and test M6's initial replay gate; do not route such an account into empty-wallet onboarding as a temporary shortcut.

## M6: Offline-first synchronization

**Status: M6 development milestone COMPLETE (M6A `cf8eeeb`, M6B `163bef6`, M6C `a0590f5`, M6D Option A `18540ad` + Android API 30 smoke check `M6D_SMOKE_PASS`, 24 December 2026). Supabase Realtime WebSockets, journal/receipt pruning, OS WorkManager, and M7 production release sign-off remain deferred/pending.** **Objective:** add recoverable cloud replication without data loss. **Dependencies:** M5 complete (`a2ac562`) plus stable local mutation/outbox behavior.

Implement in this order: (1) server counter/receipt/journal and versioned RPC (**M6A**), (2) local sealing/dependencies/retries (**M6A**), (3) initial and incremental pull (**M6B**), (4) acknowledgements with concurrent local edits (**M6A/M6B**), (5) tombstones and manual conflicts (**M6C**), (6) UI status mapping (**M6A–M6D**), (7) adversarial multi-client tests (**M6A–M6D**). Use manual foreground sync initially, then opt-in foreground auto-sync (**M6D Option A**). No silent LWW, unprotected REST upsert or timestamp-only cursor.

### M6A — Server Protocol & Push Synchronization

**Status: development gate PASS (18 December 2026, QA baseline `e9d552c`).** **Dependencies:** M5 complete (`a2ac562`). [Protocol and historical local suites](M6A_SERVER_PROTOCOL_PUSH_SYNC.md) · [Android and hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md)

- [x] **M6A.1 Versioned Protocol & Cross-Runtime Canonical Hashing:** `protocol_version = 1`, pure-Dart FIPS 180-4 SHA-256 + UTF-8 byte-order (`COLLATE "C"`) canonical JSON (`lib/core/sync/sync_crypto.dart`, `lib/core/sync/sync_protocol.dart`) verified byte-for-byte against PostgreSQL 17 `cashflow_sync.canonical_json` & `pg_catalog.sha256` with zero `pubspec.lock` changes.
- [x] **M6A.2–M6A.3 Narrow PostgreSQL 17 Push RPC & Transactional Guarantees:** Additive migration `supabase/migrations/20261216000001_m6a_sync_push_rpc.sql` adding least-privilege `NOLOGIN` role `cashflow_sync_writer` (no `BYPASSRLS`/`SUPERUSER`), private non-exposed `cashflow_sync` schema, and `public.push_sync_operation(jsonb)` (`EXECUTE` only to `authenticated`), with `sync_counters` `FOR UPDATE` per-owner locking, immutable `sync_operation_receipts`, ordered `sync_changes` journal, version/deleted/unique/reference conflict snapshots, full 7-root + `safe_to_spend_wallets` validation, and ±`1,000,000,000,000,000` `numeric` overflow protection.
- [x] **M6A.4–M6A.6 Outbox Sealing, Foreground Manual Push Worker, Cancellation & Honest UI:** `SyncPushPolicy` (fail-closed in `production` & `AppBuildMode.release`), `OutboxStore` (lease recovery, dependency/predecessor ordering, cycle detection, immutable sealing, edit-during-send preservation, `sync_checkpoints.initialized = false`), socket-cancellable 30s `SupabaseSyncPushTransport` (`Retry-After`, full-jitter backoff), `ActiveSyncWorkerTracker` hooked into `AuthController._teardownActiveOwnerDatabase()` before SQLite closure, and honest `/account/sync` UI (`SyncCenterScreen`) never displaying global `Tersinkron`.
- [x] **Local Disposable Verification (16 December 2026):** `287/287` pgTAP (`01..04`), `46/46` M5A REST HTTP, `13/13` M6A RPC HTTP, `8/8` real PG 17 concurrency/lock-barrier/M5A->M6A upgrade checks, `16/16` Flutter M6A offline unit/worker/UI tests, `12/12` live local Docker Supabase Flutter integration tests (`1` M6A 13-op push E2E + `9` M5B + `2` M5C), `1/1` M4 file-backed E2E, `0` static analysis issues, and `336 passed / 0 failed / 12 skipped` offline full Flutter regression after `npx supabase stop --no-backup`.
- [x] **M6A Hosted Rollout Security Hardening (16 December 2026, baseline `925685a`):** Read-only hosted check confirmed only M5A migrations exist on `cashflow-staging`; folded deny-by-default server-side owner allowlist (`cashflow_sync.sync_authorized_owners`, admin-only `authorize_sync_owner`/`revoke_sync_owner`, `sync_owner_not_authorized` before counter/lock/receipt/write) into unapplied `20261216000001_m6a_sync_push_rpc.sql` and added fail-closed Flutter handling (`pausedServerUnauthorized` / `SyncUiStatus.serverUnauthorized`). Re-verified locally: `311/311` pgTAP, `46/46` M5A REST, `17/17` M6A HTTP, `8/8` concurrency/upgrade, `17/17` Flutter M6A offline, `12/12` live integration, `1/1` M4 E2E, `0` analyze issues, `337 passed / 0 failed / 12 skipped` offline regression. [M6A Hosted Rollout Hardening](M6A_HOSTED_ROLLOUT_HARDENING.md)
- [x] Hosted staging migration deployed. Native Android preserved all 13 operations through authorization denial, then acknowledged 13/13 after exact single-owner verification. Cold-start and empty-queue checks passed. Read-only PostgreSQL reconciliation matched hashes, journal sequence 1–13, counter 13, all 12 dependencies and entities, and financial totals. [M6A Android and hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md)

### M6B — Initial Cloud Replay & Incremental Pull

**Status: development gate PASS (21 December 2026, QA baseline `d8df2de`).** **Dependencies:** M6A complete (`cf8eeeb`). [M6B initial replay & incremental pull](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md) · [M6B Android and hosted verification](M6B_ANDROID_HOSTED_VERIFICATION.md)

- [x] **M6B.1 Read-Only PostgreSQL 17 Pull RPC & Least-Privilege Reader:** Additive migration `supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql` introducing `cashflow_sync_reader` (`NOLOGIN NOBYPASSRLS`, explicit `REVOKE ALL` + column-scoped `SELECT` under `FORCE RLS`), `public.pull_sync_changes(jsonb)` (`STABLE SECURITY DEFINER`, fixed `search_path = pg_catalog, pg_temp`, QA allowlist HTTP 403 `sync_owner_not_authorized`, single-statement `READ COMMITTED`-safe counter/journal snapshot, `<= 200` entries and `768 KiB` wire byte cap).
- [x] **M6B.2–M6B.4 Client Protocol, Atomic Pull Store, Bootstrap Routing & Honest UI:** Strict wire validation (`sync_pull_protocol.dart`), socket-cancellable `SyncPullTransport`, atomic `PullStore` with Drift stream invalidation, archived-wallet returning-owner support, dirty-local conflict preservation & atomic `.pull-conflicts/` evidence lifecycle, `OwnerBootstrapController._evaluateCloudOwner`, serialized push-then-pull worker with `AuthController.handleObservedSessionRevocation`, fail-closed `syncPullPolicyProvider` (`CASHFLOW_M6B_*`), offline returning-owner UI gate, and persisted `lastPullAtMs` WIB display on `SyncCenterScreen`.
- [x] **Local Disposable & Two-Client Verification (20 December 2026, `d8df2de`):** `344/344` pgTAP (`01..05`), `46/46` M5A REST, `17/17` M6A HTTP, `7/7` M6B HTTP (incl. concurrent first-push + pull race, held-writer rollback, revocation/reauth, 768 KiB pagination), `8/8` concurrency/upgrade (`CASHFLOW_TEST_M6B=1`), `17/17` focused M6B Flutter tests, `13/13` live local Flutter integration tests (incl. real two-client file-backed E2E replaying 13 ops with mid-replay resume to Rp3.322.500 across 12 entities + incremental pull to `14/14` + Owner B isolation), `0` analyze issues, `191 files` formatted, and `354 passed / 0 failed / 13 skipped` offline regression.
- [x] **Hosted Staging Deployment & Native Android QA (21 December 2026):** Pre-deploy backup (`210,248` bytes / `171` TOC entries) verified & removed; `20261218000001_m6b_sync_pull_rpc.sql` deployed cleanly to `cashflow-staging` (`HOSTED_DEPLOY_PASS`, M6A 13-op QA fixture untouched); native Android API 30 (`CashFlow_M0_API_30`, debug staging APK) passed fresh-DB initial cloud replay through `13/13`, exact 12-entity financial reconciliation (`Rp3.322.500`), light/dark/offline Sync Center checks, idempotent manual refresh (`0` pending, `0` conflicts, `0` duplicates), and 8 sanitized captures (`ANDROID_QA_PASS`). [M6B Android and hosted verification](M6B_ANDROID_HOSTED_VERIFICATION.md)

### M6C — Manual Conflict Resolution & `accept_remote`

**Status: development gate PASS (23 December 2026, QA baseline `c353ce2`).** **Dependencies:** M6B complete (`163bef6`). [M6C conflict resolution](M6C_CONFLICT_RESOLUTION.md) · [M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md)

- [x] **M6C.1 Server Conflict Resolution Migration (`20261221000001_m6c_sync_conflict_resolution.sql`):** Additive `CREATE OR REPLACE FUNCTION public.push_sync_operation(jsonb)` preserving `cashflow_sync_writer`, `SECURITY DEFINER`, fixed `search_path`, `FORCE RLS`, and `sync_authorized_owners` allowlist; implements idempotent `action = 'accept_remote'` across all 7 domain roots (`seq = null`, zero domain/counter/journal bump when `row.version == base_version`, durable `conflict` on version drift) and explicit version-matched tombstone restoration (`action = 'update' AND deleted_at IS NULL AND version = base_version`) strictly for `transactions`, `budgets`, and `safe_to_spend_configs`.
- [x] **M6C.2 Local Conflict Resolution Engine & Pull Evidence Store:** `SyncConflictResolutionPolicy` (`CASHFLOW_M6C_*`, unconditionally denied in `production`/`AppBuildMode.release`), `ConflictResolutionStore` (`resolveKeepLocal` / `resolveAcceptRemote`, stale-review rejection, non-restorable tombstone block, distinct-ID unique reconciliation + explicit reference remapping + soft-retirement), `PullConflictEvidenceStore` (owner-scoped `.pull-conflicts/` listing & automatic committed-cursor cleanup), and `OutboxStore` / `PullStore` resolution lifecycle & Drift invalidation.
- [x] **M6C.3 Worker Integration, Routing & FigCraft Conflict UI (`#2351`/`#2359`):** `ConflictResolutionController`, owner-scoped UUID-validated GoRoute `/account/sync/conflicts/:id` (`SyncConflictScreen` with no default selection, explicit tombstone restore checkbox, and `>= 48dp` targets across `360dp`/`390dp × 200% × Light/Dark`), tappable conflicts + `.pull-conflicts/` panel on `SyncCenterScreen`, and approved `"Tersinkron"` status gate (only when M6A + M6B + M6C enabled and zero pending/conflicts/rejected/pullConflicts with `initialized == true`).
- [x] **M6C.4 Local Disposable & Two-Client Verification (22 December 2026, `c353ce2`):** `npx supabase db reset` (5 migrations), `395/395` pgTAP (`01..06`), `46/46` M5A REST, `17/17` M6A HTTP, `7/7` M6B HTTP, `7/7` M6C HTTP, `9/9` concurrency/upgrade (`CASHFLOW_TEST_M6B=1 CASHFLOW_TEST_M6C=1`), `20/20` focused M6C Flutter offline (`12` engine + `8` UI/routing/a11y), `14/14` live local Flutter integration (incl. `m6c_two_client_conflict_e2e_test.dart` covering `keep_local`, `accept_remote` with zero PG counter/journal bump, `transactions`/`budgets` tombstone restore, distinct-ID `unique` budget collision + `.pull-conflicts/` cleanup, and cross-owner isolation), `0` analyze issues, `197 files` formatted, and `374 passed / 0 failed / 14 skipped` offline regression (`DOCKER_RUNNING=0`).
- [x] **Hosted Staging Deployment & Native Android QA (23 December 2026):** Pre-deploy backup (`218,387` bytes / `175` TOC entries) verified & removed; `20261221000001_m6c_sync_conflict_resolution.sql` deployed cleanly to `cashflow-staging` (exact `5` migrations, `handle_accept_remote` private & denied to clients, QA fixture untouched, `HOSTED_DEPLOY_PASS`); native Android API 30 (`CashFlow_M0_API_30`, debug staging APK) passed fresh-DB replay through `13/13`, exact 12-entity financial reconciliation (`Rp3.322.500`), unlocked `"Tersinkron"` status gate in light/dark mode with real WIB timestamp and zero leftover M6B copy, offline honest failure + idempotent refresh, fail-closed conflict route guard, and 5 sanitized captures (`ANDROID_QA_PASS`). [M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md)

### M6D — Foreground Automatic Synchronization Orchestration (Option A)

**Status: development & Android smoke gate PASS (24 December 2026, QA baseline `18540ad`); zero server migrations / zero new dependencies / zero hosted staging migration required.** **Dependencies:** M6C complete (`a0590f5`). [M6D foreground auto-sync](M6D_AUTO_SYNC.md) · [Reviewed smoke captures](../design/implementation/m6d-runtime/README.md)

- [x] **M6D.1 Fail-Closed Policy & Foreground Auto-Sync Coordinator:** `syncAutoSyncPolicyProvider` (`CASHFLOW_M6D_*`, default `false`, unconditionally denied in `production`/`AppBuildMode.release`) + `syncAutoSyncEnabledProvider` (requiring M6A + M6B + M6C + M6D), `OutboxQueueSummary.earliestNextRetryAtMs`/`latestPendingCreatedAtMs`, `SyncAutoCoordinator` (`2s` post-mutation debounce, `onResume` immediate pending push vs `30s` clean pull cooldown, `offlineReturningOwner → sessionRefreshPending → authenticated` reconnect sync, foreground persisted-backoff retry timer, serialized dispatch into `SyncCenterController.pushNow(scheduleImmediateRetry: false)`, strict halt on auth/unauthorized/protocol/conflict states, immediate timer cancellation on `onPause`/`onHide`/logout/owner-switch/dispose), `CashFlowApp` lifecycle wiring, and honest `Mode sinkronisasi` row in `SyncCenterScreen`.
- [x] **M6D.2 Local Offline & Live Two-Client Verification (23 December 2026, `18540ad`):** `9/9` focused `m6d_auto_sync_test.dart`, `15/15` live local Docker Supabase Flutter integration tests (incl. `m6d_auto_sync_e2e_test.dart` covering coalesced 3-op debounced auto-push, `onResume` auto-pull + `30s` cooldown, conflict halt without silent overwrite + manual M6C recovery, and pause/Owner-B teardown), `0` static analysis issues, `200 files` formatted, and `383 passed / 0 failed / 15 skipped` offline regression (`DOCKER_RUNNING=0`).
- [x] **M6D.3 Native Android API 30 Staging Smoke Check (24 December 2026):** `M6D_SMOKE_PASS` on `CashFlow_M0_API_30` (debug staging APK, read-only against `cashflow-staging` 13-op QA fixture) confirming `"Tersinkron"` + `"Mode sinkronisasi: Otomatis di latar depan"` (light/dark), honest offline failure, and `>30s` foreground resume auto-recovery (`09:01:03` → `09:03:30 WIB`, `13/13`, `0` duplicates, `0` outbox, `0` conflicts); 2 sanitized captures archived. Supabase Realtime WebSockets, journal/receipt pruning, OS-level WorkManager, and minor Sync Center footnote copy polish remain deferred to M7 / post-MVP.

**Expected output (M6 overall):** safely restartable manual & foreground auto sync, durable conflict handling and accurate cloud status. **Acceptance:** duplicates have one effect; concurrent commits never disappear; rejected/conflicted records remain recoverable; a lost response does not duplicate payments; switching accounts cannot apply a stale response to the wrong DB. **Tests:** every sync/concurrency/isolation case in [TESTING](TESTING.md), including two real staging clients and fault injection.

If the deadline is short, keep cloud features disabled rather than shipping partial conflict protection. OS-level background jobs, Supabase Realtime WebSockets, receipt/journal pruning and scalable snapshot bootstrap remain deferred. Do not claim multi-device production readiness until M7 passes.

- [x] Server atomicity, lost-ack replay idempotency, and reliable push cursor verified on disposable local PostgreSQL 17. Hosted staging independently matched the Android push receipts and journal.
- [x] Local worker recovery, initial cloud replay, and incremental pull verified on disposable local PostgreSQL 17, hosted `cashflow-staging`, and native Android API 30 (M6B development sign-off PASS).
- [x] Manual conflict/tombstone resolution engine, `accept_remote` RPC, `/account/sync/conflicts/:id` FigCraft UI, `"Tersinkron"` gate, and two-client live local conflict E2E verified across local PG 17, hosted `cashflow-staging`, and native Android API 30 (M6C development sign-off PASS).
- [x] Opt-in foreground automatic synchronization orchestration (M6D Option A: `2s` mutation debounce, `onResume` + `30s` cooldown, reconnect sync, foreground persisted-backoff timer, halt & owner-teardown guards) verified locally across offline, two-client live Docker E2E, and native Android API 30 staging smoke check (`M6` development closed; M7 physical-device acceptance & production release sign-off remain pending).

## M7: Testing, UI polish and Android build

**Objective:** release a tested Android artifact for the implemented scope. **Dependencies:** M0–M5; M6 mandatory for cloud-enabled release.

**Status (25 December 2026):** **Complete (`v1.0.0+1` staging Release Candidate verified on physical Android 16).** Release hardening landed in `dd078ce`, pre-close UI polish landed in `69a5a3f`, and signed R8 release APK acceptance passed on physical **iQOO Z10R 5G (Android 16 / API 36)** against live `cashflow-staging` with `13` sanitized captures archived. See [M7 Release Readiness](M7_RELEASE_READINESS.md), [CHANGELOG](../CHANGELOG.md), and [M7 physical captures](../design/implementation/m7-runtime/README.md).

- [x] **M7.1 Release Hardening & Automated Gates (`dd078ce`, `69a5a3f`):** R8/ProGuard keep rules for `flutter_secure_storage`/Supabase/Drift, dark cold-start splash (`#121420`), hardened Android manifest (`allowBackup=false`, `usesCleartextTraffic=false`, `debuggable=false`, single `INTERNET` permission), zero visible milestone jargon, floating themed SnackBar, clean destructive/secondary dialog actions, live Account `Sinkronisasi` status pill, `dart format` (`200 files, 0 changed`), `flutter analyze --no-pub` (`0` issues), and `flutter test --no-pub` (**`389 passed, 0 failed, 15 skipped`**).
- [x] **M7.2 Physical Android Acceptance (`iQOO Z10R 5G` / Android 16 / API 36):** Signed R8 release APK (`69,096,829` bytes / `65.9 MB`, SHA-256 `ee972ede9e98e8a34563b7650b07b4da1df248220f263a98a169236a224e923e`, v2 RSA 2048-bit upload keystore cert `efec2a2e5f51c2e48e5c5f405d56c71808b3ffb9cd6e4afe56318eb173f0b329`) verified for dark splash, Keystore session persistence across force-stop/relaunch/`adb install -r`, exact IDR totals (`Rp3.322.500`), offline honesty + `>30s` foreground resume auto-recovery, `200%` font scale, Light/Dark switching, predictive Back, `3/3` UI polish re-verification, and `0` R8/runtime logcat errors (`13` sanitized captures archived).
- [x] **M7.3 Deferred Features & Release Gating:** `CASHFLOW_ENV=production` remains fail-closed under Option A policy; Google Sign-In, Realtime WebSockets, WorkManager, and pruning remain honestly excluded/deferred.
- [x] **M7.4 Release Artifact, Version & Signing Documentation:** Version `1.0.0+1`, upload keystore/signing hygiene outside Git, manifest audit, and reproducible build instructions recorded in [M7_RELEASE_READINESS.md](M7_RELEASE_READINESS.md) and [CHANGELOG.md](../CHANGELOG.md).
- [x] **M7.5 Known Issues Assessed:** Zero critical financial/isolation/data-loss/R8 release blockers remain; TalkBack live audio traversal noted as manual/skipped (structural semantics & `48dp` targets verified via `uiautomator` and widget tests).

**Post-RC production rollout backlog (outside M0–M7 scope):**
- ~~Provision dedicated production Supabase project (isolated PostgreSQL 17, auth SMTP/OTP, migrations, backups) before enabling `CASHFLOW_ENV=production`.~~ **Completed in M8A (28 December 2026).**
- ~~Complete M8B production client configuration (Option C rollout gating, version/upgrade review), signed production APK build & physical-device verification, and GitHub Releases publication with a `README.md` download link.~~ **Completed in M8B (29 December 2026, `v1.0.0` / `1.0.0+2`).**
- Complete a dedicated full TalkBack live audio traversal pass on physical Android prior to broad public sync expansion (skipped by user scope in M7 and M8B.2).

## M8A: Production Infrastructure, Atomic Deployment & Security Verification

**Status: COMPLETED (28 December 2026).** **Dependencies:** M7 Release Candidate (`69a5a3f`) and verified app/migration baseline (`5255fd1`). [M8A Production Deployment & Security Verification](M8A_PRODUCTION_DEPLOYMENT.md) · [M8A.1 Preflight Audit](M8A_PREFLIGHT_AUDIT.md)

- [x] **M8A.1 Preflight Audit (`docs/M8A_PREFLIGHT_AUDIT.md`):** Verified baseline `5255fd1` (`1.0.0+1`), `17/17` protected-file Git blob checksums, frozen FigCraft design, Drift v1 schema, and all 5 SQL migrations unchanged.
- [x] **M8A.2 Provisioning (`cashflow-production`):** Provisioned isolated production project (`nmxgucwxxyvhghxwdmou`, `ap-southeast-1`, PostgreSQL `17.12`, separate from `cashflow-staging` `ccbskebmstxblwzcgaua`), verified TLS `verify-full` with pinned Supabase root CA over Session Pooler `5432`.
- [x] **M8A.3a Migration Rehearsal (`ci/m8a3a-migration-rehearsal`, PR #1):** Passed isolated GitHub Actions rehearsal ([Run 51909295706](https://github.com/restufrmnsyh/CashFlow/actions/runs/51909295706)) with `395/395` pgTAP + `86/86` HTTP/concurrency (`481` unique checks).
- [x] **M8A.3c Backup & Recovery Rehearsal (`ci/m8a3c-backup-recovery-rehearsal`, `2828b94`):** Passed isolated dual-archive logical backup and non-superuser PG17 restore rehearsal ([Run 52042828081](https://github.com/restufrmnsyh/CashFlow/actions/runs/52042828081), `14/14` steps, `395/395` pgTAP, `86/86` HTTP/concurrency) with explicit logical-backup scope boundaries documented.
- [x] **M8A.3b Atomic ACL Rehearsal & Production Deployment (`ci/m8a3b-acl-atomic-rehearsal`, `6cfe5a3`):** Passed isolated non-superuser PG17 Atomic All-5 rehearsal ([Run 52047163255](https://github.com/restufrmnsyh/CashFlow/actions/runs/52047163255), `13/13` steps, `0 ms` intermediate exposure, `215/215` `statements[]` parity vs CLI `3.8.0`, `395/395` pgTAP, `86/86` HTTP/concurrency), followed by accepted read-only production preflight/schema-only snapshot and production **Atomic All-5** deployment (`COMMITTED`, bundle SHA-256 `42c9252e...`, `5/5` migrations, `215/215` statements parity `902e6d24...`).
- [x] **M8A.4 Final Production Verification & Cleanup:** Verified Data API (`public` only, `Automatically expose new tables = OFF`), `13/13` anonymous HTTP negative probes (`HTTP 401` + SQLSTATE `42501`), post-remediation tri-state HTTP audit (`14 PASS`, `0 FAIL`, `3 NOT_VERIFIABLE` corroborated in Dashboard), Security Advisors (`0 errors`, `2 warnings` documented as intentional architecture on `push_sync_operation`/`pull_sync_changes`), Auth policies + interim Gmail SMTP with 4 Indonesian HTML templates, **`22/22` unique production Auth & SMTP smoke checks across two separately preserved runs** (Run #1 `Full` `19/22 PASS` + Run #2 `TailRecovery` `8 PASS / 0 FAIL` closing the exact 3 remaining recovery/sign-out/revocation checks with zero retry on `P3` login, global logout, and refresh-token probe), exact-ID smoke user cleanup, and final post-cleanup `VerifyM8A4` SQL audit (**`14/14 PASS`**, `auth_users = 0`, `storage_objects = 0`, `allowlist_row_count = 0`, `zero_unexpected_data = true`).

## M8B: Production Client Rollout (Option C), Physical QA & GitHub Releases

**Status: COMPLETED — MILESTONE M8 CLOSED (29 December 2026).** **Dependencies:** M8A Production Infrastructure & Deployment (`d4a14a4`). [M8B Production Release Report](M8B_PRODUCTION_RELEASE.md) · [CHANGELOG](../CHANGELOG.md)

- [x] **M8B.1 Production Client Implementation, Local Verification & Signed R8 APK (`1.0.0+2`):** Hard-pinned `CASHFLOW_ENV=production` to `https://nmxgucwxxyvhghxwdmou.supabase.co` (HTTPS port `443`), implemented Option C atomic full-sync gate (`CASHFLOW_ENABLE_PRODUCTION_SYNC=true`, default `false` fail-closed, server allowlist enforced), host-namespaced production secure auth storage (`SecureSupabaseLocalStorage`, `SecureGotrueAsyncStorage`, `AuthMetadataStore`, `AuthTerminationBarrier`), refined unauthorized `AuthHandoffScreen` Indonesian copy, bumped `mobile/pubspec.yaml` to `1.0.0+2`, passed `dart format` (`202` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`405 passed, 0 failed, 15 skipped`** — `15` skipped require disposable local Supabase env vars, incl. `9/9` `m8b_production_rollout_test.dart`), validated allowlist helper on disposable PG17, built and audited signed R8 production APK `CashFlow-v1.0.0-android-release.apk` (`69,113,285` bytes / `65.91 MB`, SHA-256 `fad2386cf3858ae4dce801250a2c467bca6d3e9947a430537f26c7dacfeaa40b`, upload cert `efec2a2e...329`, `0` embedded secrets, `9/9` binary auditor regression tests PASS, `0` missing icons).
- [x] **M8B.2 Physical Device QA & Controlled Hosted Verification (`iQOO Z10R 5G` / Android 16 / API 36):** Verified in-place upgrade from RC `1.0.0+1` → `1.0.0+2` without data clear, staging→production environment isolation, production Auth/SMTP 6-digit Indonesian OTP & R8 Keystore force-stop persistence, Option C unauthorized UX (`allowlist = 0`), authorized owner onboarding + M6A–M6D auto-sync, full integer-IDR financial regression (wallets, category archive exclusion, income/expense, canonical transfer + fee counted once, budget, Safe-to-Spend, Activity search, Edit Profile), offline-first + force-stop + reconnect auto-sync recovery, production in-place reinstall zero-data-loss, genuine two-client M6C conflict detection & manual `accept_remote` resolution, `revoke_sync_owner` sync denial with local data preserved, Dark theme + `200%` font scale (`0` overflow), `57/57` labeled clickable controls (`0` unlabeled), and exact-UUID QA cleanup followed by fresh `VerifyM8A4` (**`14/14 PASS`**, `allowlist_row_count = 0`, `zero_unexpected_data = true`, evidence SHA-256 `7c5513caa1cab5f4717b32530bdd025f4a73dc8c90b143a20246ce522ff757bc`). **TalkBack live audio traversal:** explicitly **SKIPPED** by user scope (not tested).
- [x] **M8B.3 Release Closure, PR Merge, Tag `v1.0.0` & GitHub Release:** Published `docs/M8B_PRODUCTION_RELEASE.md`, updated `CHANGELOG.md`, `docs/TASKS.md`, and `README.md` (with Android APK download & SHA-256 verification section), merged to `main`, tagged `v1.0.0`, published GitHub Release `v1.0.0` with `CashFlow-v1.0.0-android-release.apk` + `.sha256`, and verified downloaded APK checksum parity (`fad2386cf3858ae4dce801250a2c467bca6d3e9947a430537f26c7dacfeaa40b`). Production sync allowlist remains `0` rows (Option C deny-by-default).

## M9A: Official Branding & Visual Identity Integration

**Status: COMPLETED (`v1.0.1` / `1.0.1+3`, 29 December 2026).** **Dependencies:** M8 Production Release (`v1.0.0`, `99fb7ae`). [Brand Assets Inventory](../branding/README.md) · [CHANGELOG](../CHANGELOG.md)

- [x] **M9A.1 Master Brand Assets (`Flow Rupiah 02C`):** Vectorized master SVGs (`98.96%` white IoU, `99.48%` mint IoU vs `1254×1254` reference), artifact-free `1024×1024` master PNGs (full-color, transparent mark, monochrome white/indigo), and GitHub README rounded-square badge organized in `branding/` outside `mobile/` (zero master bloat in APK).
- [x] **M9A.2 Android Application Icons:** Replaced all default Flutter launcher icons with Android Adaptive Icons (`mipmap-anydpi-v26/ic_launcher.xml` & `ic_launcher_round.xml`), `#3734A8` background, transparent vector foreground (`maxRadius = 31.4dp <= 33dp` safe zone), Android 13+ monochrome themed icon, and supersampled legacy + round PNGs across `mdpi`..`xxxhdpi` (`android:roundIcon` wired in `AndroidManifest.xml`).
- [x] **M9A.3 Native & Flutter Splash Screen:** Implemented Android 12+ native SplashScreen API (`values-v31/styles.xml`, `values-night-v31/styles.xml`, `ic_splash_logo.xml` `288dp` with `maxRadius = 76dp <= 80dp` safe zone), pre-Android 12 `launch_background.xml` (API 24–30), canvas-matched `NormalTheme` (`#F7F8FC`/`#121420`), and branded `SplashBootScreen` (Flow Rupiah mark, `CashFlow` wordmark, *"Kendalikan arus, tentukan arah."*, reduced-motion support, zero artificial delay, `3/3` widget tests).
- [x] **M9A.4 README Branding, Build `1.0.1+3`, Physical QA & GitHub Release `v1.0.1`:** Updated `README.md`, `CHANGELOG.md`, and `docs/TASKS.md`; passed `dart format` (`203` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`408 passed, 0 failed, 15 skipped`**), `9/9` binary auditor regressions, signed R8 APK `CashFlow-v1.0.1-android-release.apk` (`69,546,085` bytes / `66.32 MB`, SHA-256 `1123f75f15ce37ba6b922ef13c685eee6df37b33ef4b57675c267610028b801c`, upload cert parity `efec2a2e...329`, `0` changes to `pubspec.lock` or 5 baseline migrations), physical **Android 16 (API 36)** in-place upgrade (`1.0.0+2 → 1.0.1+3`, `firstInstallTime` intact, cold start `486 ms`, warm start `148 ms`, `0` logcat errors; active logged-in session persistence not re-tested to preserve `auth.users = 0`), PR merge to `main`, annotated tag `v1.0.1`, and GitHub Release `v1.0.1` publication with verified downloaded APK SHA-256 parity. Production sync allowlist remains `0` rows (Option C deny-by-default).

## M9B: On-Device Receipt Scanning & Local Auto-Categorization

**Status: COMPLETED (`v1.0.2` / `1.0.2+4`, 30 December 2026).** **Dependencies:** M9A Branding Release (`v1.0.1`, `3bfe73d`). [CHANGELOG](../CHANGELOG.md)

- [x] **M9B.1 Native Android On-Device OCR, Zero-Permission Capture & Share-to-CashFlow:** Integrated bundled `com.google.mlkit:text-recognition:16.0.1` in `MainActivity.kt` + `ReceiptOcrCoordinator.kt` with Android `ImageDecoder` (`ALLOCATOR_SOFTWARE`) + `BitmapFactory` fallback on a background executor, zero-permission system camera capture (`FileProvider` scoped strictly to `cacheDir/receipt_scan/`, auto-deleted after OCR), Android 13+ Photo Picker / `ACTION_OPEN_DOCUMENT` fallback, `ACTION_SEND` `image/*` share intent gated by `BootstrapState.previewReady` & owner isolation, and full R8 `ComponentRegistrar` / ML Kit keep rules in `proguard-rules.pro`.
- [x] **M9B.2 Pure Dart Indonesian Receipt Parser & History-Aware Auto-Categorizer:** Implemented integer-only `IndonesianReceiptParser` (Grand Total priority over Subtotal/Tunai/Kembalian/PPN, `expense`/`income`/`transfer` detection, transfer principal vs admin fee separation without double counting, WIB date/time extraction rejecting future dates) and `ReceiptAutoCategorizer` (owner transaction history learning first, Indonesian merchant/keyword dictionary second, strictly matching active non-archived categories and active wallets).
- [x] **M9B.3 Quick Add Integration, Review Screen & Form Pre-Fill:** Added `Pindai bukti bayar` to `showQuickAdd`, built `/receipt-scan` (`ReceiptScanScreen`) with Light/Dark tokens and `200%` text-scale reflow, and wired `TransactionPrefillDraft` / `TransferPrefillDraft` into `TransactionFormScreen` and `TransferFormScreen` preserving `AtomicMutationWriter` commits.
- [x] **M9B.4 Verification, Physical Android 16 QA & GitHub Release `v1.0.2`:** Passed `dart format` (`212` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`420 passed, 0 failed, 15 skipped`**, incl. `12/12` `receipt_scan` unit/widget tests), signed R8 APK `CashFlow-v1.0.2-android-release.apk` (`101,264,919` bytes / `96.57 MB`, SHA-256 `087353effac7c85476e5b210efc46ca0534b06a4499d1336584bd643ae6f2b24`, upload cert parity `efec2a2e...329`, `0` embedded secrets, `0` dangerous permissions, `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, or hosted Supabase config), physical **Android 16 (API 36)** in-place upgrade (`1.0.1+3 → 1.0.2+4`, `firstInstallTime` intact, live QRIS screenshot & receipt photo OCR verified, `0` crash logcat), PR merge to `main`, annotated tag `v1.0.2`, and GitHub Release `v1.0.2` publication with verified downloaded APK SHA-256 parity.

## M9C: Offline Excel (`.xlsx`) Financial Recap Export

**Status: COMPLETED (`v1.0.3` / `1.0.3+5`, 30 December 2026).** **Dependencies:** M9B Receipt Scanning Release (`v1.0.2`, `698fae4`). [CHANGELOG](../CHANGELOG.md)

- [x] **M9C.1 Pure-Dart OOXML `.xlsx` Writer & Canonical Integer-IDR Aggregator:** Implemented zero-dependency PKZIP/Deflate writer (`xlsx_zip_writer.dart`), canonical aggregator (`excel_recap_aggregator.dart`, preserving transfer principal neutrality, single-counted transfer admin fee, and archived wallet balance inclusion), and styled 2-sheet `.xlsx` builder (`excel_recap_workbook_builder.dart`: `Ringkasan` + `Riwayat Transaksi` with Brand Indigo `#3734A8` frozen headers, `"Rp"#,##0;-"Rp"#,##0;"Rp"0` integer cells, and XML-escaped `inlineStr` formula-injection safety).
- [x] **M9C.2 Zero-Permission Android Save/Share Coordinator & Parallel Drift Querying:** Added `ExportFileCoordinator.kt` (`ACTION_CREATE_DOCUMENT` Save As + `FileProvider` `ACTION_SEND` share under `cacheDir/exports/`, `0` storage permissions) wired into `MainActivity.kt` and `receipt_scan_file_paths.xml`, plus parallel repository + `FinancialQueryService` loading in `excel_export_service.dart` (eliminating Riverpod 3 `autoDispose` stream deadlock).
- [x] **M9C.3 Activity & Account Export UI Entry Points:** Added `48×48` download action on `ActivityScreen`, `Ekspor rekap Excel (.xlsx)` item on `AccountScreen`, and `showExcelExportSheet` with period chips, live integer-IDR preview, Save/Share CTAs, and `CashFlowAppInfo.version = '1.0.3'`.
- [x] **M9C.4 Verification, Physical Android 16 QA & GitHub Release `v1.0.3`:** Passed `dart format` (`219` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`423 passed, 0 failed, 15 skipped`**, incl. `3/3` `excel_recap_export_test.dart`), signed R8 APK `CashFlow-v1.0.3-android-release.apk` (`101,396,167` bytes / `96.70 MB`, SHA-256 `1fb03f952c1dee387b6f6b4e9595d7f1eaeb6df7ec33523006284dbb775c6005`, upload cert parity `efec2a2e...329`, `0` embedded secrets, `0` dangerous permissions, `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, or hosted Supabase config), physical **Android 16 (API 36)** in-place upgrade (`1.0.2+4 → 1.0.3+5`, live `.xlsx` export verified, `0` crash logcat), PR merge to `main`, annotated tag `v1.0.3`, and GitHub Release `v1.0.3` publication with verified downloaded APK SHA-256 parity.

## M9D: E-Wallet Live Camera Scanner & Two-Column Thermal OCR Hardening

**Status: COMPLETED (`v1.0.4` / `1.0.4+6`, 31 December 2026).** **Dependencies:** M9C Excel Recap Export (`v1.0.3`, `1fe2c8f`). [CHANGELOG](../CHANGELOG.md)

- [x] **M9D.1 Native Camera2 Live Scanner (`ReceiptCameraActivity.kt`):** Implemented zero-dependency fullscreen Camera2 scanner activity with receipt framing brackets, continuous AF + tap-to-focus, flashlight/torch toggle, in-camera zero-storage-permission Gallery picker (`ACTION_PICK_IMAGES` / `ACTION_OPEN_DOCUMENT`), edge-to-edge safe insets, and graceful camera-permission fallback (`AndroidManifest.xml` adds `CAMERA` + optional `camera.any`/`camera.flash` features; `0` storage permissions).
- [x] **M9D.2 Instant Camera Entry & Riverpod 3 Fix:** Wired `ReceiptScanScreen(autoLaunchCamera: true)` on `/receipt-scan` so tapping *Pindai bukti bayar* opens the live camera immediately (auto-popping on cancel, keeping Share-to-CashFlow intact) and replaced `autoDispose` `.future` lookups in `ReceiptScanController` with direct repository queries.
- [x] **M9D.3 Two-Column Thermal OCR & `Grand Total` / `Rounding` Hardening:** Added ML Kit `boundingBox` spatial row reconstruction (`reconstructVisualRows`) in `ReceiptOcrCoordinator.kt`, split-column label/value pairing, parking-footer exclusion, `Grand Total > Total > Subtotal` scoring fix, condensed thermal-font OCR digit normalization (`28.50O` / `28. 500`), deterministic integer `Total + Rounding` reconciliation (`28.501 - 1 = 28.500`), and footer-noise filtering in `ReceiptAutoCategorizer`.
- [x] **M9D.4 Verification & Physical Android 16 QA (`v1.0.4` / `1.0.4+6`):** Passed `dart format` (`219` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`428 passed, 0 failed, 15 skipped`**, incl. `17/17` `receipt_scan` tests), signed R8 APK `CashFlow-v1.0.4-android-release.apk` (`101,494,623` bytes / `96.79 MB`, SHA-256 `546800cc080c29bdae52611a2e309255046454cc1477bd6dc24c67ba270ee602`, upload cert parity `efec2a2e...329`, `0` embedded secrets, `0` storage permissions, `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, or hosted Supabase config), and physical **Android 16 (API 36)** in-place upgrade (`1.0.3+5 → 1.0.4+6`, live camera UI, flashlight, gallery alignment, and Mie Gacoan `Grand Total` verified, `0` crash logcat).
