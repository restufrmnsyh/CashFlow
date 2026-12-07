# M4B — Monthly Budget Management

**Status:** Complete (7 December 2026)

**Baseline Git commit:** `d5c0b7e460c69fc9e8bb12841b67703bb7652ae4` (`d5c0b7e` — M4A Live Dashboard & Activity Integration)

**Dependencies:** M1B (`ccd362a`), M2A (`7f83bc6`), M2B (`b961ff7`), M3A (`11c9d73`), M3B (`78ccc9c`), M3C (`c82c2e0`), M3 Stabilization (`d9cec45`), M4A (`d5c0b7e`), frozen design `v1.0-design.5`

**Milestone split:** M4A — Live Dashboard & Activity (complete) · M4B — Monthly Budget Management (complete) · M4C — Safe-to-Spend & Final Local Integration (pending). **Overall M4 is not yet complete.**

## 1. Budget Architecture & Owner-Scoped Reactive Providers

M4B replaces the M1 preview `BudgetScreen` with live, owner-scoped Monthly Budget Management over the existing M2B `BudgetRepository`, `CategoryRepository`, `WalletRepository`, `FinancialQueryService`, `MoneyMath`, and `AtomicMutationWriter` without introducing any parallel calculation engine or modifying Drift schema v1:

- **`mobile/lib/features/budgets/application/budget_controllers.dart`**:
  - `tryParseMonthQuery(String?)`: strict `YYYY-MM` query validator backed by `MonthPeriod.parseYearMonth` (`1970..9999`, `01..12`), returning `null` for malformed or out-of-range values without throwing or leaking raw strings.
  - `budgetSelectedPeriodProvider`: `NotifierProvider<BudgetSelectedPeriodController, MonthPeriod>` shared across `/budget`, `/budget/manage`, and `/budget/new`. Defaults to `cashFlowClockProvider.todayJakarta().toMonthPeriod()`, survives tab switching, and resets automatically when `activeOwnerIdentityProvider` changes.
  - `monthlyBudgetOverviewProvider`: `StreamProvider.autoDispose<MonthlyBudgetScreenState?>` emitting `null` when no authenticated owner database is active, and combining:
    1. `BudgetRepository.watchMonthlyBudgetOverview(period)` (`SELECT 1 AS budget_overview_trigger`)
    2. `CategoryRepository.watchCategories(includeArchived: true)`
    3. `_watchAvailableBudgetPeriods(db)` (`SELECT 1 AS budget_available_months_trigger`, reading `{db.budgets, db.transactions, db.transfers}`)
  - `budgetFormOptionsProvider(MonthPeriod)`: combines active expense categories (`CategoryRepository.watchCategories(kind: 'expense', includeArchived: false)` — including `transfer_fee` when present, never income or archived categories) with `BudgetRepository.watchMonthlyBudgets(period)` to surface existing category-month budgets cleanly before submission.
  - `budgetDetailProvider(String budgetId)`: validates canonical UUID format before querying; emits `null` for invalid, missing, tombstoned, or foreign-owned UUIDs; combines a uniquely keyed Drift trigger (`SELECT 1 AS budget_detail_trigger` watching `{db.budgets, db.transactions, db.transfers}`), `WalletRepository.watchWallets(includeArchived: true)`, and `CategoryRepository.watchCategories(includeArchived: true)` to deliver live `BudgetProgressRecord`, category metadata (preserving archived names), and related monthly `activity_events` (`category_id == budget.categoryId OR fee_category_id == budget.categoryId`).
  - `budgetMutationControllerProvider`: re-entrancy-safe `NotifierProvider.autoDispose<BudgetMutationController, bool>` wrapping `BudgetRepository.createBudget`, `updateBudget`, and `deleteBudget`.
  - **Lifecycle safety**: every combined `StreamController` cancels all Drift `StreamSubscription`s synchronously in `onCancel` before awaiting `Future.wait<void>(pending)`, and every `customSelect` trigger uses a unique SQL column alias to prevent Drift `StreamQueryStore` key collisions across concurrent Beranda, Aktivitas, and Anggaran streams.

## 2. Live Budget Screens & Routes

All budget destinations live inside the Anggaran (`StatefulShellBranch`) navigation branch in `mobile/lib/core/routing/app_router.dart`, with static paths registered ahead of `:id`:

| Route | Screen | Behavior & Frozen Reference |
|---|---|---|
| `/budget`, `/budget?month=YYYY-MM` | `BudgetScreen` | Live monthly overview (`282-anggaran.png`), `RENCANA BULANAN` eyebrow (M1 `PRATINJAU` removed), period chip (`Nov 2026`), hero card (`Sisa anggaran`, `dari Rp...`, clamped bar, `Terpakai Rp...`, tenths-percent overview), unbudgeted expense notice when applicable, category rows (`CategoryBudgetRow`), top-severity alert banner, and `Kelola anggaran` / `Tambah anggaran` CTAs. Invalid `?month=` query is rejected safely without echoing raw URI input. |
| `/budget/manage` | `BudgetManageScreen` | Monthly budget management (`2156-kelola-anggaran.png`) with period selector, total limit summary card, per-category rows with detail tap, `Ubah` (`/budget/:id/edit`), `Hapus` confirmation sheet, and `Tambah anggaran` CTA (`/budget/new`). |
| `/budget/new` | `BudgetFormScreen` | Create monthly budget (`2164-tambah-anggaran.png`): strict positive integer IDR limit (`1..1_000_000_000_000`), active expense category picker (`2418-kategori-anggaran.png`) including `transfer_fee` when present and empty-category CTA to `/categories/new?kind=expense` preserving form draft, monthly period picker (`2419-periode-anggaran.png`), duplicate category-month prevention (`2196-anggaran-sudah-ada.png`), duplicate-submit guard, stable `operationId` reuse/regeneration, and dirty-draft `PopScope`. |
| `/budget/:id` | `BudgetDetailScreen` | Category budget detail (`2180-detail-anggaran-kategori.png`, `2204-batas-anggaran-tercapai.png`): category title preserving `(Diarsipkan)`, period subtitle, status card (`Aman` / `Mendekati batas` / `Batas tercapai` / `Melebihi batas`, whole percent, bar, negative-remaining text when exceeded), `Batas bulanan` & `Sisa anggaran` info rows, related `Transaksi terkait` list via `CanonicalActivityRow` (linking expenses to `/transactions/:id` and transfer fees with `showFeeAsAmount: true` to `/transfers/:id`), `Edit anggaran`, and `Hapus anggaran` modal confirmation (`2188-hapus-anggaran.png`). Neutral `CashFlowUnavailableView` for invalid/missing/tombstoned/foreign UUIDs. |
| `/budget/:id/edit` | `BudgetFormScreen` | Pre-populated limit editor (`2172-edit-anggaran.png`): locks category and period read-only per `UpdateBudgetCommand` contract (`limitAmount` + `expectedLocalRevision`), preserves archived category labels, handles `StaleRevisionFailure` retaining the user's edited draft with `Muat ulang data`, and guards unsaved edits with `PopScope`. |

## 3. Financial Integrity, Thresholds & Section 20 Reconciliation

All budget math stays strictly integer IDR (`int` / `BigInt`) via `MoneyMath` and `BudgetRepository` (zero `double` arithmetic for money, ratios, or percentages; visual-only `[0.0, 1.0]` clamping is limited to Flutter `LinearProgressIndicator`):

- **Exact rational thresholds (`MoneyMath.evaluateBudgetStatus`)**:
  - `normal` (`Aman`): `spent * 100 < limit * 80` (e.g. `79.999 / 100.000` displays `80%` yet remains `Aman`)
  - `warning` (`Mendekati batas`): `spent * 100 >= limit * 80 && spent < limit` (e.g. `99.999 / 100.000` displays `100%` yet remains `Mendekati batas`)
  - `reached` (`Batas tercapai`): `spent == limit`
  - `exceeded` (`Melebihi batas`): `spent > limit` (displays negative signed remaining `−Rp...` and exceeded phrasing)
- **Rounding**:
  - Category utilization: half-up whole percent (`MoneyMath.budgetWholePercent`).
  - Monthly overview utilization: half-up tenths of a percent with Indonesian comma (`MoneyMath.budgetOverviewTenthsPercent` + `formatIndonesianTenthsPercent`, e.g. `58,4%`).
- **Budgeted vs unbudgeted spending & transfer fees**:
  - `totalBudgetedSpent` sums only expenses in categories that have an active budget in that month; `totalMonthlyExpense` sums all monthly `expense_events` (including transfer fees once, excluding transfer principal).
  - When `totalMonthlyExpense > totalBudgetedSpent`, `BudgetScreen` displays `Pengeluaran belum dianggarkan` with the exact difference (`MoneyMath.checkedSubtract`) and explains total monthly expenses so Beranda and Anggaran reconcile transparently.
  - Creating, updating, or deleting (tombstoning) a budget never deletes transactions and never alters wallet balances; tombstoned category-month slots can be recreated cleanly with a new UUID.
- **Verified Section 20 Financial Verification Scenario**:
  1. Base November budgets & expenses: Makanan `Rp600.000` / `Rp520.000` (`87%`, `Mendekati batas`, sisa `Rp80.000`), Belanja `Rp700.000` / `Rp385.000` (`55%`, `Aman`, sisa `Rp315.000`), Transportasi `Rp850.000` / `Rp350.000` (`41%`, `Aman`, sisa `Rp500.000`) -> Total `Rp2.150.000`, Terpakai `Rp1.255.000`, Sisa `Rp895.000`, Overview `58,4%`.
  2. Canonical transfer `BCA → DANA` `Rp200.000` + fee `Rp2.500` (without `transfer_fee` budget) -> Monthly expense `Rp1.257.500`, Budgeted spent `Rp1.255.000`, Unbudgeted expense `Rp2.500`.
  3. Add `Rp100.000` budget for `Biaya transfer` (`transfer_fee`) -> Total `Rp2.250.000`, Terpakai `Rp1.257.500`, Sisa `Rp992.500`, Overview `55,9%`, Unbudgeted `Rp0`, transfer fee counted once, wallet balances unchanged, detail row displays `−Rp2.500` and navigates to `/transfers/:id`.

## 4. Fixture Removal Boundary, Local Honesty & Isolation

- `BudgetScreen` has **zero dependency** on `financialFixtureProvider` and no longer renders `PRATINJAU`.
- Loading (`Memuat anggaran…`), error (`Belum dapat memuat` + `Coba lagi`), and empty (`Belum ada anggaran`) states never fabricate `Rp0` or preview numbers.
- Local mutation feedback explicitly confirms device-local persistence (`'Anggaran tersimpan di perangkat.'`, `'Perubahan anggaran tersimpan di perangkat.'`, `'Anggaran dihapus di perangkat.'`) and never claims cloud synchronization success.
- Owner isolation verified across `/budget`, `/budget/manage`, `/budget/:id`, and `/budget/:id/edit` (Owner B sees empty state / neutral unavailable view with zero leakage from Owner A).
- `AppBuildMode.release` and `AppBuildMode.profile` block all budget routes to `/auth/welcome` without opening any debug database.
- All M3 Stabilization protections (`NegativeBalanceConsent`, `AppDatabase.close()` shared Future, `OwnerDatabaseManager`) remain unmodified and verified.

## 5. Automated Verification Results

Executed on Antigravity Linux x86_64 VM (Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`):

| Check | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/budgets/` | Exit 0; **21 passed**, 0 failed |
| `flutter test --no-pub` (full suite) | Exit 0; **209 passed** (188 M1–M4A baseline + 21 M4B), 0 failed |
| Frozen design `design/CashFlow.figcraft` | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Drift schema v1 | `.drift` files, `app_database.g.dart`, and `drift_schema_v1.json` unchanged |

Responsive & accessibility coverage verified across `360`/`390` logical widths × `1.0x`/`2.0x` text scales × Light/Dark themes on `/budget`, `/budget/manage`, `/budget/new`, `/budget/:id`, and `/budget/:id/edit` with `androidTapTargetGuideline` (48px), `labeledTapTargetGuideline`, keyboard focus, and zero overflow.

## 6. Deferred Android Verification & Readiness for M4C

- **Deferred Android runtime verification for M4B** (Linux VM lacks Android Emulator, NDK, and `build-tools 36.0.0`; prior M3 Android runtime evidence is not claimed for M4B UI):
  - `flutter build apk --debug --no-pub` including M4B changes
  - Android emulator launch & screenshot review of live Anggaran, Kelola Anggaran, Tambah/Edit Anggaran, Detail Anggaran, and Hapus Anggaran flows (Light/Dark, keyboard insets, sheets)
  - Physical-device TalkBack traversal and newer-API predictive Back verification
- **Next milestone — M4C (*Safe-to-Spend & Final Local Integration*)**:
  - Implement `/safe-to-spend` and `/safe-to-spend/edit` over `SafeToSpendRepository` (wallet subset selection, archived selected wallet warning, next income date, expired/deficit/floor daily allowance states, local-midnight Jakarta refresh) and run final offline local integration verification across all M3–M4 screens.
