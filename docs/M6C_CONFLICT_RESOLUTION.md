# M6C — Manual Conflict Resolution & `accept_remote`

**Status:** **M6C development sign-off PASS (23 December 2026)** — local PG 17 & two-client conflict E2E (`c353ce2`), hosted `cashflow-staging` deployment (`HOSTED_DEPLOY_PASS`), and native Android API 30 staging QA (`ANDROID_QA_PASS`) complete. See [M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md). **Pending:** M6D (background/realtime sync) and M7 (production release sign-off).

> **Evidence boundary for sections 1–5 below:** The local results recorded in this document were executed on 22 December 2026 (`c353ce2`) on top of baseline commit `163bef6` (M6B closed) against offline Flutter suites and a disposable local Docker Supabase stack (`postgres:17.12.0.006`, `gotrue`, `postgrest`, `kong`, `mailpit`, Supabase CLI `3.7.0`, stopped cleanly via `npx supabase stop --no-backup` with `0` running containers prior to final offline checks). Subsequent hosted `cashflow-staging` (`ccbskebmstxblwzcgaua`) deployment and native Android API 30 staging QA (23 December 2026, read-only against the untouched 13-op QA fixture) are recorded in [M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md).

## 1. Source, Migration & Test Inventory

All M6C changes sit cleanly on top of baseline `163bef6` (**20 code/migration/test files** across Batches 1–3, plus 8 documentation files):

**Batch 1 — Server Migration, Backend Tests & Local Conflict Engine (13 files):**
- Server migration & backend tests (`supabase/`):
  - `supabase/migrations/20261221000001_m6c_sync_conflict_resolution.sql` (additive `CREATE OR REPLACE FUNCTION public.push_sync_operation(jsonb)`; SHA-256 `62fa1454dfcbb8f20f000f0890a3ba349ca3594df1760fe8675c1d33d6a3f006`)
  - `supabase/tests/06_m6c_conflict_resolution_test.sql` (51 explicit pgTAP assertions)
  - `supabase/tests/m6c_rpc_http_security_test.mjs` (7 live PostgREST/GoTrue HTTP security & protocol checks)
  - `supabase/tests/04_m6a_rpc_security_test.sql`, `supabase/tests/m6a_rpc_http_security_test.mjs`, `supabase/tests/m6a_concurrency_test.mjs` (`CASHFLOW_TEST_M6C=1` scratch upgrade + concurrent `accept_remote` checks)
- Flutter protocol, rollout policy & conflict engine (`mobile/`):
  - `mobile/lib/core/config/sync_push_policy.dart` (`SyncConflictResolutionPolicy` / `syncConflictResolutionPolicyProvider` / `CASHFLOW_M6C_*`)
  - `mobile/lib/core/sync/sync_protocol.dart` (`accept_remote` envelope & `seq == null` receipt validation)
  - `mobile/lib/features/synchronization/data/conflict_resolution_store.dart` (`ConflictResolutionStore` & `PullConflictEvidenceStore`)
  - `mobile/lib/features/synchronization/data/outbox_store.dart` (resolution ack/conflict lifecycle, `accept_remote` canonical application, `resolution_pending` -> `resolved` / re-open handling, Drift reactive invalidation)
  - `mobile/lib/features/synchronization/data/pull_store.dart` (distinct-ID unique pull collision capture, `resolution_pending` re-open on server movement, tombstone restoration handling, automatic `.pull-conflicts/` cleanup on committed cursor)
  - `mobile/test/core/sync/sync_protocol_and_crypto_test.dart`
  - `mobile/test/features/synchronization/m6c_conflict_engine_test.dart` (12 offline SQLite/engine tests)

**Batch 2 — Worker Integration, Controller, Routing & FigCraft Conflict UI (6 files):**
- `mobile/lib/features/synchronization/application/sync_push_worker.dart` (exposes `openConflicts`, `resolutionPendingConflictCount`, `pullConflictEvidence`, `m6cEnabled`, and approved `"Tersinkron"` status gate)
- `mobile/lib/features/synchronization/application/conflict_resolution_controller.dart` (owner-scoped conflict loading, `keep_local` / `accept_remote` submission, stale-review & reference-block Indonesian error mapping, serialized sync trigger)
- `mobile/lib/core/routing/app_router.dart` (registers `/account/sync/conflicts/:id` with strict UUID validation and owner scoping)
- `mobile/lib/features/synchronization/presentation/sync_center_screen.dart` (tappable conflicts when M6C enabled, owner-scoped `.pull-conflicts/` evidence panel, honest `"Tersinkron"` gate & offline returning-owner CTA gating)
- `mobile/lib/features/synchronization/presentation/sync_conflict_screen.dart` (FigCraft `#2351`/`#2359` manual comparison screen with no default selection, Indonesian financial field diff, explicit tombstone restoration confirmation, and distinct-ID unique reconciliation)
- `mobile/test/features/synchronization/m6c_conflict_resolution_test.dart` (8 widget, routing, owner-isolation, and 360dp/390dp × 200% text × light/dark a11y tests)

**Batch 3 — Two-Client Live Conflict E2E & Documentation:**
- `mobile/test/features/synchronization/m6c_two_client_conflict_e2e_test.dart` (real two-client file-backed SQLite + local Docker PG 17/GoTrue/PostgREST/Mailpit E2E covering all 5 scenarios)

Zero changes were made to applied M5A/M6A/M6B migrations (`20261208000001`, `20261208000002`, `20261216000001`, `20261218000001`), Drift schema v1 (`mobile/drift_schemas/`, `mobile/lib/core/database/app_database.g.dart`), `mobile/pubspec.yaml`, `mobile/pubspec.lock`, or frozen FigCraft design (`design/CashFlow.figcraft`).

## 2. Server Conflict Resolution Contract (`push_sync_operation`)

Implemented in additive migration `supabase/migrations/20261221000001_m6c_sync_conflict_resolution.sql` (preserving `cashflow_sync_writer` ownership, `SECURITY DEFINER`, fixed `search_path = pg_catalog, public, cashflow_sync`, `FORCE ROW LEVEL SECURITY`, and `cashflow_sync.sync_authorized_owners` deny-by-default allowlist):

- **Idempotent `action = 'accept_remote'` across all 7 domain roots:**
  - Runs under the caller's per-owner `sync_counters FOR UPDATE` lock after JWT owner verification and allowlist enforcement (`sync_owner_not_authorized`).
  - Requires `base_version >= 1` and exact match with the current row's `version`.
  - When `row.version == base_version`, records a durable `accepted` receipt with **`seq = null`**, current `server_version`, and current `server_snapshot`, while performing **zero** domain mutation, **zero** `sync_counters.last_seq` increment, and **zero** `sync_changes` journal insertion.
  - When the server row moved or changed state before acknowledgement, returns a durable `conflict` (`version` or `deleted`) with the latest `server_snapshot`.
  - Exact replay of `(user_id, operation_id, payload_hash)` returns the durable receipt from `sync_operation_receipts` without mutating state; mismatched hash reuse is rejected.
- **Explicit version-matched tombstone restoration:**
  - Allowed strictly for `transactions` and `budgets` (alongside existing `safe_to_spend_configs`) when `action = 'update' AND deleted_at IS NULL AND row.version = base_version`.
  - Revalidates live same-owner foreign keys, `budgets` active partial uniqueness (`uq_budgets_active`), and integer IDR ±`1,000,000,000,000,000` balance bounds atomically before committing.
  - Stale updates or duplicate deletes against a tombstone return `conflict('deleted')` with the tombstoned `server_snapshot`.
  - `wallets`, `categories`, `profiles`, and `transfers` remain strictly non-restorable via tombstone update (`conflict('deleted')`).

## 3. Local Conflict Engine, Routing & FigCraft UI

- **No silent LWW & no sealed-envelope mutation (`ConflictResolutionStore`):**
  - `resolveKeepLocal(...)` verifies `reviewedLocalRevision` and `reviewedServerVersion` inside one SQLite transaction, rejects stale screen revisions without discarding newer edits, blocks non-restorable tombstones unless explicitly permitted and confirmed (`confirmedTombstoneRestore`), creates a **new** outbox operation with a fresh `operation_id` re-based onto the confirmed `server_version`, supersedes reviewed unacknowledged drafts without rewriting any already-sealed envelope, and sets the conflict row to `resolution_pending`.
  - `resolveAcceptRemote(...)` leaves the user's visible local row untouched until server acknowledgement, queues an idempotent `accept_remote` operation, and upon `accepted` receipt atomically applies the reviewed canonical server snapshot, clears `dirty = false`, supersedes the reviewed chain, notifies Drift reactive streams, and transitions the conflict to `resolved`. If the user edits locally while `accept_remote` is in flight, the newer local edit is never overwritten and the conflict re-opens cleanly.
  - **Distinct-ID `unique` collisions** (e.g., two offline budgets for the same `(category_id, period_start)` or duplicate `transfer_fee` system categories): targets the authoritative `_existing_entity_id` explicitly, requires explicit reference remapping (`allowReferenceRemap`) with new operation IDs if dependent unacknowledged rows point at the duplicate UUID, and soft-retires the duplicate local draft (`deleted_at != null`, never hard-deleted) only after acknowledgement.
- **Structural `.pull-conflicts/` evidence lifecycle (`PullConflictEvidenceStore`):**
  - Persists owner-private canonical JSON evidence under `<ownerDbPath>.pull-conflicts/<cursor>-<highWater>.json` whenever `PullStore` encounters a blocking structural/unique collision, surfaces a sanitized Indonesian summary on `SyncCenterScreen` with a manual retry CTA, and automatically clears committed evidence files once the pull cursor advances cleanly past the blocked range.
- **Fail-closed M6C policy & approved `"Tersinkron"` gate (`sync_push_policy.dart`, `sync_push_worker.dart`, `sync_center_screen.dart`):**
  - Separate `syncConflictResolutionPolicyProvider` (`CASHFLOW_M6C_ENABLE_LOCAL_CONFLICT_RESOLUTION`, `CASHFLOW_M6C_ENABLE_STAGING_CONFLICT_RESOLUTION`, `CASHFLOW_M6C_AUTHORIZED_STAGING_OWNER_IDS`), unconditionally disabled in `production` and `AppBuildMode.release`.
  - `"Tersinkron"` (with `Pemeriksaan cloud terakhir` in `Asia/Jakarta` `WIB`) unlocks **only** when M6A + M6B + M6C are all enabled AND `pending == 0 && conflicts == 0 && rejected == 0 && pullConflicts == 0 && initialized == true`. Otherwise `SyncCenterScreen` stays on `"Data cloud tersedia"` / `"Konflik terdeteksi"` / `"Luring"` and keeps manual cloud CTAs disabled for `offlineReturningOwner`.
- **FigCraft `#2351` & `#2359` Conflict Comparison Screen (`/account/sync/conflicts/:id`):**
  - Strictly UUID-validated, owner-scoped GoRoute returning a neutral unavailable screen with Back action on invalid/missing/foreign IDs.
  - Displays side-by-side Indonesian financial details (`Di perangkat` vs `Di cloud`) with **no default selection**, explicit tombstone restoration confirmation checkbox when applicable, distinct-ID unique reconciliation messaging, and `>= 48dp` interactive targets verified at `360dp`/`390dp × 200% text × Light/Dark`.

## 4. Two-Client Live Conflict E2E Summary

Executed in `mobile/test/features/synchronization/m6c_two_client_conflict_e2e_test.dart` against real disposable local Docker PostgreSQL 17, GoTrue, PostgREST, and Mailpit with two independent file-backed SQLite databases (`Client A` and `Client B`):

1. **Concurrent edit version conflict → `keep_local`:** Client A pushes `v1 -> v2` (`Rp40.000`); Client B edits offline at `base_version = 1` (`Rp45.000`), receives durable `conflict('version')`, resolves via `resolveKeepLocal` (`resolution_pending`), pushes `v2 -> v3`, reaches `0` pending/conflicts; Client A pulls incrementally and both converge on `Rp45.000` (balance `Rp455.000`).
2. **Concurrent edit version conflict → `accept_remote` (zero server bump):** Client A pushes `v3 -> v4` (`Rp50.000`); Client B edits offline (`Rp60.000`), hits `conflict('version')`, resolves via `resolveAcceptRemote`, verifies local row stays untouched before ack, pushes `accept_remote` (`seq = null`), confirms directly in PostgreSQL 17 that `sync_counters.last_seq` and `COUNT(*) FROM public.sync_changes` incremented by **`0`**, applies the remote snapshot locally (`dirty = false`), and both clients converge on balance `Rp450.000` with `"Tersinkron"` preconditions satisfied.
3. **Edit-vs-delete tombstone conflict → explicit restoration (`transactions` & `budgets`):** Client A deletes both a transaction and a budget and pushes (`deleted_at != null`); Client B edits both offline, hits `conflict('deleted')`, explicitly confirms tombstone restoration (`confirmedTombstoneRestore: true`), pushes version-matched restores (`deleted_at = null`), and Client A pulls both restored entities cleanly (`deleted_at == null`, exact balance `Rp445.000`).
4. **Distinct-ID `unique` budget collision + `.pull-conflicts/` evidence lifecycle:** Both clients create a `Transportasi` `2026-11` budget offline with distinct UUIDs; Client A pushes first; Client B receives `conflict('unique')` (`_existing_entity_id == budgetA.id`), and the immediate post-push pull phase safely writes 1 owner-scoped `.pull-conflicts/` evidence file and holds the pull cursor back; after `resolveAcceptRemote(allowReferenceRemap: true)` + sync pass, `budgetB` is soft-retired (`deleted_at != null`, not hard-deleted), `budgetA` (`Rp200.000`) is adopted, `.pull-conflicts/` evidence clears automatically to `0`, and balance remains `Rp445.000`.
5. **Cross-owner isolation:** Owner B cannot read Owner A's local conflict UUID (`getConflictById` returns `null`), and a crafted remote `accept_remote` RPC envelope targeting Owner A's transaction UUID is rejected by PostgreSQL 17 (`outcome == rejected`, `server_snapshot == null`).

## 5. Complete Local Regression Gate Comparison (M6B vs M6C Actual)

Disposable local Docker stack stopped cleanly (`npx supabase stop --no-backup`, `DOCKER_RUNNING=0`) prior to final offline checks:

| Suite / Gate | M6B Local Baseline (`d8df2de`) | M6C Local Actual (Batches 1–3) |
|---|---|---|
| `npx supabase db reset` | 4 migrations (M5A×2 + M6A + M6B) | **5 migrations** (M5A×2 + M6A + M6B + M6C), exit `0` |
| pgTAP (`npx supabase test db`) | `01..05`: `344 passed, 0 failed, 0 skipped` | **`01..06`: `395 passed, 0 failed, 0 skipped`** (`01`: 82, `02`: 47, `03`: 88, `04`: 94, `05`: 33, `06`: 51) |
| `rest_api_security_test.mjs` | `46 passed, 0 failed, 0 skipped` | **`46 passed, 0 failed, 0 skipped`** |
| `m6a_rpc_http_security_test.mjs` | `17 passed, 0 failed, 0 skipped` | **`17 passed, 0 failed, 0 skipped`** |
| `m6b_rpc_http_security_test.mjs` | `7 passed, 0 failed, 0 skipped` | **`7 passed, 0 failed, 0 skipped`** |
| `m6c_rpc_http_security_test.mjs` | N/A | **`7 passed, 0 failed, 0 skipped`** |
| `m6a_concurrency_test.mjs` (`M6B=1 M6C=1`) | `8 passed, 0 failed, 0 skipped` | **`9 passed, 0 failed, 0 skipped`** (incl. M5A→M6A→M6B→M6C scratch upgrade & concurrent `accept_remote`) |
| `flutter pub get --enforce-lockfile` | Exit `0` | **Exit `0`** (`pubspec.yaml` & `pubspec.lock` unchanged) |
| `dart format --output=none --set-exit-if-changed lib test` | Exit `0` (`191 files, 0 changed`) | **Exit `0` (`197 files, 0 changed`)** |
| `flutter analyze --no-pub` | Exit `0` (`0 issues`) | **Exit `0` (`0 issues`)** |
| Focused M6C Flutter offline suites | N/A | **`20 passed, 0 failed, 0 skipped`** (`12` engine + `8` UI/routing/a11y) |
| Offline `flutter test --no-pub` | `354 passed, 0 failed, 13 skipped` | **`374 passed, 0 failed, 14 skipped`** (`14` live local Supabase tests skipped offline) |
| Live local Flutter integration (`M5B + M5C + M6A + M6B + M6C`) | `13 passed, 0 failed, 0 skipped` | **`14 passed, 0 failed, 0 skipped`** (`9` M5B + `2` M5C + `1` M6A + `1` M6B + `1` M6C two-client) |

## 6. Remaining Gates & Deferred Milestones

- **Hosted `cashflow-staging` deployment & native Android QA:** **PASS (23 December 2026)** — see [M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md) and [reviewed captures](../design/implementation/m6c-runtime/README.md).
- **M6D & M7:** Background sync scheduling, realtime triggers, journal/receipt retention design, physical Android device acceptance (TalkBack, predictive Back, release signing), and production release sign-off.
