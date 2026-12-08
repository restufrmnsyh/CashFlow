# M5A — Hosted Supabase Staging Verification Report

**Status:** Complete & Verified (8 December 2026). All M5A acceptance criteria — local disposable foundation **and** hosted staging deployment, security regression, constraint verification, and cleanup — have passed. **M5A is fully complete; M5B, M5C, and overall M5 remain pending/in progress.**

**Git Baseline:** `9264bceae7342426b543ab9dd96728818b6917d9` (`9264bce` — `feat: establish Supabase database foundation and row-level security`)

---

## 1. Hosted Staging Environment

| Attribute | Verified Value |
|---|---|
| Project Name | `cashflow-staging` (staging only — not production) |
| Project Reference | `ccbskebmstxblwzcgaua` |
| Project URL | `https://ccbskebmstxblwzcgaua.supabase.co` |
| Region | `ap-southeast-1` (Southeast Asia — Singapore) |
| Status | `ACTIVE_HEALTHY` |
| PostgreSQL Engine | `PostgreSQL 17.12 on aarch64-unknown-linux-gnu` (Supabase build `17.12.0.002`) |
| Supabase Auth (GoTrue) | `v2.199.0` |
| Supabase Data API (PostgREST) | `v17.1` |
| Database Connection Path | IPv4 Supavisor Session Pooler (`aws-1-ap-southeast-1.pooler.supabase.com:5432`, `sslmode=require`) |
| Supabase CLI | `3.5.0` |

---

## 2. Deployment & Migration History

Both M5A migrations were verified via `--dry-run` against the empty `cashflow-staging` database (`0` public tables, `0` views, `0` policies, `0` auth users) and then deployed with explicit user approval via `supabase db push --remote=<session-pooler> --skip-vault --yes`:

| Local | Remote | Migration File | Applied Status |
|---|---|---|---|
| `20261208000001` | `20261208000001` | `supabase/migrations/20261208000001_m5a_cloud_schema.sql` | Applied |
| `20261208000002` | `20261208000002` | `supabase/migrations/20261208000002_m5a_rls_and_grants.sql` | Applied |

Post-deployment `supabase db push --remote=<session-pooler> --skip-vault --dry-run` confirmed: **`Remote database is up to date.`**

---

## 3. Structural Catalog Audit (RLS, Policies, Grants & Hosted Platform Compatibility)

Read-only catalog inspection on `cashflow-staging` confirmed:
- **11 cloud tables** in `public`: 8 domain tables (`profiles`, `wallets`, `categories`, `transactions`, `transfers`, `budgets`, `safe_to_spend_configs`, `safe_to_spend_wallets`) + 3 cloud sync metadata tables (`sync_counters`, `sync_changes`, `sync_operation_receipts`).
- **0 device-only tables** (`entity_sync_state`, `sync_outbox`, `outbox_dependencies`, `sync_checkpoints`, `sync_conflicts` absent).
- **0 public financial views** (`information_schema.views` = `0`).
- **19 foreign keys**, all `ON UPDATE RESTRICT ON DELETE RESTRICT` (`non_restrict_fks = 0`, zero hard-delete cascades).
- **2 partial unique indexes**: `uq_categories_user_system_key` and `uq_budgets_user_category_period_active`.
- **RLS enabled AND forced** on all 11 tables (`relrowsecurity = true`, `relforcerowsecurity = true`).
- **Exactly 11 RLS policies**: 1 `FOR SELECT TO authenticated` policy per table using `(((SELECT auth.uid()) IS NOT NULL) AND (user_id = (SELECT auth.uid())))`; zero `anon`, `public`, or DML policies.
- **Privileges**: `PUBLIC = false` (all privileges), `anon = false` (all privileges), `authenticated = SELECT only` (`INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER = false`).

### Hosted vs Local Platform Compatibility Findings
1. **Built-in `public.rls_auto_enable()` function**: Present on newly provisioned hosted Supabase projects (`owner: postgres`, `SECURITY DEFINER`, `search_path=pg_catalog`, return type `event_trigger`). Verified via live HTTPS `POST /rest/v1/rpc/rls_auto_enable` as both `anon` and `authenticated` (`Owner A`): rejected with HTTP 4xx — not callable as an RPC and cannot bypass ownership boundaries. Left completely unmodified.
2. **Tighter default `service_role` table privileges on hosted Supabase**: Unlike local Docker Supabase (where `service_role` receives automatic default privileges on new `public` tables), hosted Supabase (`17.12.0.002`) does not automatically grant `INSERT`/`DELETE` on newly created `public` tables to `service_role`. Rather than relaxing any grants on `cashflow-staging`, the hosted verification harness (`supabase/tests/hosted_security_test.mjs`) uses the table-owner `postgres` role strictly for atomic administrative fixture setup and exact-ID cleanup, while GoTrue Admin API (`apikey: sb_secret_...`) handles temporary QA user creation and deletion.

---

## 4. Actual Hosted Security Verification Results (`run=e6d6aa787d2e`)

Executed against `https://ccbskebmstxblwzcgaua.supabase.co` using `supabase/tests/hosted_security_test.mjs` (explicit opt-in `CASHFLOW_HOSTED_STAGING_OPT_IN=YES` + allowlisted ref `ccbskebmstxblwzcgaua`):

| Test Category | Role / Headers Used | Scope | Actual Result |
|---|---|---|---|
| **Anonymous Access Denial** | `apikey: sb_publishable_...` (no `Authorization` header) | `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `UPSERT` across all 11 tables | **55 / 55 PASS** — every request denied with HTTP 401/403 & PostgreSQL SQLSTATE `42501` (`permission denied`) |
| **Authenticated Owner Isolation** | `apikey: sb_publishable_...` + `Authorization: Bearer <GoTrue JWT>` (`Owner A` & `Owner B`) | Positive-control `GET` (all 11 tables × 2 owners) + bidirectional cross-owner direct UUID/PK lookup (all 11 tables × 2 directions) | **44 / 44 PASS** — each owner read exact own fixtures (`user_id = self`) and received `[]` (0 rows) on every foreign-owner lookup |
| **Unauthorized Direct Mutations** | `Owner A` & `Owner B` real GoTrue JWTs | Direct `INSERT` (own `user_id` & spoofed foreign `user_id`), `UPDATE` (own & foreign row), `DELETE` (own & foreign row), `UPSERT` (own & foreign) across all 11 domain & sync metadata tables | **154 / 154 PASS** — every direct mutation denied with HTTP 403 & SQLSTATE `42501` |
| **Post-Attack Fixture Immutability** | `Owner A` & `Owner B` positive-control reads | Verifies transaction amounts, versions, and `sync_counters.last_seq` untouched after all unauthorized requests | **1 / 1 PASS** |
| **Platform Function Non-Callability** | `anon` & `authenticated` (`Owner A`) | `POST /rest/v1/rpc/rls_auto_enable` | **2 / 2 PASS** — rejected with HTTP 4xx |
| **Total Hosted HTTP Security Checks** | — | — | **256 / 256 PASS (0 failed)** |

---

## 5. Actual Hosted Financial Schema Integrity Verification

Executed directly on hosted `cashflow-staging` PostgreSQL `17.12.0.002` via `supabase/tests/hosted_constraints_check.sql` inside a single `DO` block with automatic PostgreSQL subtransaction rollback (zero extensions installed, zero persistent rows):

- **25 / 25 constraint assertions PASS**:
  1. Valid baseline insert across `profiles`, `wallets`, `categories`, `transactions` (including `16:59:59.999Z` = `24 Nov WIB`, `17:00:00.000Z` = `25 Nov WIB`, and max `Rp1.000.000.000.000`), `budgets`, `safe_to_spend_configs`.
  2. Cross-owner composite FK rejections (`23503`) on `transactions` (foreign wallet & foreign category), `transfers` (foreign destination wallet), and `safe_to_spend_wallets` (foreign wallet).
  3. Invalid monetary amounts (`23514`): negative `initial_balance`, zero `transactions.amount`, and `1_000_000_000_001` (> Rp1T).
  4. Invalid enum values (`23514`): `wallets.type = 'crypto'`, `transactions.kind = 'transfer'`.
  5. Transfer integrity (`23514`): identical `source_wallet_id = destination_wallet_id`, positive `fee_amount` with `NULL fee_category_id`, and zero `fee_amount` with non-`NULL fee_category_id`.
  6. Budget uniqueness & period (`23505` / `23514`): duplicate active `(user_id, category_id, period_start)` rejected; non-1st-of-month `period_start = '2026-12-15'` rejected.
  7. System category protection (`23505` / `23514`): duplicate `transfer_fee` per owner rejected; archiving `transfer_fee` rejected.
  8. Single-root uniqueness (`23505`): duplicate `safe_to_spend_configs` and duplicate `profiles` per `user_id` rejected.
  9. `Asia/Jakarta` `occurred_on` midnight consistency (`23514`) on both `transactions` (`17:00:00.000Z` vs `2026-11-24`) and `transfers` (`16:59:59.999Z` vs `2026-11-25`).
  10. `ON DELETE RESTRICT` (`23503`): hard-deleting referenced wallet or category blocked.
  11. Cloud protocol integrity (`23514`): `version = 0` rejected; malformed `sync_operation_receipts.payload_hash` rejected.

**Boundary reminder:** Cross-row and transactional financial rules (category kind matching, server-clock future-date guards, `occurred_on >= opened_on`, archived-entity new-selection blocks, `±1_000_000_000_000_000` aggregate cap, per-owner `sync_counters` locking, version-checked conflicts, and idempotent receipts) remain **M6A server RPC scope**.

---

## 6. Cleanup Verification

Executed automatically in the `finally` block of `hosted_security_test.mjs` using exact fixture IDs in strict reverse foreign-key order (no `TRUNCATE`, no `DROP`, no `db reset`, no unscoped `DELETE`), followed by exact QA user deletion via GoTrue Admin API and post-cleanup read-only SQL verification:

| Post-Cleanup Check | Pre-Flight | Post-Cleanup | Status |
|---|---:|---:|:---:|
| `auth.users` count | `0` | `0` | Match (both temporary QA users deleted) |
| Total rows across all 11 `public` tables | `0` | `0` | Clean (all 11 tables at `0` rows) |
| `supabase_migrations.schema_migrations` count | `2` | `2` | Unchanged |
| Forced RLS tables in `public` | `11` | `11` | Unchanged |
| `authenticated` `SELECT` RLS policies | `11` | `11` | Unchanged |
| `anon` / `authenticated` DML grant violations | `0` | `0` | Unchanged |
| `supabase db push --remote --dry-run` | Up to date | Up to date | Zero pending migrations |

---

## 7. Credential Safety & Known Limitations

- **Credential handling:** Modern Supabase headers verified (`apikey: sb_publishable_...` for `anon`; `apikey: sb_publishable_...` + `Authorization: Bearer <GoTrue JWT>` for `authenticated`; `apikey: sb_secret_...` only for GoTrue admin QA user lifecycle). API keys were retrieved in-memory for the run and immediately unset; zero keys, passwords, JWTs, access tokens, or connection strings were written to disk, committed to Git, or logged.
- **Flutter untouched:** `mobile/`, Drift schema v1, generated Drift code, `pubspec.lock`, and `design/CashFlow.figcraft` (`2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`) were not modified. The **230 passing Flutter tests** are carried forward unchanged from baseline `9264bce`, while this hosted verification pass re-ran `flutter pub get --enforce-lockfile`, `dart format --output=none --set-exit-if-changed lib test` (139 files, 0 changes), and `flutter analyze --no-pub` (0 issues).
- **Known limitations / next steps:**
  - M5B (Flutter Email Authentication, Session Lifecycle, Account Switching Isolation, and Onboarding Ownership) has not started.
  - M6A (Audited Transactional Sync RPCs) has not started; direct client writes remain intentionally blocked (`42501`).
  - Remember to rotate or revoke any temporary Personal Access Token used for M5A CLI verification when no longer needed.
