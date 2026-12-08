# M4C — Safe-to-Spend & Final Local Integration

**Status:** Complete (8 December 2026 — M4 implementation complete; Post-M4 Android Quality Gate pending on local Android workstation)

**Baseline Git commit:** `8190aa21963c55eef4727499fe46556b71c007a7` (`8190aa2` — M4B Monthly Budget Management)

**Dependencies:** M1B (`ccd362a`), M2A (`7f83bc6`), M2B (`b961ff7`), M3A (`11c9d73`), M3B (`78ccc9c`), M3C (`c82c2e0`), M3 Stabilization (`d9cec45`), M4A (`d5c0b7e`), M4B (`8190aa2`), frozen design `v1.0-design.5`

**Milestone split:** M4A — Live Dashboard & Activity (complete) · M4B — Monthly Budget Management (complete) · M4C — Safe-to-Spend & Final Local Integration (complete). **All M4 local implementation is complete; Post-M4 Android Quality Gate remains pending.**

## 1. Implemented Screens & Routes

All Safe-to-Spend routes are live in `mobile/lib/core/routing/app_router.dart` (replacing the last remaining financial `DevelopmentDestination` placeholder):

| Route | Screen | Behavior & Frozen Reference |
|---|---|---|
| `/safe-to-spend` | `SafeToSpendDetailScreen` | Live Safe-to-Spend detail matching `2221-aman-dibelanjakan.png` (`ok`), `2237-dana-tidak-mencukupi.png` (`deficit`), `2245-batas-belum-diatur.png` (`unconfigured`), and `2253-tanggal-pemasukan-tiba.png` (`expiredDate`). Displays daily allowance hero card, remainder note when `remainder > 0`, archived-wallet exclusion warning, simultaneous expired + deficit warning, full calculation breakdown (`Saldo dompet terpilih`, `Kewajiban terencana`, `Dana darurat`, `Dana tersedia`, `Pemasukan berikutnya`, `Sisa hari`, `Dompet diperhitungkan`), honest loading/error/retry states, and `Atur batas harian` / `Atur perhitungan` CTA. |
| `/safe-to-spend/edit` | `SafeToSpendFormScreen` | Live configuration form matching `2229-atur-batas-harian.png` and `2420-saldo-dompet-terpilih.png`: `all_active` vs multi-wallet `selected` picker (active wallets only; empty-wallet CTA to `/wallets/new` preserving draft), archived-wallet migration notice, integer IDR `Kewajiban terencana` & `Dana darurat` (`0..1_000_000_000_000`, empty allowed as `Rp0`), Jakarta calendar `showDatePicker` for `Pemasukan berikutnya` with expired-date inline notice, prefill on edit, `expectedLocalRevision`, `StaleRevisionFailure` + `Muat ulang data` retaining draft, duplicate submit guard, stable `operationId` reuse/regeneration, and dirty-draft `PopScope`. |

## 2. Application Controllers & Repository Integration

- **`mobile/lib/features/safe_to_spend/application/safe_to_spend_controllers.dart`**:
  - `durationUntilNextJakartaMidnight(DateTime nowUtc)`: computes exact delay until `00:00:00 WIB` (`Asia/Jakarta`, UTC+7) independent of device timezone and safe across month/year/leap-day boundaries.
  - `jakartaTodayProvider`: `NotifierProvider<JakartaTodayController, JakartaDate>` shared by both `dashboardStateProvider` (Beranda `SafeToSpendCard`) and `safeToSpendStateProvider` (`/safe-to-spend`). Schedules a deterministic one-shot midnight timer via injectable `jakartaMidnightTimerFactoryProvider`, exposes `refresh()` for app resume, resets cleanly on `activeOwnerIdentityProvider` or `cashFlowClockProvider` changes, and cancels pending timers in `ref.onDispose`.
  - `safeToSpendStateProvider`: owner-scoped `StreamProvider.autoDispose<SafeToSpendScreenState?>` combining `SafeToSpendRepository.watchSafeToSpend(todayOverride: today)`, `WalletRepository.watchWallets(includeArchived: true)`, and `FinancialQueryService.watchAllWalletBalances(includeArchived: true)`. All Drift `StreamSubscription`s cancel synchronously inside `onCancel` before `await Future.wait(...)`.
  - `safeToSpendMutationControllerProvider`: re-entrancy-safe `NotifierProvider.autoDispose<SafeToSpendMutationController, bool>` wrapping `SafeToSpendRepository.saveConfiguration` and `resetConfiguration` (preserving reset repository capability without inventing unapproved reset UI absent from frozen `2229-atur-batas-harian.png`).
- **`mobile/lib/app/cashflow_app.dart`**:
  - Attaches `AppLifecycleListener(onResume: ...)` calling `ref.read(jakartaTodayProvider.notifier).refresh()` on app resume and disposes cleanly on widget teardown.
- **`mobile/lib/features/dashboard/application/dashboard_controllers.dart` & `dashboard_cards.dart`**:
  - `dashboardStateProvider` now watches `jakartaTodayProvider`, guaranteeing Beranda's `SafeToSpendCard` and `/safe-to-spend` remain 100% consistent across ledger updates, wallet changes, config saves, Jakarta midnight rollover, and app resume.
  - `SafeToSpendCard` displays archived-wallet exclusion notice when `calc.hasArchivedSelectionWarning` is true and navigates directly to live `/safe-to-spend`.

## 3. Financial Formulas, Wallet Selection & Special States

All calculations delegate strictly to `SafeToSpendRepository.calculateSafeToSpend` and `MoneyMath` (`int` / `BigInt` checked arithmetic — zero `double`):

- **Available funds:** `selected wallet balances − planned obligations − emergency reserve` (never mutates wallet balances; never creates ledger transactions; never mixes monthly budget limits).
- **Remaining days:** `today.daysUntil(nextIncomeOn)` in `Asia/Jakarta` calendar dates (today included, income date excluded).
- **Daily allowance:** `max(0, availableFunds) ~/ remainingDays` (integer floor; `remainder = availableFunds % remainingDays` retained unallocated and shown when `> 0`).
- **Wallet selection modes:**
  - `all_active`: dynamically tracks every non-deleted, non-archived wallet as wallets are added or archived.
  - `selected`: explicit owner-scoped active wallet UUID set; archived wallets are excluded from new choices, trigger an explicit warning if previously selected, and transition to `unconfigured` (preserving the historical config row without silent deletion) if all selected wallets are archived.
  - Transfers between two selected wallets reduce eligible balance by only the transfer fee; transfers between a selected wallet and an unselected wallet adjust eligible balance by the actual wallet movement.
- **Special states:**
  - `unconfigured`: displays `Batas harian belum diatur` + `Atur batas harian` CTA (plus archived-wallet explanation if caused by archiving all selected wallets).
  - `deficit`: displays `Rp0` daily allowance, explicit negative `Dana tersedia` (`−Rp...`), and deficit guidance.
  - `expiredDate`: displays `Rp0` daily allowance, `0 hari`, never divides by zero, prompts updating `Pemasukan berikutnya`, and explicitly preserves negative deficit visibility if `availableFunds < 0` simultaneously.

## 4. Aggregate Atomicity, Idempotency & Outbox

- `SafeToSpendRepository.saveConfiguration` commits the single stable owner root (`safe_to_spend_configs`), atomic replacement of `safe_to_spend_wallets` membership rows, `entity_sync_state`, `sync_outbox`, and `outbox_dependencies` (parent wallet refs) in one Drift transaction.
- Resetting and recreating configuration reuses the exact same stable root UUID per owner.
- Injected `MutationFaultStage.beforeOutboxInsert` rolls back root, membership, and outbox atomically while retaining the UI form draft.
- Duplicate submission is blocked while saving; identical retry reuses the same `operationId`, and editing the draft regenerates a fresh `operationId`.

## 5. Final Local Integration Audit

Full audit of all local financial features confirms:
- **Zero financial preview fixtures in functional sessions:** Beranda, Anggaran, Aktivitas, Wallets, Categories, Transactions, Transfers, and Safe-to-Spend all run exclusively on real owner-scoped Drift/SQLite repositories with zero automatic financial seeding.
- **Honest deferred placeholders:** Only M5/M6/M7 non-financial/cloud destinations remain explicit `DevelopmentDestination` placeholders (`/account/profile`, `/account/security`, `/account/sync`, `/account/about`), and `AccountScreen` displays live active-wallet and durable pending-outbox counts.
- **Deterministic Section 15 vectors verified via repository & UI:**
  - Baseline (`24 Nov 2026`, `BCA 2.45M + DANA 1.295M + Tunai 1.5M = 5.245M`, obligations `3.405M`, reserve `1M`, next income `4 Des 2026`): Available `Rp840.000`, `10 hari`, Daily **`Rp84.000`**.
  - Scenario A (`BCA` only): Eligible `Rp2.450.000`, Available **`−Rp1.955.000`**, Daily **`Rp0`** (`deficit`).
  - Scenario B (next income `24 Nov`): Daily **`Rp0`** (`expiredDate`), with deficit still shown when negative.
  - Scenario C (`Rp10` / 3 days): Daily **`Rp3`**, Remainder **`Rp1`**.
  - Scenario D (midnight rollover `24 Nov -> 25 Nov`): `9 hari`, Daily **`Rp93.333`**, Remainder **`Rp3`**; app resume to `26 Nov`: `8 hari`, Daily **`Rp105.000`**.
  - Scenario E (`-Rp35.000` expense on 24 Nov): Available `Rp805.000`, Daily **`Rp80.500`**.
  - Scenario F (`Rp200.000` transfer + `Rp2.500` fee between two selected wallets): Eligible `Rp5.242.500`, Available `Rp837.500`, Daily **`Rp83.750`**.
  - Scenario G (all selected wallets archived): `unconfigured` with archived-wallet warning; historical config retained.
- **Section 17 End-to-End File-Backed Integration Journey verified:** Empty DB -> wallets/categories -> income/expense/transfer+fee -> Dashboard reconciliation -> canonical Activity -> Budgets -> Safe-to-Spend -> reactive expense edit across all 4 surfaces -> durable outbox verification -> clean file-backed SQLite close & reopen -> full reconciliation.

## 6. Automated Verification & Visual Verification

Executed on Antigravity Linux x86_64 VM (Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`):

| Check | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/safe_to_spend/` | Exit 0; **16 passed**, 0 failed |
| `flutter test --no-pub` (full suite) | Exit 0; **225 passed** (209 M1–M4B baseline + 16 M4C), 0 failed |
| Frozen design `design/CashFlow.figcraft` | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Drift schema v1 | `.drift` files, `app_database.g.dart`, and `drift_schema_v1.json` unchanged |

Visual verification compared `/safe-to-spend` and `/safe-to-spend/edit` against frozen exports (`2221`, `2229`, `2237`, `2245`, `2253`, `2420`) and verified responsive + accessibility checks across `360`/`390` logical widths × `1.0x`/`2.0x` text scale × Light/Dark themes with `androidTapTargetGuideline` (48px), `labeledTapTargetGuideline`, keyboard focus, and zero overflow.

## 7. Known Limitations & Post-M4 Android Quality Gate (Deferred)

- **Deferred Android runtime verification** (Linux VM lacks Android Emulator, NDK, and `build-tools 36.0.0`; widget tests do not substitute for native Android device testing):
  - `flutter build apk --debug --no-pub` for full M4 (M4A + M4B + M4C)
  - Android emulator/device runtime verification across Beranda, Anggaran, Aktivitas, Safe-to-Spend, Wallets, Categories, Transactions, and Transfers (Light/Dark, keyboard insets, restart persistence, date/midnight resume)
  - Physical-device TalkBack traversal and newer-API predictive Back verification
- **Post-M4 readiness:** All M4 local offline-first features are implemented and verified with 225 automated tests. After the Safe Git Checkpoint M4C, the **Post-M4 Android Quality Gate** can be executed via Codex on a local Android workstation before starting **M5 (Authentication & Supabase Integration)**.
