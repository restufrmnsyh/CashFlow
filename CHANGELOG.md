# Changelog

All notable milestone deliverables for **CashFlow** (`com.restufrmnsyh.cashflow`) are documented here.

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
