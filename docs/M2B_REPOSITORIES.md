# M2B — Repositories, Financial Integrity & Atomic Outbox

Implementation date: 5 December 2026. M2B completes the overall **M2 (Drift Database & Repository Foundation)** milestone on top of the committed M2A database infrastructure (`7f83bc6`). It delivers financial domain utilities, typed errors, the shared transactional `AtomicMutationWriter`, reactive `FinancialQueryService`, all 7 owner-scoped feature repositories, Riverpod DI providers, and deterministic repository test fixtures. No M1 UI screen or frozen design asset was modified, and UI-to-repository integration remains M3/M4 scope.

## File structure

Paths below are relative to `mobile/`:

| Path | Responsibility |
|---|---|
| `lib/core/errors/financial_failure.dart` | Sealed `CashFlowFailure` hierarchy (12 typed failure classes with user-safe Indonesian copy) |
| `lib/core/utils/clock.dart` | Injectable `CashFlowClock`, `SystemCashFlowClock`, `FixedCashFlowClock` |
| `lib/core/utils/id_generator.dart` | Injectable `IdGenerator`, `UuidV4Generator`, `SequentialIdGenerator` |
| `lib/core/utils/jakarta_date.dart` | Timezone-independent `Asia/Jakarta` (UTC+7) `JakartaDate` and half-open `MonthPeriod` (`[start, nextStart)`) |
| `lib/core/utils/money_math.dart` | Strict integer IDR parsing, bounds checks, `BigInt`-backed checked arithmetic, exact rational budget thresholds, half-up rounding, Safe-to-Spend floor |
| `lib/core/utils/rupiah.dart` | Exact integer IDR formatting (`rupiah`, `rupiahIncome`, `rupiahExpense`, `rupiahSigned`) |
| `lib/core/database/canonical_json.dart` | Deterministic recursively key-sorted canonical JSON encoder (rejects `double`) |
| `lib/core/database/atomic_mutation_writer.dart` | Shared Drift transaction wrapper, operation-ID idempotency, `entity_sync_state` revision tracking, append-only `sync_outbox` + `outbox_dependencies`, and test fault injection |
| `lib/core/database/financial_queries.dart` | Owner-scoped checked integer balance, monthly income/expense/fee, category spending, activity history, and pending sync count queries |
| `lib/core/database/owner_database_manager.dart` | Hardened with sequential lifecycle transition queue to prevent concurrent account-switch races |
| `lib/features/settings/domain/profile_models.dart`, `data/profile_repository.dart` | `ProfileRepository` & `DriftProfileRepository` (create, read, watch, update, atomic onboarding completion) |
| `lib/features/wallets/domain/wallet_models.dart`, `data/wallet_repository.dart` | `WalletRepository` & `DriftWalletRepository` (CRUD, archive, opening balance/date guards, current/historical/total balance) |
| `lib/features/categories/domain/category_models.dart`, `data/category_repository.dart` | `CategoryRepository` & `DriftCategoryRepository` (CRUD, archive, kind immutability, idempotent `transfer_fee` provisioning) |
| `lib/features/transactions/domain/transaction_models.dart`, `data/transaction_repository.dart` | `TransactionRepository` & `DriftTransactionRepository` (income/expense CRUD, edit/tombstone reversal, negative consent) |
| `lib/features/transfers/domain/transfer_models.dart`, `data/transfer_repository.dart` | `TransferRepository` & `DriftTransferRepository` (canonical transfer + atomic fee provisioning + internal tombstone reversal) |
| `lib/features/budgets/domain/budget_models.dart`, `data/budget_repository.dart` | `BudgetRepository` & `DriftBudgetRepository` (expense-only monthly limits, spending/remaining/status, overview) |
| `lib/features/safe_to_spend/domain/safe_to_spend_models.dart`, `data/safe_to_spend_repository.dart` | `SafeToSpendRepository` & `DriftSafeToSpendRepository` (stable root + atomic child wallet memberships, daily floor calculation) |
| `lib/shared/providers/repository_providers.dart` | Riverpod providers for clock, ID generator, `AtomicMutationWriter`, `FinancialQueryService`, and all 7 repositories |
| `test/repositories/repository_test_fixtures.dart` | Deterministic `RepositoryTestHarness` and reconciled `BUSINESS_RULES.md` October/November seeder |
| `test/repositories/financial_utilities_test.dart` | Unit tests for IDR parsing/formatting, checked arithmetic, overflow, thresholds, Jakarta dates & months |
| `test/repositories/financial_repositories_test.dart` | Full accounting & business-rule tests across all 7 repositories |
| `test/repositories/atomicity_outbox_test.dart` | Fault-injection rollback tests (all 4 stages + multi-root transfer), idempotency, sealing preservation, and file-reopen durability |
| `test/repositories/ownership_reactive_test.dart` | Cross-owner isolation, concurrent account switch, Riverpod disposal, and reactive stream invalidation tests |

## Financial domain utilities & accounting rules

- **Zero floating point**: All amounts use Dart `int` with `BigInt` intermediates inside `MoneyMath.checkedAdd`, `checkedSubtract`, `checkedSum`, and budget ratio checks so 64-bit signed integer wraparound is impossible before enforcing `±1.000.000.000.000.000`.
- **Individual bounds**: `1..1.000.000.000.000` for transaction amounts, transfer principals, and budget limits; `0..1.000.000.000.000` for opening balances, fees, planned obligations, and emergency reserves.
- **Timezone-independent `Asia/Jakarta` dates**: `JakartaDate` uses fixed UTC+7 (`kJakartaUtcOffset`), validates Gregorian leap years (`2024-02-29` valid, `2026-02-29` / `2026-04-31` rejected), computes `daysUntil` via UTC calendar midnight, and defines half-open monthly periods `[YYYY-MM-01, next-month-01)`.
- **Derived accounting**:
  - `wallet_movements` excludes opening balances (`wallets.initial_balance` is added once when `opened_on <= asOf`).
  - Transfer principal cancels across total balance and never enters `expense_events`; transfer fee (`fee_amount > 0`) enters `expense_events` exactly once under the owner's `transfer_fee` system category.
  - Budget status (`normal`, `warning`, `reached`, `exceeded`) compares exact integer ratios (`spent * 100 >= limit * 80`), never rounded display percentages.
  - Safe-to-Spend uses `available = eligibleBalance - plannedObligations - emergencyReserve`, returning `dailyAllowance = 0` when unconfigured, `remainingDays <= 0`, or `available <= 0`, and integer floor `available ~/ remainingDays` otherwise.

## Repository APIs & Dependency Injection

All 7 repositories are exposed in [repository_providers.dart](file:///home/antigravity/restufrmnsyh/CashFlow/mobile/lib/shared/providers/repository_providers.dart) and bound to `requiredOwnerDatabaseProvider`:

- `profileRepositoryProvider` → `ProfileRepository` (`getProfile`, `watchProfile`, `createProfile`, `updateProfile`, `completeOnboarding`)
- `walletRepositoryProvider` → `WalletRepository` (`getWallet`, `watchWallets`, `createWallet`, `updateWallet`, `archiveWallet`, `getWalletBalance`, `getHistoricalBalance`, `getTotalWalletBalance`, `watchWalletBalance`, `watchTotalWalletBalance`)
- `categoryRepositoryProvider` → `CategoryRepository` (`getCategory`, `getTransferFeeCategory`, `watchCategories`, `createCategory`, `updateCategory`, `archiveCategory`, `provisionTransferFeeCategory`)
- `transactionRepositoryProvider` → `TransactionRepository` (`getTransaction`, `watchTransactions`, `createIncome`, `createExpense`, `createTransaction`, `updateTransaction`, `deleteTransaction`)
- `transferRepositoryProvider` → `TransferRepository` (`getTransfer`, `watchTransfers`, `createTransfer`, `tombstoneTransferInternal`)
- `budgetRepositoryProvider` → `BudgetRepository` (`getBudget`, `getMonthlyBudgets`, `watchMonthlyBudgets`, `watchMonthlyBudgetOverview`, `createBudget`, `updateBudget`, `deleteBudget`, `getBudgetSpending`, `getRemainingBudget`, `getBudgetStatus`)
- `safeToSpendRepositoryProvider` → `SafeToSpendRepository` (`getConfiguration`, `watchConfiguration`, `saveConfiguration`, `resetConfiguration`, `getEligibleWallets`, `calculateSafeToSpend`, `watchSafeToSpend`)
- Shared services: `financialQueryServiceProvider`, `atomicMutationWriterProvider`, `cashFlowClockProvider`, `idGeneratorProvider`.

## Transaction boundaries, Atomic Outbox Writer, Idempotency & Revisions

Every mutating repository method runs inside `AtomicMutationWriter.runAtomic(...)` (a single Drift SQLite transaction):

1. **Idempotency (`checkIdempotency`)**: Checks `(user_id, operation_id)` in `sync_outbox`. An identical `(entity_type, entity_id, action, canonical_payload)` returns the already-committed entity without repeating financial effects. Reusing an `operation_id` with any differing content throws `DuplicateCommandConflictFailure`.
2. **Domain write**: Executes validated domain table insert/update/tombstone (plus aggregate children for `safe_to_spend_wallets`, or multi-root writes for onboarding first-wallet creation and fee-bearing transfer `transfer_fee` auto-provisioning).
3. **Revision separation**: Updates `entity_sync_state.local_revision` (`create` → `1`, `update`/`delete` → `expectedLocalRevision + 1`, throwing `StaleRevisionFailure` on mismatch) and sets `dirty = true`. Never modifies `domain.version`, `entity_sync_state.server_version`, or `acknowledged_local_revision`.
4. **Append-only outbox & sealing protection**: Appends a new unsealed row to `sync_outbox` with deterministic canonical JSON (`encodeCanonicalJson`). Never overwrites existing or sealed rows (`sealed_at != null`). Links `predecessor_operation_id` when a prior unacknowledged operation exists for the same entity.
5. **Dependency ordering (`outbox_dependencies`)**: Automatically records dependency edges to unacknowledged `create` operations of referenced parent entities (wallets, categories, auto-provisioned `transfer_fee` category, onboarding first wallet) and marks dependent operations `status = 'waiting'`.
6. **Rollback guarantee**: Any exception at any stage rolls back the entire SQLite transaction; verified across all 4 `MutationFaultStage` injection points and multi-root fee-bearing transfer provisioning.

## Ownership isolation & reactive queries

- Every query and mutation filters by `db.owner.userId` (never trusting any `user_id` supplied by UI) and asserts `!db.isClosed`.
- `OwnerDatabaseManager` serializes concurrent `openForOwner` / `closeCurrent` / `dispose` transitions so account switches cleanly close the prior DB handle before opening the next owner.
- Reactive queries (`watchWalletBalance`, `watchTotalWalletBalance`, `watchMonthlyIncome`, `watchMonthlyExpense`, `watchMonthlyTransferFeeExpense`, `watchCategoryMonthlySpending`, `watchMonthlyBudgets`, `watchMonthlyBudgetOverview`, `watchActivityHistory`, `watchSafeToSpend`, `watchPendingSyncCount`) declare full table dependencies and invalidate automatically on domain writes.

## Typed errors

Defined in `lib/core/errors/financial_failure.dart`: `InvalidInputFailure`, `InvalidDateFailure`, `EntityNotFoundFailure`, `OwnerMismatchFailure`, `ArchivedEntityFailure`, `ConstraintViolationFailure`, `DuplicateCommandConflictFailure`, `StaleRevisionFailure`, `NegativeBalanceConfirmationRequiredFailure`, `ArithmeticOverflowFailure`, `DatabaseLifecycleFailure`, `DatabaseWriteFailure`.

## Financial test vectors & automated verification results (5 December 2026)

Reconciled October/November dataset from `docs/BUSINESS_RULES.md` verified end-to-end through the real repositories:
- Wallets: BCA `2,450,000`, DANA `1,295,000`, Tunai `1,500,000`, Total `5,245,000`.
- November totals: Income `6,500,000`, Expense `1,255,000`.
- Budgets: Food `520,000/600,000` (`87%`, `warning`), Shopping `385,000/700,000` (`55%`, `normal`), Transport `350,000/850,000` (`41%`, `normal`); Overview `1,255,000/2,150,000` (`58,4%`, remaining `895,000`).
- Post-baseline transfer `200,000 + fee 2,500`: BCA `2,247,500`, DANA `1,495,000`, Total `5,242,500`, extra expense `2,500` counted once.
- Negative transfer `3,000,000 + fee 2,500`: projected BCA `−552,500`, requires `NegativeBalanceConfirmationRequiredFailure`.
- Safe-to-Spend: `840,000 / 10 days = 84,000/day`; BCA-only deficit `−1,955,000` (`0/day`); zero-day expired (`0/day`); archived selection warning & unconfigured fallback.

Verification (Antigravity Linux x86_64 VM — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6):

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| Drift code generation | Not required (schema v1 `.drift` files unchanged) |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 89 files, zero changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/repositories/` | Exit 0; 25 passed, 0 failed |
| `flutter test --no-pub` (full regression suite) | Exit 0; 94 passed (51 M1 + 18 M2A + 25 M2B), 0 failed |
| Frozen design `design/CashFlow.figcraft` SHA-256 | Unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Android debug APK & emulator launch | Deferred to local workstation (no Android emulator or NDK/build-tools 36.0.0 in Linux VM) |

## Known limitations

- No M1/M3 UI screens are wired to these repositories yet (intentional M2B boundary).
- Network push/pull worker, operation sealing (`payload_hash`/`sealed_at`), Supabase Auth/RPC, and remote conflict resolution belong to M5/M6.
- Android APK build & emulator verification remain deferred to the local workstation.

## Instructions for M3 & M4 integration

1. Generate a stable `operationId` (`ref.read(idGeneratorProvider).newUuid()`) per user form submission draft and reuse it across retries of the same submit button action; generate a new `operationId` whenever the user edits the draft after an error.
2. Catch `NegativeBalanceConfirmationRequiredFailure` in controllers to display the frozen negative-balance confirmation modal with `projectedBalance`, then resubmit with `negativeBalanceConfirmed: true` and a fresh `operationId`.
3. Catch `StaleRevisionFailure` to reload the latest record before saving edits.
4. Keep M1 UI preview fixtures isolated from production controllers; replace preview reads gradually in M3 (CRUD screens) and M4 (Dashboard, Anggaran, Aktivitas, Safe-to-Spend) via `repository_providers.dart`.
