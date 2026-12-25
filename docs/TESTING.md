# Testing specification

M4C verification on Antigravity Linux retains all 209 M1–M4B tests and adds 16 new tests under `test/features/safe_to_spend/` (**225 automated tests passing total**), including Section 15 deterministic vectors A–G, Jakarta midnight timer & app-resume rollover, atomic rollback, and Section 17 end-to-end file-backed local reconciliation across Beranda, Anggaran, Aktivitas, and Safe-to-Spend. The Post-M4 Android Quality Gate (native debug APK build and emulator/device runtime verification) remains deferred to a local Android workstation; widget tests do not substitute for native Android device testing. [M4C Safe-to-Spend](M4C_SAFE_TO_SPEND.md)

M4B verification on Antigravity Linux retains all 188 M1–M4A tests (with `main_screens_test.dart` updated to seed real repositories for live Anggaran and `navigation_test.dart` updated to bind an in-memory owner DB for `/budget/manage` bootstrap deferral) and adds 21 new tests under `test/features/budgets/` (**209 automated tests passing total**). M4B Android debug build and emulator verification remain deferred to a local Android workstation; prior M3 Android runtime evidence is not claimed for M4B UI. [M4B monthly budgets](M4B_BUDGETS.md)

M4A verification on Antigravity Linux retains all 167 M1–M3S tests (with `main_screens_test.dart` updated to seed real repositories for live Beranda and Aktivitas) and adds 21 new tests under `test/features/dashboard/` and `test/features/activity/` (**188 automated tests passing total**). M4A Android debug build and emulator verification remain deferred to a local Android workstation; prior M3 Android runtime evidence is not claimed for M4A UI. [M4A dashboard & activity](M4A_DASHBOARD_ACTIVITY.md)

M3S verification on Windows retains the 156 baseline tests and adds 11 regression tests. The suite passed 167 tests after the fixes, and the file-backed financial journey passed three successive Windows runs, including temporary directory cleanup. Repository regressions compare wallet balances, domain tables, sync state, dependencies and outbox before and after stale consent is rejected. Widget tests change the ledger while expense and transfer dialogs are open and check that they show the updated projection before accepting a fresh approval. The earlier Windows failure remains recorded. [M3 Stabilization](M3_STABILIZATION.md) · [Post-M3 Android verification](M3_ANDROID_VERIFICATION.md)

M0, M1 (51 widget/theme/navigation/fixture tests), M2A (18 Drift schema/view/ownership/persistence tests under `test/database/`), M2B (25 financial utility, repository accounting, fault-injection rollback, idempotency, owner isolation, and reactive stream tests under `test/repositories/`), M3A (24 wallet & category UI, integration, file-backed persistence, owner isolation, responsive, and accessibility tests under `test/features/`), M3B (19 income/expense transaction UI, accounting reversal, tombstone delete, negative-balance consent, fault-injection rollback, file-backed persistence, owner isolation, responsive, and accessibility tests under `test/features/transactions/`), M3C (19 transfer UI, canonical fee accounting, negative-balance confirmation, fault-injection rollback, durable pending count, end-to-end file-backed offline journey, owner isolation, release/profile gating, responsive, and accessibility tests under `test/features/transfers/`), M3S (11 stale negative-balance consent & concurrent SQLite close regressions), M4A (21 live Dashboard & Activity reconciliation, search/filter, archived reference, isolation, loading/error, lifecycle, and responsive/a11y tests), M4B (21 live Monthly Budget Management CRUD, Section 20 reconciliation, exact rational threshold, cross-feature reactivity, atomic fault rollback, idempotency, stale revision, dirty PopScope, owner isolation, file-backed reopen, loading/error, release/profile gating, and responsive/a11y tests), and M4C (16 live Safe-to-Spend CRUD, Section 15 deterministic vectors A–G, Jakarta midnight timer & app-resume rollover, atomic rollback, idempotency, stale revision, dirty PopScope, owner isolation, loading/error, release/profile gating, responsive/a11y matrix, and Section 17 full end-to-end file-backed local integration tests) are implemented (**225 automated tests total**). [Milestone record](TASKS.md) Production auth/sync/cloud-concurrency and physical Android device scenarios below remain future requirements for M5–M7. [M1 runtime screenshots](../design/implementation/m1/README.md) and API 30 debug build/launch are distinct from Phase 5 native design evidence in [DESIGN_FREEZE](DESIGN_FREEZE.md). Use injected clocks/IDs, disposable databases, owned staging accounts and deterministic fixtures. Never run destructive tests on production records.

## Financial unit cases

| Scenario | Expected result |
|---|---|
| Every numerical vector in BUSINESS_RULES | Exact integer result, no floating point |
| Valid grouped IDR, ungrouped digits, optional Rp | Same integer; formatting round-trip preserves value |
| Empty required amount, 0, decimal, exponent, malformed grouping, max+1 | Typed validation error; no mutation |
| Largest allowed values / cumulative aggregate cap | Safe exact result or deliberate range error, no overflow |
| Income/expense, opening balances | Correct wallet change; opening excluded from income |
| Transfer with/without fee | Principal cancels across total; fee deducted once and counted once |
| Same wallet, foreign owner, archived new choice | Rejected before commit |
| Negative transfer consent then amount/balance changes | Old consent invalid; require new review |
| Expense amount/wallet/category/date edit | Reverse old effect, apply new; both month totals correct |
| Delete expense/transfer in repository | Full reversal; transfer fee reversed too; no orphan leg |
| Archive funded wallet/category | History and overall money remain; active choices hide it |
| Initial balance correction | Not income; changes derived balance by exact delta |
| 79.999%, 80%, 99.999%, 100%, >100% budget | Threshold based on exact ratio, not rounded display |
| Unbudgeted fee | Total expense includes fee, assigned category budgets do not absorb it |
| Safe allowance remainder, deficit, zero/negative days | Floor; never divide by zero; visible reason/state |
| Jakarta midnight/month/year/leap-day, device timezone change | Accounting dates stay Jakarta; correct calendar-day difference |
| Selected wallet archived / all selections gone | Exclusion notice; unconfigured if none eligible |

Use the reconciled October/November fixture from BUSINESS_RULES. A visible recent row is a subset of its aggregate, not an extra seed. Keep fee-bearing transfer scenarios separate from the frozen baseline.

## Drift, repository and migration cases

| Scenario | Expected result |
|---|---|
| Insert every domain root and valid same-owner FK | Round-trip preserves integer/UUID/date values |
| Cross-owner FK, invalid enum, invalid date, missing parent | Database/DAO rejects; no outbox |
| Two active budgets for same category/month | Unique constraint fails; deleted old limit permits new UUID |
| Exception after domain write but before outbox | Rollback restores both; observers see no partial state |
| Exception during transfer/config child mutation | No half transfer or partial wallet membership |
| Reactive observer during transaction | Emits committed coherent snapshot only |
| Double Save with same operation UUID | One entity effect; duplicate returns prior result or safe dedup |
| Stale local revision edit | Reject; preserve newer local data |
| App process death then file reopen | Committed rows and pending operations remain |
| Migration from each supported schema fixture | IDs, money, owners, pending/conflict metadata unchanged |
| Migration failure / disk full / DB open failure | No silent reset; draft retained and recovery guidance |
| Derived balances vs independent movement sum | Identical across edits, deletes and archives |

Use both in-memory and file-backed databases; in-memory tests cannot establish crash/reopen durability. Check foreign_keys/integrity after migrations. Repository fakes may test presentation contracts, but financial atomicity requires actual Drift/SQLite tests.

## Widget and navigation cases

Compare both semantic modes to native references at 390 × 844. Assert visible Indonesian labels, amount formatting, 48 targets, accessible names and useful errors, not only pixel similarity. Include empty/loading/error/offline/success and disabled submission. Test 360-pixel width, long wallet/category names, max amounts, 200% text, keyboard insets and reachable submit controls.

Verify four independent branch stacks with five visual items; centered Tambah opens and dismisses Quick Add over each branch; active tab remains selected. Test cancel/save/delete return destinations, dirty form pop guard, edit prefill, hidden balance semantics, category/wallet/date filters, missing entity and invalid parameters, owner-scoped deep links, auth/onboarding completion and logout reset. Back cannot revisit a previous account. Physical gesture/predictive Back still needs device testing.

## Authentication and account isolation

Use staging provider accounts, not mocked success alone. Register -> receive/verify email -> onboarding -> wallet -> Home. Invalid, expired and reused code/link must fail safely. Recovery context must permit password reset without bypassing normal guards. Wrong password and auth outage retain appropriate input and offer recovery/retry. Never log password or tokens. Password change must require provider-supported recent authentication where applicable.

Returning initialized owner can read/write locally offline. Fresh installation cannot fake login offline. Expired/revoked token pauses sync and preserves outbox. Google cancellation/provider error returns to a usable auth screen if Google is implemented; otherwise no dead release CTA.

Test UID A -> logout -> UID B with A's unsent edits and an in-flight request. B must see none of A's profile, wallet names, amounts, filters, cached widgets, files or pending counts. A's delayed response cannot mutate B's store. Reauthenticating A restores A's pending work. Check direct REST SELECT/DML, crafted UUIDs and RPC owner/parent tampering: all cross-owner access denied. RLS alone must not be assumed to secure a privileged RPC.

## Synchronization and conflict cases

| Fault / interleaving | Expected result |
|---|---|
| Same sealed operation delivered 2+ times | Same receipt, one mutation/version/journal entry |
| Same operation ID, changed payload/hash | Reject ID reuse; do not apply new content |
| Server commits but response is lost | Retry returns accepted receipt; no second payment |
| Server crashes before commit | No domain/journal/receipt partial state |
| Worker dies with sending lease | Restart retries same sealed envelope after lease expiry |
| New local edit while previous operation sends | Ack updates shadow/version; newer local value remains; successor waits |
| Parent wallet/category operation still pending | Dependent financial operation waits; no orphan remote FK |
| Writer A locks user counter and pauses, B attempts commit | B cannot allocate later sequence until A commits/rolls back |
| Pull while A uncommitted, then after A/B commit | No missed lower sequence; all accepted snapshots eventually arrive |
| Pull batch fails at record N | Entire local batch and checkpoint roll back |
| First bootstrap interrupted | Resume at durable cursor; initialized stays false until high-water reached |
| Existing account first login on new device | Cloud history loads before onboarding decision; no duplicate first wallet |
| Two devices edit same base version | One accepted, other conflict with both versions preserved |
| Two UUID budgets for same owner/category/month | Structural conflict, no hidden overwrite |
| Resolve uniqueness conflict with dependent local records | Target existing entity ID explicitly; retain/remap dependencies atomically; never rewrite a sealed envelope |
| Edit vs tombstone | Conflict; no implicit resurrection |
| Pick device version, server changes again | New version conflict; no silent force overwrite |
| Pick cloud version, local draft changes during resolution | Stale resolution rejected; newer local changes retained |
| Pick cloud version and acknowledgement lost | Idempotent resolution receipt; apply only reviewed chain |
| Offline/retry/backoff/auth-expired/429/5xx | Correct durable state; pending data preserved; no false synced label |
| Journal/receipt retention | No pruning in MVP; arbitrarily delayed retry remains deduplicated |
| Owner changes during request | Response discarded from new owner's context |

Run integration cases against real PostgreSQL transactions with two independent clients and synchronization barriers. Unit mocks cannot demonstrate the commit-order cursor guarantee or RLS. Test statement-level privileges, RPC auth checks and same-owner FKs together. Simulate failed conflict resolution and restart while a resolution is pending. Include a malicious request trying to call privileged helpers directly.

## Manual Android acceptance record

Record device model, Android version, app commit/build, text scale, theme, date/timezone, network condition and observed result. Required journeys:

1. Fresh install and real email auth/onboarding; keyboard never covers the final action.
2. Record income, expense and fee transfer in airplane mode; force stop/reopen; totals and pending count survive.
3. Edit/delete with Cancel and Confirm; inspect affected wallets and months.
4. Navigate each tab, Quick Add close/drag/Back, long lists and horizontal wallet scrolling.
5. Use TalkBack traversal, meaningful icon labels, error announcements and selected-tab semantics; test large fonts and landscape.
6. Switch both themes, reduced animations and system bars; inspect focus/contrast on device.
7. Reconnect, lose connection mid-send, retry, compare with a second device and resolve a conflict if cloud is enabled.
8. Logout with pending work, switch accounts, reauthenticate original owner; verify isolation and retained edits.
9. Install upgrade over seeded prior schema; verify history and pending work, then build/install signed release candidate.

Run formatting, analysis, unit/DB/repository/widget tests, and the Android debug build from `mobile/`. M1A/M1B tests live directly in `test/`; M2A adds `test/database/` (`schema_constraints_test.dart`, `financial_views_test.dart`, `ownership_persistence_test.dart`); M2B adds `test/repositories/` (`financial_utilities_test.dart`, `financial_repositories_test.dart`, `atomicity_outbox_test.dart`, `ownership_reactive_test.dart`); M3A adds `test/features/wallets/wallet_management_test.dart`, `test/features/categories/category_management_test.dart`, and `test/features/m3a_safety_a11y_test.dart`; M3B adds `test/features/transactions/transaction_management_test.dart` and `test/features/transactions/transaction_safety_a11y_test.dart`; M3C adds `test/features/transfers/transfer_management_test.dart`, `test/features/transfers/transfer_safety_a11y_test.dart`, and `test/features/transfers/e2e_local_financial_journey_test.dart`; M3S adds `test/database/close_completion_test.dart` and `test/repositories/negative_balance_consent_test.dart`; M4A adds `test/features/dashboard/dashboard_live_test.dart`, `test/features/dashboard/m4a_safety_a11y_test.dart`, and `test/features/activity/activity_live_test.dart`; M4B adds `test/features/budgets/budget_management_test.dart` and `test/features/budgets/budget_safety_a11y_test.dart`; M4C adds `test/features/safe_to_spend/safe_to_spend_management_test.dart`, `test/features/safe_to_spend/safe_to_spend_safety_a11y_test.dart`, and `test/features/safe_to_spend/e2e_m4_final_local_integration_test.dart`. Auth/sync/backend concurrency and physical-device scenarios above belong to M5–M7. [Run commands](../README.md#android-development) · [Executed checks](TASKS.md)

## Executed Post-M4 QA (Windows and Android)

On 8 December 2026, checkpoint 27b8d1a passed all 225 Windows tests and 39 focused tests. The final M4 file-backed E2E passed three sequential runs with no newly retained temporary directories. Android API 30 verified the debug APK, M3 database compatibility, native ledger entry, budgets, Safe-to-Spend, the reactive expense edit, persistence, and SQLite integrity. Native Activity search lost input focus after the first character. The existing widget test enters a full string in one operation. Future search regression coverage must type sequential characters and assert focus and keyboard visibility between inputs.

At this initial run, M4-QA-01 and M4-QA-03 kept the Android gate open. The Android wallet picker intermittently returned the form to All active wallets on Apply even when DANA was checked. A picker regression should assert the selected wallet in the form after the modal closes and after a platform-triggered rebuild. The [verification report](M4_ANDROID_VERIFICATION.md) records the reproduction, native checks, remaining coverage and evidence.

## Executed M4 Stabilization gate

M4S retained all 225 baseline cases and added five, for 230 passing tests. The focused group passed 30 cases, analysis was clean, and the final M4 SQLite E2E passed three sequential Windows runs with cleanup. Android API 30 reproduced and then verified the three M4 defects, selected-wallet membership, reconciled totals, and persistence after relaunch. Physical TalkBack and newer predictive Back remain deferred. [M4 Stabilization](M4_STABILIZATION.md)

## Executed M5A Supabase Database & Security Foundation

On 8 December 2026 (baseline `a2c090e`), M5A verified the cloud PostgreSQL 17 schema, forced RLS, and least-privilege grants against a disposable local Supabase stack (`supabase/postgres:17.12.0.006`, `supabase/gotrue:v2.199.0`, `supabase/postgrest:v16.6`, `supabase/kong:2.8.1`, CLI `3.5.0`):

- Reproducible empty-DB reset (`npx supabase db reset`) applied both M5A migrations cleanly with zero warnings.
- pgTAP database test suite (`npx supabase test db` under `supabase/tests/`): **3 files, 217/217 tests PASS** (`01_schema_structure_test.sql`: 82 structure/index/RLS/grants checks; `02_schema_integrity_test.sql`: 47 financial bounds/enum/composite-FK/Jakarta-date/tombstone checks; `03_rls_security_test.sql`: 88 `anon`/`authenticated` owner-isolation and direct-DML denial checks).
- Real HTTP Data API regression (`supabase/tests/rest_api_security_test.mjs`): **46/46 checks PASS** through Kong + PostgREST + GoTrue JWTs confirming `42501` denial for anonymous requests and all direct authenticated `POST`/`PATCH`/`DELETE`/`UPSERT` (including owner spoofing and cloud sync metadata tables), plus strict Owner A / Owner B isolation across all 11 tables.
- Flutter regression protection retained all **230/230 automated tests**, zero static analysis issues, unchanged Drift schema v1, unchanged `pubspec.lock`, and unchanged frozen design.
- Hosted Supabase staging (`cashflow-staging` / `ccbskebmstxblwzcgaua`, `ap-southeast-1`, PostgreSQL `17.12.0.002`, GoTrue `v2.199.0`, PostgREST `v17.1`) verified on 8 December 2026 (baseline `9264bce`): both M5A migrations deployed cleanly (`Remote database is up to date`), **256/256 hosted HTTPS security checks PASS** (`supabase/tests/hosted_security_test.mjs`: 55 `anon` `42501` denials, 44 Owner A/B positive-control isolation & cross-owner `[]` lookups, 154 direct `INSERT`/`UPDATE`/`DELETE`/`UPSERT` + spoofed-owner `42501` denials, 1 post-attack immutability check, 2 platform `rls_auto_enable()` non-callable RPC checks), **25/25 rolled-back SQL constraint assertions PASS** (`supabase/tests/hosted_constraints_check.sql`), and post-cleanup read-only inspection confirmed `0` `auth.users`, `0` rows across all 11 `public` tables, `11` forced-RLS tables, `11` `SELECT` policies, and `0` grant violations. `mobile/` remained untouched (230 Flutter tests carried forward from baseline `9264bce`; lockfile, formatting, and static analysis re-verified cleanly during this hosted pass). [M5A Supabase foundation](M5A_SUPABASE_FOUNDATION.md) · [M5A hosted verification](M5A_HOSTED_VERIFICATION.md)

## Executed M5B Authentication & Session Management

On 11 December 2026 (baseline `8f1b8c6`), M5B added four test files under `mobile/test/features/auth/` explicitly separating fake-adapter unit/widget tests from real local Supabase + Mailpit integration tests:

- **Fake-adapter unit, widget, lifecycle, file-backed isolation & a11y tests** (`auth_flows_test.dart`: 6, `auth_session_isolation_test.dart`: 6, `auth_responsive_a11y_test.dart`: 8): **20/20 PASS** covering `SupabaseConfigResolver` (`local`/`staging`/`production`, staging-in-production rejection, secret-key rejection), strict PKCE `AuthCallbackValidator` (rejecting wrong scheme/host/path, implicit token fragments, and unexpected codes), registration/OTP paste/resend cooldown/`#1350`/handoff, login errors/duplicate submit lock/unconfirmed redirect, forgot/reset password/`#1366`, fail-closed recovery across restart & `tokenRefreshed` events, Owner A/B file-backed SQLite & outbox isolation, `#2392` logout confirmation & Android Back blocking, offline returning owner vs server revocation, offline logout honesty, concurrent auth event serialization, and 360/390 × 1.0x/2.0x × light/dark + keyboard + 48px touch targets.
- **Real local Supabase GoTrue + Mailpit integration** (`supabase_local_auth_integration_test.dart`): **1/1 PASS** against real Docker PostgreSQL 17 + GoTrue `v2.199.0` + Mailpit `v1.31.3` verifying real signup, unconfirmed login rejection, Mailpit 6-digit OTP extraction (`confirm_signup.html` `{{ .Token }}`), wrong OTP rejection, resend OTP, signup verification, reused OTP rejection, session refresh, cold-start restore from encrypted `SecureSupabaseLocalStorage`, real logout, real login, Mailpit recovery OTP (`reset_password.html`), fail-closed restart guard, password reset, old-password rejection, new-password login, and distinct GoTrue UUID Owner A/B file-backed SQLite isolation.
- **Full offline regression suite** (`flutter test --no-pub`): **250 passed, 1 skipped** (230 M1–M4S baseline + 20 M5B fake-adapter/file-backed tests; 1 real Docker Supabase integration test explicitly skipped when local Docker env vars are unset); zero static analysis issues.
- **Pending / Deferred**: hosted `cashflow-staging` real Gmail SMTP & auth verification (pending explicit user approval / M5C) and native Android APK build, device runtime, deep-link intent, TalkBack, and predictive Back verification for `com.restufrmnsyh.cashflow` (deferred to local Android workstation). [M5B authentication](M5B_AUTHENTICATION.md)

## Executed initial Post-M5B Authentication Quality Gate

On 11 December 2026 at baseline 8919d64, Windows passed 250 tests and skipped one local Docker integration, passed 31 focused regressions, and reported zero analysis issues. The M4 file-backed E2E passed three serial runs with zero newly retained temporary directories on each run. The Antigravity GoTrue and Mailpit run remains historical evidence.

The explicit Post-M5B security contract suite returned 5 passed and 6 failed. The initial run exposed failures in hosted debug isolation and public client key validation. AVD API 30 booted with the old package present. Staging APK, actual SMTP/auth, recovery restart, native callbacks and Android Keystore checks were still pending at that checkpoint. TalkBack, newer predictive Back and native finance account switching are deferred. [Gate report](M5B_ANDROID_VERIFICATION.md)

## Executed M5B Stabilization tests

The Windows default suite passed 284 cases and skipped one local Docker integration. The 34 additional cases include all 11 previous security audit cases, nine configuration cases, 13 lifecycle and storage fault cases, and one SDK cold-start regression. Focused regression passed 77 cases, static analysis found zero issues and the M4 SQLite E2E passed 3/3 with clean teardown. The isolated GoTrue adapter verifies partial session and PKCE deletion failure without using real credentials. Rerun the actual GoTrue and Mailpit stack before final sign-off. [Stabilization report](M5B_STABILIZATION.md)

### Hosted Android QA after stabilization

On the staging APK, the QA user confirmed signup and recovery OTP delivery to Gmail, correct signup verification, incorrect-password rejection, valid login, password reset and old/new password behavior. Device-side read-only checks recorded only credential-slot presence or absence. They covered online and offline relaunch, reconnection, authenticated storage and verified local cleanup after logout and recovery. The invalid-path callback during pending recovery left the device without an authenticated session. Offline logout timed out before cleanup was observed. Controlled server refresh, independent revocation, a fresh GoTrue/Mailpit rerun and the native interruption checkpoint between OTP verification and password update remain open. No additional hosted screenshots were retained. [Hosted Android results](M5B_ANDROID_VERIFICATION.md#hosted-qa-dengan-akun-terverifikasi)

## Executed Final M5B Integration Verification (13 December 2026)

On 13 December 2026 (baseline `b042283`, `mobile/lib/` untouched), `mobile/test/features/auth/supabase_local_auth_integration_test.dart` was re-executed and expanded against a disposable local Docker Supabase stack (`postgres:17.12.0.006`, `gotrue:v2.199.0`, `mailpit:v1.31.3`, `postgrest:v16.7`, `kong:2.8.1`, CLI `3.6.0`) with `[auth.email.notification.password_changed]` enabled in local `supabase/config.toml`:

- **Real local GoTrue + Mailpit integration** (`supabase_local_auth_integration_test.dart`): **6/6 PASS** (**60/60 PASS** across `test/features/auth/` while the local stack was running), verifying full signup/OTP/resend/verify/reuse/login/recovery/reset/Owner-A-B SQLite isolation, controlled refresh-token rotation persistence, cold-start restore (including expired-JWT auto-refresh through production `SupabaseAuthAdapter.initializeAppClient`), independent remote refresh-token revocation (HTTP `400` on `/token`, `401`/`403` on `/user`, contrasted with stateless `200` on PostgREST `/rest/v1/wallets`), concurrent refresh + logout, stale post-logout event rejection, real offline logout cleanup via closed localhost proxy (`remoteLogoutIncomplete: true` and unrevoked remote token honesty), recovery metadata persistence & pending/verified restarts, post-OTP recovery cancellation with remote revocation, local Mailpit `password_changed` notification delivery (`Kata sandi CashFlow telah diubah`), and full SQLite ledger + pending outbox preservation.
- **Full offline regression suite** (`flutter test --no-pub`, after stopping the disposable Docker stack): **284 passed, 6 skipped**, `dart format --output=none --set-exit-if-changed lib test` exit 0, `flutter analyze --no-pub` **0 issues**, frozen design / Drift v1 / migrations / `pubspec.lock` SHA-256 unchanged.
- **Evidence boundary**: Local GoTrue/Mailpit evidence does not substitute for native Android hardware checks or hosted Gmail SMTP observations; remaining hosted/native items and three non-blocking hardening notes (`M5B-FIN-01..03`) are recorded in [Final M5B verification](M5B_FINAL_VERIFICATION.md).

## Executed M5B Final Hardening (13 December 2026)

On 13 December 2026 (baseline `c118baa`), `M5B-FIN-01`, `M5B-FIN-02`, and `M5B-FIN-03` were resolved and verified against both offline fault-injection tests and the disposable local Docker Supabase stack (`postgres:17.12.0.006`, `gotrue:v2.199.0`, `mailpit:v1.31.3`, `postgrest:v16.7`, `kong:2.8.1`, CLI `3.6.0`, stopped cleanly afterward):

- **Focused integrity & hardening suite** (`m5b_session_integrity_test.dart`): **21/21 PASS** (including 7 new offline/blackhole/file-backed SQLite tests for `AuthRefreshStale`, transport-cancelled blackholed logout timing & late-response safety, revocation durable barrier across restart, non-network refresh exception classification, and Owner A/B ledger + outbox preservation).
- **Real local GoTrue + Mailpit integration** (`supabase_local_auth_integration_test.dart`): **9/9 PASS** (**70/70 PASS** across `test/features/auth/` while the local Docker stack was active), retaining all 6 prior live tests (upgrading Test 4 Part C to assert `AuthRefreshStale`) and adding Tests 7–9 covering real GoTrue delayed-200/delayed-400 account-switch races, real blackholed `/auth/v1/logout` bounded abort + immediate Owner B login + deletion-failure barrier, and real GoTrue explicit refresh revocation barrier + restart retry + ledger/outbox preservation.
- **Full offline regression suite** (`flutter test --no-pub`, Docker stack stopped): **291 passed, 0 failed, 9 skipped**, `flutter pub get --enforce-lockfile` exit 0 (`http 1.6.0` promoted transitive -> direct with 0 version changes), `dart format --output=none --set-exit-if-changed lib test` exit 0, `flutter analyze --no-pub` **0 issues**, frozen design / Drift v1 / migrations unchanged. Targeted Android reverification on Codex is required for the updated auth source. [M5B Final Hardening](M5B_FINAL_HARDENING.md)

## Executed targeted Android reverification (13 December 2026)

- Windows checkpoint `673f176` passed lockfile enforcement, formatting (164 files, 0 changed), static analysis (0 issues), focused session integrity (21/21), and the offline suite (291 passed, 9 skipped). Three serial file-backed M4 E2E runs passed and cleaned up their SQLite temporary directories.
- Staging APK update preserved an existing Android API 30 session and opened the authenticated handoff on cold start. With no default network during logout, the first Welcome frame appeared within 2.429 seconds of ADB tap dispatch. Secure storage cleanup was observed within 2.697 seconds. Cold start and Back while offline kept the prior session inaccessible. The app reported that server revocation could not be confirmed.
- The QA user reauthenticated after reconnection. The verified-account handoff and secure session persisted through background/resume and two online cold starts. The first cold start exceeded the ADB launch wait timeout and then reached handoff. The second reached handoff within 11.196 seconds of launch dispatch. These results passed the M5B development gate. [Methods and screenshots](M5B_FINAL_ANDROID_VERIFICATION.md)

## Executed M5C Onboarding Ownership, Profile & Account Security Verification (14 December 2026)

On 14 December 2026 (baseline `be4cb2a`, Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`, Docker `29.10.0`, Supabase CLI `3.6.0`), M5C was verified across offline unit/widget/a11y suites and a disposable local Docker Supabase stack (`postgres:17`, `gotrue`, `postgrest`, `mailpit`, stopped cleanly afterward with `npx supabase stop --no-backup`):

- **Offline M5C suites**: `m5c_ownership_bootstrap_test.dart` (**17/17 PASS**) and `m5c_onboarding_profile_security_ui_test.dart` (**12/12 PASS**), covering fail-closed production/release/staging/local authorization policies, returning-owner `production`/`release` block when `cloudBootstrapComplete=false`, 11-table remote footprint blocking (including tombstones and sync metadata), retryable network failure, recovery-session isolation, single-transaction atomic onboarding + `outbox_dependencies` (`profileOp -> walletOp`) + fault rollback + Rp0 opening balance + zero synthetic income rows + untouched `sync_checkpoints`, `ActiveDatabaseTracker` `disposed`-guarded `onClosed` invalidation (same-owner re-login, concurrent close, Owner A/B switch, container dispose), stale `changePassword` & stale remote probe isolation, real localhost `HttpServer` wire-protocol GoTrue `PUT /auth/v1/user` (`current_password_mismatch`, `reauthentication_needed`, invalid & reused `reauthentication_not_valid`), full onboarding UI (`#1406`/`#1414`/`#1438`/`#1422`/`#1446`/`#1430`) + Android Back safety, live profile management (`#2368`) + dynamic initials + file-backed SQLite reopen + Owner A/B isolation, account security (`#2384`/`#2376`) + reauthentication nonce + session revocation, and an 8-combination `360/390 dp × Light/Dark × 1.0x/2.0x` + keyboard + `>=48 dp` accessibility matrix.
- **Live local Supabase + Mailpit + file-backed SQLite integration**:
  - `supabase_local_auth_integration_test.dart`: **9/9 PASS** (all M5B + M5B-FIN-01..03 live tests preserved).
  - `m5c_local_e2e_integration_test.dart`: **2/2 PASS**, verifying (1) the full 20-step M5C E2E journey (Register Owner A -> Mailpit OTP -> real 11-table PostgREST RLS footprint probe -> atomic onboarding -> full M4 financial ledger reconciliation `Rp4.722.500` -> profile edit -> logout -> Owner B isolation -> re-login Owner A -> live password change + Mailpit notification -> expired-JWT offline cold-start `offlineReturningOwner` keeping local ledger intact -> online restart + logout + old/new password verification) and (2) live GoTrue `reauthenticate()` 6-digit nonce delivery via Mailpit + nonce-authenticated `changePassword` + unreachable PostgREST fail-closed `remoteCheckFailed`.
  - Combined live `test/features/auth/ test/features/onboarding/`: **101/101 PASS** (`0` failed, `0` skipped).
- **Full offline regression gate** (after stopping disposable Docker stack): `flutter pub get --enforce-lockfile` exit 0, `dart format --output=none --set-exit-if-changed lib test` exit 0 (178 files, 0 changed), `flutter analyze --no-pub` **0 issues**, `e2e_m4_final_local_integration_test.dart` **1/1 PASS**, and full `flutter test --no-pub` **320 passed, 0 failed, 11 skipped** (`291` M0–M5B + `29` offline M5C tests; `9` M5B + `2` M5C live tests skipped offline).
- **Evidence boundary**: 11 Flutter headless widget PNG captures (`390 × 844 @2x`, light & dark) are archived in [`design/implementation/m5c/README.md`](../design/implementation/m5c/README.md); native Android runtime QA and hosted `cashflow-staging` QA remain pending. [M5C inventory & verification](M5C_ONBOARDING_ACCOUNT_SECURITY.md)

## Executed M5C Windows and Android staging follow-up (15 December 2026)

- On `8503720`, Windows passed the locked pub, formatting and analysis checks, focused ownership/bootstrap **17/17**, onboarding/profile/security UI **12/12**, session integrity **21/21**, and full regression **320 passed, 11 skipped, 0 failed**. All three serial Windows M4 file-backed E2E runs passed and cleaned up temporary SQLite directories.
- On API 30, existing staging auth passed the owner gate and read-only footprint probe. Atomic onboarding, profile revision, wallet/transaction/transfer reconciliation, budget and Safe-to-Spend matched the fixtures. The Rp25.000 offline expense and 13 pending operations persisted through force-stop, offline cold start, and reconnection.
- Account Security and blank Change Password validation passed on Android. The authorized hosted current-password test failed the rejection criterion. The app reported success after the email reauthentication challenge while the current password remained intentionally incorrect. Further hosted tests were stopped. [M5C Android and hosted results](M5C_ANDROID_HOSTED_VERIFICATION.md)
- After the user enabled the hosted current-password requirement, a fresh-session retest rejected the wrong current password. The authorized password change succeeded and the user confirmed Gmail notification delivery. Read-only inspection confirmed that the active owner, ledger, and 13 pending operations remained intact. The previous password was rejected and the latest password accepted.
- Hosted recovery OTP was received through Gmail. Reset succeeded without the old password while the current-password policy was active. Cleanup removed session/PKCE/lifecycle and owner handles. Login using the reset password and final background/resume and online cold start preserved the same owner, Rp3.322.500, profile revision 2, and 13 pending operations with cloud bootstrap false. Final cold start ADB wait was 3.214 seconds, with Beranda verified within 8.752 seconds including UI-check overhead. M5C development gate passed. [Final decision and remaining limits](M5C_ANDROID_HOSTED_VERIFICATION.md#keputusan-akhir-dan-remaining-limitations)

## Executed M6A Server Protocol & Push Sync Verification (16 December 2026)

On 16 December 2026 (baseline `a2ac562`, Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`, Docker `29.10.0`, Supabase CLI `3.6.0`), M6A was verified against both offline Flutter suites and a disposable local Docker Supabase stack (`postgres:17.12.0.006`, `gotrue:v2.199.0`, `postgrest:v16.7`, `kong:2.8.1`, `mailpit:v1.31.3`, stopped cleanly afterward via `npx supabase stop --no-backup`):

- **PostgreSQL 17 pgTAP suite** (`npx supabase test db`, `supabase/tests/01..04`): **4 files, 287/287 PASS** (`01_schema_structure_test.sql`: 82, `02_schema_integrity_test.sql`: 47, `03_rls_security_test.sql`: 88, `04_m6a_rpc_security_test.sql`: 70 covering canonical UTF-8 byte-order JSON & `pg_catalog.sha256` golden vectors, least-privilege `cashflow_sync_writer` role & private `cashflow_sync` schema denial, owner mismatch & anonymous denial, 64 KiB envelope size cap & `<= 200` `wallet_ids` bound, all 7 root CRUD + `safe_to_spend_wallets`, duplicate `operation_id` replay & hash-mismatch reuse rejection, version/deleted/unique/reference conflicts, cross-table financial rules, exact `numeric` ±`1,000,000,000,000,000` balance overflow rollback, and negative-balance retention).
- **Real HTTP PostgREST/GoTrue security suites**:
  - M5A regression (`supabase/tests/rest_api_security_test.mjs`): **46/46 PASS** (all direct `anon`/`authenticated` writes still `42501`-denied).
  - M6A RPC HTTP (`supabase/tests/m6a_rpc_http_security_test.mjs`): **13/13 PASS** (real GoTrue JWTs, anonymous denial, `cashflow_sync` non-exposure, spoofed owner rejection, cross-owner FK denial, tampered hash, idempotent replay, version conflict, balance overflow, 7-root lifecycle).
- **Real PostgreSQL 17 concurrency, lock-barrier & upgrade suite** (`supabase/tests/m6a_concurrency_test.mjs`): **8/8 PASS** (concurrent first-ever pushes provisioning `sync_counters`, concurrent duplicate `operation_id` same-hash & diff-hash, concurrent updates race, concurrent update vs delete, concurrent distinct-ID unique collisions on budget/profile/transfer_fee/STS, multi-session `psql` lock barrier proving delayed lower-seq commit never leaks higher seq + rollback leaves zero gaps + Owner B is not blocked by Owner A's lock, and M5A-seeded scratch DB -> M6A additive migration upgrade).
- **Flutter M6A offline unit, worker, blackhole-socket, lifecycle & UI suites**:
  - `test/core/sync/sync_protocol_and_crypto_test.dart`: **8/8 PASS** (NIST FIPS 180-4 & 55/56/64-byte block-padding vectors, Dart-vs-PG 17 golden vectors, key-order invariance, float/NUL rejection, protocol/receipt validation, `SyncPushPolicy` fail-closed production/release denial, full-jitter exponential backoff & `Retry-After`).
  - `test/features/synchronization/m6a_outbox_worker_test.dart`: **8/8 PASS** (dependency ordering, immutable sealing, edit-during-send preservation, `sync_checkpoints.initialized = false`, file-backed SQLite abandoned-lease restart recovery, durable conflict & rejection blocking dependents while independent entities push, cycle fail-closed detection, loopback blackhole HTTP socket abort + `429 Retry-After`, logout & account-switch cancellation before DB closure, same-owner logout -> re-login fresh worker & DB handle + recovery push denial + duplicate `pushNow()` serialization, honest `/account/sync` UI at 360dp / 200% text / light & dark never showing `Tersinkron`).
- **Live local Docker Supabase Flutter integration suites** (while disposable Docker stack was running): **12/12 PASS** (`0` failed, `0` skipped) — `m6a_local_push_e2e_integration_test.dart` (**1/1 PASS**: full 13-op M5C financial fixture pushed to PG 17, verified exact balances/totals/receipts/journal, lost-ack replay idempotency, and Owner B isolation), `supabase_local_auth_integration_test.dart` (**9/9 PASS**), and `m5c_local_e2e_integration_test.dart` (**2/2 PASS**).
- **Final offline Flutter regression gate** (after `npx supabase stop --no-backup`): `flutter pub get --enforce-lockfile` exit 0, `dart format --output=none --set-exit-if-changed lib test` exit 0 (188 files, 0 changed), `flutter analyze --no-pub` **0 issues**, `e2e_m4_final_local_integration_test.dart` **1/1 PASS**, and full `flutter test --no-pub` **336 passed, 0 failed, 12 skipped** (`320` M0–M5C baseline + `16` M6A offline; `12` live integration tests skipped offline).
- **Evidence boundary for this run:** The disposable local run did not deploy to staging or exercise native Android. [M6A Server Protocol & Push Sync](M6A_SERVER_PROTOCOL_PUSH_SYNC.md) · [Subsequent hosted and Android verification](M6A_ANDROID_HOSTED_VERIFICATION.md)

## Executed M6A Hosted Rollout Security Hardening Verification (16 December 2026)

On 16 December 2026 (baseline `925685a`, Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`, Docker `29.10.0`, Supabase CLI `3.6.0`), following the native Windows Codex NO-GO preflight, server-side deny-by-default owner allowlist enforcement (`cashflow_sync.sync_authorized_owners`, `sync_owner_not_authorized`, admin-only `authorize_sync_owner`/`revoke_sync_owner`) was folded into the unapplied M6A migration (`20261216000001_m6a_sync_push_rpc.sql`) after read-only catalog verification confirmed hosted `cashflow-staging` (`ccbskebmstxblwzcgaua`) still only has the two M5A migrations (`20261208000001`, `20261208000002`):

- **PostgreSQL 17 pgTAP suite** (`npx supabase test db`, `supabase/tests/01..04`): **4 files, 311/311 PASS** (`01`: 82, `02`: 47, `03`: 88, `04_m6a_rpc_security_test.sql`: 94 — adding allowlist empty-by-default, forced RLS, admin-owned schema, zero writer CREATE/write/EXECUTE privileges, column-scoped `SELECT (user_id, revoked_at)`, empty-allowlist denial with zero side effects, unauthorized Owner B denial, revocation blocking both replay and new pushes, and reauthorization restoring exact receipt seq).
- **Real HTTP PostgREST/GoTrue security suites**:
  - M5A regression (`supabase/tests/rest_api_security_test.mjs`): **46/46 PASS**.
  - M6A RPC HTTP (`supabase/tests/m6a_rpc_http_security_test.mjs`): **17/17 PASS** (adds empty-allowlist denial + zero side effects, PostgREST non-exposure of `sync_authorized_owners` and admin helpers including `Accept-Profile: cashflow_sync`, privileged local admin authorization, revocation blocking replay & new pushes while leaving Owner B unaffected, and reauthorization restoring replay).
- **Real PostgreSQL 17 concurrency, lock-barrier & upgrade suite** (`supabase/tests/m6a_concurrency_test.mjs`): **8/8 PASS** (authorized local owners keep gapless ordering; M5A->M6A scratch upgrade test verifies pre-authorization denial before admin authorization enables update).
- **Flutter M6A offline unit, worker, blackhole-socket, lifecycle & UI suites**:
  - `test/core/sync/sync_protocol_and_crypto_test.dart`: **8/8 PASS**.
  - `test/features/synchronization/m6a_outbox_worker_test.dart`: **9/9 PASS** (adds `sync_owner_not_authorized` pause without retry/rejection, sealed outbox & local data preservation, `hasServerAuthorizationDenial`, and identical sealed envelope resend after authorization).
- **Live local Docker Supabase Flutter integration suites** (while disposable Docker stack was running): **12/12 PASS** (`0` failed, `0` skipped) — `m6a_local_push_e2e_integration_test.dart` (**1/1 PASS**: verifies unauthorized 13-op denial -> `pausedServerUnauthorized` + `SyncUiStatus.serverUnauthorized` + 13 pending preserved -> privileged local admin authorization -> 13/13 accepted + lost-ack replay + Owner B isolation), `supabase_local_auth_integration_test.dart` (**9/9 PASS**), and `m5c_local_e2e_integration_test.dart` (**2/2 PASS**).
- **Final offline Flutter regression gate** (after `npx supabase stop --no-backup`, `docker ps` = 0): `flutter pub get --enforce-lockfile` exit 0, `dart format --output=none --set-exit-if-changed lib test` exit 0 (188 files, 0 changed), `flutter analyze --no-pub` **0 issues**, `e2e_m4_final_local_integration_test.dart` **1/1 PASS**, and full `flutter test --no-pub` **337 passed, 0 failed, 12 skipped** (`320` M0–M5C + `17` M6A offline; `12` live integration tests skipped offline).
- **Evidence boundary for this run:** Hosted staging was inspected read-only. Deployment, QA-owner authorization, and Android testing occurred in the later staging gate. [M6A Hosted Rollout Hardening](M6A_HOSTED_ROLLOUT_HARDENING.md)

## Executed M6A Android and Hosted Staging Verification (17–18 December 2026)

- The staging debug APK at `e9d552c` was verified on Android API 30, user 0. The empty hosted allowlist returned `sync_owner_not_authorized`, and all 13 pending operations and the sealed envelope survived both the denial and cold start.
- After exact single-owner challenge verification, one Android manual push acknowledged 13/13 with no rejections, unresolved conflicts, or pending operations. Force-stop, online cold start, and an empty-queue tap preserved the fixture and acknowledgement state.
- Read-only PostgreSQL reconciliation matched all 13 receipt hashes, sequence 1–13, counter 13, all 12 dependencies and entity versions, and all fixture totals. Local bootstrap remained `false` with pull cursor `0`.
- Empty-queue testing verifies a no-op. Lost-ack and idempotent replay results come from the disposable local integration tests above. M6B has not started and production release sign-off is pending.

[M6A Android and hosted verification](M6A_ANDROID_HOSTED_VERIFICATION.md) · [Reviewed native captures](../design/implementation/m6a-runtime/README.md)

## Executed M6B Initial Cloud Replay & Incremental Pull Local Verification (20 December 2026)

On 20 December 2026 (foundation `a6e303d` + local Batches 1–2 hardening, Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, Docker `29.10.0`, Supabase CLI `3.7.0`), M6B was verified against offline Flutter suites and a disposable local Docker Supabase stack (`npx supabase db reset` applying 4 migrations M5A + M6A + M6B cleanly, then stopped via `npx supabase stop --no-backup` with `0` running containers):

- **PostgreSQL 17 pgTAP suite** (`npx supabase test db`, `supabase/tests/01..05`): **5 files, 344/344 PASS** (`01`: 82 allowlisting both `push_sync_operation` and `pull_sync_changes`, `02`: 47, `03`: 88, `04`: 94, `05_m6b_pull_rpc_test.sql`: 33 explicit plan covering `cashflow_sync_reader` least-privilege grants, `search_path=pg_catalog, pg_temp`, `anon`/missing-JWT denial, QA allowlist & revocation, `H=0` empty pull without counter provisioning, owner spoofing, invalid windows, tombstones, and 768 KiB 200-wallet pagination).
- **Real HTTP PostgREST/GoTrue security & concurrency suites**:
  - `supabase/tests/rest_api_security_test.mjs`: **46/46 PASS**.
  - `supabase/tests/m6a_rpc_http_security_test.mjs`: **17/17 PASS**.
  - `supabase/tests/m6b_rpc_http_security_test.mjs`: **7/7 PASS** (anonymous rejection, HTTP 403 `sync_owner_not_authorized`, `H=0` empty pull, concurrent first-push + 8 parallel pulls × 5 fresh owners verifying single-statement `READ COMMITTED` snapshot safety, held-writer rollback & incremental pull, revocation -> HTTP 403 -> reauthorization, and 768 KiB byte-bound 120×200-wallet pagination).
  - `CASHFLOW_TEST_M6B=1 node supabase/tests/m6a_concurrency_test.mjs`: **8/8 PASS** (including `M6B_UPGRADE_OK` additive M5A -> M6A -> M6B upgrade on seeded scratch DB).
- **Flutter M6B offline & full regression gate** (Docker stopped):
  - `flutter pub get --enforce-lockfile`: exit `0` (`pubspec.yaml` & `pubspec.lock` unchanged).
  - `dart format --output=none --set-exit-if-changed lib test`: exit `0` (`191 files, 0 changed`).
  - `flutter analyze --no-pub`: exit `0` (**0 issues**).
  - `test/features/synchronization/m6b_pull_worker_test.dart`: **17/17 PASS** (empty bootstrap, interrupted 13-entry resume, FK rollback + `.pull-conflicts/` evidence, dirty conflict preservation, archive/tombstone, archived-wallet returning-owner bootstrap, live Drift stream invalidation, pull auth-revocation barrier escalation without deadlock, malformed pages, serialization/teardown, rollout gating, routing, 360dp/390dp × 200% text × light/dark UI + 48dp target + `lastPullAt` WIB + offline pull button hiding, and real loopback transport).
  - Full offline `flutter test --no-pub`: **354 passed, 0 failed, 13 skipped** (`13` live local Supabase tests skipped offline).
- **Live local Docker Supabase Flutter integration suites** (`0` failed, `0` skipped): **13/13 PASS** — `m6a_local_push_e2e_integration_test.dart` (**2/2 PASS**: M6A 13-op push E2E + real M6B two-client file-backed E2E replaying 13 ops after mid-replay interruption to Rp3.322.500 across 12 entities, incremental pull `14/14`, and Owner B isolation), `m5c_local_e2e_integration_test.dart` (**2/2 PASS**), and `supabase_local_auth_integration_test.dart` (**9/9 PASS**).
- **Evidence boundary for this run:** The 20 December disposable local run did not deploy to hosted staging or exercise native Android. [M6B Initial Cloud Replay & Incremental Pull](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md) · [Subsequent hosted and Android verification](M6B_ANDROID_HOSTED_VERIFICATION.md)

## Executed M6B Android and Hosted Staging Verification (21 December 2026)

- **Hosted `cashflow-staging` deployment (`HOSTED_DEPLOY_PASS`):** Pre-deploy logical backup (`210,248` bytes / `171` TOC entries) was verified and removed cleanly; `20261218000001_m6b_sync_pull_rpc.sql` was applied cleanly (4 migrations total) with `cashflow_sync_reader` least-privilege grants and read-only role denial probes verified while leaving the 13-op M6A QA fixture untouched (`1` QA owner, `13` receipts, `13` journal rows `seq 1..13`, counter `13`, `12` entities).
- **Native Android API 30 staging QA (`ANDROID_QA_PASS`):** On `CashFlow_M0_API_30` (Android 11 / API 30, debug staging APK built from `d8df2de`, fresh cleared storage `FRESH_EMPTY_DB`), initial cloud replay recovered all `12` entities through `cursor=13 / high_water=13` directly onto **Beranda** (`Total saldo Rp3.322.500`, `Tunai QA Rp525.000`, `Bank QA Rp2.797.500`, `Pemasukan Des 2026 Rp2.000.000`, `Pengeluaran Des 2026 Rp177.500`, `Budget Makan QA Rp175.000 / Rp300.000`, `3` transactions, `1` canonical transfer with `Rp2.500` fee, matching Safe-to-Spend `Rp743.750` daily limit).
- **Sync Center, offline & idempotent pull:** Verified cursor `13` / `13 dari 13`, real `WIB` timestamp, honest M6C notice (no premature `"Tersinkron"` claim), light & dark mode readability, offline cold-start ledger readability + honest transport-error handling on unexpired JWT (`offlineReturningOwner` CTA hiding remains covered by `m6b_pull_worker_test.dart`), and idempotent manual pull after network restore (`0` pending outbox ops, `0` conflicts, `0` duplicates, `0` unintended hosted mutations).
- **Status:** M6B development sign-off **PASS**. M6C local verification has since passed (recorded below); hosted M6C deployment, native Android M6C QA, M6D, and M7 production release sign-off remain pending.

[M6B Android and hosted verification](M6B_ANDROID_HOSTED_VERIFICATION.md) · [Reviewed native captures](../design/implementation/m6b-runtime/README.md)

## Executed M6C Manual Conflict Resolution & `accept_remote` Local Verification (22 December 2026)

On 22 December 2026 (baseline `163bef6`, Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, Docker `29.10.0`, Supabase CLI `3.7.0`), M6C was verified across offline Flutter suites and a disposable local Docker Supabase stack (`npx supabase db reset` applying 5 migrations M5A×2 + M6A + M6B + M6C cleanly, then stopped via `npx supabase stop --no-backup` with `DOCKER_RUNNING=0` prior to final offline checks):

- **PostgreSQL 17 pgTAP suite** (`npx supabase test db`, `supabase/tests/01..06`): **6 files, 395/395 PASS** (`01`: 82, `02`: 47, `03`: 88, `04`: 94, `05`: 33, `06_m6c_conflict_resolution_test.sql`: 51 explicit plan covering idempotent `accept_remote` across all 7 domain roots with zero domain/counter/journal bump, stale-version `conflict` on `accept_remote`, exact replay idempotency, explicit version-matched tombstone restoration on `transactions`/`budgets`/`safe_to_spend_configs` with FK/uniqueness/balance revalidation, non-restorable denial on `wallets`/`categories`/`profiles`/`transfers`, owner isolation, and allowlist enforcement).
- **Real HTTP PostgREST/GoTrue security & concurrency suites**:
  - `supabase/tests/rest_api_security_test.mjs`: **46/46 PASS**.
  - `supabase/tests/m6a_rpc_http_security_test.mjs`: **17/17 PASS**.
  - `supabase/tests/m6b_rpc_http_security_test.mjs`: **7/7 PASS**.
  - `supabase/tests/m6c_rpc_http_security_test.mjs`: **7/7 PASS** (HTTP 403 allowlist denial, `accept_remote` accepted/conflict/replay HTTP checks, tombstone restore & non-restorable denial).
  - `CASHFLOW_TEST_M6B=1 CASHFLOW_TEST_M6C=1 node supabase/tests/m6a_concurrency_test.mjs`: **9/9 PASS** (including M5A→M6A→M6B→M6C scratch DB upgrade and concurrent `accept_remote` vs update race).
- **Flutter M6C offline & full regression gate** (Docker stopped, `DOCKER_RUNNING=0`):
  - `flutter pub get --enforce-lockfile`: exit `0` (`pubspec.yaml` & `pubspec.lock` unchanged).
  - `dart format --output=none --set-exit-if-changed lib test`: exit `0` (`197 files, 0 changed`).
  - `flutter analyze --no-pub`: exit `0` (**0 issues**).
  - `test/features/synchronization/m6c_conflict_engine_test.dart`: **12/12 PASS** (policy fail-closed gating, `accept_remote` wire contract, `keep_local`/`accept_remote` engine & stale-review rejection, in-flight edit protection, second-conflict re-open, tombstone confirmation & non-restorable block, `PullStore` re-open on server drift, distinct-ID budget & `transfer_fee` reconciliation with reference remap & `.pull-conflicts/` cleanup, and owner isolation).
  - `test/features/synchronization/m6c_conflict_resolution_test.dart`: **8/8 PASS** (Sync Center `"Tersinkron"` gate, M6C-disabled read-only honesty, `.pull-conflicts/` panel, `/account/sync/conflicts/:id` invalid/foreign UUID isolation, FigCraft `#2359` comparison with no default selection, tombstone restoration confirmation, distinct-ID reconciliation, and 360dp/390dp × 200% text × light/dark `>= 48dp` targets).
  - Full offline `flutter test --no-pub`: **374 passed, 0 failed, 14 skipped** (`14` live local Supabase tests skipped offline).
- **Live local Docker Supabase Flutter integration suites** (`0` failed, `0` skipped): **14/14 PASS** — `m6c_two_client_conflict_e2e_test.dart` (**1/1 PASS**: two independent file-backed SQLite clients covering concurrent edit `keep_local`, `accept_remote` with verified `0` PG counter/journal increment, `transactions` & `budgets` tombstone restore, distinct-ID `unique` budget collision + `.pull-conflicts/` automatic cleanup, and cross-owner isolation), `m6a_local_push_e2e_integration_test.dart` (**2/2 PASS**), `m5c_local_e2e_integration_test.dart` (**2/2 PASS**), and `supabase_local_auth_integration_test.dart` (**9/9 PASS**).
- **Evidence boundary for this run:** The 22 December disposable local run did not deploy to hosted staging or exercise native Android. [M6C Manual Conflict Resolution & `accept_remote`](M6C_CONFLICT_RESOLUTION.md) · [Subsequent hosted and Android verification](M6C_ANDROID_HOSTED_VERIFICATION.md)

## Executed M6C Android and Hosted Staging Verification (23 December 2026)

- **Hosted `cashflow-staging` deployment (`HOSTED_DEPLOY_PASS`):** Pre-deploy logical backup (`218,387` bytes / `175` TOC entries) was verified and removed cleanly; `20261221000001_m6c_sync_conflict_resolution.sql` was applied cleanly (exact `5` migrations total) with private `cashflow_sync.handle_accept_remote` denied to client roles and live read-only denial probes passing while leaving the 13-op QA fixture untouched (`1` QA owner, `13` receipts, `13` journal rows `seq 1..13`, counter `13`, `12` entities).
- **Native Android API 30 staging QA (`ANDROID_QA_PASS`):** On `CashFlow_M0_API_30` (Android 11 / API 30, debug staging APK built from `c353ce2`, fresh cleared storage `FRESH_EMPTY_DB`), initial replay recovered all `12` entities through `13 / 13` directly onto **Beranda** (`Total saldo Rp3.322.500`, `Tunai QA Rp525.000`, `Bank QA Rp2.797.500`, `Pemasukan Des 2026 Rp2.000.000`, `Pengeluaran Des 2026 Rp177.500`, `Budget Makan QA Rp175.000 / Rp300.000`, Safe-to-Spend `Rp1.487.500` daily limit for `Sisa 2 hari`).
- **`"Tersinkron"` gate, offline, refresh & conflict-route guard:** Sync Center displayed **`"Tersinkron"`** with real `WIB` timestamp (`23/12/2026 08:37 WIB` → `08:39 WIB`), zero leftover M6B placeholder copy, readable light & dark themes, honest offline failure under airplane mode + idempotent refresh returning to `"Tersinkron"`, and fail-closed rejection/interception of external `VIEW` and cold-start `--es route` conflict paths with zero crashes (`0` outbox, `0` conflicts, `0` `.pull-conflicts/` files, `0` unintended hosted mutations).
- **Status:** M6C development sign-off **PASS**. M6D Option A (Foreground Auto-Sync) local verification has since passed (recorded below); optional Android staging smoke check and M7 production release sign-off remain pending.

[M6C Android and hosted verification](M6C_ANDROID_HOSTED_VERIFICATION.md) · [Reviewed native captures](../design/implementation/m6c-runtime/README.md)

## Executed M6D Foreground Auto-Sync Local Verification (23 December 2026)

On 23 December 2026 (baseline `a0590f5`, Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, Docker `29.10.0`, Supabase CLI `3.8.0`), M6D Option A (Foreground Auto-Sync Orchestration; `0` server migrations, `0` new dependencies, Drift schema v1 unchanged) was verified across offline Flutter suites and a disposable local Docker Supabase stack (`npx supabase db reset` applying the existing 5 migrations cleanly, then stopped via `npx supabase stop --no-backup` with `DOCKER_RUNNING=0` prior to final offline checks):

- **Flutter M6D offline & full regression gate** (Docker stopped, `DOCKER_RUNNING=0`):
  - `flutter pub get --enforce-lockfile`: exit `0` (`pubspec.yaml` & `pubspec.lock` unchanged).
  - `dart format --output=none --set-exit-if-changed lib test`: exit `0` (`200 files, 0 changed`).
  - `flutter analyze --no-pub`: exit `0` (**0 issues**).
  - `test/features/synchronization/m6d_auto_sync_test.dart`: **9/9 PASS** (fail-closed `CASHFLOW_M6D_*` gating in `production`/`release`/unflagged/missing M6A–M6C prerequisites, `2s` mutation debounce coalescing & uninitialized guard, `onResume` immediate pending push vs `30s` clean cooldown, `offlineReturningOwner → sessionRefreshPending → authenticated` reconnect trigger, foreground persisted-backoff retry timer & `onAppPaused` cancellation, manual-vs-auto serialization + edit-during-send follow-up, clean halting on `pausedServerUnauthorized`/`pausedAuthRequired`/`pausedProtocolError`/open conflicts, Owner A → Owner B switch & dispose timer teardown, and `SyncCenterScreen` `Mode sinkronisasi` honesty at `360dp × 200% × Light/Dark`).
  - Full offline `flutter test --no-pub`: **383 passed, 0 failed, 15 skipped** (`15` live local Supabase tests skipped offline).
- **Live local Docker Supabase Flutter integration suites** (`0` failed, `0` skipped): **15/15 PASS** — `m6d_auto_sync_e2e_test.dart` (**1/1 PASS**: two independent file-backed SQLite clients verifying coalesced 3-op debounced auto-push, `onResume` auto-pull + `30s` cooldown suppression, conflict halt without silent overwrite + manual M6C resolution convergence, and pause/Owner-B teardown isolation), `m6c_two_client_conflict_e2e_test.dart` (**1/1 PASS**), `m6a_local_push_e2e_integration_test.dart` (**2/2 PASS**), `m5c_local_e2e_integration_test.dart` (**2/2 PASS**), and `supabase_local_auth_integration_test.dart` (**9/9 PASS**).
- **Evidence boundary for this run:** Zero server migrations were added (`supabase/` unchanged), so no hosted `cashflow-staging` migration deployment was required. Subsequent native Android staging smoke verification (24 December 2026) is recorded below. [M6D Foreground Auto-Sync](M6D_AUTO_SYNC.md)

## Executed M6D Android Smoke Verification (24 December 2026)

- **Native Android API 30 staging smoke check (`M6D_SMOKE_PASS`):** On `CashFlow_M0_API_30` (Android 11 / API 30, debug staging APK built from `18540ad`, fresh cleared storage `FRESH_EMPTY_DB`, read-only against `cashflow-staging` 13-op QA fixture), initial replay recovered all `12` entities (`Rp3.322.500`, `cursor=13/13`, `0` outbox/conflicts) and Sync Center displayed **`"Tersinkron"`** with **`Mode sinkronisasi: Otomatis di latar depan`** cleanly in light and dark modes (zero overflow).
- **Offline honesty & foreground resume recovery (`>30s`, no manual tap):** Under airplane mode (`Active default network: none`), tapping `"Perbarui data cloud"` failed honestly (`Sinkronisasi gagal sementara`) without mutating cursor or outbox. After restoring network, backgrounding (`KEYCODE_HOME`), waiting `35s`, and resuming CashFlow without tapping Refresh, M6D automatically recovered back to **`"Tersinkron"`** (`last_pull_at` advanced `09:01:03` → `09:03:30 WIB`, `13/13`, `0` duplicates, `0` outbox, `0` conflicts, `0` unintended hosted mutations). Minor Sync Center footnote copy polish is deferred to M7.
- **Status:** **M6 (M6A–M6D) closed.** Supabase Realtime WebSockets, journal/receipt pruning, OS WorkManager, and **M7** physical-device production release sign-off remain deferred/pending.

[M6D Foreground Auto-Sync](M6D_AUTO_SYNC.md) · [Reviewed smoke captures](../design/implementation/m6d-runtime/README.md)

## Executed M7 Signed R8 Release APK & Physical Android 16 Acceptance (25 December 2026)

- **Offline Flutter & static verification (`69a5a3f`, post-polish):**
  - `dart format --output=none --set-exit-if-changed lib test`: exit `0` (`200 files, 0 changed`).
  - `flutter analyze --no-pub`: exit `0` (**`0` issues**).
  - `flutter test --no-pub --reporter compact`: exit `0` (**`389 passed, 0 failed, 15 skipped`** — including new widget assertions in `test/features/m4_feedback_test.dart` for floating dark SnackBar `#252A3F` / `3s` auto-dismiss, `"Buang perubahan?"` dialog at `390dp/1.0×` and `360dp/2.0×` Light/Dark, and Account `SynchronizationStatusIndicator` status mapping; `15` skipped are live local Docker Supabase integration tests).
- **Signed R8 release APK build & manifest audit (`v1.0.0+1`, `com.restufrmnsyh.cashflow`):**
  - Initial RC APK (`dd078ce`): `69,064,061` bytes (`65.9 MB`), SHA-256 `c2031dae255cd3439a75a535257f272b47d5fb8e6f5156e58387ccae9ab4847f`.
  - Final post-polish RC APK (`69a5a3f`): `69,096,829` bytes (`65.9 MB`), SHA-256 `ee972ede9e98e8a34563b7650b07b4da1df248220f263a98a169236a224e923e`.
  - Validated with `apksigner verify --verbose` (v2 RSA 2048-bit upload keystore cert SHA-256 `efec2a2e5f51c2e48e5c5f405d56c71808b3ffb9cd6e4afe56318eb173f0b329`, non-debug) and `aapt2` (`debuggable=false`, `allowBackup=false`, `usesCleartextTraffic=false`, single `INTERNET` permission, `0` R8 missing-class errors).
- **Physical device acceptance (`iQOO Z10R 5G` / `I2505`, Android 16 / API 36, `1080 × 2392`, read-only vs `cashflow-staging`):**
  - **PASS:** Dark cold-start splash (`#121420`, zero white flash), Android Keystore session persistence across force-stop/relaunch/`adb install -r`, full ledger reconciliation (`Total saldo Rp3.322.500`, `Tunai QA Rp525.000`, `Bank QA Rp2.797.500`, `Pemasukan Rp2.000.000`, `Pengeluaran Rp177.500`, `Budget Makan QA Rp175.000 / Rp300.000 (58,3%)`, `Transfer Rp200.000 / Biaya Rp2.500`, `0` duplicates/outbox/conflicts), zero milestone jargon, offline honest failure + `>30s` foreground resume auto-recovery, `200%` font scale without overflow, Light/Dark live switching, predictive Back, `3/3` post-polish UI checks (`• Tersinkron` pill in Account, elevated `#252A3F` floating SnackBar on read-only refresh, spaced `"Buang perubahan?"` dialog with clean discard and `0` mutations), and `0` logcat R8/runtime errors.
  - **MANUAL / SKIPPED:** Full TalkBack live audio traversal (structural `uiautomator` semantics & `>= 48dp` targets verified; full audio pass tracked in post-RC rollout backlog).
- **Status:** **M7 complete (`v1.0.0+1` staging RC closed).** `CASHFLOW_ENV=production` remains fail-closed pending dedicated production Supabase setup and Play Store `.aab` rollout.

[M7 Release Readiness](M7_RELEASE_READINESS.md) · [CHANGELOG](../CHANGELOG.md) · [Reviewed physical Android captures](../design/implementation/m7-runtime/README.md)
