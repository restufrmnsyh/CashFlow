# Offline-first synchronization contract

Status: **M6A (server push RPC, owner allowlist, canonical envelope hashing, local outbox sealing/claiming/retry, and manual push worker) passed development sign-off on local PostgreSQL 17, hosted `cashflow-staging`, and Android API 30 (`cf8eeeb`, 18 December 2026). M6B (read-only pull RPC `public.pull_sync_changes`, atomic SQLite replay, incremental pull, bootstrap guard, and two-client local E2E) passed development sign-off on local PostgreSQL 17 (`d8df2de`), hosted `cashflow-staging`, and native Android API 30 (`163bef6`, 21 December 2026). M6C (manual conflict resolution UI, idempotent `accept_remote` RPC, explicit `transactions`/`budgets` tombstone restoration, distinct-ID uniqueness reconciliation, `"Tersinkron"` gate, and two-client live local conflict E2E) passed development sign-off on local PostgreSQL 17 (`c353ce2`), hosted `cashflow-staging`, and native Android API 30 (`a0590f5`, 23 December 2026). M6D (Option A — fail-closed opt-in foreground automatic synchronization orchestration: `2s` mutation debounce, `onResume` + `30s` cooldown, reconnect sync, foreground persisted-backoff timer, zero server migrations, zero new packages) passed local offline & two-client live E2E verification on 23 December 2026 (pending Git checkpoint & optional Android staging smoke check). Supabase Realtime WebSockets, journal/receipt pruning, OS WorkManager, and M7 production release sign-off remain deferred/pending.** Read [schema](DATABASE_SCHEMA.md), [financial rules](BUSINESS_RULES.md), [M6A server protocol & push sync](M6A_SERVER_PROTOCOL_PUSH_SYNC.md), [M6A Android & hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md), [M6B initial replay & incremental pull](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md), [M6B Android & hosted verification](M6B_ANDROID_HOSTED_VERIFICATION.md), [M6C manual conflict resolution](M6C_CONFLICT_RESOLUTION.md), [M6C Android & hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md), and [M6D foreground auto-sync](M6D_AUTO_SYNC.md) before modifying replication behavior.

## Guarantees and scope

Local committed data drives the UI. A local domain mutation and its outbox entry either both commit or neither commits. Delivery is at least once; durable server idempotency makes retries have one accounting effect. Conflicting financial records are never silently overwritten. A per-owner ordered journal provides incremental replication; client timestamps are never cursors. Push and pull are serialized per device/account by one worker.

Build foreground/manual synchronization first (M6A–M6C), followed by fail-closed foreground automatic orchestration (M6D Option A) sharing the same serialized worker. OS-level background scheduling, realtime WebSocket triggers, receipt/journal pruning, and multi-device production release remain deferred until all M7 release gates pass. Connectivity is only a hint, not proof of server reachability. Never label queued or sending work `Tersinkron`.

## Local mutation and durable operation

1. Validate draft outside the transaction for quick feedback, then recheck owner, local revision, live references, arithmetic and confirmation inside a Drift transaction.
2. Mutate one domain aggregate, increment local_revision, and insert outbox operation/dependencies atomically. Multi-root onboarding writes profile/wallet operations together locally, with profile completion depending on wallet acceptance.
3. After commit, publish reactive state and show `Tersimpan di perangkat`. The outbox remains pending until a server receipt arrives.
4. A worker claims the next eligible operation with a persisted lease. Before sealing, resolve its base_version from the acknowledged predecessor and parent dependencies. Store its hash and sealed_at. Never change its payload, operation_id or base version after first send.
5. An edit made while another edit is in flight appends a successor with the new desired snapshot and predecessor ID. It does not mutate the in-flight envelope. Keep the old remote shadow and both local revisions.

An operation envelope contains `protocol_version` (`1`), `operation_id`, optional `owner_id` (strictly checked against `auth.uid()` if present; `user_id` inside envelope or payload is rejected), `entity_type`, `entity_id`, `action` (`create`, `update`, `delete`, or `accept_remote` implemented in M6C), `base_version`, `local_revision`, full `payload`, and `payload_hash`. Owner is authenticated server-side; a client owner field, if sent for consistency checking, must match. JSON canonicalization and SHA-256 hash rules are identical across Dart (`lib/core/sync/sync_crypto.dart`) and PostgreSQL 17 (`cashflow_sync.canonical_json` / `cashflow_sync.sha256_canonical`): UTF-8 byte-order (`COLLATE "C"`) recursive object key sorting with zero insignificant whitespace, integer amounts (floating-point values rejected), UTC epoch millisecond timestamps, ISO `YYYY-MM-DD` dates, sorted `wallet_ids` on `safe_to_spend_configs`, and no volatile retry fields outside the sealed envelope core `{action, base_version, entity_id, entity_type, local_revision, payload, protocol_version}`. Envelopes exceeding 64 KiB are rejected fail-closed (`payload_too_large`) prior to recursive canonical hashing or lock acquisition. Explicit version-matched tombstone restoration (`action = 'update'` with `deleted_at = null` and `base_version` matching the current tombstoned server version) is permitted strictly for `safe_to_spend_configs`, `transactions`, and `budgets` (revalidating live references, partial uniqueness, and integer IDR balance bounds); stale versions or post-delete updates on `wallets`, `categories`, `profiles`, and `transfers` return durable `conflict(deleted)`.

## Server transaction

All writes for one UID use this sequence in a single PostgreSQL transaction:

1. Authorize the caller and lock that UID's `sync_counters` row with SELECT FOR UPDATE. The lock is held until commit/rollback. No domain-write path may bypass this lock.
2. Look up receipt `(user_id,operation_id)`. Same hash returns its exact original outcome without mutating again. Different hash rejects ID reuse. Concurrent duplicate requests serialize at this lock.
3. Create requires base_version=0 and absent entity ID. Update/delete requires exact current version. A stale version returns a conflict containing the current server snapshot/tombstone; it does not change the entity. Distinct IDs violating budget/profile/system-category uniqueness return a structural conflict with the existing ID. Validate same-owner FKs and all domain checks even after version match.
4. If accepted, write the full aggregate, increment its version, set canonical server timestamps, increment the transactional per-user counter and insert a full snapshot/tombstone into `sync_changes` at that sequence. Safe-config child membership is part of this transaction.
5. Insert immutable receipt with accepted/conflict/rejected result and commit. Send the acknowledgement only after commit. Any exception rolls back domain, journal, counter and receipt together.

**Why this cursor cannot skip a late commit:** writer A holds the user counter lock while assigning N and committing. Writer B cannot allocate N+1 until A releases it. If A rolls back, its increment and journal row roll back too. A reader that sees committed counter N can fetch every change <=N. This deliberately uses a locked transactional counter, not a PostgreSQL sequence, client time, updated_at watermark or UUID ordering. Ordinary sequence allocation is not commit ordering. PostgreSQL's concurrency behavior must be tested in the actual configured provider version. [PostgreSQL transaction isolation](https://www.postgresql.org/docs/current/transaction-iso.html)

This serializes each user's writes, acceptable for a personal-finance MVP; it does not globally serialize all users. All maintenance writers must obey the same contract.

## Acknowledgement and retries

On accepted receipt, an owner-scoped local transaction marks the exact outbox row acknowledged, records canonical version/remote payload and advances acknowledged_local_revision. If no newer local edit exists, apply canonical fields to the visible row and clear dirty. Otherwise retain the newest visible local snapshot, keep dirty, and ready its successor using the accepted version. Never replace a newer local edit with an older acknowledgement.

On network failure, timeout or lost response, retry the same sealed operation ID/hash. Use exponential backoff with full jitter: random [0,min(300 seconds,2 seconds * 2^attempt)] and a bounded request timeout (30 seconds initially). Respect server Retry-After where supplied; persist retry time and attempt count. A manual Retry schedules eligible work immediately but cannot bypass auth, conflicts, dependency ordering or validation. Reset an abandoned sending lease to retry after restart; idempotency handles an already committed request.

4xx validation rejects are durable `rejected` work with corrective UI, not an infinite retry loop. Auth failures pause until refresh/reauthentication. Version/uniqueness conflicts become durable conflicts. Do not remove a pending operation because a network call exceeded its timeout. Keep server receipts and journal history for MVP; deleting them without a retention/bootstrap design would break old retries.

## Pull and initial synchronization

Fetch changes with `user_id=current owner AND seq>cursor AND seq<=high_water ORDER BY seq LIMIT batch_size`. Capture high_water from the committed counter at the start of a sync pass. Return entries, high_water and next_cursor (last entry sequence, or the previous cursor for an empty page). Batches are bounded (initial target 200 records). The complete journal is retained; no gap caused by pruning is permitted in MVP.

In one local transaction: validate schema/owner for the entire batch, update remote shadows, apply clean entities, flag conflicting dirty records and advance checkpoint. If a batch fails, advance nothing. A pulled version matching this device's acknowledged operation is not a new duplicate transaction. A higher remote version while local unacknowledged edits exist must not overwrite them; retain both and resolve or await the pending operation receipt. Materialized projections update from the final local snapshot.

On first successful login for an owner with no initialized store, capture high_water H and replay from zero to H into that owner's database while `initialized=false`. No financial writes/onboarding decisions are allowed until that baseline completes. Persist progress so interrupted bootstraps resume. A zero-history new account reaches initialized at H=0 and proceeds to onboarding. Then perform another pass for changes >H. Complete retained history avoids unstable offset pagination of mutable domain tables. Full-log bootstrap is a deliberate small-MVP tradeoff; a future snapshot/compaction protocol requires a separate correctness review.

Subsequent offline launches use the initialized local store; an unavailable cloud connection must not block financial entry. Push dependencies first, pull after push to reconcile others' work; a conflict on one entity blocks its dependents, while independent valid work may continue.

## Conflict and deletion handling

Store local desired payload, last base version, current server payload/version, operation ID and reason. The comparison screen has no default selection. Show relevant financial fields and deletion state, not only timestamps. No automatic last-write-wins or per-field monetary merge.

Choosing the device version creates a **new** operation with the latest confirmed server version and the explicitly reviewed full local snapshot. Supersede unresolved queued descendants only with the user's explicit choice and preserve their evidence; reject stale screen revisions so a newer local edit cannot be discarded accidentally. A further server edit causes another conflict.

For a uniqueness conflict involving two different IDs (for example the same category/month budget), do not apply the existing row's version to the rejected new UUID. Return the existing entity ID and require explicit reconciliation against that ID: keep the existing record, or apply the reviewed values to it as a version-checked update. Retire the duplicate local draft atomically only after acknowledgement. If other pending records reference the duplicate, preserve them and require an explicit reference-remapping transaction; already sealed envelopes cannot be rewritten, so replacements need new operation IDs. Never automatically merge financial values or abandon dependent pending work.

Choosing the cloud version also uses a new idempotent `accept_remote` resolution operation. The RPC checks the reviewed server version under the owner lock and returns accepted only if still current; this changes no domain row and creates no journal entry, only a receipt. The acknowledgement applies the reviewed snapshot locally and supersedes the reviewed pending chain atomically. If either local revision or server version changed, ask the user to review again. Never mark a conflict resolved merely on tapping a choice. `resolution_pending` becomes resolved only after acknowledgement and durable local application.

Delete is a versioned tombstone, included in pull payloads. A stale update against a tombstone is a conflict, not resurrection. Choosing local against deletion must explicitly confirm restoration, revalidate references and submit the new versioned update; no silent revival. Archive uses archived_at and preserves linked history. Permanent account erasure, tombstone GC and device eviction are outside this MVP.

## Identity and lifecycle

Access-token expiry pauses remote operations while local initialized data remains available. Attempt supported token refresh; if revoked or refresh fails, request login without discarding the outbox. First login, password reset and Google provider authorization require network. Offline auth must never imply permission to access another UID.

Each owner gets a separate app-private database and provider scope. Cancel/await the worker before closing it. Every request carries an owner/session-generation token; stale responses are rejected before applying to any current store. On account switch, close old DB and clear all in-memory streams/routes before opening the new owner. Local storage encryption/security choices require platform testing; do not claim encrypted financial storage simply because SQLite is used.

Logout with pending work offers synchronize first, cancel, or explicit logout keeping local work. Offline users can choose the latter. Retain durable unsent records under the old UID, clear session tokens and hide the store until the same UID authenticates again. Never upload old-user data using a new user's token. A release with unsafe isolation must be blocked, even if sync is otherwise functional.

## UI mapping and release gate

| Persisted/observed condition | UI |
|---|---|
| Initialized local data; no successful cloud pass | Lokal; no invented sync timestamp |
| Pending + unreachable | Luring, changes stored on device |
| Pending, eligible | Menunggu sinkronisasi |
| Request in flight | Sedang menyinkronkan; do not claim success |
| Retriable error | Sinkronisasi gagal + Retry |
| Open conflict | Konflik terdeteksi + compare versions |
| Acknowledged operations, pull through captured high-water, no pending/rejected/conflict | Tersinkron with actual last success time |

Test duplicate submits, lost acknowledgement, process death, rollback, reordered retries, two devices editing one record, distinct-budget UUID collisions, edit-vs-delete, local edits during send, delayed lower cursor commit, batch rollback, auth expiry and account switching before cloud rollout. Expected cases are in [TESTING](TESTING.md). Prototype success screens are not evidence these guarantees work.
