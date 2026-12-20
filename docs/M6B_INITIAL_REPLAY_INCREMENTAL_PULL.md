# M6B — Initial Cloud Replay & Incremental Pull

**Status:** **M6B local development & verification PASS** (20 December 2026; foundation commit `a6e303de813f028ec45ee133a8650c403976e8aa` + local Batches 1–2 hardening). **Pending:** Git checkpoint approval, hosted `cashflow-staging` migration deployment (`20261218000001_m6b_sync_pull_rpc.sql`), hosted staging security/pull QA, native Android runtime QA, M6C (manual conflict resolution UI & `accept_remote`), M6D (background/realtime sync), and M7 (production release sign-off).

> **Evidence boundary:** All M6B results below were executed against offline Flutter suites and a disposable local Docker Supabase stack (`postgres:17.12.0.006`, `gotrue`, `postgrest`, `kong`, `mailpit`, Supabase CLI `3.7.0`). Hosted `cashflow-staging` (`ccbskebmstxblwzcgaua`), hosted QA allowlists, and native Android fixtures were **not** modified by M6B. M6A development sign-off (`cf8eeeb`, 18 December 2026) remains intact.

## 1. Source, Migration & Test Inventory

**Foundation commit `a6e303d` (16 files):**
- Server & SQL/HTTP tests:
  - `supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql`
  - `supabase/tests/05_m6b_pull_rpc_test.sql`
  - `supabase/tests/m6b_rpc_http_security_test.mjs`
  - `supabase/tests/m6a_concurrency_test.mjs` (`CASHFLOW_TEST_M6B=1` scratch upgrade path)
- Flutter client & tests:
  - `mobile/lib/core/config/sync_push_policy.dart` (`syncPullPolicyProvider` / `CASHFLOW_M6B_*`)
  - `mobile/lib/core/sync/sync_protocol.dart` (`SyncServerAuthorizationException`)
  - `mobile/lib/core/sync/sync_pull_protocol.dart`
  - `mobile/lib/features/synchronization/data/pull_store.dart`
  - `mobile/lib/features/synchronization/data/supabase_sync_push_transport.dart` (`SyncPullTransport`)
  - `mobile/lib/features/synchronization/application/sync_push_worker.dart`
  - `mobile/lib/features/onboarding/application/onboarding_controllers.dart`
  - `mobile/lib/features/auth/presentation/splash_boot_screen.dart`
  - `mobile/lib/features/synchronization/presentation/sync_center_screen.dart`
  - `mobile/test/features/synchronization/m6b_pull_worker_test.dart`
  - `mobile/test/features/synchronization/m6a_local_push_e2e_integration_test.dart` (two-client `verifyPull` path)
  - `docs/M6B_IMPLEMENTATION_REPORT.md` (superseded by this document)

**Local hardening Batches 1 & 2 (14 modified working-tree files on top of `a6e303d`):**
- Batch 1 (`supabase/`, 4 files):
  - `supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql`
  - `supabase/tests/01_schema_structure_test.sql`
  - `supabase/tests/05_m6b_pull_rpc_test.sql`
  - `supabase/tests/m6b_rpc_http_security_test.mjs`
- Batch 2 (`mobile/`, 10 files):
  - `mobile/lib/core/sync/sync_pull_protocol.dart`
  - `mobile/lib/features/auth/application/auth_controllers.dart`
  - `mobile/lib/features/auth/presentation/splash_boot_screen.dart`
  - `mobile/lib/features/onboarding/application/onboarding_controllers.dart`
  - `mobile/lib/features/synchronization/application/sync_push_worker.dart`
  - `mobile/lib/features/synchronization/data/outbox_store.dart`
  - `mobile/lib/features/synchronization/data/pull_store.dart`
  - `mobile/lib/features/synchronization/presentation/sync_center_screen.dart`
  - `mobile/test/features/synchronization/m6a_local_push_e2e_integration_test.dart`
  - `mobile/test/features/synchronization/m6b_pull_worker_test.dart`

Zero changes were made to applied M5A/M6A migrations (`20261208000001`, `20261208000002`, `20261216000001`), Drift schema v1, generated `.g.dart` files, `pubspec.yaml`, `pubspec.lock`, or frozen FigCraft design (`design/CashFlow.figcraft`).

## 2. Pull RPC Contract & Server Security Model

Implemented in `supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql`:

- **Dedicated read-only definer role `cashflow_sync_reader`:** `NOLOGIN NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS` (verified non-superuser, zero membership for `authenticated`).
- **Explicit least-privilege posture:** Explicit `REVOKE ALL` on schemas `public, cashflow_sync`, all 12 tables (11 M5A tables + `cashflow_sync.sync_authorized_owners`), and `cashflow_sync` helpers before granting strictly:
  - `USAGE` on `public, cashflow_sync` (zero `CREATE` privilege retained after function ownership transfer),
  - `EXECUTE` only on `cashflow_sync.current_auth_uid()` and `cashflow_sync.is_canonical_uuid(text)` (zero access to `authorize_sync_owner`/`revoke_sync_owner`),
  - Column-scoped `SELECT` on `cashflow_sync.sync_authorized_owners (user_id, revoked_at)`, `public.sync_counters (user_id, last_seq)`, and `public.sync_changes (user_id, seq, entity_type, entity_id, version, payload)`.
  - Zero `SELECT` on domain tables or `sync_operation_receipts`, and zero `INSERT`/`UPDATE`/`DELETE` privileges anywhere.
- **Defense-in-depth `FORCE ROW LEVEL SECURITY`:** Owner-scoped `FOR SELECT TO cashflow_sync_reader` policies on `sync_authorized_owners`, `sync_counters`, and `sync_changes`, each enforcing `(SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid())`.
- **Entrypoint `public.pull_sync_changes(p_request jsonb)`:**
  - `STABLE SECURITY DEFINER`, owned by `cashflow_sync_reader`, `SET search_path = pg_catalog, pg_temp`, `EXECUTE` granted solely to `authenticated` (revoked from `PUBLIC` and `anon`).
  - Request envelope allowlist (`<= 512` bytes): `{protocol_version: 1, owner_id, cursor, high_water, page_size}` (`page_size` in `1..200`, `cursor >= 0`, `high_water` null or integer `<= 9007199254740991`).
  - Derives owner strictly from `cashflow_sync.current_auth_uid()`, enforces `cashflow_sync.sync_authorized_owners` (`revoked_at IS NULL` -> SQLSTATE `42501` `sync_owner_not_authorized`, mapped by PostgREST to **HTTP 403**), and rejects `owner_id` spoofing (`42501 sync_pull_owner_mismatch`).
  - **Single-statement high-water snapshot (`READ COMMITTED` race fix):** Captures `v_current` (`sync_counters.last_seq`) and `v_has_changes` (`EXISTS (SELECT 1 FROM public.sync_changes ...)`) in one single `SELECT` statement so a concurrent first write can never trigger a false-positive `sync_pull_invalid_history`. Empty owners return `high_water = 0, next_cursor = 0, complete = true, entries = []` without provisioning `sync_counters`.
  - **Bounded pagination:** Walks `seq > cursor AND seq <= high_water ORDER BY seq LIMIT page_size`, enforces contiguous `seq = prev + 1` with zero gaps, and enforces a **768 KiB** UTF-8 wire response budget (`786432` bytes), splitting large snapshots (e.g., 200-wallet `safe_to_spend_configs`) cleanly across pages.

## 3. Atomic SQLite Application, Stream Invalidation & Conflict Preservation

Implemented in `mobile/lib/core/sync/sync_pull_protocol.dart` and `mobile/lib/features/synchronization/data/pull_store.dart`:

- **Wire validation (`SyncPullPage.parse`):** Validates strict schema keys, protocol version, owner match, fixed `high_water`, contiguous `seq` progression, per-entity version ordering, canonical UUIDs, integer rupiah bounds, Jakarta `occurred_on` consistency, and sorted unique `wallet_ids` (up to 200) before opening a SQLite transaction.
- **Atomic batch commit (`PullStore.applyPage`):** Applies an entire page inside one `db.transaction(...)`, verifying active owner/session before and after each step, applying clean rows via allowlisted upsert (`_applyDomain`) with atomic `safe_to_spend_wallets` child replacement, running `FinancialQueryService` balance/monthly overflow checks, and advancing `sync_checkpoints` (`cursor`, `bootstrap_high_water`, `initialized`, `last_pull_at`) only on full page success. Any failure rolls back the entire page and leaves `cursor` untouched.
- **Drift reactive stream invalidation:** `_applyDomain` passes `updates: {table}` on `db.customUpdate(...)` and uses typed Drift writes for `safe_to_spend_wallets`, `entity_sync_state`, `sync_conflicts`, `sync_outbox`, and `sync_checkpoints` — verified live via `FinancialQueryService.watchTotalBalance()` and `select(wallets).watchSingle()`.
- **Tombstones & archived-wallet returning owners:** Versioned tombstones retain full rows and adjust derived projections without silent resurrection (except `safe_to_spend_configs` single-root reset/reactivation). Bootstrap completion checks `profiles.onboarding_completed_at IS NOT NULL` and at least one non-deleted wallet (`deleted_at IS NULL`, allowing legitimate returning owners whose wallets are all archived).
- **Dirty local edits & structural conflict evidence (pending M6C):**
  - Pulling a newer server version for a dirty local entity never overwrites the user's visible local row or pending outbox; it updates `entity_sync_state` remote shadow/version and records/updates an `open` row in `sync_conflicts` while marking the blocking outbox row `conflict`.
  - Structural/reference/FK collisions that lack a local `sync_outbox.operation_id` roll back the page and persist owner-private canonical JSON evidence under `<ownerDbPath>.pull-conflicts/<cursor>-<highWater>.json` using atomic `.tmp` write + rename with `.tmp` cleanup on cancellation/filesystem error (always raising `SyncProtocolFailure`, never misclassified as transient network retry). Full manual conflict comparison/resolution UI and `accept_remote` remain deferred to **M6C**.

## 4. Bootstrap Routing, Worker Lifecycle & Honest Sync Center UI

- **Fail-closed M6B opt-in (`sync_push_policy.dart`):** Separate `syncPullPolicyProvider` (`CASHFLOW_M6B_ENABLE_LOCAL_PULL`, `CASHFLOW_M6B_ENABLE_STAGING_PULL`, `CASHFLOW_M6B_AUTHORIZED_STAGING_OWNER_IDS`), unconditionally disabled in `production` and `AppBuildMode.release`.
- **Bootstrap routing (`OwnerBootstrapController._evaluateCloudOwner`):** When M6B pull is enabled and `sync_checkpoints.initialized == false`, online owners execute serialized `bootstrapCloud()` (`0 -> H`, plus `verifyEmptyBootstrap` 11-table probe when `H == 0`) with progress shown on `SplashBootScreen` before deciding `ready` (completed profile + non-deleted wallet, including archived wallets) vs `authorizedOnboarding` (`cursor == 0` and no local/cloud history). Offline uninitialized owners remain strictly blocked (`BootstrapBlockReason.offlineUninitialized`); initialized returning owners continue working offline.
- **Serialized push-then-pull worker & revocation barrier:** `SyncPushWorker._runSync` runs eligible M6A push first, then incremental pull through captured `H` inside one serialized pass with socket force-close cancellation (`30s` timeout, `followRedirects = false`, `768 KiB` response cap, `sessionGeneration` check). If `tryRefreshSession` observes `AuthRefreshRevoked` during pull/push, the failure is recorded on `_SyncPushWorkerScope` and escalated immediately after `runManualPushPass` exits via `AuthController.handleObservedSessionRevocation(...)` — activating the unified M5B durable termination barrier without deadlocking `ActiveSyncWorkerTracker.cancelAndWaitActive()`.
- **Honest Sync Center UI (`sync_center_screen.dart`):**
  - Displays `"Kursor perubahan cloud"` (`cursor` / `cursor dari highWater`) and `"Pemeriksaan cloud terakhir"` formatted in `Asia/Jakarta` (`WIB`) from persisted `OutboxQueueSummary.lastPullAtMs` (or `"Belum pernah"` when null).
  - Hides/disables `"Perbarui data cloud"` when `offlineReturningOwner` is active (`!syncState.isOnlineAuthenticated` / `SyncUiStatus.offline`).
  - Never displays global `"Tersinkron"` before M6C conflict resolution is complete (uses `"Data cloud tersedia"` / `"Pemeriksaan cloud dijeda"` with explicit M6C notice). Verified at 360dp & 390dp × 200% text scale × light/dark mode with `>= 48dp` button target and zero overflow.

## 5. Two-Client Local E2E Reconciliation Summary

Executed in `mobile/test/features/synchronization/m6a_local_push_e2e_integration_test.dart` (`verifyPull = true`) against real local GoTrue, Mailpit, PostgREST, and PostgreSQL 17 with two independent file-backed SQLite databases:

1. **Client A** registers, verifies OTP, completes atomic onboarding, posts the 13-op M5C/M6A financial fixture, verifies pre-authorization denial (`pausedServerUnauthorized`), gets authorized via local admin fixture, and pushes **13/13** (`last_seq = 13`).
2. **Client B** opens an empty file-backed SQLite DB for Owner A, starts `bootstrap: true` with `pageSize = 2`, is interrupted after `cursor = 4` (`(cursor: 4, bootstrapHighWater: 13, initialized: false)`), closes and reopens the file-backed DB, and resumes cleanly to `(cursor: 13, bootstrapHighWater: 13, initialized: true)`.
3. **Client B reconciled totals across all 12 entities** (`dirty = false`, `serverVersion >= 1`, Profile `localRevision = 2`, **0** synthetic outbox rows):
   - Tunai: **Rp525.000** | Bank: **Rp2.797.500** | Total Saldo: **Rp3.322.500**
   - Pemasukan (Nov 2026): **Rp2.000.000** | Pengeluaran (Nov 2026): **Rp177.500**
   - Budget Makan: **Rp175.000 / Rp300.000**
   - Transactions: **3** | Canonical Transfer: **1** (fee **Rp2.500**) | Matching Safe-to-Spend `plannedObligations`
4. **Incremental pull:** Client A updates wallet Tunai to `"Tunai tersinkron"` and pushes (`seq = 14`); Client B pulls incrementally to `(cursor: 14, highWater: 14)` — wallet name updates, total remains **Rp3.322.500**, entity count stays **12**, outbox stays empty.
5. **Owner B isolation:** Unapproved Owner B pull throws `SyncServerAuthorizationException` (HTTP 403); after local admin authorization, Owner B receives `(highWater: 0, nextCursor: 0, complete: true)` with zero Owner A visibility.

## 6. Complete Local Regression Gate Comparison (M6A Baseline vs M6B Actual)

Disposable local Docker stack stopped cleanly (`npx supabase stop --no-backup`, `DOCKER_RUNNING=0`) prior to final offline checks:

| Suite / Gate | M6A Hardened Baseline (`e9d552c`) | M6B Local Actual (Batches 1–2) |
|---|---|---|
| `npx supabase db reset` | 3 migrations (M5A + M6A) | **4 migrations** (M5A + M6A + M6B), exit `0` |
| pgTAP (`npx supabase test db`) | `01..04`: `311 passed, 0 failed, 0 skipped` | **`01..05`: `344 passed, 0 failed, 0 skipped`** (`01`: 82, `02`: 47, `03`: 88, `04`: 94, `05`: 33) |
| `rest_api_security_test.mjs` | `46 passed, 0 failed, 0 skipped` | **`46 passed, 0 failed, 0 skipped`** |
| `m6a_rpc_http_security_test.mjs` | `17 passed, 0 failed, 0 skipped` | **`17 passed, 0 failed, 0 skipped`** |
| `m6b_rpc_http_security_test.mjs` | N/A | **`7 passed, 0 failed, 0 skipped`** (incl. HTTP 403 allowlist, concurrent first-push + 8 parallel pulls × 5 owners, held-writer rollback, revocation/reauth, 768 KiB byte-bound pagination) |
| `m6a_concurrency_test.mjs` (`CASHFLOW_TEST_M6B=1`) | `8 passed, 0 failed, 0 skipped` | **`8 passed, 0 failed, 0 skipped`** (incl. `M6B_UPGRADE_OK` M5A->M6A->M6B scratch DB upgrade) |
| `flutter pub get --enforce-lockfile` | Exit `0` | **Exit `0`** (`pubspec.yaml` & `pubspec.lock` unchanged) |
| `dart format --output=none --set-exit-if-changed lib test` | Exit `0` (`188 files, 0 changed`) | **Exit `0` (`191 files, 0 changed`)** |
| `flutter analyze --no-pub` | Exit `0` (`0 issues`) | **Exit `0` (`0 issues`)** |
| Focused `m6b_pull_worker_test.dart` | N/A | **`17 passed, 0 failed, 0 skipped`** |
| Offline `flutter test --no-pub` | `337 passed, 0 failed, 12 skipped` | **`354 passed, 0 failed, 13 skipped`** |
| Live local Flutter integration (`M5B + M5C + M6A + M6B`) | `12 passed, 0 failed, 0 skipped` | **`13 passed, 0 failed, 0 skipped`** (`9` M5B + `2` M5C + `1` M6A + `1` M6B two-client) |

## 7. Remaining Gates & Deferred Milestones

- **Git checkpoint:** Pending user review and explicit commit/push approval.
- **Hosted `cashflow-staging` M6B deployment & QA:** Separate preflight, backup, approval, and deployment of `20261218000001_m6b_sync_pull_rpc.sql`, followed by hosted pull/replay verification (keeping existing QA owner allowlist and Android 13-op fixture safe).
- **Native Android M6B runtime QA:** Pending on physical/emulator Android API 30+ (fresh install/second device replay, offline uninitialized blocking, incremental pull, and cold-start checkpoint persistence).
- **M6C:** Manual conflict comparison UI (`/account/sync/conflicts/:id`), `accept_remote` RPC support, distinct-UUID uniqueness reconciliation & dependent remapping, explicit tombstone restoration, and structural `.pull-conflicts/` review UI.
- **M6D / M7:** Background sync scheduling, realtime triggers, journal/receipt retention design, physical-device acceptance, and production release sign-off.
