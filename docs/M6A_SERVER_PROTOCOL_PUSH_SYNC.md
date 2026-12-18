# M6A — Server Protocol & Push Synchronization

**Status:** M6A development sign-off **PASS** (18 December 2026, QA baseline `e9d552c`). Hosted deployment, native denial and authorization verification, and PostgreSQL reconciliation are complete. [M6A Android and hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md)
M6B initial replay and incremental pull have not started. M6C conflict resolution, M6D background/realtime sync, and M7 production release sign-off remain pending.

## 1. Architectural Scope & Boundaries

M6A implements the authoritative server-side push contract and the owner-scoped foreground manual push worker without altering Drift schema v1, existing M5A migrations, frozen FigCraft design, or `pubspec.lock`.

- **Cloud side (additive migration only):**
  - `supabase/migrations/20261216000001_m6a_sync_push_rpc.sql`
  - Dedicated least-privilege `NOLOGIN` role `cashflow_sync_writer` (`NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION`, no `BYPASSRLS`, no `SUPERUSER`, never granted to `PUBLIC`, `anon`, or `authenticated`).
  - Private non-exposed schema `cashflow_sync` (`REVOKE ALL` from `PUBLIC`, `anon`, and `authenticated`).
  - Narrow authenticated RPC `public.push_sync_operation(p_envelope jsonb)` (`SECURITY DEFINER`, owned by `cashflow_sync_writer`, `SET search_path = pg_catalog, public, cashflow_sync`, `EXECUTE` granted solely to `authenticated`).
- **Mobile side (zero Drift v1 / lockfile / repository payload changes):**
  - `mobile/lib/core/config/sync_push_policy.dart` applies a fail-closed policy. Local debug/profile uses `CASHFLOW_M6A_ENABLE_LOCAL_PUSH`. Staging debug/profile requires `CASHFLOW_M6A_ENABLE_STAGING_PUSH` and an exact owner in `CASHFLOW_M6A_AUTHORIZED_STAGING_OWNER_IDS`. Production and release push remain disabled.
  - `mobile/lib/core/sync/sync_crypto.dart` — pure-Dart FIPS 180-4 SHA-256 and recursive UTF-8 byte-order (`COLLATE "C"`) canonical JSON encoder rejecting floating-point values and NUL bytes.
  - `mobile/lib/core/sync/sync_protocol.dart` — `kSyncProtocolVersion = 1`, `SyncOperationEnvelope`, `SyncPushReceipt.parseAndVerify`, and typed `SyncPushException` hierarchy.
  - `mobile/lib/features/synchronization/data/outbox_store.dart` — `OutboxStore`, `OutboxQueueSummary`, abandoned-lease restart recovery, dependency & predecessor ordering, cycle detection, immutable sealing, durable ack preserving newer local edits, durable `sync_conflicts` & `rejected` recording, and untouched `sync_checkpoints.initialized = false`.
  - `mobile/lib/features/synchronization/data/supabase_sync_push_transport.dart` — `SyncCancelToken`, `SyncAccessTokenSource`, and `SupabaseSyncPushTransport` with 30-second socket-level `HttpClient.close(force: true)` cancellation and `Retry-After` parsing.
  - `mobile/lib/features/synchronization/application/sync_push_worker.dart` — `SyncBackoffCalculator` (`random[0, min(300s, 2s * 2^attempt)]`), `ActiveSyncWorkerTracker`, serialized `SyncPushWorker`, `SyncCenterController`, and honest `SyncUiStatus` (never emits global `Tersinkron` in M6A).
  - `mobile/lib/features/synchronization/presentation/sync_center_screen.dart` — honest M6A `/account/sync` status & manual push screen wired in `mobile/lib/core/routing/app_router.dart`.
  - `mobile/lib/features/auth/data/supabase_auth_adapter.dart` & `mobile/lib/features/auth/application/auth_controllers.dart` — `SyncAccessTokenSource.readActiveAccessTokenForOwner` (bound to owner, `_persistRefreshes`, and monotonic `_sessionGeneration`) and `ActiveSyncWorkerTracker.cancelAndWaitActive()` invoked before closing SQLite during logout/account switch.

## 2. Canonical Protocol & Cross-Runtime Hashing (`protocol_version = 1`)

The sealed operation envelope submitted to `POST /rest/v1/rpc/push_sync_operation` uses:

```json
{
  "protocol_version": 1,
  "operation_id": "<lowercase-uuid>",
  "owner_id": "<optional-lowercase-uuid-checked-against-auth-uid>",
  "entity_type": "profiles|wallets|categories|transactions|transfers|budgets|safe_to_spend_configs",
  "entity_id": "<lowercase-uuid>",
  "action": "create|update|delete",
  "base_version": 0,
  "local_revision": 1,
  "payload": { "...": "..." },
  "payload_hash": "<64-lowercase-hex-sha256>"
}
```

- **Canonical hash core:** SHA-256 over the UTF-8 canonical JSON of `{action, base_version, entity_id, entity_type, local_revision, payload, protocol_version}` (keys sorted recursively by UTF-8 byte order matching PostgreSQL `COLLATE "C"`, zero insignificant whitespace, integer rupiah only, UTC epoch milliseconds, ISO `YYYY-MM-DD` dates, sorted unique `wallet_ids` on `safe_to_spend_configs`).
- **Volatile fields excluded from hash:** `operation_id`, `owner_id`, retry timestamps, and attempt counters never change the canonical `payload_hash`.
- **Server-side verification & size bounds:** PostgreSQL 17 enforces a 64 KiB envelope byte-size bound (`payload_too_large`) before recursive JSONB parsing or lock acquisition, bounds `safe_to_spend_configs.wallet_ids` to `<= 200` elements (`wallet_ids_too_many`), recomputes `cashflow_sync.sha256_canonical(v_core)` using built-in `pg_catalog.sha256` (zero external extensions), and rejects any mismatch with `payload_hash_mismatch`.
- **Native repository compatibility:** All seven existing M2B Dart repositories already serialize exact UTC epoch-ms integers, ISO `YYYY-MM-DD` dates, integer IDR, sorted `wallet_ids`, and omit server-owned columns (`user_id`, `created_at`, `updated_at`, `version`) from `sync_outbox.payload`, requiring zero changes to existing repositories or Drift schema v1.

## 3. PostgreSQL 17 Security & Transactional Guarantees

- **Authentication & authorization:** `public.push_sync_operation` derives the owner solely from `cashflow_sync.current_auth_uid()` (reading PostgREST JWT claims `request.jwt.claim.sub` / `request.jwt.claims->>'sub'` identically to `auth.uid()` without requiring `GRANT USAGE ON SCHEMA auth`, which is owned by `supabase_admin` on hosted Supabase). If `p_envelope->>'owner_id'` differs from `auth.uid()` or any `user_id` is supplied in the envelope or payload, the RPC rejects immediately (`42501`).
- **Defense-in-depth RLS:** `cashflow_sync_writer` has no `BYPASSRLS` and no `SUPERUSER`. Every table retains `FORCE ROW LEVEL SECURITY` with owner-scoped policies for `cashflow_sync_writer`, minimal DML grants (zero `DELETE` on domain/counter/journal/receipt tables; `DELETE` only on `safe_to_spend_wallets` for atomic child replacement; zero `UPDATE` on immutable `sync_changes` and `sync_operation_receipts`). Existing M5A `anon` (no access) and `authenticated` (`SELECT`-only) grants and policies are untouched.
- **Per-owner transactional lock & gapless commit-order cursor:**
  1. Provisions `sync_counters(user_id, last_seq)` via `INSERT ... ON CONFLICT DO NOTHING` and acquires `SELECT last_seq FROM public.sync_counters WHERE user_id = v_uid FOR UPDATE`.
  2. Checks `sync_operation_receipts(user_id, operation_id)`: exact same `payload_hash` returns the original immutable receipt with zero side effects; different `payload_hash` returns ephemeral rejection `operation_id_reused`.
  3. Validates version (`create` requires `base_version = 0` and absent entity; `update`/`delete` require exact `base_version = current.version`), tombstone protection (post-delete updates return durable `conflict(deleted)` except `safe_to_spend_configs` single-root reset/reactivation with matching `base_version`), uniqueness collisions (`profiles`, `categories(system_key='transfer_fee')`, active `budgets(category_id, period_start)`, `safe_to_spend_configs` returning durable `conflict(unique)` with `existing_entity_id` and `server_snapshot`), and full cross-table business rules (`occurred_on` Jakarta UTC+7 consistency, `>= wallet.opened_on`, category kind match & immutability, active-vs-archived reference retention, non-referenced wallet/category tombstone guard, `transfer_fee` consistency, `onboarding_completed_at` wallet prerequisite, `safe_to_spend_configs` `selected`/`all_active` invariants, and exact `numeric` ±`1,000,000,000,000,000` aggregate balance cap across create/update/delete—including old & new transfer wallets and unreferenced wallet tombstones—via savepoint rollback returning durable `rejected: balance_overflow`).
  4. **Negative-balance server policy:** Consistent with `docs/BUSINESS_RULES.md`, independently offline-consented records (`negative_balance_confirmed`) are retained by the server even if merged balances go negative, while still enforcing the ±`1,000,000,000,000,000` overflow bound.
  5. Atomically writes the root (plus `safe_to_spend_wallets` replacement), increments `version` and `sync_counters.last_seq`, appends the full snapshot/tombstone to `sync_changes`, inserts the immutable receipt into `sync_operation_receipts`, and commits.

## 4. Local Outbox, Retry, Cancellation & UI Honesty

- **Lease & sealing:** `OutboxStore.claimNextEligibleOperation` respects `outbox_dependencies`, `predecessor_operation_id`, `next_attempt_at`, and cycle detection. Before first send, it resolves `base_version` from `entity_sync_state.server_version`, computes `payload_hash`, sets `sealed_at`, and persists a 45-second `sending` lease. Sealed envelopes (`operation_id`, `base_version`, `payload`, `payload_hash`) are never rewritten on retry or restart.
- **Edit-during-send safety:** `OutboxStore.recordAcceptedReceipt` advances `entity_sync_state.server_version`, `acknowledged_local_revision`, and `remote_payload`; if `local_revision > op.local_revision`, it preserves the newer local row and keeps `dirty = true` so the queued successor pushes next with the updated `base_version`. `sync_checkpoints.initialized` stays `false` throughout M6A.
- **Transport cancellation, response bound & backoff:** `SupabaseSyncPushTransport` bounds each RPC call to 30 seconds by force-closing a dedicated per-request `HttpClient` socket (`close(force: true)`) on timeout or `SyncCancelToken` cancellation (logout/account switch/dispose), caps HTTP response bodies at 1 MiB, and parses HTTP `Retry-After` headers. Retriable failures persist full-jitter exponential backoff `random[0, min(300s, 2s * 2^attempt)]`.
- **Session teardown & Riverpod 3 worker scope:** `AuthController._teardownActiveOwnerDatabase()` awaits `ActiveSyncWorkerTracker.cancelAndWaitActive()` before calling `ActiveDatabaseTracker.closeActive()`, and `_syncPushWorkerScopeProvider` binds the `SyncPushWorker` lifecycle strictly to `(owner, db, isOnlineAuthenticated)` (decoupled from reactive `outboxSummaryProvider` rebuilds), preventing stale worker/closed-DB reuse across same-owner logout -> re-login, recovery sessions, or concurrent `pushNow()` taps.
- **Honest `/account/sync` UI:** Displays exact outbox counts (`ready`/`retry`/`sending`, `conflict`, `rejected`), last push time, fail-closed M6A scope notice (pull/initial replay pending M6B, conflict resolution UI pending M6C), and never displays global `Tersinkron`. When `SyncPushPolicy` disables push (including always in `production` / `AppBuildMode.release`), the manual push CTA is hidden/disabled cleanly.

## 5. Verification Results (16 December 2026 — Local Disposable Environment)

All backend and live integration suites were executed against a disposable local Docker Supabase stack (`postgres:17.12.0.006`, `gotrue:v2.199.0`, `postgrest:v16.7`, `kong:2.8.1`, `mailpit:v1.31.3`, Supabase CLI `3.6.0`), which was stopped cleanly (`npx supabase stop --no-backup`) prior to the final offline Flutter regression gate. This 16 December test run did not modify hosted staging. See the [separate native and hosted record](M6A_ANDROID_HOSTED_VERIFICATION.md).

| Suite / Check | Target | Actual Result |
|---|---|---|
| `npx supabase db reset` | Disposable local PG 17 (all 3 migrations) | Exit 0; clean apply |
| `npx supabase test db` (`01..04`) | `supabase/tests/` (pgTAP) | **4 files, 287/287 PASS** (`01`: 82, `02`: 47, `03`: 88, `04`: 70) |
| `node supabase/tests/rest_api_security_test.mjs` | Local PostgREST/GoTrue (M5A regression) | **46/46 PASS** |
| `node supabase/tests/m6a_rpc_http_security_test.mjs` | Local PostgREST/GoTrue RPC HTTP | **13/13 PASS** |
| `node supabase/tests/m6a_concurrency_test.mjs` | Real PG 17 concurrency, lock barriers, M5A->M6A upgrade | **8/8 PASS** |
| `flutter test test/core/sync/sync_protocol_and_crypto_test.dart` | NIST/block-boundary SHA-256, PG 17 golden vectors, policy, backoff | **8/8 PASS** |
| `flutter test test/features/synchronization/m6a_outbox_worker_test.dart` | Sealing, restart recovery, conflicts, cycle, blackhole timeout, logout/re-login/recovery/serialization, UI/a11y | **8/8 PASS** |
| Live local integration (`m6a_local_push_e2e`, `supabase_local_auth`, `m5c_local_e2e`) | Real local Docker GoTrue + Mailpit + PostgREST + PG 17 | **12/12 PASS** (`1` M6A 13-op push E2E + `9` M5B + `2` M5C; `0` skipped) |
| `flutter pub get --enforce-lockfile` | `mobile/` | Exit 0; `pubspec.yaml` & `pubspec.lock` unchanged |
| `dart format --output=none --set-exit-if-changed lib test` | `mobile/` | Exit 0; 188 files, 0 changed |
| `flutter analyze --no-pub` | `mobile/` | Exit 0; **0 issues** |
| `flutter test --no-pub test/features/safe_to_spend/e2e_m4_final_local_integration_test.dart` | File-backed M4 local E2E | **1/1 PASS** |
| `flutter test --no-pub` (Docker stopped) | Full offline Flutter regression suite | **336 passed, 0 failed, 12 skipped** (`320` M0–M5C + `16` M6A offline; `12` live integration tests skipped offline) |
| Preservation audit | `design/CashFlow.figcraft`, Drift v1, M5A migrations, `pubspec.lock` | **100% unchanged** (`design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) |

## 6. Hosted verification and next milestones

- **Hosted staging verification (17–18 December 2026):** The hardened migration was deployed to `cashflow-staging`. Android verified denial with 13 pending, then 13 acknowledgements after single-owner verification. Hosted receipt hashes, journal, entity versions, and financial totals matched SQLite. The empty-queue check verifies a local no-op. Lost-ack and replay evidence remains in the local integration suite. [Verification record](M6A_ANDROID_HOSTED_VERIFICATION.md)
- **Hosted rollout security hardening (16 December 2026, baseline `925685a`):** Following the NO-GO preflight, `20261216000001_m6a_sync_push_rpc.sql` (verified unapplied on hosted `cashflow-staging`) now enforces a deny-by-default server-side owner allowlist (`cashflow_sync.sync_authorized_owners`, empty by default, admin-owned schema, admin-only `authorize_sync_owner`/`revoke_sync_owner`, `sync_owner_not_authorized` before counter/lock/receipt/write) and Flutter pauses cleanly (`SyncPushPassStatus.pausedServerUnauthorized` / `SyncUiStatus.serverUnauthorized`) without retry loops or local outbox loss. Updated local verification: `311/311` pgTAP, `46/46` M5A REST, `17/17` M6A HTTP, `8/8` concurrency/upgrade, `17/17` M6A offline Flutter, `12/12` live integration, `337 passed / 0 failed / 12 skipped` offline regression. See [M6A Hosted Rollout Hardening](M6A_HOSTED_ROLLOUT_HARDENING.md).
- **Native Android runtime verification:** Pending on local Android workstation / physical device (Windows + Android API 30).
- **M6B:** Initial cloud replay (`sync_checkpoints.initialized = true` only after replaying `0..bootstrap_high_water`), incremental pull RPC & worker, multi-device bootstrap.
- **M6C:** Manual conflict comparison UI, `accept_remote` RPC support, distinct-UUID uniqueness reconciliation & dependent remapping, explicit tombstone restoration.
- **M6D / M7:** Background scheduling, realtime triggers, receipt/journal retention design, and production release sign-off.
