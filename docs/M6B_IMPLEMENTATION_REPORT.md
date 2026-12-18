# M6B Initial Cloud Replay & Incremental Pull — Implementation Report

Date: 2026-12-18

## Status

M6B implementation is **in progress and not ready for sign-off**. The offline Flutter regression suite passed, but static analysis has two errors and the required live PostgreSQL/PostgREST/GoTrue verification has not been run. M6B is not deployed to hosted Supabase. M6C and later milestones have not started.

## Implemented in the local worktree

- Added `20261218000001_m6b_sync_pull_rpc.sql` for an owner-authorized, read-only pull RPC with bounded pages and a fixed high-water mark.
- Added a pull response protocol validator and Supabase RPC transport.
- Added owner-scoped pull application, checkpoint handling, page rollback, resume, dirty-local conflict preservation, and structural conflict reporting.
- Connected bootstrap replay and incremental pull to the serialized Sync Center worker, with separate M6B opt-in policy flags and owner allowlisting.
- Added bootstrap progress and Sync Center pull status UI.
- Added Flutter, SQL, and local HTTP security/integration test coverage for replay, paging, cursor validation, authorization, and conflict handling.

These changes have not been committed. Exact working-tree file inventory could not be refreshed for this report.

## Verification results

- Full Flutter test suite: **348 passed, 13 skipped, 0 failed**.
- `flutter analyze`: **not clean**. It reported two errors:
  - `mobile/lib/features/synchronization/application/sync_push_worker.dart:342` — expected `)`.
  - `mobile/lib/features/synchronization/data/pull_store.dart:430` — `Table` cannot be assigned to `ResultSetImplementation<dynamic, dynamic>`.
- Analyzer also reported nine informational lint findings. Re-run analysis after fixing the two errors to obtain the current count.
- Live PostgreSQL 17, GoTrue/PostgREST, M5A-to-M6B migration upgrade, and two-client end-to-end tests: **not run**. Docker, Supabase CLI, and `psql` were unavailable on the workstation.
- No hosted migration or hosted data changes were performed for M6B.
- No APK build or Android runtime QA was completed for M6B.

## Remaining work before M6B sign-off

1. Fix both analyzer errors above and run `dart format`, `flutter analyze`, and the full Flutter suite again.
2. Run the migration and SQL tests against the required local PostgreSQL 17 / GoTrue / PostgREST stack, including the M5A-to-M6B upgrade and pull RPC security cases.
3. Run the two-client integration test for initial replay, interrupted-page resume, incremental pull, conflict preservation, and idempotent behavior.
4. Review all migration and pull-store semantics against the schema and sync contract; inspect the full diff for unintended files and secrets.
5. Update `docs/TASKS.md`, `docs/TESTING.md`, and `docs/SYNC_SPECIFICATION.md` only after verification results are known. Do not claim live or hosted tests passed without evidence.
6. Re-check Git baseline, branch, remote, working tree, and staged diff before any commit or push.

## Git and environment note

The last verified baseline before M6B implementation was `cf8eeebef5e3a57dbdb8c0f4943b0fb484c33f96` on `main`. Current HEAD, remote state, and working-tree cleanliness could not be verified because the workspace command runner repeatedly failed to start with `helper_unknown_error: setup refresh had errors`. No commit or push was made.

