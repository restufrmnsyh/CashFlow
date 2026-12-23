# M6D — Foreground Automatic Synchronization Orchestration (Option A)

**Status:** **M6D Option A (Foreground Auto-Sync) local development & verification PASS (23 December 2026); zero server migrations, zero new dependencies, and zero hosted staging migration required; pending Git checkpoint, optional Android staging smoke check, and M7 production release sign-off.**

> **Evidence boundary:** All verification results recorded in this document were executed on 23 December 2026 on top of baseline commit `a0590f5` (M6C closed) against offline Flutter suites and a disposable local Docker Supabase stack (`postgres:17.12.0.012`, `gotrue:v2.200.0`, `postgrest`, `kong`, `mailpit`, Supabase CLI `3.8.0`, stopped cleanly via `npx supabase stop --no-backup` with `DOCKER_RUNNING=0` prior to final offline checks). No `supabase/` migration was added or modified, no `pubspec.yaml`/`pubspec.lock` dependency was added, Drift schema v1 remained unchanged, and no hosted `cashflow-staging` data or allowlist was modified.

## 1. File Inventory (`mobile/` Only — 8 Files: 5 Modified, 3 Created)

**Created (3):**
- `mobile/lib/features/synchronization/application/sync_auto_coordinator.dart` — owner-scoped `SyncAutoCoordinator`, injectable `syncAutoTimerFactoryProvider`, `syncAutoMutationDebounceProvider` (`2s`), `syncAutoResumeCooldownProvider` (`30s`), and `SyncAutoCoordinatorState`.
- `mobile/test/features/synchronization/m6d_auto_sync_test.dart` — 9 offline unit, lifecycle, serialization, halt-guard, owner-isolation, and responsive Sync Center UI tests.
- `mobile/test/features/synchronization/m6d_auto_sync_e2e_test.dart` — live two-client file-backed SQLite + disposable Docker Supabase E2E test covering all 4 foreground auto-sync scenarios.

**Modified (5):**
- `mobile/lib/core/config/sync_push_policy.dart` — added fail-closed `syncAutoSyncPolicyProvider` (`CASHFLOW_M6D_ENABLE_LOCAL_AUTO_SYNC`, `CASHFLOW_M6D_ENABLE_STAGING_AUTO_SYNC`, `CASHFLOW_M6D_AUTHORIZED_STAGING_OWNER_IDS`).
- `mobile/lib/features/synchronization/data/outbox_store.dart` — exposed `earliestNextRetryAtMs` and `latestPendingCreatedAtMs` on `OutboxQueueSummary` from existing `sync_outbox` columns (zero schema changes).
- `mobile/lib/features/synchronization/application/sync_push_worker.dart` — added `syncAutoSyncEnabledProvider` (strictly requiring M6A + M6B + M6C + M6D all enabled) and surfaced `autoSyncEnabled` on `SyncCenterState`.
- `mobile/lib/app/cashflow_app.dart` — mounted `syncAutoCoordinatorProvider.select((s) => s.enabled)` and forwarded `onResume`, `onPause`, and `onHide` from the single existing `AppLifecycleListener`.
- `mobile/lib/features/synchronization/presentation/sync_center_screen.dart` — added compact honest `Mode sinkronisasi` row (`Otomatis di latar depan`, `Otomatis dijeda (luring)`, or `Manual saja`) while preserving manual `"Perbarui data cloud"` CTA and frozen FigCraft tokens.

Zero changes were made to `supabase/`, `mobile/pubspec.yaml`, `mobile/pubspec.lock`, Drift schema v1 (`mobile/drift_schemas/`, `mobile/lib/core/database/`), or frozen FigCraft design (`design/CashFlow.figcraft`).

## 2. Fail-Closed Rollout Policy, Timing Constants & Orchestration Rules

- **Fail-closed `CASHFLOW_M6D_*` gating (`sync_push_policy.dart` & `sync_push_worker.dart`):**
  - Default `false` across all environments (`CASHFLOW_M6D_ENABLE_LOCAL_AUTO_SYNC`, `CASHFLOW_M6D_ENABLE_STAGING_AUTO_SYNC`, empty `CASHFLOW_M6D_AUTHORIZED_STAGING_OWNER_IDS`).
  - Unconditionally disabled in `CashFlowEnvironment.production` and `AppBuildMode.release`.
  - Requires **M6A push + M6B pull + M6C conflict resolution + M6D auto-sync** to all be authorized for the active owner before any automatic pass can be scheduled or dispatched.
- **Approved foreground triggers (all dispatched strictly through serialized `SyncCenterController.pushNow(scheduleImmediateRetry: false)`):**
  1. **Post-mutation debounce (`2 seconds`):** Coalesces rapid local outbox writes into a single push-then-pull pass without mutating sealed envelopes or overlapping in-flight manual sync.
  2. **App resume (`onAppResumed`):** Triggers immediately when eligible pending outbox operations exist (or when persisted retry backoff is due); when the local queue is clean, enforces a **`30 seconds`** cooldown since the last pull or automatic sync pass.
  3. **Reconnect (`offlineReturningOwner → sessionRefreshPending → authenticated`):** Tracks the pending offline returning-owner marker across the intermediate `sessionRefreshPending` state during `AuthController.refreshSession()` and dispatches one foreground sync pass once the same owner transitions to `authenticated`.
  4. **Foreground persisted-backoff retry timer (`earliestNextRetryAtMs`):** Schedules a single foreground one-shot timer matching persisted `sync_outbox.next_attempt_at` (never bypassing exponential backoff), cancelling immediately on `onPause`/`onHide` and re-arming for the remaining delay on `onResume`.
- **Strict halt & teardown guards:**
  - Never fires before M6B bootstrap completes (`cloudBootstrapInitialized == true`), while offline, or when `onAppPaused` (`onPause`/`onHide`) is active.
  - Halts cleanly with zero retry spam on `pausedServerUnauthorized` (`sync_owner_not_authorized`), `pausedAuthRequired`, `pausedProtocolError`, and open or structural conflicts (never auto-resolving conflicts or silently overwriting local edits). Clears halt cleanly once a manual pass completes or the owner/DB scope resets.
  - Cancels every debounce/retry timer immediately on `onAppPaused`, logout, Owner A → Owner B switch, DB teardown, or provider disposal.

## 3. Live Two-Client Foreground Auto-Sync E2E Summary

Executed in `mobile/test/features/synchronization/m6d_auto_sync_e2e_test.dart` against real disposable local Docker PostgreSQL 17, GoTrue, PostgREST, and Mailpit with two independent file-backed SQLite clients (`Client A` and `Client B`):

1. **Debounced auto-push on Client A:** 3 rapid local mutations (`Makan` category, `Rp35.000` lunch, `Rp15.000` coffee) coalesced into 1 active `2s` timer; firing it dispatched `1` auto-push pass committing all 3 operations to PG 17 (`0` pending ops, `SyncUiStatus.synced`, balance `Rp450.000`).
2. **Foreground `onResume` auto-pull + `30s` cooldown on Client B:** Resuming Client B after `+35s` pulled incrementally without manual Refresh (`cursor = 5`, balance `Rp450.000`, `SyncUiStatus.synced`, `autoDispatchCount = 1`); a second resume `+5s` later was suppressed by the `30s` cooldown (`autoDispatchCount` remained `1`).
3. **Conflict safety under auto-sync:** Competing edits on Client A (`Rp40.000`, auto-pushed) and paused Client B (`Rp60.000`) surfaced `1` open `version` conflict on Client B upon resume while preserving `Rp60.000` untouched, cancelling timers, and keeping auto-sync halted across subsequent resumes; after manual M6C `keep_local` resolution + push, Client A auto-pulled on resume so both converged at `Rp425.000`.
4. **Pause cancellation & Owner A → Owner B teardown isolation:** `onAppPaused()` cancelled an armed `2s` debounce timer immediately; signing out Owner A and signing in Owner B on the same container left stale callbacks as no-ops and isolated Owner B at `Rp0` with zero Owner A leakage.

## 4. Complete Local Regression Comparison (M6C Closed vs M6D Local Actual)

Disposable local Docker stack stopped cleanly (`npx supabase stop --no-backup`, `DOCKER_RUNNING=0`) prior to final offline checks:

| Suite / Gate | M6C Closed Baseline (`a0590f5`) | M6D Local Actual (Batches 1–2) |
|---|---|---|
| `npx supabase db reset` | 5 migrations (M5A×2 + M6A + M6B + M6C) | **5 migrations unchanged** (0 new migrations), exit `0` |
| `flutter pub get --enforce-lockfile` | Exit `0` | **Exit `0`** (`pubspec.yaml` & `pubspec.lock` unchanged) |
| `dart format --output=none --set-exit-if-changed lib test` | Exit `0` (`197 files, 0 changed`) | **Exit `0` (`200 files, 0 changed`)** |
| `flutter analyze --no-pub` | Exit `0` (`0 issues`) | **Exit `0` (`0 issues`)** |
| Focused M6D offline suite (`m6d_auto_sync_test.dart`) | N/A | **`9 passed, 0 failed, 0 skipped`** |
| Offline `flutter test --no-pub` | `374 passed, 0 failed, 14 skipped` | **`383 passed, 0 failed, 15 skipped`** (`15` live local Supabase tests skipped offline) |
| Live local Flutter integration (`M5B + M5C + M6A + M6B + M6C + M6D`) | `14 passed, 0 failed, 0 skipped` | **`15 passed, 0 failed, 0 skipped`** (`9` M5B + `2` M5C + `1` M6A + `1` M6B + `1` M6C + `1` M6D two-client) |

## 5. Explicitly Deferred Post-MVP Boundaries

Per [SYNC_SPECIFICATION](SYNC_SPECIFICATION.md), [DATABASE_SCHEMA](DATABASE_SCHEMA.md), and [TASKS](TASKS.md), the following remain intentionally **deferred beyond MVP** and are NOT claimed as implemented:

- **Supabase Realtime WebSockets (`postgres_changes`):** `[realtime]` remains disabled in `supabase/config.toml` and no `supabase_realtime` publication was added.
- **Journal & receipt pruning / snapshot compaction:** Complete `sync_changes` journal and `sync_operation_receipts` retention remains intact to preserve idempotent delayed retries and `0 → H` bootstrap integrity.
- **OS-level headless background jobs (`WorkManager` / `JobScheduler`):** No native background-isolate plugin was added to `pubspec.yaml` or `AndroidManifest.xml`; synchronization runs strictly inside the active owner's foreground lifecycle.
- **M7 Production Release Sign-Off:** Physical Android device acceptance (TalkBack, predictive Back, release signing, production flag review) remains pending; production and release builds keep M6A–M6D unconditionally disabled.
