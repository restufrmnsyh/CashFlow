# M5A — Supabase Database Foundation & Row-Level Security

**Status:** **Complete (8 December 2026)** — Both local disposable PostgreSQL 17 verification and hosted `cashflow-staging` (`ccbskebmstxblwzcgaua`) deployment, security regression (256 HTTP checks + 25 rolled-back SQL constraint assertions), and exact-ID cleanup have passed. See [M5A Hosted Verification](M5A_HOSTED_VERIFICATION.md). Overall **M5 (Authentication & Supabase Integration)** remains **in progress** (M5B and M5C pending).

**Baseline Git commit:** `a2c090e30daa31dd6dac8a09f8ba5a6d575ed2bd` (`a2c090e` — M4 Stabilization) · **M5A foundation checkpoint:** `9264bceae7342426b543ab9dd96728818b6917d9` (`9264bce`)

**Milestone split:**
- **M5A — Supabase Database Foundation & Row-Level Security** (complete — local & hosted `cashflow-staging` verified)
- **M5B — Flutter Email Authentication, Session Lifecycle & Onboarding Ownership** (pending)
- **M5C — Staging Auth Verification, Security Hardening & Google Sign-In Scope Decision** (pending)

---

## 1. Environment & Verification Toolchain

Executed on the Antigravity Linux x86_64 VM using a disposable local Docker-based Supabase stack (never linked to any remote or production project):

| Component | Verified Version |
|---|---|
| Supabase CLI | `3.5.0` (via `npx supabase`) |
| Docker Engine / Compose | `29.10.0` / `v5.8.0` |
| PostgreSQL (`supabase/postgres`) | `17.12.0.006` (PostgreSQL 17) |
| Supabase Auth (`supabase/gotrue`) | `v2.199.0` |
| Supabase Data API (`supabase/postgrest`) | `v16.6` |
| API Gateway (`supabase/kong`) | `2.8.1` |
| pgTAP runner (`supabase/pg_prove`) | `3.36` |
| Node.js (REST API security suite) | `v22.23.5` |
| Flutter / Dart (regression suite) | `3.50.0` / `3.14.0` |

---

## 2. Repository Files & Migration Inventory

| Path | Responsibility |
|---|---|
| `supabase/config.toml` | Standard local Supabase CLI configuration (`major_version = 17`, `local_smtp`, `public` schema only, email confirmations enabled, anonymous sign-ins disabled, `com.example.cashflow://auth-callback` redirect ready for M5B) |
| `supabase/migrations/20261208000001_m5a_cloud_schema.sql` | Creates all 8 cloud domain tables + 3 cloud-only sync metadata tables, CHECK constraints, composite same-owner `RESTRICT` foreign keys, partial unique indexes, and owner-scoped indexes |
| `supabase/migrations/20261208000002_m5a_rls_and_grants.sql` | Enables & forces RLS on all 11 tables, revokes all `PUBLIC`/`anon`/`authenticated` table privileges, grants `SELECT`-only to `authenticated`, and creates 11 owner-scoped `SELECT` RLS policies |
| `supabase/tests/01_schema_structure_test.sql` | pgTAP suite (82 assertions): exact 11 cloud tables, absence of 5 device-only tables / public views / password columns / balance cache / `SECURITY DEFINER` RPCs, types, indexes, forced RLS, policies, grants, and `RESTRICT` FKs |
| `supabase/tests/02_schema_integrity_test.sql` | pgTAP suite (47 assertions): monetary bounds (`1..1T` / `0..1T`), enums, `version >= 1`, trimmed names, note lengths, transfer distinct wallets & fee consistency, system `transfer_fee` protection & uniqueness, partial unique active budgets, single Safe-to-Spend root, cross-owner composite FK rejection, `Asia/Jakarta` `occurred_on` midnight boundaries, archive/tombstone preservation, `ON DELETE RESTRICT`, and sync metadata checks |
| `supabase/tests/03_rls_security_test.sql` | pgTAP suite (88 assertions): two isolated owners (`Owner A`, `Owner B`) across all 11 tables verifying `anon` read/write denial, `authenticated` NULL-`auth.uid()` zero visibility, strict `Owner A` / `Owner B` read isolation, and `42501` denial on direct `INSERT` (own & spoofed), `UPDATE`, `DELETE`, and `UPSERT` |
| `supabase/tests/rest_api_security_test.mjs` | Real HTTP PostgREST + GoTrue + Kong security suite (46 checks) using real GoTrue-issued JWTs and publishable key without hardcoded secrets |
| `.env.example` | Safe placeholder template containing only `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` |
| `.gitignore` | Updated to ignore `supabase/.temp/` and `supabase/.branches/` alongside existing `.env*`, signing keys, and SQLite files |

---

## 3. Cloud Database Schema & Local/Cloud Boundary

### Included Cloud Tables (11 tables in `public`)

**Domain Tables (8):**
1. `public.profiles` — `UNIQUE (user_id)`, `UNIQUE (user_id, id)`, `currency = 'IDR'`, `accounting_timezone = 'Asia/Jakarta'`, `appearance IN ('light', 'dark')`, no password column (email/password managed by `auth.users`).
2. `public.wallets` — `type IN ('cash', 'bank', 'ewallet')`, `initial_balance BIGINT [0..1T]`, `opened_on DATE`, `icon_key IN ('wallet', 'bank', 'cash')`, `color_key IN ('indigo', 'green', 'red', 'amber')`, `archived_at`, no balance cache column.
3. `public.categories` — `kind IN ('income', 'expense')`, `icon_key IN ('food', 'shopping', 'transport', 'briefcase', 'income', 'expense', 'transfer')`, `system_key IN ('transfer_fee')` nullable, partial `UNIQUE (user_id, system_key) WHERE system_key IS NOT NULL`, system-category protection (`kind = 'expense' AND archived_at IS NULL AND deleted_at IS NULL`).
4. `public.transactions` — `kind IN ('income', 'expense')`, `amount BIGINT [1..1T]`, `occurred_at TIMESTAMPTZ(3)`, `occurred_on DATE` matching fixed UTC+7 Jakarta date, `note <= 500`, `negative_balance_confirmed BOOLEAN`, same-owner composite FKs to `wallets` and `categories`.
5. `public.transfers` — canonical single record with `source_wallet_id <> destination_wallet_id`, `amount BIGINT [1..1T]`, `fee_amount BIGINT [0..1T]`, nullable `fee_category_id` consistent with `fee_amount`, `occurred_at`/`occurred_on` Jakarta check, same-owner composite FKs to source wallet, destination wallet, and fee category.
6. `public.budgets` — `period_start DATE` (`EXTRACT(DAY FROM period_start) = 1`), `limit_amount BIGINT [1..1T]`, partial `UNIQUE (user_id, category_id, period_start) WHERE deleted_at IS NULL`, same-owner composite FK to `categories`.
7. `public.safe_to_spend_configs` — `UNIQUE (user_id)` single stable aggregate root per owner, `selection_mode IN ('all_active', 'selected')`, `planned_obligations` & `emergency_reserve` `BIGINT [0..1T]`, `next_income_on DATE`.
8. `public.safe_to_spend_wallets` — child aggregate membership table, `PRIMARY KEY (user_id, config_id, wallet_id)`, same-owner composite FKs to `safe_to_spend_configs` and `wallets`.

**Cloud-Only Sync Protocol Metadata Tables (3):**
9. `public.sync_counters` — `PRIMARY KEY (user_id)`, `last_seq BIGINT >= 0 DEFAULT 0`.
10. `public.sync_changes` — `PRIMARY KEY (user_id, seq)` (`seq > 0`), allowlisted `entity_type`, `entity_id UUID`, `version BIGINT > 0`, `payload JSONB` (object), `deleted_at TIMESTAMPTZ(3)`, `committed_at TIMESTAMPTZ(3)`.
11. `public.sync_operation_receipts` — `PRIMARY KEY (user_id, operation_id)`, 64-char lowercase hex SHA-256 `payload_hash`, `outcome IN ('accepted', 'conflict', 'rejected')`, allowlisted `entity_type`, `entity_id UUID`, `server_version BIGINT >= 0`, `response JSONB` (object), `created_at TIMESTAMPTZ(3)`.

### Explicitly Excluded from Cloud
- **Device-only Drift/SQLite tables (5):** `entity_sync_state`, `sync_outbox`, `outbox_dependencies`, `sync_checkpoints`, `sync_conflicts` remain strictly local in `mobile/lib/core/database/schema/sync_tables.drift`.
- **Public financial views:** `wallet_movements`, `expense_events`, and `activity_events` are NOT created as public cloud views in M5A (preventing accidental RLS bypass on views and preserving local derivation).

---

## 4. Drift SQLite to PostgreSQL Mapping

| Logical Contract | Drift / SQLite (Local v1) | Supabase PostgreSQL (M5A) |
|---|---|---|
| UUID | `TEXT` + 36-char lowercase `GLOB` check | `uuid` |
| Money / version / seq | `INTEGER` + `typeof() = 'integer'` | `bigint` |
| Instant | `INTEGER` UTC epoch milliseconds | `timestamptz(3)` |
| Local accounting date | `TEXT` (`YYYY-MM-DD`, `date(col) = col`) | `date` |
| Boolean | `INTEGER` (`0` / `1`) | `boolean` (`false` / `true`) |
| Enum | `TEXT` + `CHECK (... IN (...))` | `text` + `CHECK (... IN (...))` |
| JSON payload | `TEXT` + `json_valid(...) = 1` | `jsonb` + `jsonb_typeof(...) = 'object'` |
| Root `version` | `>= 0` (`0` = local unacknowledged) | `>= 1` (`DEFAULT 1`, server-incremented) |
| Owner reference | `user_id` validated per DB file | `user_id REFERENCES auth.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT` |
| Same-owner child FK | Composite `(user_id, ref_id) RESTRICT` | Composite `(user_id, ref_id) ON UPDATE RESTRICT ON DELETE RESTRICT` |
| Jakarta `occurred_on` | Validated in M2B repositories (`UTC+7`) | Enforced via `CHECK ((((occurred_at AT TIME ZONE 'UTC') + INTERVAL '7 hours')::date) = occurred_on)` |

---

## 5. Constraints vs Cross-Row Rules Reserved for M6A RPCs

### Enforced Directly in PostgreSQL (M5A)
- Integer IDR types (`bigint`) and individual bounds (`[1..1_000_000_000_000]` or `[0..1_000_000_000_000]`).
- Trimmed non-empty names (`1..80` chars) and bounded notes (`<= 500` chars).
- Exact enum & canonical wallet/category `icon_key` allowlists matching `cashflow_constants.dart`.
- Distinct transfer wallets (`source_wallet_id <> destination_wallet_id`) and transfer fee/category presence consistency.
- System `transfer_fee` category protection (expense only, cannot be archived/tombstoned, max one per owner).
- Monthly budget first-of-month date (`EXTRACT(DAY FROM period_start) = 1`) and partial unique active budget per `(user_id, category_id, period_start) WHERE deleted_at IS NULL`.
- Single `profiles` and single `safe_to_spend_configs` root per owner (`UNIQUE (user_id)`).
- Composite same-owner `RESTRICT` foreign keys on all child relationships and `auth.users` (zero hard-delete cascades).
- Exact fixed UTC+7 (`Asia/Jakarta`) `occurred_on` vs `occurred_at` consistency on `transactions` and `transfers`.
- Cloud `version >= 1`, `sync_counters.last_seq >= 0`, `sync_changes.seq > 0`, and 64-char hex `sync_operation_receipts.payload_hash`.

### Cross-Row & Transactional Invariants Deferred to M6A Server RPCs
Standard PostgreSQL `CHECK`/`FK`/`UNIQUE` constraints cannot enforce cross-table or time-dependent business rules; **cloud financial integrity is NOT complete until M6A RPCs validate all of the following inside a single per-owner locked transaction**:
1. `transactions.kind` must match the referenced `categories.kind`.
2. `transfers.fee_category_id` (when `fee_amount > 0`) must reference the owner's `categories.system_key = 'transfer_fee'` (`kind = 'expense'`).
3. `budgets.category_id` must reference an `expense` category (`categories.kind = 'expense'`).
4. `occurred_at` / `occurred_on` and `wallets.opened_on` must not be in the future (canonical server `Asia/Jakarta` clock); movement `occurred_on` must be `>= wallets.opened_on` (both source and destination wallets for transfers), and editing `wallets.opened_on` cannot place it after existing non-deleted movements.
5. New transactions, transfers, budgets, and `safe_to_spend_wallets` cannot newly select archived or tombstoned wallets/categories (while edits to non-reference fields on existing historical rows may retain archived references).
6. `categories.kind` is immutable once referenced; wallets and categories cannot be tombstoned while referenced.
7. `profiles.onboarding_completed_at` may be set only after both a profile and at least one active wallet exist.
8. `safe_to_spend_configs` in `selected` mode requires at least one active wallet in `safe_to_spend_wallets` on save, whereas `all_active` mode holds zero explicit child rows.
9. Checked aggregate cap (`±1_000_000_000_000_000`), version-checked optimistic concurrency (`base_version`), structural conflict reporting (distinct-UUID budget/profile/system-category collisions), atomic `sync_counters` row lock (`SELECT ... FOR UPDATE`), `sync_changes` journal append, and `sync_operation_receipts` idempotency.

---

## 6. Row-Level Security, Grants & M6A RPC Security Plan

### Active M5A Security Posture
- **Forced RLS:** `ENABLE ROW LEVEL SECURITY` and `FORCE ROW LEVEL SECURITY` active on all 11 tables.
- **Explicit Privilege Lockdown:** `REVOKE ALL PRIVILEGES` from `PUBLIC`, `anon`, and `authenticated` on all 11 tables, followed by `GRANT SELECT` to `authenticated` only.
- **Owner-Scoped Read Policies:** 11 `FOR SELECT TO authenticated` policies with `USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()))`.
- **Zero Anonymous Access:** `anon` has zero table privileges and zero RLS policies (`42501 permission denied`).
- **Zero Direct Client Writes:** Neither `authenticated` nor `anon` has `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, or `TRIGGER` privileges, and zero DML RLS policies exist. Direct `INSERT`, `UPDATE`, `DELETE`, and `UPSERT` fail with `42501` at both PostgreSQL role and PostgREST API layers.
- **No Unaudited Functions or Views:** Zero `SECURITY DEFINER` RPCs and zero public views exist in `public`.

### Planned M6A RPC Security Contract (Not Implemented in M5A)
When M6A introduces cloud sync RPCs (push mutation & pull changes):
- Derive owner strictly from verified `auth.uid()`; reject NULL/unauthenticated callers and reject any client-supplied `user_id` mismatch.
- Use least-privilege definer ownership if DML is encapsulated, with explicit `SET search_path = ''`, fully qualified object names (`public.*`, `auth.*`), zero dynamic SQL, and `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon; GRANT EXECUTE ... TO authenticated;`.
- Validate ownership of every referenced entity UUID inside the transaction (never rely on RLS alone inside `SECURITY DEFINER`).
- Acquire `SELECT last_seq FROM public.sync_counters WHERE user_id = v_uid FOR UPDATE` before checking receipts, validating versions/business rules, mutating domain aggregates, appending `sync_changes`, and inserting durable `sync_operation_receipts` atomically.

---

## 7. Actual Local Verification Results (8 December 2026)

| Check | Scope | Actual Result |
|---|---|---|
| `npx supabase start -x realtime,storage-api,imgproxy,mailpit,postgres-meta,studio,edge-runtime,logflare,vector,supavisor` | Disposable local PG 17.12 + GoTrue + PostgREST + Kong | Exit 0; both M5A migrations applied cleanly with zero warnings |
| `npx supabase db reset` | Clean empty-DB migration reproducibility | Exit 0; both M5A migrations reapplied cleanly |
| `npx supabase test db` | pgTAP (`01_schema_structure_test.sql`, `02_schema_integrity_test.sql`, `03_rls_security_test.sql`) | Exit 0; **3 files, 217/217 tests PASS** (82 structure/grants + 47 schema integrity + 88 RLS/isolation/DML denial) |
| `node supabase/tests/rest_api_security_test.mjs` | Real HTTP PostgREST + GoTrue + Kong with publishable key & Owner A/B JWTs | Exit 0; **46/46 REST API security checks PASS** (`42501` denial for `anon` and all direct authenticated DML; strict Owner A/B isolation across all 11 tables) |
| `flutter pub get --enforce-lockfile` | Flutter dependency lockfile protection | Exit 0; zero dependency or lockfile changes |
| `dart format --output=none --set-exit-if-changed lib test` | Flutter formatting | Exit 0; 139 files, zero changes |
| `flutter analyze --no-pub` | Flutter static analysis | Exit 0; zero issues |
| `flutter test --no-pub` | Full Flutter M1–M4S regression suite | Exit 0; **230/230 passed**, 0 failed |
| Frozen design `design/CashFlow.figcraft` | Integrity checksum | Unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| Drift schema v1 & M3/M4 Stabilization protections | `mobile/lib/core/database/schema/`, `app_database.g.dart`, `drift_schema_v1.json`, `NegativeBalanceConsent`, `CashFlowFeedbackHost` | Unchanged |

### Local vs Hosted Staging Status
- **Local backend foundation:** **COMPLETE & VERIFIED** (217 pgTAP assertions + 46 real PostgREST/GoTrue HTTP security assertions passing on disposable PostgreSQL 17.12).
- **Hosted staging setup:** **COMPLETE** (`cashflow-staging` / `ccbskebmstxblwzcgaua`, `ap-southeast-1`, PostgreSQL `17.12.0.002`, both M5A migrations deployed cleanly).
- **Actual hosted staging verification:** **COMPLETE & VERIFIED** (**256/256** hosted HTTPS PostgREST/GoTrue security checks + **25/25** rolled-back SQL constraint assertions + verified zero-row/zero-QA-user cleanup). See [M5A Hosted Verification](M5A_HOSTED_VERIFICATION.md).

---

## 8. Secret Management & `.gitignore` Audit

- Public client configuration uses `SUPABASE_URL` and the modern **Publishable key** (`sb_publishable_...`), templated in `.env.example` with placeholder values only. Per official Supabase documentation (November 2026), legacy `anon` and `service_role` keys are scheduled for deprecation in early 2027 in favor of `sb_publishable_...` (safe for client with RLS enabled) and `sb_secret_...` (server-only, bypasses RLS).
- **Never commit or ship in Flutter:** `sb_secret_...`, legacy `service_role` JWT, database passwords, Supabase personal access tokens, SMTP credentials, Google OAuth client secrets, or Android signing keys.
- `.gitignore` excludes `.env`, `.env.*` (except `!.env.example`), `*.env`, `*.local.json`, `supabase/.temp/`, `supabase/.branches/`, signing files, and local SQLite databases.
- Repository scan confirmed zero secrets, tokens, passwords, or private keys in tracked or untracked M5A files.

---

## 9. Panduan Setup Supabase Staging untuk Pengguna (Handoff M5B)

Ikuti langkah berikut pada akun Supabase Anda (tidak perlu layanan berbayar atau pembelian domain):

### A. Ringkasan Batasan Supabase Free Plan (Dokumen Resmi Supabase)
- **Jumlah proyek aktif:** Maksimal **2 proyek Free Plan aktif** lintas seluruh organisasi tempat Anda menjadi Owner/Admin (proyek yang di-pause tidak dihitung).
- **Project pausing:** Proyek Free Plan dapat di-pause otomatis jika tidak ada aktivitas database yang memadai selama 1 minggu (dapat di-restore dari dashboard).
- **Compute & Database:** Instance **Nano**, kuota database **500 MB per proyek** (fixed disk 2 GB tanpa autoscaling; read-only di 95%).
- **Auth & Egress:** **50.000 Monthly Active Users (MAU)**, **5 GB egress**, **1 GB storage**, **500.000 Edge Function invocations**.
- **Catatan biaya:** Tidak ada tagihan otomatis pada Free Plan.

### B. Membuat Proyek Staging CashFlow
1. Buka [https://supabase.com/dashboard](https://supabase.com/dashboard) dan login (atau buat akun gratis).
2. Buat organisasi (Free Plan) lalu klik **New project**:
   - **Name:** `cashflow-staging` (khusus staging/pengembangan, bukan produksi).
   - **Database Password:** Buat password kuat acak dan simpan **hanya** di password manager pribadi (jangan simpan di repository Git).
   - **Region:** Pilih **Southeast Asia (Singapore) — `ap-southeast-1`** (terdekat untuk Indonesia / `Asia/Jakarta`). **Penting:** Region tidak dapat diubah setelah proyek dibuat.
   - **PostgreSQL version:** Gunakan versi default terbaru (PostgreSQL 17, sesuai `supabase/config.toml`).
3. Tunggu hingga provisioning proyek selesai.

### C. Mengambil Konfigurasi Client yang Aman
1. Buka **Project Settings → API Keys** (atau tombol **Connect** pada dashboard):
   - Salin **Project URL** (`https://<project-ref>.supabase.co`).
   - Salin **Publishable key** (`sb_publishable_...`).
2. Simpan keduanya di file lokal yang diabaikan Git (mis. `.env.local` dari `.env.example`) atau masukkan lewat `--dart-define` saat M5B dimulai.
3. **JANGAN** menyalin **Secret key** (`sb_secret_...`) atau legacy `service_role` key ke kode Flutter, `.env.example`, log, atau commit Git.

### D. Menjalankan Migration & Uji Keamanan pada Staging (Setelah Anda Menyetujui)
Jalankan dari root repository menggunakan Supabase CLI setelah proyek staging siap:
```bash
# 1. Login CLI (hanya di mesin lokal Anda)
npx supabase login

# 2. Tautkan proyek staging (ganti <STAGING_PROJECT_REF>)
npx supabase link --project-ref <STAGING_PROJECT_REF>

# 3. Preview migration sebelum push (dry-run)
npx supabase db push --dry-run

# 4. Terapkan migration M5A ke staging setelah dry-run sesuai
npx supabase db push
```
Setelah migration diterapkan ke staging, verifikasi keamanan pada staging dengan:
1. Memastikan di Supabase Dashboard (**Table Editor / Authentication → Policies**) bahwa ke-11 tabel memiliki **RLS Enabled**, hanya ada 11 policy `SELECT` untuk `authenticated`, dan tidak ada policy `anon` atau DML.
2. Menjalankan uji REST API terisolasi terhadap staging menggunakan dua akun uji staging (`supabase/tests/rest_api_security_test.mjs`) dari lingkungan lokal yang aman (tanpa menyimpan secret key di repo).

### E. Persiapan Email Authentication untuk M5B
Sebelum memulai implementasi Flutter M5B:
1. Di **Authentication → Providers → Email**: pastikan **Enable Email provider** dan **Confirm email** aktif (cocok dengan `supabase/config.toml`).
2. Di **Authentication → URL Configuration**:
   - Tambahkan Redirect URL aplikasi Android sementara: `com.example.cashflow://auth-callback` (perbarui bila release `applicationId` ditetapkan sebelum M7).
3. Di **Authentication → Email Templates**: tinjau template **Confirm signup** dan **Reset password** agar sesuai dengan alur verifikasi/recovery M5B (periksa apakah menggunakan 6-digit OTP `{{ .Token }}` atau deep link callback sebelum membekukan UI M5B).
4. **Rate limits bawaan SMTP Free Plan:** Supabase built-in email memiliki rate limit ketat untuk pengujian pengembangan; untuk uji intensif di M5B gunakan akun uji terbatas atau custom SMTP staging nanti bila dibutuhkan.
