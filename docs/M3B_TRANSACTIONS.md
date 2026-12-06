# M3B — Income & Expense Transactions

**Status:** Complete (6 December 2026)  
**Baseline Git commit:** `11c9d7328d94ac4b2cd0f1f56e0006a020c0ed7e` (`11c9d73`)  
**Dependencies:** M1B (`ccd362a`), M2A (`7f83bc6`), M2B (`b961ff7`), M3A (`11c9d73`), frozen design `v1.0-design.5`  
**Milestone split:** M3A (complete) · M3B (complete) · M3C Transfer & Financial Integration (pending). **Overall M3 is not yet complete.**

## 1. Implemented Screens & Routes

Static routes are registered before dynamic `:id` routes in `mobile/lib/core/routing/app_router.dart`:

| Route | Screen | Frozen Design Reference |
|---|---|---|
| `/transactions/new?kind=expense` | `TransactionFormScreen` (create expense) | `2009-tambah-pengeluaran.png` |
| `/transactions/new?kind=income` | `TransactionFormScreen` (create income) | `2017-tambah-pemasukan.png` |
| `/transactions/:id/edit` | `TransactionFormScreen` (edit transaction) | `2033-edit-transaksi.png` |
| `/transactions/:id` | `TransactionDetailScreen` | `2025-detail-transaksi.png`, `2041-hapus-transaksi.png` |

Quick Add (`Tambah cepat`) connects **Pengeluaran** and **Pemasukan** to `TransactionFormScreen` above the four independent navigation branches without a FAB, while **Transfer** (`/transfers/new`) remains an honest non-saving preview (`DraftPreviewScreen`) until M3C.

Real activity rows in `WalletDetailScreen` (`mobile/lib/features/wallets/presentation/wallet_detail_screen.dart`) navigate to `/transactions/:id` for non-transfer events so users can inspect, edit, and delete persisted income/expense transactions directly from wallet history. M1 preview rows in `HomeScreen` and `ActivityScreen` display an explicit preview snackbar rather than passing non-UUID fixture IDs (`lunch`, `shopping`, `salary`) into `/transactions/:id`.

## 2. Transaction Controllers & Repository Integration

- **`mobile/lib/features/transactions/application/transaction_controllers.dart`**:
  - `selectableTransactionCategoriesProvider(kind)`: reactive list of active, non-system categories matching `kind` (excludes archived categories and `system_key = 'transfer_fee'`).
  - `transactionRecordProvider(transactionId)`: owner-scoped reactive record stream for edit screens; invalid UUIDs, missing, tombstoned, or foreign-owner IDs emit `null`.
  - `transactionDetailProvider(transactionId)`: reactive detail view model combining `watchTransactions()`, `watchWallets(includeArchived: true)`, `watchCategories(includeArchived: true)`, and `watchAllWalletBalances(includeArchived: true)` so archived historical wallet/category references are always preserved.
  - `transactionMutationControllerProvider`: re-entrancy-safe Riverpod `Notifier` invoking `TransactionRepository.createIncome`, `createExpense`, `updateTransaction`, and `deleteTransaction`. Screens `ref.watch(transactionMutationControllerProvider)` while mounted and read `.notifier` right when submitting so async confirmation dialogs never hit a disposed notifier.
- **`mobile/lib/features/transactions/presentation/transaction_pickers.dart`**:
  - `showTransactionWalletPicker` (`2409-pilih-dompet.png`): active wallets with derived balances; empty state provides `Tambah dompet` (`/wallets/new`) without discarding the form draft and auto-selects the created wallet on return.
  - `showTransactionCategoryPicker` (`2410`/`2411`): active non-system categories filtered by `kind`; empty state provides `Tambah kategori` (`/categories/new?kind=...`) without discarding the form draft and auto-selects the created category on return.
- **`mobile/lib/shared/widgets/entity_pickers.dart` & `mobile/lib/core/utils/jakarta_date_format.dart`**:
  - Added `showNegativeBalanceConfirmationSheet` (`2147-konfirmasi-saldo-negatif.png`), `showDeleteTransactionConfirmationSheet` (`2041-hapus-transaksi.png`), leading-icon support on `CashFlowFormOptionRow`, and timezone-independent `Asia/Jakarta` WIB time extraction/conversion (`jakartaTimeOfDayFromUtcEpochMs`, `jakartaDateTimeToUtcEpochMs`, `formatIndonesianDateTime`).

## 3. Form Validation

- **Amount**: parsed strictly via `MoneyMath.parseIdrAmount(..., allowZero: false)`. Rejects `Rp0`, decimals, negative numbers, malformed separators, and values above `Rp1.000.000.000.000`.
- **Wallet & category**: mandatory owner-scoped selections; archived entities and `transfer_fee` are excluded from new choices.
- **Date & time (`Asia/Jakarta`)**: calendar date and WIB clock converted to consistent `(occurredAt, occurredOn)`. Rejects future timestamps/dates and dates earlier than the selected wallet's `opened_on`.
- **Note**: optional, validated up to `500` characters (`kMaxNoteLength`).

## 4. Negative Balance Confirmation

- Triggered authoritatively by `NegativeBalanceConfirmationRequiredFailure(walletId, projectedBalance)` from `TransactionRepository` on:
  1. Creating an expense exceeding available wallet balance,
  2. Editing an amount or switching wallets such that either the old or target wallet would become negative,
  3. Tombstone-deleting an income whose reversal pushes the wallet below `Rp0`.
- `showNegativeBalanceConfirmationSheet` renders the exact `projectedBalance` returned by the repository alongside wallet balance context.
- Cancelling returns to editing/detail with zero database mutations and intact draft; confirming re-submits with `negativeBalanceConfirmed: true` and the same `operationId`, revalidated inside the repository's atomic SQLite transaction.

## 5. Edit & Tombstone Delete Accounting Behavior

- **Edit (`/transactions/:id/edit`)**: pre-populates actual persisted amount, wallet, category, date/time, and note before enabling Save; `Jenis transaksi` is locked on edit per frozen design (`2033-edit-transaksi.png`). Amount changes replace the prior effect; wallet switches reverse the effect on the old wallet and apply the new effect to the target wallet. Existing archived wallet/category references are retained when unchanged. `StaleRevisionFailure` preserves the user draft and offers an explicit `Muat ulang data` reload action.
- **Delete (`Hapus transaksi`)**: uses soft tombstone (`deleted_at` set via `TransactionRepository.deleteTransaction`), never hard delete, preserving foreign keys and sync history while reversing the wallet balance immediately through derived views (`wallet_movements`, `expense_events`, `activity_events`). Cancelling makes zero DB mutations.

## 6. Atomic Mutation, Outbox & Reactive Wallet Balances

- Every create, edit, and tombstone delete commits atomically in one Drift transaction via `AtomicMutationWriter` alongside `entity_sync_state`, append-only `sync_outbox`, and `outbox_dependencies` (parent wallet + category dependencies on create/update).
- Failed commits (verified with injected `MutationFaultStage.beforeOutboxInsert`) roll back completely with zero partial rows and retain UI draft values.
- Forms block concurrent double-taps, reuse the same `operationId` on identical retry after failure, and allocate a fresh `operationId` whenever draft content changes.
- Wallet List, Wallet Detail, and Transaction Detail update reactively on every create, edit, and delete. Local saves show honest local-only copy (`Transaksi tersimpan di perangkat.`, `Perubahan transaksi tersimpan di perangkat.`, `Transaksi dihapus di perangkat. Saldo dompet telah diperbarui.`) and never claim cloud sync success.

## 7. Automated Test Results & Visual Verification

Executed on Antigravity Linux x86_64 VM (Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`):

| Check | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; zero pending changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/features/transactions/` | Exit 0; **19 passed**, 0 failed |
| `flutter test --no-pub` | Exit 0; **137 passed** (51 M1 + 18 M2A + 25 M2B + 24 M3A + 19 M3B), 0 failed |
| Frozen design `design/CashFlow.figcraft` | SHA-256 unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Drift schema v1 | `.drift` files, `app_database.g.dart`, and `drift_schema_v1.json` unchanged |

Visual verification compared all M3B forms, detail cards, pickers, and confirmation sheets against frozen PNG exports (`2009`, `2017`, `2025`, `2033`, `2041`, `2147`, `2409`, `2410`, `2411`, `2412`, `2427`) and verified responsive layout across `360`/`390` widths, `1.0x`/`2.0x` text scale, Light/Dark themes, keyboard-visible form scrolling (`viewInsets.bottom = 300`), and Android `48 × 48` touch target + label semantics guidelines.

## 8. Known Limitations & Deferred Verification

- **Preview boundary**: Beranda, Anggaran, Aktivitas, and Quick Add Transfer still use M1 debug preview fixtures until M3C and M4.
- **Deferred Android checks (Linux VM has no Android Emulator, NDK, or `build-tools 36.0.0`)**:
  - `flutter build apk --debug --no-pub`
  - Android emulator launch and device screenshot captures
  - Physical-device TalkBack and newer-API predictive Back verification

## 9. Readiness & Instructions for M3C

M3C (*Transfer & Financial Integration*) can now proceed directly on top of M3A and M3B:
1. Replace `/transfers/new` (`DraftPreviewScreen`) with real `TransferFormScreen` + `TransferReviewScreen` (`/transfers/review`) and `TransferDetailScreen` (`/transfers/:id`) wired to `TransferRepository`.
2. Reuse `showTransactionWalletPicker`, `showNegativeBalanceConfirmationSheet`, and `jakarta_date_format.dart`.
3. Keep transfer edit/delete out of MVP UI per `docs/TASKS.md` and `docs/BUSINESS_RULES.md`, count transfer principal as neither income nor expense, and count transfer fee once under `transfer_fee`.
4. Link transfer rows in `WalletDetailScreen._WalletActivityRow` to `/transfers/:id`.
