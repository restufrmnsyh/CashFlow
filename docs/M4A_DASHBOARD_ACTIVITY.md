# M4A — Live Dashboard & Activity Integration

**Status:** Complete (7 December 2026)  
**Baseline Git commit:** `d9cec454c4d7b52ac851bbc46befce588aba37f7` (`d9cec45` — M3 Stabilization & Android Runtime Verification)  
**Dependencies:** M1B (`ccd362a`), M2A (`7f83bc6`), M2B (`b961ff7`), M3A (`11c9d73`), M3B (`78ccc9c`), M3C (`c82c2e0`), M3 Stabilization (`d9cec45`), frozen design `v1.0-design.5`  
**Milestone split:** M4A — Live Dashboard & Activity (complete) · M4B — Monthly Budget Management (pending) · M4C — Safe-to-Spend & Final Local Integration (pending). **Overall M4 is not yet complete.**

## 1. Dashboard Architecture & Reactive Providers

M4A introduces owner-scoped Riverpod application controllers over existing M2B repositories and `FinancialQueryService` without duplicating any financial calculation engine:

- **`mobile/lib/features/dashboard/application/dashboard_controllers.dart`**:
  - `dashboardSelectedPeriodProvider`: `NotifierProvider.autoDispose<DashboardSelectedPeriodController, MonthPeriod>` defaulting to `cashFlowClockProvider.todayJakarta().toMonthPeriod()`, automatically resetting when `activeOwnerIdentityProvider` changes.
  - `dashboardBalanceVisibleProvider`: session-scoped visibility toggle surviving branch tab switches and automatically resetting on owner switch or logout.
  - `dashboardStateProvider`: `StreamProvider.autoDispose<DashboardState?>` watching `ownerDatabaseProvider` (emits `null` when no authenticated owner is active) and combining live streams from:
    1. `WalletRepository.watchWallets(includeArchived: true)`
    2. `FinancialQueryService.watchAllWalletBalances(includeArchived: true)`
    3. `FinancialQueryService.watchMonthlyIncome(period)`
    4. `FinancialQueryService.watchMonthlyExpense(period)`
    5. `FinancialQueryService.watchMonthlyTransferFeeExpense(period)`
    6. `FinancialQueryService.watchActivityHistory()`
    7. `CategoryRepository.watchCategories(includeArchived: true)`
    8. `SafeToSpendRepository.watchSafeToSpend(todayOverride: today)`
    9. `ProfileRepository.watchProfile()`
  - All combined Drift `StreamSubscription`s are cancelled **synchronously** inside `StreamController.onCancel` before returning `Future.wait(...)`, preserving M3 Stabilization's concurrent close lifecycle guarantees (`AppDatabase.close()` / `OwnerDatabaseManager`) without `StreamQueryStore` concurrent modification errors.
  - Distinct SQL aliases (`SELECT 1 AS wallet_balances_trigger`, `sts_config_trigger`, `sts_calc_trigger`, `monthly_budgets_trigger`, `budget_overview_trigger`) prevent Drift's `StreamQueryStore` from deduplicating unrelated table-watch triggers when multiple reactive streams are active concurrently on Beranda.

- **`mobile/lib/features/dashboard/presentation/home_screen.dart` & `dashboard_cards.dart`**:
  - Displays Jakarta date eyebrow (`formatIndonesianWeekdayAndDateUpper`) and owner profile greeting (`Halo, <firstName>` when a profile exists, or honest `Halo` without hardcoded fixture names).
  - `BalanceCard`: shows total balance across all non-deleted wallets (including archived wallets, labeled `'Termasuk saldo dompet diarsipkan'` when archived wallets exist), period selector (`Pilih periode`) separating lifetime **Total saldo** from **Ringkasan bulan** (`Pemasukan` / `Pengeluaran`), and balance visibility toggle whose masked state never leaks monetary figures into `semanticsLabel`.
  - `Dompet saya`: horizontal active-wallet carousel (`PageStorageKey('wallet-rail')`) using real wallet names, types, semantic icons (`walletIconGlyph`), semantic colors (`resolveSemanticColorPair`), and live derived balances. Tapping any wallet card opens `/wallets/${wallet.id}` using its canonical UUID. Empty active wallet state shows an honest prompt with a `'Tambah dompet'` CTA (`/wallets/new`).
  - `SafeToSpendCard`: read-only live evaluation from `SafeToSpendRepository.watchSafeToSpend`, rendering honest `Belum diatur`, `Tanggal pemasukan tiba`, `Dana tersedia minus`, or `Sisa N hari` + integer floor allowance without preview fixtures, while keeping `/safe-to-spend` as the navigation entry point for M4C.
  - `Transaksi terbaru`: top 3 canonical `activity_events` via reusable `CanonicalActivityRow`, navigating directly to `/transactions/:id` or `/transfers/:id` with real entity UUIDs.

## 2. Financial Calculations & Reconciliation

All monetary aggregates derive strictly from `FinancialQueryService`, SQLite derived views (`wallet_movements`, `expense_events`, `activity_events`), and `MoneyMath` checked integer arithmetic:
- **No floating point**: every balance, total, and allowance stays exact integer `int` IDR.
- **Opening balances**: included once per wallet (`opened_on <= asOf`); never counted as monthly income (including after opening balance corrections).
- **Archived wallets**: included in total balance (`Total saldo`) while hidden from the active wallet carousel.
- **Monthly periods**: half-open `Asia/Jakarta` calendar intervals `[first of month, first of next month)`, verified across UTC/WIB midnight boundaries (`2026-10-31 23:50 WIB` vs `2026-11-01 00:10 WIB`).
- **Transfers**: principal is neither income nor expense; optional admin fee is counted exactly once in `monthlyExpense` via `expense_events`.
- **Tombstones & cross-month edits**: tombstoned transactions disappear immediately from totals and history; editing a transaction's date across months updates both old and new monthly summaries reactively.
- **Verified deterministic scenario (Section 13)**:
  - Seed via repositories: `BCA` Rp1.000.000, `DANA` Rp500.000, Income Rp6.500.000, Expense Rp350.000, Transfer `BCA → DANA` Rp200.000 + Fee Rp2.500.
  - Live UI reconciliation on Beranda & Aktivitas: `BCA = Rp6.947.500`, `DANA = Rp700.000`, `Total saldo = Rp7.647.500`, `Pemasukan = Rp6.500.000`, `Pengeluaran = Rp352.500`, `Canonical activity events = 3`.

## 3. Activity Query, Search & Filter Behavior

- **`mobile/lib/features/activity/application/activity_controllers.dart`**:
  - `ActivityDateFilter` (`ActivityDateAll`, `ActivityDateToday`, `ActivityDateMonth(MonthPeriod)`).
  - `activityFilterProvider`: preserves search query, date/period filter, wallet filter, activity kind (`expense` / `income` / `transfer`), and category filter across bottom-tab switches and detail round-trips, while resetting cleanly on owner switch or logout.
  - `activityHistoryProvider`: pushes `period`, `walletId`, `categoryId`, and `eventKind` into `FinancialQueryService.watchActivityHistory(...)`, applies case-insensitive search across `note`, category name (including `feeCategoryId`), and source/destination wallet names, and groups results by Jakarta calendar date (`Hari ini`, `Kemarin`, Indonesian weekday + `DD MMM`) preserving stable SQLite ordering (`occurred_on DESC, occurred_at DESC, source_id ASC`).
- **`mobile/lib/features/activity/presentation/activity_screen.dart` & `CanonicalActivityRow`**:
  - Renders income (`+`), expense (`−`), and one neutral canonical transfer row (`src → dst · Biaya Rp...` when `feeAmount > 0`), never duplicate debit/credit rows.
  - Preserves historical names of archived wallets and categories with `'(Diarsipkan)'`.
  - Distinguishes empty ledger (`Belum ada transaksi`) from filtered empty results (`Transaksi tidak ditemukan` with `'Hapus filter'` reset CTA).
  - Preserves scroll position (`PageStorageKey('/activity')`) and active filters across tab switches and detail navigation.

## 4. Fixture Removal Boundary & Honest Loading/Error States

- **Beranda (`HomeScreen`) & Aktivitas (`ActivityScreen`)**: zero dependency on `financialFixtureProvider` in functional sessions. Empty databases display `Rp0` and honest empty states with zero automatic financial seeding.
- **Loading & error honesty**: database loading displays `Memuat ringkasan…` / `Memuat aktivitas…` and query/lifecycle errors display `Belum dapat memuat` with `'Coba lagi'` — never substituting `Rp0` or M1 fixtures.
- **Anggaran (`BudgetScreen`)**: remains clearly labeled `PRATINJAU · RENCANA BULANAN` until M4B wires `BudgetRepository`.
- **Safe-to-Spend configuration (`/safe-to-spend`)**: remains an explicit development destination until M4C; Beranda renders only read-only repository state.
- **Pure preview utilities**: `FinancialFixture` and `filterPreviewEntries` remain intact solely for M1 preview screens (`BudgetScreen`) and explicit fixture unit tests (`financial_fixture_test.dart`).

## 5. Owner Isolation, M3 Stabilization & Navigation

- Every dashboard and activity stream is scoped to `activeOwnerIdentityProvider` / `ownerDatabaseProvider`; switching owners disposes old streams synchronously and resets filter/period/visibility state so Owner B never sees Owner A's data.
- `AppBuildMode.release` and `AppBuildMode.profile` block `/home` and `/activity` to `/auth/welcome` without opening any debug database or exposing fixtures.
- All M3 Stabilization protections (`NegativeBalanceConsent` atomic validation, `AppDatabase.close()` shared completion Future, and `OwnerDatabaseManager` close completion wait) remain untouched and passing.
- Four independent navigation branches, five bottom navigation items, centered modal `Tambah` (no FAB), and existing Quick Add flows remain unchanged.

## 6. Automated Test Results & Visual Verification

Executed on Antigravity Linux x86_64 VM (Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`):

| Check | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/dashboard/ test/features/activity/` | Exit 0; **21 passed**, 0 failed |
| `flutter test --no-pub` (full suite) | Exit 0; **188 passed** (167 M1–M3S baseline + 21 M4A), 0 failed |
| Frozen design `design/CashFlow.figcraft` | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Drift schema v1 | `.drift` files, `app_database.g.dart`, and `drift_schema_v1.json` unchanged |

Visual verification compared live Beranda and Aktivitas screens against frozen PNG exports (`251-beranda.png`, `313-aktivitas.png`, `2423-filter-transaksi.png`, `2424-filter-dompet.png`, `2425-filter-kategori.png`, `2426-filter-tanggal.png`, `2245-batas-belum-diatur.png`) and verified responsive layout across `360`/`390` logical widths, `1.0x`/`2.0x` text scale, Light/Dark themes, search keyboard insets (`viewInsets.bottom = 300`), Android `48 × 48` touch targets, labeled semantics, and zero `RenderFlex` overflow.

## 7. Known Limitations & Deferred Android Verification

- **M4B / M4C scope boundaries**:
  - `BudgetScreen` (`/budget`, `/budget/manage`, `/budget/:id`) still uses M1 preview data (marked `PRATINJAU · RENCANA BULANAN`) until M4B.
  - `/safe-to-spend` configuration UI is not implemented yet (M4C).
  - Account profile display on `AccountScreen` still references preview profile strings until M5 authentication/profile management.
- **Deferred Android runtime verification for M4A**:
  - Prior M3 Android runtime verification (`docs/M3_STABILIZATION.md`) validated M3 screens only and is **not** claimed as Android device verification of M4A's live Beranda and Aktivitas UI.
  - The following checks remain deferred to a local Android workstation (this Linux VM has no Android Emulator, NDK, or `build-tools 36.0.0`):
    - `flutter build apk --debug --no-pub` with M4A changes
    - Android emulator launch & live Beranda/Aktivitas device screenshot review (Light/Dark, keyboard search, filter sheets)
    - Physical-device TalkBack traversal (including hidden balance announcements) and newer-API predictive Back verification

## 8. Readiness & Instructions for M4B

M4B (*Monthly Budget Management*) can now proceed directly on top of M4A:
1. Build owner-scoped reactive budget controllers over `BudgetRepository` and `FinancialQueryService` (monthly period selector, assigned vs unbudgeted spending, and `transfer_fee` spending inclusion).
2. Replace M1 preview data in `BudgetScreen` (`/budget`), `/budget/manage`, and `/budget/:id` using exact unrounded integer ratio thresholds (`<80%`, `80%–99%`, `>=100%`) and half-up integer percentage display rounding per `docs/BUSINESS_RULES.md`.
3. Remove the `PRATINJAU` marker from `BudgetScreen` once backed by live `BudgetRepository` data and keep Safe-to-Spend configuration UI scoped to M4C.
