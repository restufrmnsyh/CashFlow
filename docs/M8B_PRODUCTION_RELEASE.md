# CashFlow — M8B Production Client Rollout & GitHub Releases (`v1.0.0` / `1.0.0+2`)

**Status:** **M8B COMPLETED & MILESTONE M8 CLOSED (29 December 2026)** — Signed production R8 Android APK (`1.0.0+2`, tag `v1.0.0`) built, audited, verified on physical Android 16 against live `cashflow-production`, cleaned up to zero test data (`allowlist_row_count = 0`, `VerifyM8A4 14/14 PASS`), and prepared for GitHub Releases distribution.

> **Security & privacy boundary:** This document records non-secret architecture decisions, integrity checksums, and actual verification outcomes only. No passwords, publishable/secret keys, signing keystores, QA email addresses, QA UUIDs, device serial numbers, or private JSON/dump artifacts are committed to Git.

---

## 1. Release Artifact, Signing & Binary Audit Summary

| Field | Verified Value |
|---|---|
| Application ID | `com.restufrmnsyh.cashflow` (unchanged from M7 RC) |
| Release Version & Tag | **`1.0.0+2`** (`versionName = 1.0.0`, `versionCode = 2`), Git tag **`v1.0.0`** |
| Release Asset | `CashFlow-v1.0.0-android-release.apk` + `CashFlow-v1.0.0-android-release.apk.sha256` |
| APK Size | **`69,113,285` bytes (`65.91 MB`)** |
| APK SHA-256 | `fad2386cf3858ae4dce801250a2c467bca6d3e9947a430537f26c7dacfeaa40b` |
| Build Mode | Signed R8 release APK (`flutter build apk --release --no-pub`, `isMinifyEnabled = true`, `isShrinkResources = true`) |
| Signing Scheme & Certificate | APK Signature Scheme v2, RSA 2048-bit upload keystore (`efec2a2e5f51c2e48e5c5f405d56c71808b3ffb9cd6e4afe56318eb173f0b329`, exact match to M7 RC) |
| Manifest Hardening (`aapt2`) | `android:debuggable = false` (absent), `android:allowBackup = false`, `android:usesCleartextTraffic = false`, `android.permission.INTERNET` (+ AndroidX `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`), deep link `com.restufrmnsyh.cashflow://auth-callback` |
| Binary Credential Audit | `3` Dart AOT ABIs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) + `classes.dex` scanned: **`0` embedded secret credentials**, **`0` `service_role`**, **`0` legacy JWTs**, `6` production host hits (`2` per ABI) |
| Verified Guard Constants in Binary | `3` bare `"sb_secret_"` prefix literals (`1` per ABI, `0` trailing token chars — upstream `supabase-2.16.5/lib/src/api_key.dart: const _secretKeyPrefix = 'sb_secret_';` guard) and `3` staging host literals (`1` per ABI — `SupabaseConfigResolver._stagingSupabaseHost` rejection guard) |
| Icon & Font Bundle Audit | `0` `CupertinoIcons` references in `mobile/lib/`; `MaterialIcons-Regular.otf` bundled cleanly (`43` tree-shaken glyphs covering all `32` unique `Icons.*` refs) + `Inter-Variable.ttf`; `0` missing icons |
| Baseline Immutability | All `5` baseline SQL migration Git blobs identical to `5255fd1`; `design/CashFlow.figcraft`, `mobile/drift_schemas/drift_schema_v1.json`, and `mobile/pubspec.lock` untouched |

---

## 2. Production Configuration, Option C Controlled Rollout & Environment Isolation

### 2.1 Fail-Closed Production Configuration (`--dart-define`)
- **Production host hard-pinning (`mobile/lib/core/config/supabase_config.dart`):** `CASHFLOW_ENV=production` requires exact HTTPS port `443` host `nmxgucwxxyvhghxwdmou.supabase.co` and a valid public `sb_publishable_...` key. Missing URL/key, staging host (`ccbskebmstxblwzcgaua.supabase.co`), arbitrary foreign hosts, HTTP, non-443 ports, paths, `sb_secret_`, legacy JWTs, and placeholders fail closed.
- **No fallback to staging:** Production builds never fall back to staging URLs, keys, or policies.

### 2.2 Option C — Controlled Rollout (NOT Open Cloud Sync for All Users)
- **Client compile-time opt-in (`mobile/lib/core/config/sync_push_policy.dart`, `sync_push_worker.dart`):** `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` (default `false`, fail-closed) enables the complete **M6A + M6B + M6C + M6D** sync suite atomically across all four policy gates. Any partial combination fails closed across all four gates. `LocalOnboardingAuthorizationPolicy` remains permanently denied (`productionNoBypass`).
- **Server-side deny-by-default allowlist (`cashflow_sync.sync_authorized_owners`):** Cloud synchronization is **not** open to all public accounts. Production allowlist ships with **`0` rows (deny-by-default)**. Authenticated users who are not yet explicitly authorized by the administrator land cleanly on `AuthHandoffScreen` (`Akun terverifikasi`) with clear Indonesian guidance and active `"Periksa ulang"` and `"Keluar dari akun"` actions (`>= 48dp`), without entering an empty wallet or writing cloud rows.
- **Controlled owner authorization & revocation:** Managed strictly server-side via PostgreSQL `17.12` `SECURITY INVOKER` helpers `cashflow_sync.authorize_sync_owner(uuid, text)` and `cashflow_sync.revoke_sync_owner(uuid, text)` over TLS `verify-full` with pinned Supabase root CA and explicit operator confirmation.

### 2.3 Staging vs Production Storage Isolation
- `authStorageNamespaceForConfig` (`mobile/lib/features/auth/data/secure_auth_storage.dart`) namespaces production (`nmxgucwxxyvhghxwdmou`) independently from staging/local (`''`) across:
  - `SecureSupabaseLocalStorage` (encrypted session tokens),
  - `SecureGotrueAsyncStorage` (PKCE code verifier),
  - `AuthMetadataStore` (session lifecycle, fail-closed recovery context, returning-owner record, pending PKCE flag), and
  - `AuthTerminationBarrier` (termination pending flag).
- Staging metadata is never read as production state and is never automatically deleted or migrated during an in-place upgrade from staging RC `1.0.0+1` to production `1.0.0+2`.

---

## 3. Local Automated Verification Results (M8B.1)

| Verification Gate | Actual Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | **PASS** — `202` files, `0` changed |
| `flutter analyze --no-pub` | **PASS** — **`0` issues found** |
| `flutter test --no-pub test/features/synchronization/m8b_production_rollout_test.dart` | **PASS** — **`9` passed, `0` failed** (production config matrix, Option C & 5 partial-sync fail-closed combinations, staging/production storage isolation, end-to-end unauthorized `AuthHandoffScreen` widget test) |
| Full offline `flutter test --no-pub` | **PASS** — **`405` passed, `0` failed, `15` skipped** (`15` skipped are existing disposable-local-Supabase integration tests requiring `CASHFLOW_LOCAL_SUPABASE_*` environment variables, identical to M7 baseline) |
| Disposable local PG17 allowlist helper validation | **PASS** — 4/4 negative guards rejected; `List (0)` → `Authorize (1 active)` → `Revoke (0 active, 1 revoked)` verified; revoked owner rejected by both `push_sync_operation` (`sync_owner_not_authorized`) and `pull_sync_changes` (`42501`) |
| APK builder & binary auditor regression suites | **PASS** — repository guard check PASS, `7/7` defines negative guard tests PASS, `9/9` binary credential/guard regression tests PASS (verifying synthetic `sb_secret_...`, single-char suffix, `classes.dex` prefix, duplicate ABI prefix, `service_role`, legacy JWT, missing prod host, and duplicate staging host all fail closed without leaking values), `-AuditOnly` on release APK PASS |

---

## 4. Physical Android Production QA Results (M8B.2)

- **Device:** Physical **iQOO Z10R 5G**, Android 16 (API 36), `1080 × 2392`.
- **Target:** Live `cashflow-production` (`nmxgucwxxyvhghxwdmou`) using a single controlled temporary QA account (fully cleaned up after QA).

| Scenario | Actual Outcome | Status |
|---|---|:-:|
| In-place upgrade `1.0.0+1` staging RC → `1.0.0+2` production (`adb install -r`) | `Success` without uninstall or clearing data; `versionCode = 2`, original `firstInstallTime` and signing cert preserved; cold boot `+1s266ms`, `0` crash / R8 errors | **PASS** |
| Staging → production environment isolation | Zero staging session, email, or returning-owner leakage; landed cleanly on Welcome screen | **PASS** |
| Production Auth, SMTP OTP & Keystore R8 persistence | Signup + Indonesian 6-digit OTP email delivered via configured SMTP + OTP verification + encrypted session survived `am force-stop` and cold relaunch (`0` logcat errors) | **PASS** |
| Option C unauthorized user UX (`allowlist = 0`) | Landed cleanly on `Akun terverifikasi` with clear Indonesian guidance, no misleading red error banner, zero milestone jargon, `>= 48dp` CTAs; `"Periksa ulang"` stayed fail-closed | **PASS** |
| Option C authorized onboarding & M6D auto-sync | Single QA UUID authorized → `"Periksa ulang"` entered 4-step onboarding → Beranda → automatically pushed to `"Tersinkron"` | **PASS** |
| Full financial regression (integer IDR) | 2 wallets (`Tunai QA`, `Bank QA`), categories + archived category excluded from picker, Income `+Rp200.000`, Expense `-Rp75.000`, Canonical Transfer `Rp100.000` + fee `Rp2.500` (exact Beranda totals: Total `Rp1.622.500`, Income `Rp200.000`, Expense `Rp77.500` with fee counted once and principal excluded), Monthly Budget (`Rp75.000 / Rp300.000`, `25%`, unbudgeted `Rp2.500`), Safe-to-Spend (`Rp162.250/day`), Activity search/filter, Edit Profile, all synced to `"Tersinkron"` | **PASS** |
| Offline-first, force-stop & reconnect recovery | Network disabled → added offline expense `-Rp15.000` → Beranda (`Rp1.607.500`) & Safe-to-Spend (`Rp160.750`) updated locally; Sync Center honestly reported `"Sinkronisasi gagal sementara · 1 operasi menunggu coba ulang"`; survived `force-stop` offline; re-enabling network auto-recovered to `"Tersinkron"` with `0` duplicates | **PASS** |
| Production in-place reinstall (`adb install -r`) with live data | Reinstalled `1.0.0+2` over active production SQLite ledger without uninstall/clear → session, `Rp1.607.500`, wallets, and transactions preserved with `0` data loss and `0` fatal/R8 errors | **PASS** |
| Genuine two-client M6C conflict resolution | Second client pushed `version = 2` via `push_sync_operation` while device held offline edit at `base_version = 1` → detected `"Konflik"` without silent overwrite; comparison screen showed both versions with no default selection; manual `Versi cloud` (`accept_remote`) passed through honest `"Menunggu konfirmasi server"` state and synced back to `"Tersinkron"` | **PASS** |
| Server revocation (`revoke_sync_owner`) & local preservation | Subsequent local mutation & cloud sync immediately denied (`"Belum diotorisasi server · 1 perubahan tetap tersimpan aman di perangkat"`) while local balance (`Rp1.597.500`), ledger, and outbox remained intact; logout confirmation dialog honestly warned about `1` unsynced change before clean teardown | **PASS** |
| Dark theme, `200%` font scale & structural accessibility | Dark mode & `200%` font scale rendered with `0` `RenderFlex` overflow; `uiautomator` audit across 8 core screens verified **`57/57` clickable controls with Indonesian semantic labels (`0` unlabeled)** and `>= 48dp` targets | **PASS** |
| **TalkBack live audio traversal** | **Explicitly skipped by user scope** during M8B.2 (not tested; documented as deferred accessibility verification) | **SKIPPED** |
| Post-QA cleanup & final `VerifyM8A4` (29 December 2026) | Exact-UUID QA data & Auth user removed; read-only `VerifyM8A4` returned **`all_pass = true` (`14/14`)**, `allowlist_row_count = 0`, `zero_unexpected_data = true`, `migrations_statements_sha256 = 902e6d24f1db6d2f9e0cdfe5109a9d1be3b9ce0d1098de009c79b73ef8d426a9`, `rollback = observed` (private verification SHA-256 `7c5513caa1cab5f4717b32530bdd025f4a73dc8c90b143a20246ce522ff757bc`) | **PASS** |

---

## 5. Rollback Procedure & Realistic Android Constraints

Android enforces monotonic `versionCode` upgrades and rejects installing an older `versionCode` without uninstalling (which deletes the local SQLite database). Rollback therefore follows two complementary mechanisms:

1. **Server-side sync kill-switch (no APK update required):** Run `cashflow_sync.revoke_sync_owner('<user_uuid>'::uuid, '<reason>')` on `cashflow-production`. Subsequent cloud `push_sync_operation` and `pull_sync_changes` calls for that owner are rejected (`sync_owner_not_authorized`) while local SQLite balances, transactions, and outbox queues remain intact on the device. *(No `< 1 minute` operational SLA is claimed; revocation takes effect on the next server RPC check.)*
2. **Release withdrawal & forward hotfix (never downgrade):** If a critical client defect is discovered in `v1.0.0` (`1.0.0+2`):
   - Mark GitHub Release `v1.0.0` as pre-release/draft or withdraw its APK asset and add a clear warning notice.
   - Apply server sync revocation if the defect affects cloud synchronization.
   - Build, verify, and publish a forward hotfix **`1.0.1+3`** (`versionCode = 3`, same `applicationId` and upload keystore) so existing `1.0.0+2` users can upgrade in-place without losing local SQLite data.

---

## 6. Known Limitations & Deferred Post-MVP Scope

- **Option C controlled rollout:** Production cloud sync allowlist is intentionally empty (`0` rows, deny-by-default). New accounts require explicit administrator allowlisting before cloud sync activation.
- **TalkBack live audio traversal:** Skipped in M7 and M8B.2 by user scope; structural semantic labels (`57/57`) and `200%` text scaling were verified, while a full live TalkBack audio walkthrough remains a recommended pre-broad-rollout check.
- **Interim Gmail SMTP:** Production transactional Auth emails currently use Gmail SMTP (`smtp.gmail.com:587`) pending custom domain registration and migration to a dedicated transactional email provider (SPF/DKIM/DMARC).
- **Deferred post-MVP features:** Google Sign-In, Supabase Realtime WebSockets, OS-level WorkManager background sync, server journal/receipt pruning, and Google Play `.aab` distribution.
