# M3A — Wallet & Category Management

**Status:** Complete (6 December 2026)  
**Baseline Git commit:** `6200553fb240ccc0ea4bf96d39a09e16b8ccbe83` (`6200553`)  
**Dependencies:** M1B (`ccd362a`), M2A (`7f83bc6`), M2B (`b961ff7`), frozen design `v1.0-design.5`  
**Milestone split:** M3A (complete) · M3B Income & Expense Transactions (pending) · M3C Transfer & Financial Integration (pending). **Overall M3 is not yet complete.**

## 1. Scope Implemented

M3A replaces the placeholder Wallet and Category destinations with real, offline-first Flutter screens and Riverpod application controllers backed directly by M2B Drift/SQLite repositories (`WalletRepository`, `CategoryRepository`, `FinancialQueryService`, `AtomicMutationWriter`).

Out of scope for M3A (deferred to later sub-milestones):
- Income/expense transaction create/edit/delete UI (M3B)
- Transfer creation/review UI (M3C)
- Dashboard, Budget, Activity, and Safe-to-Spend migration from M1 preview fixtures to repositories (M4)
- Real Supabase authentication & onboarding (M5)
- Cloud synchronization worker & conflict center UI (M6)

## 2. File Inventory

| File | Responsibility |
|---|---|
| `mobile/lib/core/errors/failure_message.dart` | Maps typed `CashFlowFailure` and `CashFlowDatabaseException` errors to safe Indonesian UI copy without leaking SQL, foreign IDs, or tokens. |
| `mobile/lib/core/utils/jakarta_date_format.dart` | Indonesian date formatting (`formatIndonesianDate`, `formatIndonesianShortDate`) and timezone-safe `DatePicker` conversion for `JakartaDate`. |
| `mobile/lib/shared/models/visual_catalog.dart` | Canonical UI presentation mappings for `WalletTypeValues`, `WalletIconKeyValues`, `CategoryKindValues`, `CategoryIconKeyValues`, `ColorKeyValues`, and reusable `CashFlowBadgeIcon`. |
| `mobile/lib/shared/widgets/entity_pickers.dart` | Reusable `CashFlowFormOptionRow`, `CashFlowDetailInfoRow`, `CashFlowInlineNotice`, `CashFlowUnavailableView`, wallet/category/icon/color modal picker sheets, `showDiscardDraftSheet`, and `showArchiveConfirmationSheet`. |
| `mobile/lib/shared/widgets/inputs.dart` | Exposes optional backward-compatible `enabled` and `hint` parameters on `CashFlowCurrencyInput`. |
| `mobile/lib/features/wallets/application/wallet_controllers.dart` | Reactive owner-scoped providers (`walletListProvider`, `activeWalletCountProvider`, `walletDetailProvider`, `walletRecordProvider`) and `WalletMutationController`. |
| `mobile/lib/features/wallets/presentation/wallet_list_screen.dart` | `/wallets` — total wallet balance card (including archived wallets), active & archived sections, empty/loading/error states. |
| `mobile/lib/features/wallets/presentation/wallet_form_screen.dart` | `/wallets/new` and `/wallets/:id/edit` — integer IDR opening balance, opening date picker (`<= todayJakarta`), canonical pickers, two-step opening-balance & negative-balance confirmation, stale revision reload, dirty-draft `PopScope`. |
| `mobile/lib/features/wallets/presentation/wallet_detail_screen.dart` | `/wallets/:id` — derived balance, wallet metadata, real `activity_events` history (or honest empty state), edit navigation, archive confirmation modal, neutral unavailable view for invalid/missing/foreign UUIDs. |
| `mobile/lib/features/categories/application/category_controllers.dart` | Reactive owner-scoped providers (`allCategoriesProvider`, `categoriesByKindProvider`, `categoryByIdProvider`), `hasDuplicateCategoryName`, and `CategoryMutationController`. |
| `mobile/lib/features/categories/presentation/category_list_screen.dart` | `/categories?kind=expense\|income` — `Pengeluaran` / `Pemasukan` tabs, active & archived sections, `transfer_fee` system badge, empty/loading/error states. |
| `mobile/lib/features/categories/presentation/category_form_screen.dart` | `/categories/new` and `/categories/:id/edit` — soft duplicate-name warning, canonical 7-icon picker, `transfer_fee` protection, referenced-category kind-immutability error display, archive confirmation modal, stale revision reload, dirty-draft `PopScope`. |
| `mobile/lib/core/routing/app_router.dart` | Registers static routes (`/wallets/new`, `/categories/new`) before `:id` routes and updates `availablePaths` allowlist. |
| `mobile/lib/features/dashboard/presentation/home_screen.dart` | Preview wallet cards route to `/wallets` rather than passing non-UUID fixture IDs (`bca`/`dana`/`cash`) to `/wallets/:id`. |
| `mobile/lib/features/settings/presentation/account_screen.dart` | `Dompet` row displays reactive active wallet count from `activeWalletCountProvider`. |

## 3. Navigation Contract

All M3A routes preserve the four independent `StatefulShellBranch` stacks and five visual bottom navigation items (`Beranda | Anggaran | Tambah | Aktivitas | Akun`):

- `/wallets` -> `WalletListScreen`
- `/wallets/new` -> `WalletFormScreen()` *(registered before `/wallets/:id`)*
- `/wallets/:id/edit` -> `WalletFormScreen(walletId: id)` *(registered before `/wallets/:id`)*
- `/wallets/:id` -> `WalletDetailScreen(walletId: id)`
- `/categories?kind=expense|income` -> `CategoryListScreen(initialKind: kind)`
- `/categories/new?kind=expense|income` -> `CategoryFormScreen(initialKind: kind)` *(registered before `/categories/:id/edit`)*
- `/categories/:id/edit` -> `CategoryFormScreen(categoryId: id)`

## 4. Financial Integrity, Safety & Preview Boundary

- **Integer IDR only:** Opening balance parsing uses `MoneyMath.parseIdrAmount(..., allowZero: true, emptyAsZero: true)`. Decimals, negative entries, malformed separators, and values above `Rp1.000.000.000.000` are rejected inline.
- **Separated canonical icon allowlists:** Wallet forms offer only `WalletIconKeyValues` (`wallet`, `bank`, `cash`); category forms offer only `CategoryIconKeyValues` (`food`, `shopping`, `transport`, `briefcase`, `income`, `expense`, `transfer`).
- **Opening-balance corrections & negative consent:** Changing `initial_balance` on edit prompts `'Ubah saldo awal?'`; if the repository raises `NegativeBalanceConfirmationRequiredFailure`, the UI prompts `'Saldo akan menjadi negatif'` with the exact projected balance and retries with the same `operationId` upon confirmation.
- **Archive & history preservation:** Archiving sets `archived_at` atomically. Archived wallets move to `Dompet diarsipkan` while retaining their balances inside `Saldo semua dompet` and keeping all history accessible. Archived categories move to `Kategori diarsipkan` and are excluded from active selection queries (`includeArchived: false`).
- **System category protection:** `system_key = 'transfer_fee'` (*Biaya transfer*) is displayed with a system protection indicator, cannot be archived, and cannot have its `kind` changed away from `expense`.
- **Idempotency & optimistic concurrency:** Forms disable submission while in-flight, retain all draft values on error, reuse the same `operationId` on identical retry, regenerate a fresh `operationId` when draft fields change, and handle `StaleRevisionFailure` with an explicit `'Muat ulang data'` flow instead of silently overwriting newer records.
- **Honest local-save messaging:** Successful saves display local-only Indonesian feedback (`... tersimpan di perangkat.`) and never claim cloud sync completion.
- **Preview vs real data boundary:** Beranda, Anggaran, Aktivitas, and Quick Add draft previews continue to use M1 debug fixtures until M3B/M3C/M4. Wallet and Category screens never auto-seed fake records and remain blocked in `profile`/`release` modes where `DebugOwnerIdentity` is disabled.

## 5. Verification & Deferred Checks

Executed on Antigravity Linux x86_64 VM (Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`):
- `flutter pub get --enforce-lockfile`: Exit 0, zero package version changes.
- `dart format --output=none --set-exit-if-changed lib test`: Exit 0, zero pending changes.
- `flutter analyze --no-pub`: Exit 0, zero issues.
- `flutter test --no-pub test/features/`: Exit 0, 24 passed, 0 failed.
- `flutter test --no-pub`: Exit 0, 118 passed (51 M1 + 18 M2A + 25 M2B + 24 M3A), 0 failed.
- `design/CashFlow.figcraft` SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`.
- Drift schema v1 `.drift` files and `drift_schema_v1.json` unchanged.

Deferred to local Android workstation / physical hardware (not available in Linux VM):
- Android debug APK build (`flutter build apk --debug --no-pub`)
- Android emulator launch and manual screenshot capture
- Physical-device TalkBack and newer-API predictive Back verification
