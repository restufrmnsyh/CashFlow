# M5B Final Integration Verification

- **Date:** 13 December 2026
- **Baseline commit:** `b0422837337571c097a174b0d69e37938d11ba12` (`fix(auth): harden session security and verify hosted authentication`)
- **Scope:** Re-verification of real local Supabase GoTrue + Mailpit integration, targeted adapter-managed session persistence & security invariants, remote refresh-token revocation, offline logout cleanup, recovery lifecycle integrity, and local `password_changed` security notification behavior after the M5B Stabilization changes (`mobile/lib/` untouched).

## 1. Environment & Preservation

| Component | Observed Version / State |
|---|---|
| Host environment | Linux x86_64 VM (no Android emulator/NDK) |
| Flutter / Dart | Flutter `3.50.0` (stable) / Dart `3.14.0` |
| Docker / Supabase CLI | Docker `29.10.0` / Supabase CLI `3.6.0` |
| Disposable local stack (`127.0.0.1`) | `postgres:17.12.0.006`, `gotrue:v2.199.0`, `mailpit:v1.31.3`, `postgrest:v16.7`, `kong:2.8.1` |
| Target verification | Strictly `http://127.0.0.1:54321` & `http://127.0.0.1:54324`; zero hosted staging/production accounts touched |
| Local GoTrue config verified | `GOTRUE_EXTERNAL_EMAIL_ENABLED=true`, `GOTRUE_MAILER_AUTOCONFIRM=false`, `GOTRUE_MAILER_OTP_LENGTH=6`, `GOTRUE_MAILER_OTP_EXP=600`, `GOTRUE_PASSWORD_MIN_LENGTH=8`, `GOTRUE_SECURITY_REFRESH_TOKEN_ROTATION_ENABLED=true`, `GOTRUE_SECURITY_REFRESH_TOKEN_REUSE_INTERVAL=10`, `GOTRUE_SITE_URL=com.restufrmnsyh.cashflow://auth-callback`, custom templates `confirm_signup.html` / `reset_password.html`, and `[auth.email.notification.password_changed]` enabled locally |

Preserved immutable artifacts (SHA-256 identical before and after verification):

- `design/CashFlow.figcraft`: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`
- `mobile/pubspec.lock`: `a1e13ce1083c11ff8ce648a2c83615ad34689b63c05cc3180cff74cc061cb40a`
- `mobile/drift_schemas/drift_schema_v1.json`: `c190788be8b0204d23a862c7abe2863b459e0810664bc96ddcab6430e8858d97`
- `mobile/lib/core/database/app_database.g.dart`: `8691bf8d06ac28ef330c0d6a6b629a3b8b3be3c9f615a9d8315ea5426c5d6b92`
- `supabase/migrations/20261208000001_m5a_cloud_schema.sql`: `fc44fcd9958d56bfb749c8cff7a743df71a1f4a5620b0a95e14c50dfb4e8d203`
- `supabase/migrations/20261208000002_m5a_rls_and_grants.sql`: `7b063afc17b53420c59280ce78f04e98a953ea3fe7c010e634af0b9216d43b2f`
- `mobile/lib/`: **0 files modified** (exact parity with the Android staging APK verified at `b042283`).

## 2. Automated Test Execution Summary

| Command / Suite | Actual Result |
|---|---|
| Baseline pre-edit `flutter pub get --enforce-lockfile` | Exit 0 (lockfile unchanged) |
| Baseline pre-edit `dart format --output=none --set-exit-if-changed lib test` | Exit 0 (164 files, 0 changed) |
| Baseline pre-edit `flutter analyze --no-pub` | Exit 0, **0 issues** |
| Baseline pre-edit `flutter test --no-pub` (offline) | Exit 0, **284 passed, 1 skipped** |
| Pre-expansion real GoTrue + Mailpit run (`supabase_local_auth_integration_test.dart`) | Exit 0, **1/1 passed** |
| Expanded real GoTrue + Mailpit suite (`supabase_local_auth_integration_test.dart`) | Exit 0, **6/6 passed** against live Docker GoTrue + Mailpit |
| Live auth directory (`flutter test --no-pub test/features/auth/` with Docker stack) | Exit 0, **60/60 passed** (54 offline/fault/QA/a11y + 6 real GoTrue/Mailpit) |
| Final post-edit `dart format --output=none --set-exit-if-changed lib test` | Exit 0 (164 files, 0 changed) |
| Final post-edit `flutter analyze --no-pub` | Exit 0, **0 issues** |
| Final post-edit `flutter test --no-pub` (offline, stack stopped) | Exit 0, **284 passed, 6 skipped** (all 6 live Docker GoTrue tests skip explicitly when local env vars are absent) |

## 3. Real GoTrue + Mailpit Lifecycle & Session Security Matrix

Executed in [`mobile/test/features/auth/supabase_local_auth_integration_test.dart`](../mobile/test/features/auth/supabase_local_auth_integration_test.dart) against real local `SupabaseAuthAdapter` (both `SupabaseAuthAdapter.isolated` and production `SupabaseAuthAdapter.initializeAppClient`), real `AuthController`, real `SecureSupabaseLocalStorage` / `AuthMetadataStore` / `AuthTerminationBarrier`, real file-backed SQLite (`OwnerDatabaseManager`), real local GoTrue `v2.199.0`, and real Mailpit `v1.31.3`.

*Scenario-count reconciliation:* The 18 numbered rows below cover all **17 core authentication lifecycle scenarios** (signup, unconfirmed login rejection, Mailpit OTP delivery, incorrect OTP rejection, resend OTP, correct OTP verification, reused OTP rejection, password login, controlled token refresh, persisted session restoration, logout, recovery OTP, recovery restart guard, password reset, old password rejection, new password acceptance, and Owner A/B SQLite isolation) **plus** the targeted session-security extensions (independent remote revocation vs stateless JWT, concurrent refresh/logout, stale post-logout events, real offline logout, and recovery pending/verified cancellation) consolidated into 18 verification rows:

| # | Scenario | Actual Observed Result |
|---|---|---|
| 1 | Signup (`enable_confirmations = true`) | **PASS** — `requiresEmailVerification: true`, `session: null` |
| 2 | Unconfirmed password login | **PASS** — rejected with `EmailNotConfirmedFailure` |
| 3 | Mailpit 6-digit signup OTP (`confirm_signup.html`) | **PASS** — delivered with subject `Kode verifikasi CashFlow` and 6-digit token |
| 4 | Wrong 6-digit signup OTP | **PASS** — rejected with `InvalidOrExpiredOtpFailure` |
| 5 | Resend signup OTP | **PASS** — delivered fresh 6-digit OTP after local `max_frequency` window |
| 6 | Correct signup OTP verification | **PASS** — verified owner UUID, `emailConfirmed: true`, persisted session JSON |
| 7 | Reused signup OTP | **PASS** — rejected with `InvalidOrExpiredOtpFailure` |
| 8 | Password login | **PASS** — authenticates verified owner UUID and persists `StoredNormalSession` |
| 9 | Controlled token refresh & persistence update | **PASS** — GoTrue rotates refresh token (`rt2 != rt1`, `rt3 != rt2`) and adapter persists updated JSON in encrypted storage |
| 10 | Cold-start restore (latest session + expired JWT via `initializeAppClient`) | **PASS** — fresh `AuthController.bootstrap()` restores `AuthStatus.authenticated` using latest `rt2`, and expired-JWT (`exp` in past) cold start via `initializeAppClient` (`autoRefreshToken: true`, `persistSession: false`) calls real GoTrue `/token?grant_type=refresh_token` and persists `rt4 != rt3` |
| 11 | Online logout & independent remote revocation | **PASS** — clears session JSON, PKCE, lifecycle, barrier; closes SQLite; direct `POST /auth/v1/token?grant_type=refresh_token` with prior refresh token rejected with HTTP `400`; `GET /auth/v1/user` rejected with `401`/`403`; `GET /rest/v1/wallets` with unexpired JWT still returns `200` (stateless JWT distinction verified empirically); SQLite wallet & pending outbox (`1`) preserved on re-login |
| 12 | Concurrent refresh & logout (`AuthController` + direct adapter race) | **PASS** — `AuthController` serializes `refreshSession()` and `signOut()`, closes SQLite, clears storage/lifecycle/barrier, and cold start stays `unauthenticated`; even under a direct adapter-level delayed-200 race after `signOut()`, encrypted storage stays `null` and `restoreSession()` returns `AuthRestoreNone` (see `M5B-FIN-01` below) |
| 13 | Stale post-logout `tokenRefreshed` / `signedIn` events | **PASS** — `AuthController` ignores stale events, keeps `status == unauthenticated`, `activeOwner == null`, `ownerDatabase == null`, and empty secure storage |
| 14 | Real offline logout (closed localhost proxy -> `SocketException`) | **PASS** — `localAccessBlocked: true`, `localCleared: true`, `remoteRevoked: false`, `remoteFailure: NetworkAuthFailure`, `remoteLogoutIncomplete: true`, SQLite closed, storage/lifecycle/barrier cleared, old refresh token confirmed still valid on GoTrue (`200`), and SQLite wallet + outbox (`1`) preserved on re-login |
| 15 | Recovery metadata persistence & pending restart guard | **PASS** — `StoredRecoverySession(verified: false)` persisted; controller restart restores `AuthStatus.passwordRecoveryPending` with `activeOwner == null` and `ownerDatabase == null` |
| 16 | Recovery cancellation (pending & post-OTP verified) | **PASS** — pending cancel clears metadata/barrier; post-OTP verified cancel clears session/lifecycle/barrier, revokes the GoTrue recovery refresh token (HTTP `400` on replay), and leaves old password unchanged |
| 17 | Verified recovery restart guard & password reset termination | **PASS** — controller restart locks in `AuthStatus.passwordRecoveryVerified` with `activeOwner == null` and `ownerDatabase == null`; `submitPasswordReset` updates password on GoTrue, terminates session (`unauthenticated`, `hasJustResetPassword: true`), clears storage/lifecycle/barrier, rejects old password (`InvalidCredentialsFailure`), accepts new password, and preserves SQLite ledger + outbox (`1`) |
| 18 | Owner A / Owner B real GoTrue UUID SQLite isolation | **PASS** — distinct GoTrue UUIDs bind separate `owner_<uuid>.sqlite` files; Owner B sees `0` wallets; reopening Owner A restores Owner A's wallet intact |

## 4. Security Notification Investigation (`password_changed`)

- Added `[auth.email.notification.password_changed]` (`enabled = true`, `subject = "Kata sandi CashFlow telah diubah"`) to local [`supabase/config.toml`](../supabase/config.toml) (local disposable configuration only; hosted `cashflow-staging` settings were not modified).
- Confirmed via `docker inspect supabase_auth_cashflow` that Supabase CLI `3.6.0` injects `GOTRUE_MAILER_NOTIFICATIONS_PASSWORD_CHANGED_ENABLED=true` and `GOTRUE_MAILER_SUBJECTS_PASSWORD_CHANGED_NOTIFICATION=Kata sandi CashFlow telah diubah` into GoTrue `v2.199.0`.
- **Local Mailpit result (PASS):** During both Tests 1 and 6, CashFlow's exact password recovery flow (`verifyOTP(type: OtpType.recovery)` -> `updateUser(UserAttributes(password: newPassword))`) triggered GoTrue `v2.199.0` to deliver an email to Mailpit with subject **`Kata sandi CashFlow telah diubah`**.
- **Hosted Gmail distinction (STILL UNVERIFIED):** This proves the Flutter client and GoTrue `v2.199.0` support `password_changed` notifications during recovery reset, but does **not** prove hosted Gmail delivery on `cashflow-staging` (where the notification was not observed during the previous Android QA run). Hosted Auth mailer logs, dashboard toggle persistence, Gmail spam/promotions filtering, and custom SMTP rate limits must still be checked directly on `cashflow-staging`.

## 5. Non-Blocking Security & Operational Findings (Historical — Resolved in Final Hardening)

No critical or high-severity security defect (no credential resurrection on disk, no recovery bypass, no cross-owner leakage, no ledger/outbox loss) was observed in the CashFlow app flow. Three concrete low-severity / operational findings were recorded at checkpoint `c118baa` and subsequently resolved in [M5B Final Hardening](M5B_FINAL_HARDENING.md):

1. **`M5B-FIN-01` (Low — Direct `SupabaseAuthAdapter.refreshSession()` delayed-200 return contract):**
   - **Reproduction:** Using `_LocalGoTrueProxy.pauseNextRefreshResponse()`, call `adapter.refreshSession()` and hold the upstream `200 OK` HTTP response while `adapter.signOut()` completes, then release the response.
   - **Observed:** `gotrue 2.27.3` skips `_saveSession` because `_sessionVersion` changed (`_client.auth.currentSession == null`), so `_enqueueSessionWrite` refuses to write to `SecureSupabaseLocalStorage` (**storage stays `null`**, `hasStoredSession() == false`, `restoreSession() == AuthRestoreNone`). However, because `gotrue._doRefresh` still returns the parsed `AuthResponse` payload and `SupabaseAuthAdapter.refreshSession()` does not check `identical(_client.auth.currentSession, session)`, a direct adapter caller receives `AuthRefreshSucceeded` and `_persistRefreshes` is flipped back to `true`.
   - **Why non-blocking in CashFlow:** `AuthController` serializes `refreshSession()` and `signOut()` through `_operationQueue`, GoTrue's background auto-refresh bypasses `SupabaseAuthAdapter.refreshSession()` and drops events on `_sessionVersion` mismatch, and `_enqueueSessionWrite` blocks disk writes whenever `_client.auth.currentSession != session`.
   - **Resolution:** Fixed in [M5B Final Hardening](M5B_FINAL_HARDENING.md) via monotonic `_sessionGeneration` + `identical(_client.auth.currentSession, session)` + `AuthRefreshStale`.

2. **`M5B-FIN-02` (Operational / UX — Unbounded HTTP wait during `SupabaseAuthAdapter.signOut()` on blackholed mobile networks):**
   - **Analysis:** `SupabaseAuthAdapter.signOut()` awaits `gotrue`'s `_client.auth.signOut(scope: scope)` (which posts `/auth/v1/logout` with no client-side HTTP timeout) before calling `_clearLocalSessionSafe()`. On immediate socket refusal (`SocketException`, Test 5), local cleanup completes immediately with `remoteLogoutIncomplete: true`. On silent packet drop (Android airplane mode / radio transition), the call can wait until OS TCP timeout, explaining the timeout observed during Android hosted QA.
   - **Safety property preserved:** `AuthController._terminateSession()` already blocks UI routes, closes SQLite, activates `AuthTerminationBarrier`, and writes `StoredSessionTermination` *before* calling `adapter.signOut()`, so force-stopping during a stalled offline logout still fails closed on relaunch.
   - **Resolution:** Fixed in [M5B Final Hardening](M5B_FINAL_HARDENING.md) via `_BoundedLogoutHttpClient` with 5-second transport-level `rawClient.close(force: true)` socket cancellation.

3. **`M5B-FIN-03` (Low — `AuthController.refreshSession()` revocation path consistency):**
   - **Analysis:** On `AuthRefreshRevoked` (`auth_controllers.dart:760-769`), `AuthController.refreshSession()` closes the active owner DB and emits `AuthStatus.sessionRevoked` without routing through `_terminateSession(...)` (unlike `bootstrap()` and `_handleAdapterEvent()`). `SupabaseAuthAdapter.refreshSession()` already clears session/PKCE locally and the next `bootstrap()` clears `StoredNormalSession` on `AuthRestoreNone`, so fail-closed safety holds in normal flows; routing through `_terminateSession` would also engage `AuthTerminationBarrier` if secure-storage deletion ever failed mid-revocation.
   - **Resolution:** Fixed in [M5B Final Hardening](M5B_FINAL_HARDENING.md) via unified `_terminateRevokedSession(...)` and strict `NetworkAuthFailure` classification.

## 6. Explicit Evidence Boundary (Local Real SDK vs Hosted vs Native Android)

Local real GoTrue/Mailpit verification does **not** substitute for native Android hardware or hosted `cashflow-staging` evidence:

| Verification Item | Local Real GoTrue + Mailpit (13 Dec 2026) | Hosted `cashflow-staging` / Native Android API 30 |
|---|---|---|
| Controlled token refresh & persistence rotation | **VERIFIED** (Tests 1 & 2, incl. expired-JWT `initializeAppClient`) | **PENDING** (not yet observed on live hosted Android session) |
| Remote refresh-token revocation (vs stateless JWT `exp`) | **VERIFIED** (Tests 3 & 6c) | **PENDING** (independent server-side check not run on hosted QA account) |
| Offline logout & local credential cleanup | **VERIFIED** (Test 5 via closed localhost proxy & Test 8 via blackholed logout) | **PENDING** (requires targeted Android reverification after `M5B-FIN-02` fix) |
| Recovery restart guard (pending & post-OTP verified) | **VERIFIED** (Tests 1 & 6 on real `AuthController` + GoTrue) | **PENDING (native post-OTP restart)** — UI combines OTP verify + password update in one submit; Android tested pending-recovery callback only |
| Local `password_changed` security notification | **VERIFIED** in Mailpit (`Kata sandi CashFlow telah diubah`) | **PENDING (hosted Gmail)** — not observed in Gmail during Android QA |
| Hosted wrong signup OTP rejection | Verified locally (Test 1) | **PENDING** on hosted `cashflow-staging` |
| Hosted Gmail sender display name (`CashFlow`) | Local Mailpit uses `Admin <admin@email.com>` | **PENDING** confirmation on hosted Gmail headers |
| Physical TalkBack & newer Android predictive Back | Widget a11y/Back tests pass | **DEFERRED** (later physical-device gate) |

## 7. Sign-Off Recommendation & Follow-Up

- **Local backend & Flutter SDK integration gate:** **PASSED** (and subsequently hardened to `9/9` real GoTrue + Mailpit tests, `70/70` live auth tests, and `291 passed / 9 skipped` offline in [M5B Final Hardening](M5B_FINAL_HARDENING.md)).
- **Full M5B production sign-off:** Remains **conditionally open** for targeted Android reverification of the hardened auth source (Codex) plus the remaining hosted Gmail observations listed in Section 6.
- **M5C readiness:** **Ready to start on explicit user approval** once the targeted Android reverification / checkpoint decision is finalized.
