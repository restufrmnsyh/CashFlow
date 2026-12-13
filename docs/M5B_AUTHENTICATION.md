# M5B — Authentication & Session Management

Status: **implementation complete and locally verified (11 December 2026); M5B Stabilization passed Windows verification. Hosted signup, Gmail OTP delivery, login and password recovery were verified on Android staging. Full authentication sign-off remains open. M5C has not started.**

Baseline commit: `8f1b8c63e4b7d5394a36593e6b51145814b1ce66` (`test: verify hosted Supabase security and financial constraints`).

## 1. Scope and Boundaries

M5B introduces real email/password authentication, 6-digit email OTP verification, fail-closed password recovery, encrypted session persistence, permanent Android Application ID migration, and deterministic owner-scoped local database isolation without enabling cloud financial synchronization (M6) or production onboarding (M5C).

Explicitly preserved boundaries:

- **Drift schema v1 unchanged**: all 13 tables, 3 derived views, `app_database.g.dart`, and `drift_schema_v1.json` untouched.
- **PostgreSQL migrations & RLS unchanged**: both M5A migrations, forced RLS policies, and least-privilege grants untouched.
- **Frozen FigCraft design unchanged**: `design/CashFlow.figcraft` SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`.
- **M3 & M4 Stabilization protections preserved**: `NegativeBalanceConsent`, shared `AppDatabase.close()` completion, `CashFlowFeedbackHost`, stable activity search, and Safe-to-Spend wallet picker intact.
- **Google Sign-In deferred**: no nonfunctional Google CTA is rendered in Welcome, Login, or Register.
- **Honest M5B handoff boundary**: newly authenticated Supabase accounts enter an honest authenticated holding screen (`/onboarding` — `AuthHandoffScreen`) rather than assuming an empty local SQLite database proves an empty cloud account prior to M5C onboarding and M6 initial cloud replay.

## 2. Client Environment Configuration

Implemented in [`mobile/lib/core/config/supabase_config.dart`](../mobile/lib/core/config/supabase_config.dart).

Build-time `--dart-define` parameters:

| Flag | Values / Notes |
|---|---|
| `CASHFLOW_ENV` | `local`, `staging`, or `production` (defaults to `local` in debug, `production` in profile/release) |
| `SUPABASE_URL` | Public Supabase project URL (`http://127.0.0.1:54321` / `10.0.2.2` allowed only for `local`; HTTPS required for `staging` and `production`) |
| `SUPABASE_PUBLISHABLE_KEY` | Public publishable key only (`sb_secret_*` and `service_role` keys are rejected client-side) |

Safety guarantees:

- `production` never falls back to `staging` and explicitly rejects the staging project host `ccbskebmstxblwzcgaua.supabase.co`.
- `release` builds explicitly reject `CASHFLOW_ENV=local`.
- Invalid explicit hosted configuration blocks preview and surfaces a safe Indonesian notice. The initial audit exposed the fallback that M5B Stabilization fixed.
- Debug preview mode (`authDebugPreviewActiveProvider`) is compile-time gated by `kDebugMode` + `AppBuildMode.debug` and automatically turns off whenever real Supabase configuration or an auth adapter override is present. Profile and release builds can never activate debug preview or `DebugOwnerIdentity`.

Example staging launch command (populate `SUPABASE_PUBLISHABLE_KEY` locally without committing secrets):

```bash
flutter run \
  --dart-define=CASHFLOW_ENV=staging \
  --dart-define=SUPABASE_URL=https://ccbskebmstxblwzcgaua.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<public-staging-publishable-key>
```

## 3. Permanent Android Application ID & Callback Security

Migrated provisional `com.example.cashflow` to permanent **`com.restufrmnsyh.cashflow`**:

- [`mobile/android/app/build.gradle.kts`](../mobile/android/app/build.gradle.kts): `namespace = "com.restufrmnsyh.cashflow"`, `applicationId = "com.restufrmnsyh.cashflow"`.
- [`mobile/android/app/src/main/kotlin/com/restufrmnsyh/cashflow/MainActivity.kt`](../mobile/android/app/src/main/kotlin/com/restufrmnsyh/cashflow/MainActivity.kt): moved package and removed old `com/example/cashflow/`.
- [`mobile/android/app/src/main/AndroidManifest.xml`](../mobile/android/app/src/main/AndroidManifest.xml): preserved `android:label="CashFlow"`, added `<uses-permission android:name="android.permission.INTERNET" />`, set `android:allowBackup="false"`, and added exact `<intent-filter>` matching `android:scheme="com.restufrmnsyh.cashflow"` and `android:host="auth-callback"`.
- [`supabase/config.toml`](../supabase/config.toml): updated `site_url` and `additional_redirect_urls` to `com.restufrmnsyh.cashflow://auth-callback`, aligned local `[auth.email]` to 6-digit OTP (`otp_length = 6`), `otp_expiry = 600`, `minimum_password_length = 8`, and added local OTP templates (`supabase/templates/confirm_signup.html`, `supabase/templates/reset_password.html`) using `{{ .Token }}`.

Because custom URI schemes on Android are not an exclusive proof of app ownership, [`AuthCallbackValidator`](../mobile/lib/features/auth/domain/auth_validators.dart) enforces:

1. Exact scheme (`com.restufrmnsyh.cashflow`), exact host (`auth-callback`), and empty/`/` path.
2. Rejection of implicit `#access_token` / `#refresh_token` or query token injection.
3. PKCE `?code=` acceptance only when an explicit in-app PKCE flow context is active.

## 4. Session Persistence Security Audit

Audit of `supabase_flutter 2.18.3` (`local_storage.dart`) confirmed that its default Android adapters (`SharedPreferencesLocalStorage` and `SharedPreferencesGotrueAsyncStorage`) store full session JSON (including `refresh_token`) and PKCE code verifiers in unencrypted plaintext `SharedPreferences` XML.

Remediation:

- Added **`flutter_secure_storage 11.2.0`** (with zero upgrades to any previously locked dependency in `mobile/pubspec.lock`).
- Implemented [`SecureSupabaseLocalStorage`](../mobile/lib/features/auth/data/secure_auth_storage.dart), [`SecureGotrueAsyncStorage`](../mobile/lib/features/auth/data/secure_auth_storage.dart), and [`AuthMetadataStore`](../mobile/lib/features/auth/data/secure_auth_storage.dart) backed by Android Keystore (`RSA/ECB/OAEPWithSHA-256AndMGF1Padding` key wrapping, `AES/GCM/NoPadding` data encryption, `storageNamespace: 'cashflow_auth_secure'`). The adapter sets `resetOnError: false` so initialization and storage failures can reach CashFlow's fail-closed handling.
- `InMemorySecureKeyValueStore` is injected in automated tests for deterministic offline execution.

## 5. Auth Architecture, Fail-Closed Recovery & Owner Isolation

Feature-first layout under `mobile/lib/features/auth/`:

- `domain/`: [`auth_failure.dart`](../mobile/lib/features/auth/domain/auth_failure.dart), [`auth_models.dart`](../mobile/lib/features/auth/domain/auth_models.dart) (all 11 `AuthStatus` states, `RecoveryContext`, `ReturningOwnerRecord`), [`auth_validators.dart`](../mobile/lib/features/auth/domain/auth_validators.dart), [`auth_adapter.dart`](../mobile/lib/features/auth/domain/auth_adapter.dart).
- `data/`: [`secure_auth_storage.dart`](../mobile/lib/features/auth/data/secure_auth_storage.dart), [`supabase_auth_adapter.dart`](../mobile/lib/features/auth/data/supabase_auth_adapter.dart) (`SupabaseAuthAdapter` + `UnconfiguredAuthAdapter`).
- `application/`: [`auth_controllers.dart`](../mobile/lib/features/auth/application/auth_controllers.dart) (`AuthController` with sequential async operation queue).
- `presentation/`: [`splash_boot_screen.dart`](../mobile/lib/features/auth/presentation/splash_boot_screen.dart) (`#1252`/`#4626`), [`welcome_screen.dart`](../mobile/lib/features/auth/presentation/welcome_screen.dart) (`#1254`), [`login_screen.dart`](../mobile/lib/features/auth/presentation/login_screen.dart) (`#1262`), [`register_screen.dart`](../mobile/lib/features/auth/presentation/register_screen.dart) (`#1270`), [`verify_email_screen.dart`](../mobile/lib/features/auth/presentation/verify_email_screen.dart) (`#1278`/`#1350`), [`forgot_password_screen.dart`](../mobile/lib/features/auth/presentation/forgot_password_screen.dart) (`#1286`/`#1358`), [`reset_password_screen.dart`](../mobile/lib/features/auth/presentation/reset_password_screen.dart) (`#1294`/`#1366`), [`auth_handoff_screen.dart`](../mobile/lib/features/auth/presentation/auth_handoff_screen.dart) (`/onboarding`), [`auth_shared_widgets.dart`](../mobile/lib/features/auth/presentation/auth_shared_widgets.dart) (including `#2392` logout confirmation sheet).

Key security invariants:

- **Fail-closed password recovery**: `RecoveryContext` is persisted in encrypted storage before and after `verifyOTP(type: OtpType.recovery)`. Across app restarts, process death, `tokenRefreshed`, or `signedIn` events, the app stays strictly locked on `/auth/reset` with `activeOwnerIdentityProvider == null` and zero local DB access until `updatePassword` succeeds and the recovery session is terminated (or recovery is explicitly cancelled).
- **Deterministic owner-DB teardown**: [`ActiveDatabaseTracker`](../mobile/lib/core/database/database_providers.dart) lets `AuthController` clear `activeOwnerIdentityProvider` first, yield for Riverpod dependent detachment, and await the shared `AppDatabase.close()` completion Future without circular provider dependencies. Logout never deletes the owner's SQLite file (`owner_<uuid>.sqlite`) or durable `sync_outbox`.
- **Offline returning owner vs revocation**: network failures during restore/refresh transition initialized returning owners to `AuthStatus.offlineReturningOwner` without deleting local data; server revocation transitions to `AuthStatus.sessionRevoked`, closes the DB, and prompts re-login while preserving local data.
- **Synchronous router gate**: [`appGateStateProvider`](../mobile/lib/app/bootstrap.dart) separates one-time cold-start bootstrap (`coldStartBootstrapProvider`) from subsequent auth state transitions so interactive login/OTP/logout requests never flash `/boot`.

## 6. Verification Evidence & Remaining Pending Gates

Verified on Antigravity Linux x86_64 VM (11 December 2026 — Flutter 3.50.0, Dart 3.14.0, SQLite 3.50.6, Docker local Supabase CLI 3.5.0, PostgreSQL 17.12, GoTrue v2.199.0, Mailpit v1.31.3):

| Verification Category | Scope & Exact Result |
|---|---|
| Fake-adapter M5B unit/widget/isolation/a11y tests (`test/features/auth/`) | **20/20 PASS** (`auth_flows_test.dart`: 6, `auth_session_isolation_test.dart`: 6 including real file-backed SQLite Owner A/B isolation, `auth_responsive_a11y_test.dart`: 8 matrix cases across 360/390 × 1x/2x × light/dark + keyboard + 48px targets) |
| **Real local Supabase GoTrue + Mailpit integration** (`supabase_local_auth_integration_test.dart`) | **1/1 PASS** against real Docker PostgreSQL 17 + GoTrue + Mailpit: signup -> unconfirmed rejection -> Mailpit 6-digit OTP -> wrong OTP rejection -> resend -> verify -> reused OTP rejection -> refresh -> cold-start encrypted restore -> logout -> login -> recovery Mailpit 6-digit OTP -> fail-closed restart guard -> password reset -> old password rejected -> new password login -> Owner A/B distinct GoTrue UUID file-backed SQLite isolation |
| Full offline Flutter regression suite (`flutter test --no-pub`) | **250 passed, 1 skipped** (230 M1–M4S baseline + 20 M5B fake-adapter/file-backed tests passed; 1 live Docker Supabase integration test explicitly skipped when local Docker env vars are unset) |
| Formatting & static analysis | `dart format --output=none --set-exit-if-changed lib test` exit 0; `flutter analyze --no-pub` **0 issues** |
| **Hosted `cashflow-staging` SMTP & real auth** | **PENDING** — not executed in M5B (requires the local public staging key, explicit signup approval and real inbox/SMTP verification) |
| **Native Android APK build, device runtime, deep-link intent, TalkBack & predictive Back** | **DEFERRED** — no Android emulator or NDK/build-tools 36.0.0 in this Linux VM; verify on local Android workstation with permanent ID `com.restufrmnsyh.cashflow` |

## 7. Initial Post-M5B Windows and Android quality gate

**Incomplete on 11 December 2026.** Windows reproduced 250 passed, 1 Docker test skipped, 31 focused tests passed, zero analysis issues, and 3/3 M4 file-backed E2E runs with cleanup. The dedicated configuration contract returned 5 passed and 6 failed. Explicit hosted debug configuration failures can select preview, and the key resolver accepts a synthetic privileged-role JWT fixture and unsupported key syntax. The recovery metadata and session deletion paths were flagged for fault testing. At that initial checkpoint, the QA emulator booted and staging build and hosted verification were still pending. [Findings and local setup](M5B_ANDROID_VERIFICATION.md)

## 8. M5B Stabilization

Explicit local debug opt-in, public-key allowlisting, durable recovery and logout barriers, and checked credential deletion are verified by the Windows suite. A restored session requires a matching lifecycle record. Existing unclassified sessions require sign-in again without deleting their local ledger. Re-run local GoTrue and Mailpit after the persistence changes. [Implementation and verification](M5B_STABILIZATION.md)

### Hosted QA after stabilization

User-assisted staging QA covered hosted registration, signup and recovery OTP mail delivery to Gmail, invalid-password rejection, authenticated handoff, password reset, old-password rejection and successful login with the replacement password. Android secure storage checks confirmed durable local presence and removal of the credential slots, without collecting credential values. See the Android report for the offline logout timeout, notification outcome, callback test and remaining sign-off conditions. [Hosted Android results](M5B_ANDROID_VERIFICATION.md#hosted-qa-dengan-akun-terverifikasi)

## 9. Final M5B Local Integration Verification (13 December 2026)

At checkpoint `b0422837337571c097a174b0d69e37938d11ba12`, the real local GoTrue `v2.199.0` + Mailpit `v1.31.3` + PostgreSQL `17.12.0.006` integration suite (`mobile/test/features/auth/supabase_local_auth_integration_test.dart`) was re-executed and expanded to **6/6 passing real integration tests** (**60/60** live in `test/features/auth/`; **284 passed, 6 skipped** offline; `0` static analysis issues; `mobile/lib/` untouched).

Verified locally against real GoTrue + Mailpit:

- Full signup/OTP/resend/verify/reused-OTP/login/recovery/reset/Owner-A-B SQLite isolation lifecycle.
- Controlled refresh-token rotation persistence and latest-session cold-start restore, including expired-JWT cold-start refresh via production `SupabaseAuthAdapter.initializeAppClient` (`autoRefreshToken: true`, `persistSession: false`).
- Independent remote refresh-token revocation on GoTrue (HTTP `400` on replay and `401`/`403` on `/auth/v1/user`), explicitly distinguished from stateless PostgREST JWT `exp` validity (`200`).
- Concurrent refresh + logout serialization, stale post-logout event rejection, and real offline logout cleanup (`remoteLogoutIncomplete: true`, unrevoked remote token honesty, SQLite ledger + outbox preservation).
- Recovery metadata persistence, pending/verified controller restart guards, post-OTP recovery cancellation with remote session revocation, and local Mailpit delivery of `[auth.email.notification.password_changed]` (`Kata sandi CashFlow telah diubah`).

Hosted Gmail delivery of `password_changed`, Gmail sender display name, hosted wrong signup OTP rejection, hosted/native controlled refresh & revocation, Android offline logout completion, and native interruption between OTP verification and password update remain distinct pending items. [Final M5B verification record](M5B_FINAL_VERIFICATION.md)

## 10. M5B Final Hardening (`M5B-FIN-01..03`, 13 December 2026)

At checkpoint `c118baa3847c97707e5e0b823d64ca3264491fd0`, all three findings from Final M5B Integration Verification were resolved in `mobile/lib/features/auth/`:

- **`M5B-FIN-01`**: Monotonic `_sessionGeneration` + `identical(_client.auth.currentSession, session)` + `AuthRefreshStale` prevent delayed refresh HTTP 200 or 400 responses from resurrecting persistence or modifying a newly signed-in owner's session.
- **`M5B-FIN-02`**: Promoted already-locked `http 1.6.0` (zero version changes) to inject `_BoundedLogoutHttpClient` with a 5-second transport-level socket abort (`rawClient.close(force: true)`) on `POST .../auth/v1/logout`.
- **`M5B-FIN-03`**: Unified revocation cleanup via `_terminateRevokedSession(...)` engaging `AuthTerminationBarrier` + `StoredSessionTermination`, and restricted `offlineReturningOwner` fallback strictly to `NetworkAuthFailure`.

Verified locally with **9/9** real GoTrue/Mailpit tests, **70/70** live auth tests, **291 passed / 9 skipped** offline full regression, and **0** analysis issues. Targeted Android reverification on Codex is required for the updated auth source before full production sign-off. [M5B Final Hardening](M5B_FINAL_HARDENING.md)

## 11. Targeted Android reverification

On API 30, an update to checkpoint `673f176` preserved and restored the existing session. With airplane mode on and no default network, logout returned to Welcome, Login showed the server revocation warning, and read-only checks showed the session, lifecycle and termination barrier cleared. An offline cold restart stayed signed out.

After network recovery, the QA user signed in and the verified-account handoff returned after background/resume and force-stop. The session and lifecycle were present in secure storage after login and after both online cold starts. The PKCE and termination barrier markers remained absent. The M5B development gate passed. The remaining hosted observations and physical-device checks are tracked in the release gate. [Android results and evidence](M5B_FINAL_ANDROID_VERIFICATION.md)
