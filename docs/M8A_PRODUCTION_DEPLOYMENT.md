# CashFlow — M8A Production Infrastructure, Deployment & Security Verification

**Status:** **M8A COMPLETED (28 December 2026)** — Production database deployed atomically, backup/recovery rehearsed, production Auth/SMTP/Data API verified (`22/22` unique smoke checks across two separate runs + `14/14` post-cleanup SQL PASS), and production sync allowlist remains empty (`0` rows, deny-by-default). **M8B (Production Client Configuration & Signed GitHub Releases APK) is ready for handoff review.**

| Field | Verified Value |
|---|---|
| Verified app & migration baseline | `5255fd1185f2a4feed43b3f7cee111804cf9da15` (`1.0.0+1`) |
| Production project | `cashflow-production` (ref: `nmxgucwxxyvhghxwdmou`, region: `ap-southeast-1`) |
| Production PostgreSQL | `17.12` (`170012`), Session Pooler `5432`, TLS `verify-full` with pinned Supabase CA |
| Staging project (untouched) | `cashflow-staging` (ref: `ccbskebmstxblwzcgaua`) |
| Production sync allowlist | `cashflow_sync.sync_authorized_owners` = **`0` rows** (deny-by-default) |
| Production data state (post-cleanup) | `auth.users = 0`, `storage.objects = 0`, all `11` `public` tables = `0` rows |

> **Security & privacy boundary:** This document records non-secret operational metadata, integrity checksums, and verification summaries only. No passwords, SMTP App Passwords, API keys, smoke-test email addresses, database dumps, or private JSON evidence files are stored in Git.

---

## 1. Atomic All-5 Production Deployment (M8A.3b)

Production schema deployment used the rehearsed **Atomic All-5** procedure (single `BEGIN; ... COMMIT;` transaction executed via PostgreSQL `17.12` client over Session Pooler with `sslmode=verify-full` and pinned root CA) rather than per-file `supabase db push`:

- **Why Atomic All-5 was required:** Under Supabase's pre-remediation `public` default ACLs (`6` tuples / `96` grants), committing `20261208000001_m5a_cloud_schema.sql` separately before `20261208000002_m5a_rls_and_grants.sql` creates an intermediate window where the 11 tables grant 8 privileges to `anon`/`authenticated` without RLS enabled. Executing all 5 migrations, `supabase_migrations.schema_migrations` inserts, and pre-commit security invariants in one fail-closed transaction eliminates any committed intermediate exposure (`0 ms`).
- **Pre-deployment read-only preflight & snapshot:** Accepted prior to deployment (`production-acl-evidence.json` SHA-256 `ec3e42cee402df976063acbd1b6051f7b8408c227d5c18ba3cebc3e9a8aa12c2`; pre-deploy schema-only `public` snapshot `public-schema.dump` SHA-256 `0caef104a9b189b631f74ce2920d1d4c2b80748eae40f3f094102a75a5c0a78f` — explicitly **not** a full production backup; stored privately outside Git).
- **Deployment outcome:** `COMMITTED` (atomic bundle SHA-256 `42c9252e0b3dfa5689d44ee44f4e301c467c9ec2a3f573abe4719205623273df`, `545,142` bytes; initial post-deploy SQL verification `14/14 PASS`, private evidence SHA-256 `4c36c064d1fdc18884d36da202e38999143f4a49479f00108cef5e955dae6c40`).

### Verified Baseline Migration Inventory & History Parity (`5/5` Versions, `215/215` Statements)

All five migrations remain byte-for-byte identical to verified baseline `5255fd1185f2a4feed43b3f7cee111804cf9da15`:

| Version | Migration Name | Expected & Verified Git Blob | Statements |
|---|---|---|---:|
| `20261208000001` | `m5a_cloud_schema` | `2140e0172351433a82002de3e7c95d45cf75a417` | 30 |
| `20261208000002` | `m5a_rls_and_grants` | `67a08328ef6144ca286a768aed65d689e2297465` | 35 |
| `20261216000001` | `m6a_sync_push_rpc` | `669a9eac543a10f5ac7188177a30e4f76c8efc1e` | 121 |
| `20261218000001` | `m6b_sync_pull_rpc` | `d6ae462a1b266838dbf9469a0305c5cf147e67bc` | 18 |
| `20261221000001` | `m6c_sync_conflict_resolution` | `78a8af3ef2c851d9c59d7595041724886264e988` | 11 |

- **Production `migrations_statements_sha256`:** `902e6d24f1db6d2f9e0cdfe5109a9d1be3b9ce0d1098de009c79b73ef8d426a9` (`215/215` statements matching Supabase CLI `3.8.0` byte-for-byte).

---

## 2. Isolated CI Rehearsal Evidence (M8A.3a, M8A.3b, M8A.3c)

| Sub-Milestone | Branch & Commit | GitHub Actions Run | Verified Result |
|---|---|---|---|
| **M8A.3a** Migration Rehearsal | `ci/m8a3a-migration-rehearsal` (`93b39a0`, merged PR #1) | [Run 51909295706](https://github.com/restufrmnsyh/CashFlow/actions/runs/51909295706) | **PASS** — `395/395` pgTAP + `86/86` HTTP/concurrency (`481` unique checks). |
| **M8A.3b** Atomic ACL & HTTP Security Rehearsal | `ci/m8a3b-acl-atomic-rehearsal` (`6cfe5a3`) | [Run 52047163255](https://github.com/restufrmnsyh/CashFlow/actions/runs/52047163255) | **PASS** — `13/13` steps, non-superuser PG17, production-equivalent default ACL (`6` tuples / `96` grants), `0 ms` intermediate exposure (concurrent SQL + PostgREST HTTP), injected-failure & pre-commit-guard rollback, `215/215` statements parity vs CLI `3.8.0`, `395/395` pgTAP, `86/86` HTTP/concurrency. |
| **M8A.3c** Backup & Recovery Rehearsal | `ci/m8a3c-backup-recovery-rehearsal` (`2828b94`) | [Run 52042828081](https://github.com/restufrmnsyh/CashFlow/actions/runs/52042828081) | **PASS** — `14/14` steps, dual custom-format archives (`public`+`cashflow_sync` & `schema_migrations`), non-superuser PG17 restore (temporary `CREATE` for ownership transfer, `supabase_admin` default ACL preservation, `postgres` default privilege reconciliation), PostgREST authenticated readiness polling, full catalog/data/history/ACL/RLS parity, `395/395` pgTAP, `86/86` HTTP/concurrency. |

**Logical backup & recovery scope boundary:** Dual custom-format logical archives (`public` + `cashflow_sync` and `supabase_migrations.schema_migrations`) do **not** include `auth.*` (password hashes, refresh tokens, identities), `storage.*` binary objects, `vault.*` secrets, Supabase Dashboard/SMTP/Auth/Data API settings, or cluster-level WAL/PITR.

---

## 3. Production Security, Data API, Auth & SMTP Verification (M8A.4)

### 3.1 Read-Only HTTP Negative Probes & Data API Hardening
- **Data API configuration (Dashboard verified):** `Exposed schemas = public` only (`graphql_public` removed; `cashflow_sync` and `supabase_migrations` not exposed), `Automatically expose new tables = OFF` (making future `public` tables fail-closed by default without altering existing grants/RLS/RPCs), `Extra search path = public, extensions`, `Max rows = 1000`, `Pool size = automatic`.
- **Anonymous HTTP negative probes (`sb_publishable_...` only, no `service_role`):** `13/13 PASS` across all `11` public tables + `POST /rest/v1/rpc/push_sync_operation` (`action = accept_remote`) + `POST /rest/v1/rpc/pull_sync_changes` — every call denied with **HTTP `401` + SQLSTATE `42501`** (`permission denied`, pre-remediation SHA-256 `75cedd3cd864704b5ef5231a38087e54ac372dfd605ef07272d9086431a30bb4`).
- **Post-remediation tri-state HTTP & public Auth audit:** `PASS_WITH_NOT_VERIFIABLE` (`14 PASS`, **`0 FAIL`**, `3 NOT_VERIFIABLE` — `data_api_graphql_public_not_exposed`, `data_api_only_public_schema_exposed`, `auth_password_min_length_ge_8`, all three corroborated directly via Supabase Dashboard; private evidence SHA-256 `89eb91a7b6795c4086f7105852002c8082f7340631cded956c2236c9997ab214`).

### 3.2 Security Advisors — Intentional Architecture & Accepted Risks
Supabase Security Advisor reported **`0 errors`, `2 warnings`, `0 suggestions`**:
1. `Signed-In Users Can Execute SECURITY DEFINER Function: public.push_sync_operation(p_envelope jsonb)`
2. `Signed-In Users Can Execute SECURITY DEFINER Function: public.pull_sync_changes(p_request jsonb)`

**Classification: Intentional Architecture / Accepted Architectural Risk.** Neither RPC nor migration was altered to silence these warnings:
- Owned by least-privilege `NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS` roles (`cashflow_sync_writer`, `cashflow_sync_reader`) with zero `CREATE` privileges on `public` or `cashflow_sync`.
- Fixed `search_path` (`pg_catalog, public, cashflow_sync` for push; `pg_catalog, pg_temp` for pull).
- Strict caller identity from PostgREST JWT (`auth.uid()`), per-owner `FORCE RLS` across all 11 tables, and deny-by-default allowlist (`cashflow_sync.sync_authorized_owners`, currently `0` rows).
- Proven by `395/395` pgTAP, `86/86` HTTP/concurrency, `13/13` live anonymous `42501` probes, and authenticated non-allowlisted owner rejection (`403 sync_owner_not_authorized` on pull; `outcome = rejected, reason = sync_owner_not_authorized` on push).
- **Prevent Leaked Passwords (`OFF`):** Accepted risk because this feature requires a paid Supabase Pro plan and paid services remain disabled in M8A.

### 3.3 Production Auth & Interim Custom SMTP Configuration
- **Auth configuration (aligned with Flutter `supabase_flutter 2.18.3` / `AuthValidators`):** Email/password `ON`, Confirm email `ON`, Signup `ON`, Anonymous sign-in `OFF`, Google OAuth `OFF` (deferred), `Minimum password length = 8`, `Password requirements = none` (matching Flutter's 8–128 char validator & Indonesian `PasswordPolicyFailure` copy), `OTP length = 6` / `OTP expiry = 600s`, `Secure password change = ON`, `Require current password = ON`, `Password changed notification = ON`, `Site URL` and exact `Redirect URLs` = `com.restufrmnsyh.cashflow://auth-callback`.
- **Interim Custom SMTP & Indonesian Email Templates:** Configured with Gmail SMTP (`smtp.gmail.com`, port `587`, sender display name `CashFlow`) and four CashFlow-styled Indonesian HTML templates (`Confirm signup` 6-digit OTP, `Reset password` 6-digit OTP, `Reauthentication` 6-digit OTP, and `Password changed` security notification).
- **Documented SMTP limitations & migration path:** Gmail SMTP is an interim measure because CashFlow does not yet own a custom domain. It carries Google daily sending ceilings (~100–500/day across the account), anti-automation throttling risk, and lacks custom-domain SPF/DKIM/DMARC alignment. When CashFlow acquires a custom domain or user scale grows, migrate Custom SMTP in Supabase Dashboard to a dedicated transactional provider (**Brevo** free 300/day or **Resend** free 100/day & 3,000/month) with verified DNS SPF/DKIM/DMARC records; no Flutter code changes are required.

### 3.4 Production Auth & SMTP Smoke Test (`22/22` Unique Checks Across Two Separate Runs)

End-to-end production Auth & SMTP verification achieved **`22/22` unique checks PASS (`0` failed assertions)** across **two separate, independently preserved runs** (explicitly **not** a single uninterrupted run; both runs used `sb_publishable_...` only, zero `service_role`, zero domain-table mutations, and exact-ID Dashboard cleanup):

| Run | Mode & Scope | Actual Result | Private Evidence SHA-256 |
|---|---|---|---|
| **Run #1** (`2026-12-27`) | `Full` (Steps 1–8) | **`19/22 PASS`**, `0` failed assertions, `3 NOT_VERIFIABLE` — verified password `< 8` rejection, signup OTP delivery & Indonesian template, pre-confirmation login denial, 6-digit OTP verification & login, authenticated non-allowlisted sync denial (`pull` `403` & `push` `rejected: sync_owner_not_authorized`), wrong `current_password` rejection, `GET /auth/v1/reauthenticate` 6-digit OTP, password change with `current_password + nonce` + Indonesian `Password changed` notification, old password rejection & new password login, recovery OTP + reset without `current_password` + `Password changed` notification. Interrupted at Step 9 by a `.NET Framework 4.x` idle Keep-Alive TCP drop. | `52b5e5c6ed4280d25d01a0fdec62a1cb6e593b6f00782df23152896455e9b6b1` |
| **Run #2** (`2026-12-28`) | `TailRecovery` (Steps 9–10 + setup; hardened `Connection: close`, **0 retry** on positive `P3` login, global logout, and refresh-token revocation probe) | **`8 PASS`**, **`0 FAIL`**, `14 NOT_VERIFIABLE` — closed the exact 3 remaining checks with zero false-positive risk and zero orphan sessions: `old_password_rejected_after_recovery = PASS`, `latest_password_login_after_recovery = PASS`, `global_signout_and_refresh_revoked = PASS` (single-attempt refresh-token revocation probe rejected after global sign-out). | `970e06dfb489b855606b4fb691682c1979896bf5b8e516b479ad04724f86d194` |

### 3.5 Post-Cleanup Final SQL Verification (`VerifyM8A4`)

Executed read-only (`REPEATABLE READ READ ONLY` + `ROLLBACK`, `verify-full`) on `2026-12-28` immediately after deleting the exact `TailRecovery` smoke-test user (`02edae69-6baa-42ad-9196-321255eb49a5`) in Supabase Dashboard:

- **Result:** **`14/14 PASS`** (`all_pass: true`, `rollback: observed`, `postgres_version: 170012`).
- **History & parity:** `5/5` migrations, `migrations_statements_sha256 = 902e6d24f1db6d2f9e0cdfe5109a9d1be3b9ce0d1098de009c79b73ef8d426a9`.
- **Cleanliness & deny-by-default gate:** `allowlist_row_count = 0`, `auth_users = 0`, `storage_objects = 0`, all `11` `public` tables = `0` rows (`zero_unexpected_data = true`).
- **Private evidence SHA-256:** `7c5513caa1cab5f4717b32530bdd025f4a73dc8c90b143a20246ce522ff757bc`.

---

## 4. Handoff to M8B — Production Client Rollout & GitHub Releases

M8A production infrastructure is closed. Do **not** begin M8B client modifications, production allowlist enablement, or release APK builds until M8B scope and authorization are reviewed:

1. **Production Option C Rollout Policy:** Define and approve the production sync gating policy in `mobile/lib/core/config/sync_push_policy.dart` / `onboarding_bootstrap_policy.dart` and the operational procedure for authorizing and revoking production owners in `cashflow_sync.sync_authorized_owners` (currently `0` rows).
2. **Production Client Configuration:** Supply production `CASHFLOW_ENV=production`, `SUPABASE_URL=https://nmxgucwxxyvhghxwdmou.supabase.co`, and `SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...` only — zero `sb_secret_...`, zero staging fallback) outside Git.
3. **Version & Upgrade Evaluation:** Decide version/build increment (baseline `1.0.0+1` from M7 staging RC) and verify clean upgrade/reinstall behavior for `com.restufrmnsyh.cashflow` (moving from staging RC to production without cross-environment session or SQLite leakage).
4. **Signed Production APK & Verification:** Build the signed R8 production APK (`flutter build apk --release`), audit via `apksigner verify` and `aapt2 dump`, record SHA-256 release checksum, complete physical Android verification (including a TalkBack audio traversal pass if scheduled for public distribution), and publish via **GitHub Releases** with a verified download link in `README.md`.
5. **Post-MVP / Operational Backlog (Unchanged):** Custom domain + transactional SMTP migration (Brevo/Resend), Supabase Realtime WebSockets, OS WorkManager background sync, server journal/receipt pruning, and Google Sign-In remain deferred.
