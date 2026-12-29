# Changelog

All notable milestone deliverables for **CashFlow** (`com.restufrmnsyh.cashflow`) are documented here.

## [1.0.0+2] - 2026-12-29 (`v1.0.0` — Production Release, M8 Complete)

### Highlights (M8A + M8B)
- **M8A — Production Infrastructure, Atomic All-5 Deployment & Security Verification (28 December 2026):**
  - Provisioned dedicated `cashflow-production` Supabase project (`nmxgucwxxyvhghxwdmou`, PostgreSQL `17.12`, isolated from staging) and deployed all `5` verified baseline migrations atomically (`215/215` statements parity, `0 ms` intermediate exposure).
  - Passed isolated CI rehearsals M8A.3a/b/c (`395/395` pgTAP + `86/86` HTTP/concurrency), Data API hardening (`public` only, `Automatically expose new tables = OFF`), `13/13` anonymous HTTP probes denied (`401`/`42501`), `22/22` unique production Auth & SMTP smoke checks across two separate runs, and `14/14` post-cleanup SQL invariants.
- **M8B — Production Client Rollout (Option C), Hardening & GitHub Releases (29 December 2026):**
  - **Production host pinning & fail-closed config:** Hard-pinned `CASHFLOW_ENV=production` to `https://nmxgucwxxyvhghxwdmou.supabase.co` (HTTPS port `443`) with zero fallback to staging (`supabase_config.dart`).
  - **Option C controlled sync rollout:** Added compile-time `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` (default `false`, fail-closed) enabling M6A–M6D atomically, with server-side owner allowlist (`cashflow_sync.sync_authorized_owners`, `0` rows deny-by-default) enforced by PostgreSQL. Authenticated non-allowlisted users land cleanly on `AuthHandoffScreen` (`Akun terverifikasi`) with clear Indonesian guidance.
  - **Environment storage isolation:** Host-namespaced production secure session, PKCE, lifecycle/recovery metadata, returning-owner record, and termination barrier (`secure_auth_storage.dart`) so staging RC state never leaks into production and is never auto-deleted.
  - **Signed production R8 APK (`1.0.0+2`):** `CashFlow-v1.0.0-android-release.apk` (`69,113,285` bytes / `65.91 MB`, SHA-256 `fad2386cf3858ae4dce801250a2c467bca6d3e9947a430537f26c7dacfeaa40b`, v2 RSA 2048-bit upload cert `efec2a2e...329`, `0` embedded secrets, `0` missing icons).
  - **Verification:** `dart format` (`202` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`405 passed, 0 failed, 15 skipped`**; `15` skipped require disposable local Supabase env vars), and physical **iQOO Z10R 5G (Android 16 / API 36)** production QA covering in-place upgrades (`1.0.0+1 → 1.0.0+2` and `1.0.0+2` over live data), staging isolation, Auth/SMTP OTP, Option C unauthorized/authorized flows, full integer-IDR financial regression, offline-first + reconnect recovery, genuine two-client M6C conflict resolution, server revocation with local data preserved, Dark theme + `200%` font scale (`0` overflow), `57/57` labeled clickable controls, and post-QA cleanup (`VerifyM8A4 14/14 PASS`, `allowlist_row_count = 0`).

### Known Limitations & Skipped Checks
- **Controlled rollout (Option C):** Cloud sync is not open to all public users; `cashflow_sync.sync_authorized_owners` remains empty (`0` rows, deny-by-default) until owners are explicitly authorized.
- **TalkBack live audio traversal:** **Skipped** by user scope in M8B.2 (not tested; structural semantic labels and `>= 48dp` targets were verified).
- **Interim SMTP & deferred features:** Uses temporary Gmail SMTP pending a custom domain; Google Sign-In, Realtime WebSockets, OS WorkManager, and journal/receipt pruning remain deferred post-MVP.

## [1.0.0+1] - 2026-12-25 (M7 Release Candidate — Staging Verified)

### Highlights (M0–M7)
- **M0 — Project & Android Foundation:** Flutter/Dart workspace, Android SDK/Gradle wrapper setup, locked dependency graph, and FigCraft `v1.0-design.5` design freeze.
- **M1 — Themes, Navigation & Visual Shell:** Semantic light/dark design tokens, Indonesian UI copy, five visual bottom-nav slots (`Beranda | Anggaran | Tambah | Aktivitas | Akun` with centered modal `Tambah`), and reusable financial components.
- **M2 — Local-First Database & Financial Integrity:** Owner-scoped Drift/SQLite schema v1, integer-only IDR accounting, `AtomicMutationWriter` (atomic domain write + durable outbox + dependencies), reactive `FinancialQueryService`, and seven owner-scoped repositories.
- **M3 — Financial Entry Flows:** Offline-first Wallets, Categories (with archive preservation), Income/Expense Transactions, and single-record Canonical Transfers with optional fee counted once as expense.
- **M4 — Summaries, Budgets & Safe-to-Spend:** Live repository-backed Beranda, Aktivitas search/filter, Monthly Budget Management, Safe-to-Spend daily allowance, and Post-M4 Android quality gate.
- **M5 — Authentication, Onboarding & Supabase Cloud Foundation:** PostgreSQL 17 cloud schema (8 domain + 3 sync metadata tables) with forced RLS, Android Keystore-backed `flutter_secure_storage` session persistence, email/password + 6-digit OTP + fail-closed recovery, owner-isolated DB teardown, 4-step local onboarding, Profile Management, and Change Password.
- **M6 — Safe Cloud Synchronization (M6A–M6D):**
  - **M6A:** Idempotent, version-checked server push RPC and durable client outbox worker.
  - **M6B:** Initial cloud replay gate and cursor-safe incremental pull RPC.
  - **M6C:** Manual conflict/tombstone resolution (`keep_local` & `accept_remote`), FigCraft comparison UI, and honest `"Tersinkron"` status gate.
  - **M6D (Option A):** Foreground auto-sync coordinator (`2s` mutation debounce, `onResume` + `30s` cooldown, reconnect recovery, persisted backoff, and clean halt/teardown guards).
- **M7 — Release Hardening, UI Polish & Physical Android Acceptance:**
  - Signed R8 release APK (`v1.0.0+1`, `65.9 MB`) with ProGuard/R8 rules for `flutter_secure_storage` and Supabase/Drift, dark native cold-start splash (`#121420`), hardened Android manifest (`allowBackup=false`, `usesCleartextTraffic=false`, `debuggable=false`, single `INTERNET` permission), and removal of user-visible milestone jargon.
  - Pre-close UI polish (`69a5a3f`): replaced top feedback bar with themed floating SnackBar (elevated `#252A3F` in dark mode, `3s` auto-dismiss, zero AppBar shift), refined `CashFlowConfirmationDialog` action hierarchy (`FilledButton` destructive vs `TextButton` secondary with `10dp` vertical / `12dp` horizontal spacing), and wired the Account `Sinkronisasi` row pill to reflect live sync state (`• Tersinkron`).
  - Verified on physical **iQOO Z10R 5G (Android 16 / API 36)** against live `cashflow-staging` and `389/389` offline Flutter tests (`0` failures, `0` static analysis issues).

### Release Boundary
- **Production environment (`CASHFLOW_ENV=production`) remains fail-closed** until a dedicated production Supabase project and Google Play release pipeline are provisioned.
