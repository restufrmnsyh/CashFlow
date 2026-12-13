# M5B Final Hardening (`M5B-FIN-01`, `M5B-FIN-02`, `M5B-FIN-03`)

- **Date:** 13 December 2026
- **Baseline commit:** `c118baa3847c97707e5e0b823d64ca3264491fd0` (`test(auth): verify live Supabase session lifecycle and recovery`)
- **Scope:** Resolve the three remaining M5B session-hardening findings (`M5B-FIN-01`, `M5B-FIN-02`, `M5B-FIN-03`) discovered during [Final M5B Integration Verification](M5B_FINAL_VERIFICATION.md), with zero expansion into M5C onboarding, profile management, Google Sign-In, account deletion, or cloud sync.
- **Android reverification status:** Because this pass modifies application source files under `mobile/lib/features/auth/`, **no new Android APK build or device verification was run on this Linux VM**; targeted Android reverification on a local Android workstation (Codex) is required before production sign-off.

## 1. Root Causes & Pre-Fix Reproductions

1. **`M5B-FIN-01` — Late Refresh Response & Cross-Owner Refresh Races**
   - **Root cause:** In `gotrue 2.27.3` (`_doRefresh`), when a concurrent `signOut()` or new `signInWithPassword()` changes `_sessionVersion`, GoTrue correctly skips `_saveSession(session)` (keeping `_currentSession` cleared or bound to the newer owner), **but still returns `AuthResponse(session: staleSession)`** on HTTP 200 or throws an error on HTTP 400. Previously, `SupabaseAuthAdapter.refreshSession()` did not guard with a monotonic session generation or `identical(_client.auth.currentSession, session)`: a delayed 200 after logout re-enabled `_persistRefreshes = true` and returned `AuthRefreshSucceeded`, while a delayed 400 failure after an account switch could invoke `_clearLocalSessionSafe()` against the newer owner's stored session.
   - **Reproduction (RED before fix):** Real local GoTrue + `_LocalGoTrueProxy.pauseNextRefreshResponse()` reproduced `Expected: AuthRefreshRevoked, Actual: AuthRefreshSucceeded` when HTTP 200 arrived after `adapter.signOut()`.

2. **`M5B-FIN-02` — Unbounded Remote Logout Wait on Blackholed Networks**
   - **Root cause:** In `gotrue 2.27.3` (`_signOut`), local `_removeSession()`, PKCE verifier deletion, and `AuthChangeEvent.signedOut` run first, followed by `await admin.signOut(accessToken, scope: scope)` (`POST /auth/v1/logout`). Without a custom `httpClient`, `GotrueFetch` uses an unbounded top-level HTTP request with no transport cancellation. On silent packet drop (blackholed mobile radio/airplane mode), logout waited until OS TCP timeout before `SupabaseAuthAdapter.signOut()` reached `_clearLocalSessionSafe()`, matching the timeout observed during Android hosted QA.
   - **Reproduction (RED before fix):** Observed operationally during Android API 30 hosted QA (`docs/M5B_ANDROID_VERIFICATION.md`) and reproduced deterministically via a blackholed localhost `/auth/v1/logout` endpoint that held the TCP connection open without returning headers.

3. **`M5B-FIN-03` — Revocation Cleanup Barrier & Non-Network Refresh Exception Classification**
   - **Root cause:** `AuthController.refreshSession()` handled `AuthRefreshRevoked` by calling `_teardownActiveOwnerDatabase()` and emitting `AuthStatus.sessionRevoked` directly instead of routing through `_terminateSession(...)`. Consequently, `AuthTerminationBarrier` and `StoredSessionTermination` were not engaged if secure-storage deletion failed during explicit refresh revocation. In addition, the `catch` block of `AuthController.refreshSession()` mapped *all* thrown exceptions—including `AuthStorageFailure`—to `AuthStatus.offlineReturningOwner`.
   - **Reproduction (RED before fix):** Added 4 focused tests in `m5b_session_integrity_test.dart` before patching `auth_controllers.dart`; 3 failed immediately (`signOutCalls: 0` on explicit refresh revocation; `SessionRevokedFailure` returned instead of `CredentialCleanupFailure` with no durable barrier on deletion failure; `AuthStorageFailure` misclassified as `AuthStatus.offlineReturningOwner`).

## 2. Technical Solutions

### 2.1 `M5B-FIN-01` — Monotonic Session Generation Policy & `AuthRefreshStale`
- Added sealed subtype `AuthRefreshStale` to `AuthRefreshResult` in [`mobile/lib/features/auth/domain/auth_adapter.dart`](../mobile/lib/features/auth/domain/auth_adapter.dart).
- Added monotonic `int _sessionGeneration` inside [`SupabaseAuthAdapter`](../mobile/lib/features/auth/data/supabase_auth_adapter.dart):
  - Incremented at the start of every session lifecycle transition (`signOut`, `signInWithPassword`, `signUp`, `verifySignUpOtp`, `verifyRecoveryOtp`, `handleCallbackUri`, `dispose`).
  - `refreshSession()` captures `expectedGeneration` before calling GoTrue and verifies **both** `expectedGeneration == _sessionGeneration` **and** `identical(_client.auth.currentSession, session)` before persisting or returning `AuthRefreshSucceeded`.
  - Any response or error (`400`, `401`, network failure, `null` session) whose `expectedGeneration != _sessionGeneration` immediately returns `const AuthRefreshStale()` without calling `_persistSessionSafe()`, without re-enabling `_persistRefreshes`, and without calling `_clearLocalSessionSafe()` against a newer owner's session.
  - `_enqueueSessionWrite()`, `_clearLocalSessionSafe()`, `restoreSession()`, and the `onAuthStateChange` `tokenRefreshed` listener all carry `expectedGeneration` and `identical(_client.auth.currentSession, session)` checks so queued async writes or cleanups can never cross session generations.
  - `AuthController.refreshSession()` handles `case AuthRefreshStale()` without revoking or disturbing any newer active owner, and if `state.status` is still `AuthStatus.sessionRefreshPending` for the same owner, restores the prior non-pending status (`authenticated` or `offlineReturningOwner`) so the controller never remains permanently stuck in `sessionRefreshPending`.

### 2.2 `M5B-FIN-02` — Transport-Level Bounded Logout Cancellation (5s Default)
- Promoted already-locked `http: ^1.6.0` from `transitive` to `direct main` in [`mobile/pubspec.yaml`](../mobile/pubspec.yaml) and [`mobile/pubspec.lock`](../mobile/pubspec.lock) with **zero package version changes** (exact version `1.6.0` preserved, matching M1A `shared_preferences` and M2A `path`/`path_provider`/`sqlite3` precedent).
- Implemented `_BoundedLogoutHttpClient extends http.BaseClient` in [`mobile/lib/features/auth/data/supabase_auth_adapter.dart`](../mobile/lib/features/auth/data/supabase_auth_adapter.dart), injected into both `Supabase.initialize(..., httpClient: httpClient)` and `SupabaseClient(..., httpClient: httpClient)` with `SupabaseAuthAdapter.defaultLogoutTimeout = Duration(seconds: 5)` (configurable for deterministic automated tests).
- **Why 5 seconds & real transport cancellation (not `Future.timeout`):**
  - Dart's `Future.timeout` leaves the underlying HTTP request and OS socket alive.
  - For `POST .../auth/v1/logout`, `_BoundedLogoutHttpClient` allocates an isolated ephemeral `dart:io.HttpClient` (`connectionTimeout = logoutTimeout`) paired with a hard `Timer(logoutTimeout)` that calls **`rawClient.close(force: true)`** across the entire HTTP logout lifecycle (connect, request send, response headers, and `response.stream.toBytes()` response body reading).
  - Forcibly closing the ephemeral `HttpClient` physically aborts the underlying TCP socket (whether stalled during connect, waiting for headers, or stalled mid-body), immediately throwing into `GotrueFetch._handleRequest` -> `AuthRetryableFetchException` -> `NetworkAuthFailure` without disturbing the shared `_delegate` `IOClient` used for all other requests or any subsequent Owner B login.
  - Because `gotrue 2.27.3` already completed `_removeSession()`, PKCE deletion, and `signedOut` notification before posting `/auth/v1/logout`, `SupabaseAuthAdapter.signOut()` immediately runs `_clearLocalSessionSafe(expectedGeneration: signOutGeneration)` and returns accurate independent flags (`localAccessBlocked: true`, `localCleared`, `remoteRevoked: false`, `remoteFailure: NetworkAuthFailure`, `cleanupFailure`, `remoteLogoutIncomplete: true`).
  - Late server writes after timeout hit the closed TCP socket and cannot mutate state or affect a new owner session.
  - The 5-second default bounds the **remote logout HTTP transport** (not an exact guarantee of total end-to-end logout duration, which also includes deterministic SQLite close and secure-storage cleanup/verification), balancing slow cellular TLS handshakes against prompt local logout completion on blackholed networks.

### 2.3 `M5B-FIN-03` — Unified Revocation Cleanup Barrier & Exception Classification
- Added private helper `_terminateRevokedSession({required AuthFailure failure, required ReturningOwnerRecord? returningOwner})` inside [`AuthController`](../mobile/lib/features/auth/application/auth_controllers.dart), invoked strictly inside existing `_serialize(...)` boundaries (zero recursive serialization / zero deadlock).
- Routed all three revocation entry points—`AuthController.refreshSession()` (`AuthRefreshRevoked` and non-`NetworkAuthFailure` exceptions), `bootstrap()` (`AuthRestoreRevoked`), and `_handleAdapterEvent()` (`AuthAdapterEventKind.sessionRevoked`)—through `_terminateRevokedSession(...)`.
- `_terminateRevokedSession` invokes `_terminateSession(reportRemote: false, notice: failure)`:
  1. Immediately blocks owner access (`activeOwner == null`), activates `AuthTerminationBarrier` (`SharedPreferencesAsync`), and writes `StoredSessionTermination` (`AuthMetadataStore`).
  2. Deterministically closes the active owner SQLite handle (`_teardownActiveOwnerDatabase()`).
  3. Calls `adapter.signOut(global: false)` and verifies local session JSON, PKCE verifier, and lifecycle metadata are cleared before clearing `AuthTerminationBarrier`.
  4. On cleanup failure: keeps `AuthTerminationBarrier` + `StoredSessionTermination` active, emits `AuthStatus.bootstrapFailure` (`CredentialCleanupFailure`), and returns `CredentialCleanupFailure` so restart/retry safely finishes cleanup without calling `restoreSession()`.
  5. On verified cleanup: emits `AuthStatus.sessionRevoked` preserving `returningOwner`, local SQLite ledger, and durable `sync_outbox`.
- Audited `AuthController.refreshSession()` exception handling: **only** `NetworkAuthFailure` preserves `AuthStatus.offlineReturningOwner` for initialized returning owners; `AuthStorageFailure` and other non-network errors now route through `_terminateRevokedSession`.

## 3. Verification Results (13 December 2026)

Disposable local Docker stack: `postgres:17.12.0.006`, `gotrue:v2.199.0`, `mailpit:v1.31.3`, `postgrest:v16.7`, `kong:2.8.1` (Supabase CLI `3.6.0`, strictly `127.0.0.1`, stopped cleanly with `supabase stop --no-backup` afterward).

| Verification Gate | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0 (`http 1.6.0` promoted transitive -> direct; **0 version changes** across entire `pubspec.lock`) |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0 (164 files, 0 pending changes) |
| `flutter analyze --no-pub` | Exit 0, **0 issues** |
| Focused offline integrity & hardening suite (`test/features/auth/m5b_session_integrity_test.dart`) | Exit 0, **21/21 passed** (14 prior + 7 new FIN-01/FIN-02/FIN-03 offline/blackhole/file-backed SQLite tests) |
| Real local GoTrue + Mailpit integration (`test/features/auth/supabase_local_auth_integration_test.dart`) | Exit 0, **9/9 passed** (all 6 prior tests + Test 4 Part C `AuthRefreshStale` + Tests 7, 8, 9 for FIN-01/FIN-02/FIN-03 against real GoTrue + Mailpit + local proxy) |
| Live auth suite (`flutter test --no-pub test/features/auth/` with local Docker stack) | Exit 0, **70/70 passed** (61 offline/unit/widget/fault/QA/a11y + 9 real GoTrue/Mailpit) |
| Full offline Flutter regression (`flutter test --no-pub`, Docker stack stopped) | Exit 0, **291 passed, 0 failed, 9 skipped** (284 baseline + 7 new offline hardening tests passed; 9 live Docker GoTrue tests explicitly skipped offline) |

Preserved immutable artifacts verified unchanged:
- `design/CashFlow.figcraft` SHA-256: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`
- `mobile/drift_schemas/drift_schema_v1.json`: `c190788be8b0204d23a862c7abe2863b459e0810664bc96ddcab6430e8858d97`
- `mobile/lib/core/database/app_database.g.dart`: `8691bf8d06ac28ef330c0d6a6b629a3b8b3be3c9f615a9d8315ea5426c5d6b92`
- `supabase/migrations/20261208000001_m5a_cloud_schema.sql` & `20261208000002_m5a_rls_and_grants.sql`: identical SHA-256

## 4. Remaining Limitations & Targeted Android Reverification

1. **Targeted Android reverification (Codex on local Android workstation):** Required because `mobile/lib/features/auth/` changed after `b042283`:
   - Rebuild staging debug APK (`com.restufrmnsyh.cashflow`) with updated `SupabaseAuthAdapter` and `AuthController`.
   - Re-verify online login and **offline/airplane-mode logout**, including the `remoteLogoutIncomplete` banner and clean Android secure storage slots. The 5-second bound applies to the remote transport. A device without a default network can return a failure sooner.
   - Re-verify returning-owner offline launch vs revoked session handling and cold-start restore on API 30.
2. **Remaining hosted `cashflow-staging` observations:** Hosted Gmail `password_changed` notification delivery, Gmail sender display name (`CashFlow`), hosted wrong signup OTP rejection, and native restart between recovery OTP verification and password update remain open from [M5B Android Verification](M5B_ANDROID_VERIFICATION.md) and [M5B Final Verification](M5B_FINAL_VERIFICATION.md).
3. **Stateless JWT expiry boundary:** Refresh-token revocation immediately invalidates `/auth/v1/token` (`400`) and GoTrue `/auth/v1/user` (`401`/`403`), while unexpired JWTs remain cryptographically valid at stateless PostgREST endpoints until `exp` (verified empirically in Test 3).
4. **Physical TalkBack & newer Android predictive Back:** Remain deferred to the physical-device gate.

The Android API 30 follow-up on `673f176` passed the M5B development gate. The first Welcome frame appeared within 2.429 seconds of confirming offline logout. Credential cleanup was observed within 2.697 seconds, and an offline cold restart stayed signed out. After reconnecting, the QA user signed in and the new session survived background/resume and two online cold starts. ADB reported a launch timeout once, followed by a successful handoff. Hosted remote revocation remained unconfirmed during offline logout. [Targeted Android reverification](M5B_FINAL_ANDROID_VERIFICATION.md)

## 5. File Inventory

- `mobile/pubspec.yaml`, `mobile/pubspec.lock` (classification-only promotion of `http 1.6.0`, zero version changes)
- `mobile/lib/features/auth/domain/auth_adapter.dart` (`AuthRefreshStale`)
- `mobile/lib/features/auth/data/supabase_auth_adapter.dart` (monotonic `_sessionGeneration`, `identical(currentSession, session)`, `_BoundedLogoutHttpClient`)
- `mobile/lib/features/auth/application/auth_controllers.dart` (`AuthRefreshStale`, `_terminateRevokedSession`, non-network exception classification)
- `mobile/test/features/auth/auth_fake_adapter.dart` (`nextRefreshException` test hook)
- `mobile/test/features/auth/m5b_session_integrity_test.dart` (+7 offline FIN-01/FIN-02/FIN-03 regression tests)
- `mobile/test/features/auth/supabase_local_auth_integration_test.dart` (Test 4 Part C strict `AuthRefreshStale` + Tests 7, 8, 9 live GoTrue tests)
- `docs/M5B_FINAL_HARDENING.md`, `docs/M5B_FINAL_VERIFICATION.md`, `docs/M5B_STABILIZATION.md`, `docs/M5B_AUTHENTICATION.md`, `docs/TASKS.md`, `docs/TESTING.md`, `README.md`
