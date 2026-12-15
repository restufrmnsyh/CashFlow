# M5C — Onboarding Ownership, Profile Management & Account Security

**Status:** M5C implementation complete and verified on Antigravity Linux VM (offline regression + real local Docker Supabase GoTrue/PostgreSQL 17/PostgREST/Mailpit E2E + Flutter headless widget captures). Native Android runtime QA and hosted staging QA (`cashflow-staging`) remain pending on local Android workstation / explicit user authorization.
**Date:** 14 December 2026
**Git baseline:** `be4cb2a8076d6b9191511d6500e38db08652cb78` (`test(auth): complete Android verification and close M5B development gate`)
**Scope boundary:** M5C only. Cloud financial synchronization (`M6`) remains disabled; `sync_checkpoints.initialized` is never set to `true` by M5C.

---

## 1. Architecture Summary

M5C connects verified Supabase accounts from M5B to the existing M0–M4 local financial ledger through an explicit ownership/bootstrap gate, atomic multi-root onboarding, live profile management, and provider-supported account security:

- **Ownership & Bootstrap Policy** (`mobile/lib/core/config/onboarding_bootstrap_policy.dart`)
  - Explicit build-time `LocalOnboardingAuthorizationPolicy`:
    - `CASHFLOW_M5C_ALLOW_LOCAL_FIXTURES=true` (local environment only; fail-closed by default)
    - `CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS=<uuid1,uuid2>` (explicit canonical UUID allowlist for isolated staging QA fixtures only)
  - Unconditionally denied in `CashFlowEnvironment.production` or `AppBuildMode.release` regardless of `--dart-define` flags.
- **Owner Bootstrap Controller & Onboarding Feature** (`mobile/lib/features/onboarding/`)
  - `OwnerBootstrapController` (`ownerBootstrapControllerProvider`) separates five independent concepts:
    1. Authentication/session readiness (`AuthController` / `AppAuthState`)
    2. Owner SQLite store readiness (`ownerDatabaseProvider` + `ActiveDatabaseTracker`)
    3. Local onboarding completion (`profiles.onboarding_completed_at != null` and `>= 1` active non-deleted, non-archived wallet)
    4. Cloud bootstrap readiness (`sync_checkpoints(stream='domain').initialized == true` — always `false` in M5C)
    5. Explicit local/staging fixture onboarding authorization (`LocalOnboardingAuthorizationPolicy`)
  - `OnboardingDraftController` (`onboardingDraftProvider`) keeps unsubmitted onboarding drafts in memory with stable command/entity UUIDs and automatically resets whenever `activeOwnerIdentityProvider` changes.
- **Profile Management & Atomic Multi-Root Onboarding** (`mobile/lib/features/settings/`)
  - `DriftProfileRepository.completeInitialOnboarding(...)` writes the first wallet, profile with `onboarding_completed_at`, `entity_sync_state`, `sync_outbox`, and `outbox_dependencies` (`profileOp -> walletOp`) inside a single SQLite transaction.
  - `currentProfileProvider` (`StreamProvider.autoDispose<ProfileRecord?>`) reactively powers `AccountScreen`, `HomeScreen`, and `EditProfileScreen` (`#2368`), replacing hardcoded `'NP'` / `'Pengguna CashFlow'` placeholders with live display names and dynamic initials (`computeDisplayInitials`).
- **Account Security** (`mobile/lib/features/settings/presentation/account_security_screen.dart`, `change_password_screen.dart`)
  - `#2384` (`/account/security`) displays the verified sign-in method (`Email dan kata sandi`) and working `Kata sandi -> Ubah` navigation (`/account/security/password`, `#2376`).
  - Password updates call Supabase Auth `updateUser(UserAttributes(password, currentPassword, nonce))` and on-demand `reauthenticate()` when GoTrue requires a fresh 6-digit reauthentication nonce (`reauthentication_needed`). Never calls `signInWithPassword` to verify current password and never bypasses `secure_password_change`.
- **Same-Owner Re-login Database Invalidation Hardening** (`mobile/lib/core/database/database_providers.dart`)
  - Caught by the real 20-step M5C E2E test: when `ActiveDatabaseTracker.closeActive()` closed Owner A's `AppDatabase` during logout and Owner A immediately signed back in on the same `ProviderContainer` without a widget observing `ownerDatabaseProvider` while signed out, Riverpod's `Owner A == Owner A` equality check on `activeOwnerIdentityProvider` previously skipped rebuilding `ownerDatabaseProvider`.
  - Fixed cleanly by wiring `tracker.attach(database, onClosed: ref.invalidateSelf)` (detached in `ref.onDispose`) so closing an owner's DB deterministically invalidates `ownerDatabaseProvider`.

---

## 2. M5C.1 — Ownership & Bootstrap Guard

### Fail-Closed Decision Flow

For every non-debug, non-recovery active owner session:

1. **Already locally initialized?** (`profiles.onboarding_completed_at != null` and `>= 1` active wallet in the owner's isolated SQLite DB):
   - Enters `OwnerBootstrapStatus.ready` (`BootstrapState.previewReady`) even if offline (`AuthStatus.offlineReturningOwner`).
   - Reconciles `AuthMetadataStore.ReturningOwnerRecord` if metadata was missing after SQLite commit.
   - Preserves `cloudBootstrapComplete = false` (`sync_checkpoints.initialized` is never mutated).
2. **Not locally initialized:**
   - **Offline returning owner without local store** -> `bootstrapBlocked` (`BootstrapBlockReason.offlineUnreadyStore`).
   - **Production environment or release build** -> `bootstrapBlocked` (`BootstrapBlockReason.cloudBootstrapRequired`); remote probe is not even executed as an onboarding bypass.
   - **Staging without explicit owner UUID allowlist / local without explicit fixture opt-in** -> `bootstrapBlocked` (`BootstrapBlockReason.stagingAccountNotAuthorized` or `BootstrapBlockReason.cloudBootstrapRequired`).
   - **Authorized disposable local fixture or explicitly allowlisted staging QA UUID:**
     - Runs an authenticated, RLS-enforced, read-only 11-table remote cloud footprint probe (`SupabaseAuthAdapter.probeRemoteCloudFootprint`) across all 8 domain tables (`profiles`, `wallets`, `categories`, `transactions`, `transfers`, `budgets`, `safe_to_spend_configs`, `safe_to_spend_wallets`) **without** `deleted_at IS NULL` filtering (so tombstones are detected) plus all 3 cloud sync metadata tables (`sync_counters` where `last_seq > 0`, `sync_changes`, `sync_operation_receipts`).
     - Any remote row/tombstone/counter -> `bootstrapBlocked` (`BootstrapBlockReason.remoteHistoryRequiresReplay`).
     - Any network/HTTP/PostgREST/session error -> `bootstrapBlocked` (`BootstrapBlockReason.remoteCheckFailed`, with `'Periksa ulang'` retry on `AuthHandoffScreen`).
     - Only when all 11 tables are verified empty -> `OwnerBootstrapStatus.authorizedOnboarding` (`BootstrapState.authorizedOnboarding`).

> **Snapshot honesty:** Eleven sequential read-only PostgREST `SELECT` checks are **not** a transactional multi-table cloud snapshot and do **not** substitute for M6B initial cloud replay. They act strictly as a fail-closed guard for authorized local/staging QA fixtures before M6B exists.

### Safe Staging QA Fixture Authorization (Pending User Approval)

No hosted `cashflow-staging` account has been authorized or created by this run. When the user approves native Android hosted staging QA, build with explicit `--dart-define` values using only the public staging URL, public publishable key, and the approved QA user's exact canonical Supabase Auth UUID:

```bash
flutter run \
  --dart-define=CASHFLOW_ENV=staging \
  --dart-define=SUPABASE_URL=https://ccbskebmstxblwzcgaua.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<public_staging_publishable_key> \
  --dart-define=CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS=<approved_qa_owner_uuid>
```

Never pass `CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS` for production builds (the policy unconditionally ignores it in `production` and `AppBuildMode.release`).

---

## 3. M5C.2 & M5C.3 — Onboarding UI & Atomic Persistence

### Routes & Frozen FigCraft Alignment

| Route | Screen | Frozen Reference | Behavior |
|---|---|---|---|
| `/onboarding` | `OnboardingEntryScreen` -> `OnboardingWelcomeScreen` or `AuthHandoffScreen` | `#1406` | Renders `#1406` only when `authorizedOnboarding`; otherwise renders fail-closed `AuthHandoffScreen` with honest block reason and `'Periksa ulang'` / `#2392` logout. |
| `/onboarding/profile` | `OnboardingProfileScreen` | `#1414`, `#1438` | Display name (trimmed 1–80 chars, required), fixed `Rupiah Indonesia` / `IDR`, dirty-draft `PopScope`. |
| `/onboarding/wallet` | `OnboardingWalletScreen` | `#1422`, `#1446` | 3 wallet types (`Tunai`, `Rekening bank`, `E-wallet`, stacked at 200% text scale), wallet name (1–80 chars), integer IDR opening balance (`Rp0` allowed, empty treated as `Rp0`), duplicate-submit lock. |
| `/onboarding/complete` | `OnboardingCompleteScreen` | `#1430` | Shown only after SQLite transaction commits. `PopScope(canPop: false)`. Hero wallet summary card + `'Tersimpan di perangkat • Menunggu sinkronisasi cloud (M6).'`. `'Buka beranda'` calls `acknowledgeOnboardingComplete()` and `context.go('/home')`. |

### Atomic Multi-Root Transaction Contract

`DriftProfileRepository.completeInitialOnboarding(...)` runs inside one `AtomicMutationWriter.runAtomic` transaction:

1. Validates owner scope, display name (1–80), wallet name (1–80), wallet type, integer IDR bounds (`0 <= initialBalance <= 1_000_000_000_000`), and `Asia/Jakarta` `opened_on`.
2. Inserts the first active wallet (`wallets`) + `entity_sync_state(wallets)` + `sync_outbox(walletOperationId, create)`.
3. Inserts the owner profile (`profiles`) with `onboarding_completed_at` set, `currency = 'IDR'`, `accounting_timezone = 'Asia/Jakarta'` + `entity_sync_state(profiles)` + `sync_outbox(profileOperationId, create)`.
4. Inserts `outbox_dependencies(operation_id = profileOperationId, depends_on_operation_id = walletOperationId)` so M6 sync will push wallet creation before profile onboarding completion.
5. Never inserts any synthetic `transactions` income row for opening balance (`initialBalance`), never inserts arbitrary default user categories (system `transfer_fee` remains auto-provisioned idempotently on first fee-bearing transfer), and never sets `sync_checkpoints.initialized = true`.
6. Re-submitting with the same `profileOperationId` & `walletOperationId` is idempotent; injected faults at any stage roll back both domain rows and all outbox/dependency rows cleanly.

---

## 4. M5C.4 & M5C.5 — Profile Management & Account Security

### Profile Management (`/account/profile`, `#2368`)

- Reads live `ProfileRecord` from `currentProfileProvider` (`ProfileRepository.watchProfile()`).
- Displays live display name, dynamic 1–2 letter initials (`computeDisplayInitials`, replacing hardcoded `'NP'`), read-only Supabase Auth email, and fixed `Rupiah Indonesia (IDR)`.
- Saves via `ProfileEditController.updateDisplayName(...)` -> `ProfileRepository.updateProfile(...)` with stable `operationId`, `expectedLocalRevision` check, `StaleRevisionFailure` inline reload (`'Muat ulang data'`), dirty-draft `PopScope`, and `'Profil tersimpan di perangkat.'` feedback.
- Updates `AccountScreen` and `HomeScreen` (`Halo, <firstName>`) reactively and persists across SQLite close/reopen.

### Account Security (`/account/security`, `#2384` & `/account/security/password`, `#2376`)

- `#2384` shows `Metode masuk: Email dan kata sandi` and `Kata sandi -> Ubah`.
- `#2376` validates current password (required), new password (min 8 chars, must differ from current), and confirmation match; supports visibility toggles, dirty-draft `PopScope`, and clears all text controllers in `dispose()`.
- When GoTrue responds with `reauthentication_needed`, the screen automatically calls `requestReauthentication()`, reveals the 6-digit reauthentication code input with an on-demand 60-second resend cooldown timer, and submits `updateUser(password, currentPassword, nonce)`.
- **Explicitly deferred items (zero dead CTAs):**
  - **Email change:** Not present in frozen `#2384` or `docs/NAVIGATION.md`; intentionally deferred without any broken/placeholder CTA.
  - **Google Sign-In, MFA, and Account Deletion:** Deferred and hidden.

### Recommended Hosted Staging Dashboard Settings Before Native M5C QA

No hosted `cashflow-staging` dashboard setting was modified during M5C. Before native Android hosted QA of `#2376`:

1. Enable **Require current password when updating** in Supabase Auth (`cashflow-staging`, previously disabled temporarily during M5B) so `UserAttributes.currentPassword` is enforced server-side.
2. Verify the **Reauthentication** email template includes `{{ .Token }}` (6-digit OTP) so `secure_password_change` outside GoTrue's recent-login window delivers a usable 6-digit code via Gmail SMTP.

---

## 5. Verification Evidence (14 December 2026 — Linux VM)

**Environment:** Antigravity Linux x86_64 VM — Flutter `3.50.0`, Dart `3.14.0`, SQLite `3.50.6`, Docker `29.10.0`, Supabase CLI `3.6.0` (disposable local stack: PostgreSQL 17, GoTrue, PostgREST, Mailpit).

### A. Offline Verification Gate (Docker stack stopped)

| Check | Actual Result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 178 files, 0 changed |
| `flutter analyze --no-pub` | Exit 0; **0 issues** |
| `test/features/onboarding/m5c_ownership_bootstrap_test.dart` | **17/17 PASS** (13 core ownership/bootstrap/atomic-onboarding tests + 4 pre-commit security audit regressions: `production`/`release` returning-owner `cloudBootstrapComplete=false` denial, `ActiveDatabaseTracker` `disposed`-guarded `onClosed` invalidation & concurrent close / same-owner re-login / Owner A-B switch lifecycle, stale `changePassword` & stale remote probe isolation, and real localhost `HttpServer` wire-protocol test verifying `PUT /auth/v1/user` `current_password` + `nonce`, zero `signInWithPassword` calls, and `current_password_mismatch` / `reauthentication_needed` / invalid & reused `reauthentication_not_valid` mapping) |
| `test/features/onboarding/m5c_onboarding_profile_security_ui_test.dart` | **12/12 PASS** (onboarding UI, profile management, file-backed SQLite reopen, account security + reauth nonce + revocation, 8-combo `360/390 dp × Light/Dark × 1.0x/2.0x` + keyboard + `>=48 dp` a11y matrix) |
| `test/features/safe_to_spend/e2e_m4_final_local_integration_test.dart` | **1/1 PASS** (M4 financial regression intact) |
| Full offline `flutter test --no-pub` | **320 passed, 0 failed, 11 skipped** (291 M0–M5B baseline + 29 offline M5C tests; 9 M5B + 2 M5C live integration tests cleanly skipped offline) |

### B. Live Local Supabase Integration (Disposable Docker Stack)

Executed against real local `http://127.0.0.1:54321` + Mailpit `http://127.0.0.1:54324` with migrations `20261208000001_m5a_cloud_schema.sql` and `20261208000002_m5a_rls_and_grants.sql` applied; Docker stack stopped cleanly via `npx supabase stop --no-backup` (`docker ps -a` empty afterward):

| Suite | Actual Result |
|---|---|
| `test/features/auth/supabase_local_auth_integration_test.dart` | **9/9 PASS** (all M5B + M5B-FIN-01..03 live tests preserved) |
| `test/features/onboarding/m5c_local_e2e_integration_test.dart` | **2/2 PASS**: (1) Full 20-step M5C E2E: Register Owner A -> Mailpit OTP -> real 11-table PostgREST RLS footprint probe -> atomic onboarding -> full M4 ledger reconciliation (`Rp4.722.500`, transfer fee counted once, budgets, Safe-to-Spend) -> profile edit -> logout -> Owner B registration & full isolation -> re-login Owner A -> live password change + Mailpit `"Kata sandi CashFlow telah diubah"` notification -> expired-JWT offline cold-start `AuthStatus.offlineReturningOwner` keeping `Rp4.722.500` accessible -> online restart + logout + old password rejected + new password accepted with intact file-backed SQLite data; (2) Live GoTrue `reauthenticate()` 6-digit nonce delivery via Mailpit + nonce-authenticated `changePassword` + unreachable PostgREST fail-closed `BootstrapBlockReason.remoteCheckFailed`. *(Note: GoTrue `v2.199.0` skips server-side nonce rejection while `last_sign_in_at` is inside its recent-login window, and enforces `current_password` only when `GOTRUE_SECURITY_UPDATE_PASSWORD_REQUIRE_CURRENT_PASSWORD` is enabled on the auth server; both wire-level error contracts are additionally verified against a real localhost `HttpServer` in `m5c_ownership_bootstrap_test.dart`.)* |
| Combined live `test/features/auth/ test/features/onboarding/` | **101/101 PASS** (0 failed, 0 skipped) |

### C. Startup Latency Instrumentation Notes

Debug-only (`kDebugMode`) `Stopwatch` timing logs (zero tokens/emails/secrets) were added to `AuthController.bootstrap()` and `OwnerBootstrapController._evaluateOwner()`:
- Local warm online auth bootstrap: `3–4 ms` (`26–32 ms` with expired-JWT auto-refresh).
- Local ready returning-owner SQLite evaluation: `3–10 ms`.
- Authorized fresh-account 11-table local PostgREST footprint probe: `109–340 ms`.
- Real Android API 30 cold-start timing remains to be measured on Android hardware/emulator during native M5C QA.

### D. Visual Review & Preservation Audit

- **Headless Flutter widget screenshots:** 11 PNG captures (`390 × 844 @2x`, light & dark, bundled Inter & MaterialIcons fonts) saved and visually reviewed in [`design/implementation/m5c/README.md`](../design/implementation/m5c/README.md). These are Flutter headless captures, **not** native Android emulator/device captures.
- **Preservation SHA-256 unchanged:**
  - `design/CashFlow.figcraft`: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`
  - `mobile/drift_schemas/drift_schema_v1.json`: `c190788be8b0204d23a862c7abe2863b459e0810664bc96ddcab6430e8858d97`
  - `mobile/lib/core/database/app_database.g.dart`: `8691bf8d06ac28ef330c0d6a6b629a3b8b3be3c9f615a9d8315ea5426c5d6b92`
  - `mobile/pubspec.lock`: `83187c6dd0bcfc7cf2cfbee69b4f1efc3c9f71601ce55ef268e951437a82e5ca`
  - `supabase/migrations/20261208000001_m5a_cloud_schema.sql`: `fc44fcd9958d56bfb749c8cff7a743df71a1f4a5620b0a95e14c50dfb4e8d203`
  - `supabase/migrations/20261208000002_m5a_rls_and_grants.sql`: `7b063afc17b53420c59280ce78f40e98a1f43ea3fe7c010e634af0b9216d43b2f`
- **Secrets audit:** Zero real credentials, tokens, passwords, or private keys in repository files.

---

## 6. Remaining Verification Outside Linux VM Scope

1. **Native Android M5C QA (Codex / Android workstation):** Debug/staging APK build, install on API 30 / physical device, native onboarding + profile + change-password + returning-owner offline restart + Android Back + native `adb screencap` visual review.
2. **Hosted `cashflow-staging` QA (requires explicit user approval):** Enable *Require current password when updating* & verify *Reauthentication* template, authorize a dedicated disposable staging QA owner UUID via `CASHFLOW_M5C_LOCAL_ONBOARDING_OWNER_IDS`, verify Gmail SMTP `password_changed` & reauthentication delivery, and verify live 11-table PostgREST footprint probe against `cashflow-staging`.
3. **M6 Cloud Synchronization (future milestone):** Initial transactional cloud replay (`sync_checkpoints.initialized = true`), push/pull workers, versioned server RPCs, and conflict resolution.

## 7. Windows and Android follow-up (15 December 2026)

Checkpoint `8503720` passed Windows regression and staging debug APK verification. On API 30, one authorized staging owner passed the 11-table footprint check, completed local onboarding, reconciled the financial fixtures, updated the local profile, and reopened the ledger after an offline expense and cold start. Cloud bootstrap remains uninitialized. The account-security form and blank-input validation were verified on Android.

The initial hosted current-password test failed. In the authorized QA attempt, the app reported a successful password update after the email challenge while the intentionally incorrect current password was still entered. The effective setting was unknown at that point, so hosted QA stopped. [Android and hosted evidence](M5C_ANDROID_HOSTED_VERIFICATION.md)

In the follow-up, the user confirmed the hosted current-password requirement had been OFF and enabled it. The intentionally incorrect current password was rejected after a fresh login. The subsequent legitimate change succeeded, and the user confirmed the Gmail security notification. The earlier blocker is closed for the verified path. The previous password was rejected and the updated password accepted.

Recovery through Gmail OTP and a new password succeeded with the current-password requirement active. Secure credentials were cleared after reset. Login with the reset password, background/resume, and online cold start restored the same owner with Rp3.322.500, profile revision 2 and 13 pending operations. **M5C development gate PASSED. M5 COMPLETE. M6A READY. M6 NOT STARTED. Production release sign-off PENDING.** Hosted challenge combinations, cross-owner native tests, sender display name, controlled refresh/revocation, and physical-device gates retain their documented limits. [Final Android and hosted decision](M5C_ANDROID_HOSTED_VERIFICATION.md#keputusan-akhir-dan-remaining-limitations)
