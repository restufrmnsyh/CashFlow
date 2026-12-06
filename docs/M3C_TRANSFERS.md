# M3C — Transfer & Financial Integration

**Status:** Complete (6 December 2026)  
**Baseline Git commit:** `78ccc9cae10cfc83a15ee12a86bf98b23590ed30` (`78ccc9c`)  
**Dependencies:** M1B (`ccd362a`), M2A (`7f83bc6`), M2B (`b961ff7`), M3A (`11c9d73`), M3B (`78ccc9c`), frozen design `v1.0-design.5`  
**Milestone split:** M3A (complete) · M3B (complete) · M3C (complete) → **Overall M3 is now complete.**

## 1. Implemented Screens, Routes & Integration Points

Static transfer routes are registered before the dynamic `/transfers/:id` route in `mobile/lib/core/routing/app_router.dart`:

| Route | Screen | Frozen Design Reference |
|---|---|---|
| `/transfers/new` | `TransferFormScreen` | `2115-transfer-antardompet.png`, `2139-dompet-harus-berbeda.png` |
| `/transfers/review` | `TransferReviewScreen` | `2123-konfirmasi-transfer.png`, `2147-konfirmasi-saldo-negatif.png` |
| `/transfers/:id` | `TransferDetailScreen` | `2131-detail-transfer.png`, `4630-transfer-tersimpan.png` |

Key M3C integration points across the app:
- **Quick Add (`Tambah cepat`)**: **Transfer** now opens the real `TransferFormScreen` (`/transfers/new`) above the four independent navigation branches without a FAB, replacing the M1 `DraftPreviewScreen` placeholder. All three Quick Add flows (**Pengeluaran**, **Pemasukan**, **Transfer**) are now backed by real owner-scoped Drift repositories.
- **Navigation stack hygiene after save**: Upon confirmation on `/transfers/review`, `TransferReviewScreen` returns the persisted `TransferRecord` to `TransferFormScreen`, which replaces `/transfers/new` with `/transfers/:id` (`extra: true` for the local confirmation banner) and shows the honest local snackbar `'Transfer tersimpan di perangkat.'`. Tapping Back from `TransferDetailScreen` returns directly to the originating navigation branch and never reopens `/transfers/review` or `/transfers/new`.
- **Direct `/transfers/review` guard**: Navigating directly to `/transfers/review` without a typed in-memory `TransferDraft` renders the neutral `CashFlowUnavailableView` (`'Ringkasan transfer tidak tersedia'`) with a safe Back action; no transfer draft is ever serialized into URLs or query parameters.
- **Wallet Detail transfer history linking**: `_WalletActivityRow` in `mobile/lib/features/wallets/presentation/wallet_detail_screen.dart` links transfer activity events to `/transfers/${event.sourceId}` in both source and destination wallets so tapping from either wallet opens the exact same canonical transfer record.
- **Durable pending sync indicator**: `AccountScreen` (`mobile/lib/features/settings/presentation/account_screen.dart`) and `SynchronizationStatusIndicator` (`mobile/lib/features/settings/presentation/settings_widgets.dart`) now observe `pendingSyncCountProvider` (`FinancialQueryService.watchPendingSyncCount()`), displaying `• Luring` when offline, `• N tertunda` when local outbox operations are pending, or `• Lokal` when zero operations are pending — never falsely claiming `'Tersinkron'`.
- **M1 Preview route guards**: Preview rows on `HomeScreen` and `ActivityScreen` (including fixture transfer `'topup'`) remain guarded with an honest preview snackbar so non-UUID fixture IDs are never passed into real `/transactions/:id` or `/transfers/:id` routes.

## 2. Transfer Controllers & Reactive State

- **`mobile/lib/features/transfers/application/transfer_controllers.dart`**:
  - `TransferDraft`: immutable typed in-memory draft holding `operationId`, `feeCategoryProvisionOperationId`, `sourceWalletId`, `destinationWalletId`, `amount`, `feeAmount`, `occurredAt`, `occurredOn`, `note`, optional `origin`, and checked `totalOutflow` (`MoneyMath.checkedAdd(amount, feeAmount)`).
  - `TransferDetailState` & `transferDetailProvider(transferId)`: validates canonical UUID format, combines `watchTransfers()`, `watchWallets(includeArchived: true)`, and `watchAllWalletBalances(includeArchived: true)` via a leak-free `_combine3` stream so archived source/destination wallet names remain visible as `'(Diarsipkan)'`. Invalid UUIDs, missing, tombstoned, or foreign-owner IDs emit `null`.
  - `transferMutationControllerProvider`: re-entrancy-safe Riverpod `Notifier` invoking `TransferRepository.createTransfer`. `TransferReviewScreen` watches this provider while mounted so async negative-balance dialogs never encounter a disposed notifier.
- **`mobile/lib/shared/providers/repository_providers.dart`**:
  - Added `pendingSyncCountProvider` (`StreamProvider.autoDispose<int>`) streaming `FinancialQueryService.watchPendingSyncCount()` (emitting `0` when no active owner database is open).

## 3. Repository Integration & Transfer Accounting

- Every transfer persists **one canonical record** in `transfers` via `TransferRepository.createTransfer` (zero rows inserted into `transactions`).
- **Source wallet**: decreases by `amount + feeAmount` (`totalOutflow`).
- **Destination wallet**: increases by `amount`.
- **Total balance**: decreases by `feeAmount` only (principal cancels out across wallets).
- **Monthly income & expense**: transfer principal is neither income nor expense (`0` effect on both); optional `feeAmount` is counted **once** as expense via the derived `expense_events` view.
- **Activity history**: `activity_events` produces one canonical `'transfer'` event matching both source and destination wallet filters.
- **MVP scope boundary**: transfer edit and delete UI are intentionally omitted per `docs/TASKS.md` and `docs/BUSINESS_RULES.md`. `TransferDetailScreen` is read-only and exposes no edit/delete controls.

## 4. Fee Handling & Atomic `transfer_fee` Provisioning

- When `feeAmount == 0`: no `transfer_fee` category is provisioned (`feeCategoryId == null`), total balance is unchanged, and monthly expense impact is `0`.
- When `feeAmount > 0`: `DriftTransferRepository.createTransfer` resolves or atomically provisions the owner's reserved `transfer_fee` system category (`CategorySystemKeyValues.transferFee`) inside the **same** Drift `AtomicMutationWriter.runAtomic` transaction using `draft.feeCategoryProvisionOperationId`, chaining `outbox_dependencies` so parent wallets and the fee category precede the transfer operation.
- Subsequent fee-bearing transfers reuse the existing `transfer_fee` category idempotently without creating duplicate categories.

## 5. Form Validation & `< 2` Active Wallets Experience

- **Principal**: parsed strictly with `MoneyMath.parseIdrAmount(..., allowZero: false)`. Rejects empty, `0`, decimals, negative numbers, malformed separators, and values above `Rp1.000.000.000.000`.
- **Admin fee**: optional (`allowZero: true, emptyAsZero: true`); empty input equals `Rp0`. Checked sum `MoneyMath.checkedAdd(principal, feeAmount)` prevents aggregate overflow.
- **Wallet selection**: reuses `showTransactionWalletPicker` listing active wallets with live derived balances (archived wallets excluded). Selecting the same wallet as source and destination displays `'Dompet asal dan tujuan tidak boleh sama.'`. A swap action (`'Tukar dompet asal dan tujuan'`) swaps selections without clearing entered amounts or notes.
- **`< 2` active wallets**: displays inline guidance with a `'Tambah dompet'` CTA that pushes `/wallets/new` and returns with the entire typed draft intact, auto-assigning the newly created wallet.
- **Date & time (`Asia/Jakarta`)**: calendar date and WIB clock validated against `occurredAt <= now`, `occurredOn <= todayJakarta`, and `occurredOn >= opened_on` for both source and destination wallets.
- **Note**: optional, validated up to `500` characters (`kMaxNoteLength`).
- **Dirty-draft guard**: `PopScope` prompts `'Buang perubahan?'` (`showDiscardDraftSheet`) on Back/Cancel when any field has been edited.

## 6. Negative Balance Confirmation Flow

- If `sourceBalance - (principal + feeAmount) < 0`, `TransferRepository.createTransfer` throws `NegativeBalanceConfirmationRequiredFailure(walletId, projectedBalance)` before mutating any table.
- `TransferReviewScreen` displays `showNegativeBalanceConfirmationSheet` with the authoritative repository `projectedBalance` (`rupiah(failure.projectedBalance)`), current source balance, and total outflow.
- **Cancel (`'Kembali mengedit'`)**: returns to `/transfers/review` with zero transfer rows, zero newly provisioned `transfer_fee` category rows, zero outbox rows, and unchanged balances.
- **Confirm (`'Setujui saldo negatif'`)**: retries `createTransfer` with `negativeBalanceConfirmed: true` and the exact same `draft.operationId` and `draft.feeCategoryProvisionOperationId`, committing atomically inside SQLite.

## 7. Atomicity, Rollback & Duplicate Submit Prevention

- Injected storage faults at `MutationFaultStage.beforeOutboxInsert` during a fee-bearing transfer roll back **both** the transfer row **and** the auto-provisioned `transfer_fee` category alongside `entity_sync_state`, `sync_outbox`, and `outbox_dependencies`, leaving balances untouched and keeping the user on `/transfers/review` with a safe Indonesian error message.
- `TransferReviewScreen` locks the primary `'Konfirmasi transfer'` button (`loading: true`, `onPressed: null`) and blocks Back navigation while submitting.
- Retrying after a storage failure without editing the draft reuses the exact same `operationId` and `feeCategoryProvisionOperationId`. Returning to `/transfers/new` and editing any field clears both pending IDs so the next review generates fresh UUIDs.

## 8. End-to-End Offline Local Financial Journey

Verified in `mobile/test/features/transfers/e2e_local_financial_journey_test.dart` against a real file-backed SQLite database (`FileOwnerDatabaseFactory`):
1. Start from an empty owner database on disk.
2. Create two wallets via UI: `BCA` (`Rp1.000.000`) and `DANA` (`Rp500.000`).
3. Create income category `Gaji` and expense category `Makanan` via UI.
4. Record income via Quick Add (`+Rp6.500.000` into `BCA`).
5. Record expense via Quick Add (`−Rp350.000` from `BCA`).
6. Record fee-bearing transfer via Quick Add (`Rp200.000` + `Rp2.500` fee from `BCA` to `DANA`).
7. Verify AccountScreen displays `• 8 tertunda` (2 wallets + 2 categories + 2 transactions + 1 auto-provisioned `transfer_fee` category + 1 transfer) and never `'Tersinkron'`.
8. Close the widget tree and SQLite database handle completely, then reopen a fresh `ProviderContainer` against the same directory on disk.
9. Verify persisted exact integer IDR reconciliation:
   - `BCA`: `Rp6.947.500` (`1.000.000 + 6.500.000 - 350.000 - 200.000 - 2.500`)
   - `DANA`: `Rp700.000` (`500.000 + 200.000`)
   - Total balance: `Rp7.647.500` (`1.500.000 + 6.500.000 - 350.000 - 2.500`)
   - Monthly income: `Rp6.500.000`
   - Monthly expense: `Rp352.500` (`350.000 + 2.500`, fee counted once)
   - Monthly transfer fee expense: `Rp2.500`
   - Canonical counts: 2 transactions, 1 transfer, 1 `transfer_fee` category, 3 `activity_events`, 8 pending outbox entries.

## 9. Automated Test Results & Visual Verification

Executed on Antigravity Linux x86_64 VM (Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`):

| Check | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/transfers/` | Exit 0; **19 passed**, 0 failed |
| `flutter test --no-pub` | Exit 0; **156 passed** (51 M1 + 18 M2A + 25 M2B + 24 M3A + 19 M3B + 19 M3C), 0 failed |
| Frozen design `design/CashFlow.figcraft` | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Drift schema v1 | `.drift` files, `app_database.g.dart`, and `drift_schema_v1.json` unchanged |

Visual verification compared all M3C transfer screens and confirmation states against frozen PNG exports (`2115-transfer-antardompet.png`, `2123-konfirmasi-transfer.png`, `2131-detail-transfer.png`, `2139-dompet-harus-berbeda.png`, `2147-konfirmasi-saldo-negatif.png`, `4630-transfer-tersimpan.png`) and verified responsive layout across `360`/`390` widths, `1.0x`/`2.0x` text scale, Light/Dark themes, keyboard-visible scrolling (`viewInsets.bottom = 300`), and Android `48 × 48` touch target + label semantics guidelines.

## 10. Known Limitations & Deferred Verification

- **M4 preview boundary**: Beranda (`HomeScreen`), Anggaran (`BudgetScreen`), and Aktivitas (`ActivityScreen`) still read M1 deterministic debug fixtures until M4 wires Dashboard, Budgets, Activity, and Safe-to-Spend to Drift repositories.
- **Transfer edit/delete**: Intentionally excluded from MVP UI per `docs/TASKS.md` and `docs/BUSINESS_RULES.md`.
- **Deferred Android checks (Linux VM has no Android Emulator, NDK, or `build-tools 36.0.0`)**:
  - `flutter build apk --debug --no-pub`
  - Android emulator launch and device screenshot captures
  - Physical-device TalkBack and newer-API predictive Back verification

## 11. Readiness & Instructions for M4

With M3A, M3B, and M3C complete, **overall M3 is complete** and M4 (*Dashboard, Budget, Activity & Safe-to-Spend*) can begin directly on top of the verified local financial ledger:
1. Replace M1 preview fixtures on **Beranda** (`/home`) with reactive owner-scoped `FinancialQueryService`, `WalletRepository`, and `SafeToSpendRepository` providers (preserving balance masking, horizontal wallet scroll, and local-midnight refresh).
2. Wire **Anggaran** (`/budget`, `/budget/manage`, `/budget/:id`) to `BudgetRepository` with exact integer ratio thresholds (`80%`, `100%`, `>100%`) and unbudgeted/transfer-fee handling.
3. Wire **Aktivitas** (`/activity`) to `FinancialQueryService.watchActivityHistory` with search, wallet/type/date filters, stable IDs, and direct navigation to real `/transactions/:id` and `/transfers/:id` screens.
4. Wire **Aman dibelanjakan** (`/safe-to-spend`) to `SafeToSpendRepository` with integer floor calculation, zero/negative remaining-day guards, and archived selected-wallet exclusion notices.
5. Keep real authentication (M5) and cloud synchronization (M6) disabled until M4 passes all verification gates.
