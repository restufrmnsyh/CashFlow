# M6A Hosted Rollout Hardening — Server-Side Owner Allowlist

**Status: M6A development sign-off PASS (18 December 2026).** Hardening was committed in `e9d552c`, deployed to staging, and verified with native Android denial, authorized push, and hosted PostgreSQL reconciliation. [Android and hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md)
Baseline: `925685a` (`feat(sync): implement secure push synchronization and server protocol`).

## Why

The hosted deployment preflight returned NO-GO because any authenticated user could call
`public.push_sync_operation(jsonb)` and the Flutter staging allowlist was client-side only.
The server now enforces a deny-by-default owner allowlist before any write.

## Pre-deployment migration history (read-only, 16 December 2026)

Verified through a read-only PostgreSQL connection to `cashflow-staging` (`default_transaction_read_only=on`):

- `supabase_migrations.schema_migrations`: only `20261208000001` and `20261208000002` (M5A).
- No `cashflow_sync` schema, no `cashflow_sync_writer` role, no `public.push_sync_operation`.
- At that point M6A was unapplied on hosted staging. The hardening was included in
  `20261216000001_m6a_sync_push_rpc.sql` before the migration was deployed.
- Limit: the Supabase CLI access token was invalid (`supabase projects list` failed), so the
  management API was not used; only the database connection was. No hosted data was changed.

## Design

- Private table `cashflow_sync.sync_authorized_owners` (`user_id` FK `auth.users(id) ON DELETE RESTRICT`, `authorized_at`,
  `revoked_at`, `note`). Empty by default; no UUID is hardcoded; nothing lives in JWT metadata.
  Because `ON DELETE RESTRICT` intentionally prevents physical deletion of an `auth.users` row while an
  allowlist record exists, any future post-MVP account-deletion implementation (out of scope for M6A)
  must explicitly handle or archive the allowlist entry before deleting the auth user.
- Owned by the migration administrator. RLS enabled and forced. `anon`, `authenticated` and
  `cashflow_sync_writer` have no write privilege. The writer has column-scoped `SELECT (user_id, revoked_at)`
  restricted by policy to the caller's own row. The schema is no longer owned by the writer and the writer
  has no `CREATE` on it.
- Admin-only `SECURITY INVOKER` helpers: `cashflow_sync.authorize_sync_owner(uuid, text)` and
  `cashflow_sync.revoke_sync_owner(uuid, text)`; `EXECUTE` revoked from `PUBLIC`, `anon`, `authenticated`,
  `cashflow_sync_writer`. The schema is not exposed by PostgREST.
- `push_sync_operation` derives the owner from the trusted PostgREST JWT context and checks the allowlist
  right after authentication, size and spoof checks, and **before** counter provisioning, locking, receipt
  lookup, domain writes or journal writes. Unauthorized callers receive
  `{"outcome":"rejected","reason":"sync_owner_not_authorized"}` with zero side effects.
  Because the check precedes receipt lookup, revocation also blocks retries and idempotent replays.

## Admin procedure (database administrator only, never from the app)

Run as `postgres` via `psql` or the Supabase SQL editor, after the M6A migration has been deployed:

```sql
SELECT cashflow_sync.authorize_sync_owner('<auth.users uuid>', 'QA staging');
SELECT cashflow_sync.revoke_sync_owner('<auth.users uuid>', 'reason');
```

The user must already exist in `auth.users`. Authorize hosted QA accounts only after deployment and
preflight approval. Never place real UUIDs in source, migrations or docs.

## Flutter behavior

- `kSyncOwnerNotAuthorizedReason` (`sync_owner_not_authorized`) is not transient: `SyncPushWorker` releases
  the lease to `ready` keeping `last_error_code`, stops the pass (`SyncPushPassStatus.pausedServerUnauthorized`)
  and does not retry, back off or mark the operation rejected. The sealed envelope, `attempt_count`,
  `payload_hash` and local financial data are untouched.
- Sync Center shows `SyncUiStatus.serverUnauthorized` (“Belum diotorisasi server”) and never “Tersinkron”.
- Recovery: after an administrator authorizes the owner, the user taps push/retry in Sync Center and the
  identical sealed operations are resent.
- `SyncPushPolicy` (build-mode and staging-owner allowlist) remains as defense-in-depth; production and
  release stay disabled.

## Verification (local disposable stack, 16 December 2026)

| Suite / Check | Actual Result |
|---|---|
| `npx supabase db reset` (all 3 migrations) | Exit 0; clean apply |
| `npx supabase test db` (`01..04` pgTAP) | **4 files, 311/311 PASS** (`01`: 82, `02`: 47, `03`: 88, `04`: 94) |
| `node supabase/tests/rest_api_security_test.mjs` | **46/46 PASS** |
| `node supabase/tests/m6a_rpc_http_security_test.mjs` | **17/17 PASS** |
| `node supabase/tests/m6a_concurrency_test.mjs` | **8/8 PASS** |
| `flutter test test/core/sync/sync_protocol_and_crypto_test.dart` | **8/8 PASS** |
| `flutter test test/features/synchronization/m6a_outbox_worker_test.dart` | **9/9 PASS** |
| Live local Flutter integration (`m6a_local_push_e2e`, `supabase_local_auth`, `m5c_local_e2e`) | **12/12 PASS** (`0` skipped) |
| `npx supabase stop --no-backup` & `docker ps` | Stopped cleanly (`0` running containers) |
| `flutter pub get --enforce-lockfile` | Exit 0; lockfile unchanged |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 188 files, 0 changed |
| `flutter analyze --no-pub` | Exit 0; **0 issues** |
| `flutter test --no-pub test/features/safe_to_spend/e2e_m4_final_local_integration_test.dart` | **1/1 PASS** |
| `flutter test --no-pub` (Docker stopped) | **337 passed, 0 failed, 12 skipped** |

See also [docs/TESTING.md](TESTING.md).

## Hosted rollout and Android verification (17–18 December 2026)

The migration was deployed with an empty server allowlist. The authorized Flutter staging client received `sync_owner_not_authorized` and preserved all 13 operations across denial and restart. A one-time challenge and matching SHA-256 verified that the Android owner was the single active owner in the hosted allowlist. That owner then pushed 13/13 operations, and read-only PostgreSQL reconciliation matched receipt hashes, journal entries, entity versions, and financial totals. [Verification and scoped recovery rehearsal](M6A_ANDROID_HOSTED_VERIFICATION.md)
