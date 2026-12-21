# M6B — Android and Hosted Staging Verification

**Status:** **M6B development sign-off PASS (21 December 2026); production release sign-off and M6C conflict resolution remain pending.**

Hosted `cashflow-staging` migration deployment (`HOSTED_DEPLOY_PASS`) and native Android staging QA (`ANDROID_QA_PASS`) verified initial cloud replay from an empty SQLite database, full 12-entity financial reconciliation, Sync Center light/dark/offline behavior, and idempotent incremental pull against the untouched 13-op M6A QA fixture. **M6C** (manual conflict comparison UI & `accept_remote`), **M6D** (background/realtime sync), and **M7** (production release sign-off) have not started. [M6B local implementation & test report](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md) · [Reviewed native captures](../design/implementation/m6b-runtime/README.md) · [JSON manifest](../design/implementation/m6b-runtime/manifest.json)

## 1. Hosted `cashflow-staging` Deployment (`HOSTED_DEPLOY_PASS`)

Target project: `cashflow-staging` (project ref `ccbskebmstxblwzcgaua`, PostgreSQL `17.12`).

| Check | Verified result |
| --- | --- |
| Pre-deploy logical backup | Custom-format PostgreSQL 17.12 backup verified at **210,248 bytes** / **171 TOC entries** in local non-committed scratch storage and removed cleanly after verification. |
| Additive migration | `supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql` applied cleanly (`4` migrations total: M5A `20261208000001`, `20261208000002`, M6A `20261216000001`, M6B `20261218000001`). |
| Least-privilege role & security probes | `cashflow_sync_reader` (`NOLOGIN NOBYPASSRLS`) column-scoped `SELECT`-only grants under `FORCE ROW LEVEL SECURITY` verified; live read-only role denial probes (`anon`, non-allowlisted owner, write-privilege absence) passed. |
| M6A QA fixture preservation | Untouched: `1` active QA owner in `cashflow_sync.sync_authorized_owners`, `13` accepted receipts, `13` contiguous journal rows (`seq 1..13`), owner counter `13`, and `12` root entities. |

## 2. Native Android Staging QA (`ANDROID_QA_PASS`)

- **Device / Emulator:** `CashFlow_M0_API_30` (Android 11 / **API 30**, `x86_64`, `-gpu host`, captured at `960 × 1600` px).
- **Build & baseline:** Debug staging APK only (`mobile/build/app/outputs/flutter-apk/app-debug.apk`, built from `d8df2de1efad4ab841aa0fa90fd84dcfc119243c`); no release or production build was created. Clean install + `pm clear com.restufrmnsyh.cashflow` verified empty storage (`FRESH_EMPTY_DB`) before sign-in.
- **Exact `--dart-define` flags (values redacted):**
  - `CASHFLOW_ENV=staging`
  - `SUPABASE_URL=<redacted>`
  - `SUPABASE_PUBLISHABLE_KEY=<redacted>`
  - `CASHFLOW_M6A_ENABLE_STAGING_PUSH=true`
  - `CASHFLOW_M6A_AUTHORIZED_STAGING_OWNER_IDS=<redacted>`
  - `CASHFLOW_M6B_ENABLE_STAGING_PULL=true`
  - `CASHFLOW_M6B_AUTHORIZED_STAGING_OWNER_IDS=<redacted>`

### Scenario Results (Strictly Read-Only Against the 13-Op QA Fixture)

| Scenario | Verdict | Verified observations |
| --- | --- | --- |
| **A. Initial cloud replay from empty DB** | **PASS** | Signed in on fresh empty SQLite storage; M6B bootstrap replayed through high-water `13` (`sync_checkpoints`: `cursor=13`, `bootstrap_high_water=13`, `initialized=1`, `last_pull_at=2026-12-21T09:19:09+07:00`) and landed directly on **Beranda**, bypassing empty-wallet onboarding. Cold start restored cleanly (`1053 ms`). |
| **B. 12-entity financial reconciliation** | **PASS** | Read-only SQLite + UI reconciliation matched all `12` root entities (`1` profile `v2`, `2` wallets, `3` categories, `3` transactions, `1` canonical transfer, `1` budget, `1` Safe-to-Spend config; `entity_sync_state=12`, `dirty=0`). |
| **C. Sync Center UI, dark mode, offline & idempotent pull** | **PASS** | Cursor `13` / `13 dari 13`, `WIB` timestamp (`21/12/2026 09:19 WIB` → `21/12/2026 09:46 WIB`), honest M6C notice (no premature `"Tersinkron"` claim), light & dark mode readability with zero overflow, offline ledger readability + honest transport error handling, and clean idempotent manual refresh (`Operasi diunggah: 0`, `0` duplicates). |
| **D. Sanitized screenshot evidence** | **PASS** | 8 PNG captures archived under `design/implementation/m6b-runtime/` with verified zero EXIF/tEXt metadata and zero personal email, tokens, keys, or UUIDs. |

### Reconciled On-Device Financial Totals

| Financial metric | Reconciled Android UI & SQLite |
| --- | ---: |
| Tunai QA | Rp525.000 (`initial_balance` Rp500.000) |
| Bank QA | Rp2.797.500 (`initial_balance` Rp1.000.000) |
| Total saldo | Rp3.322.500 |
| Pemasukan (`Des 2026`*) | Rp2.000.000 (`Gaji QA`, `2026-12-15`) |
| Pengeluaran (`Des 2026`*) | Rp177.500 (`Makan QA` Rp150.000 + Rp25.000 + fee Rp2.500) |
| Budget Makan QA | Rp175.000 / Rp300.000 (`58,3%`, sisa Rp125.000; unbudgeted Rp2.500) |
| Transaksi & Transfer kanonik | 3 transaksi + 1 transfer (`Bank QA → Tunai QA` Rp200.000, biaya Rp2.500 dihitung sekali) |
| Safe-to-Spend | `all_active`, `planned_obligations` Rp300.000, `emergency_reserve` Rp47.500, `next_income_on` `2026-12-25`, batas harian Rp743.750 (`Sisa 4 hari`) |

- **Hosted fixture month note:** The live `cashflow-staging` M6A QA fixture records its entries on `2026-12-15` (`Des 2026`), whereas the local two-client E2E unit fixture uses `Nov 2026`; every integer IDR total, wallet balance, budget ratio, canonical transfer fee, and Safe-to-Spend field matches identically.
- **Offline CTA note:** With airplane mode enabled (`Active default network: none`), cold-starting CashFlow kept the entire recovered ledger readable offline on **Beranda** (`Rp3.322.500`). Because the cached session JWT from sign-in (`09:19 WIB`) was still unexpired (`< 1 h`), `SupabaseAuthAdapter.restoreSession()` resolved locally as `authenticated` rather than `offlineReturningOwner`; tapping `"Perbarui data cloud"` therefore exercised the transport-level network failure path (`"Sinkronisasi gagal sementara"` / `"Gagal mengambil perubahan cloud. Periksa koneksi dan coba lagi."`) without corrupting local state, cursor (`13`), or outbox (`0`). Hiding the manual CTA when `AuthStatus.offlineReturningOwner` is active (expired JWT offline cold start) remains verified by unit/widget tests in `mobile/test/features/synchronization/m6b_pull_worker_test.dart`.
- **Post-QA integrity:** `0` pending outbox rows (`sync_outbox=0`, `outbox_dependencies=0`), `0` open conflicts (`sync_conflicts=0`), `0` dirty entities, `last_push_at=null`, and `0` unintended hosted mutations.

## 3. Sanitized Evidence Archive

Archived under [`design/implementation/m6b-runtime/`](../design/implementation/m6b-runtime/README.md) with checksums in [`manifest.json`](../design/implementation/m6b-runtime/manifest.json):

| Capture | Dimensions | Verified content |
| --- | --- | --- |
| [01-beranda-light.png](../design/implementation/m6b-runtime/01-beranda-light.png) | 960 × 1600 | Beranda light mode (`Rp3.322.500`, `Tunai QA Rp525.000`, `Bank QA Rp2.797.500`, `Des 2026`) |
| [02-anggaran-light.png](../design/implementation/m6b-runtime/02-anggaran-light.png) | 960 × 1600 | Anggaran light mode (`Makan QA Rp175.000 / Rp300.000`, `58,3%`, unbudgeted `Rp2.500`) |
| [03-aktivitas-light.png](../design/implementation/m6b-runtime/03-aktivitas-light.png) | 960 × 1600 | Aktivitas light mode (`-Rp25.000`, canonical transfer `Rp200.000 · Biaya Rp2.500`, `-Rp150.000`) |
| [04-sync-center-light.png](../design/implementation/m6b-runtime/04-sync-center-light.png) | 960 × 1600 | Sync Center light mode (`Data cloud tersedia`, `Kursor 13 • 21/12/2026 09:19 WIB`, M6C notice) |
| [05-sync-center-dark.png](../design/implementation/m6b-runtime/05-sync-center-dark.png) | 960 × 1600 | Sync Center dark mode (high contrast, zero overflow) |
| [06-sync-center-offline.png](../design/implementation/m6b-runtime/06-sync-center-offline.png) | 960 × 1600 | Sync Center with airplane mode active (honest network error banner, `0` pending) |
| [07-sync-center-after-refresh.png](../design/implementation/m6b-runtime/07-sync-center-after-refresh.png) | 960 × 1600 | Sync Center after network restore & idempotent manual pull (`Operasi diunggah: 0`) |
| [08-sync-center-details-light.png](../design/implementation/m6b-runtime/08-sync-center-details-light.png) | 960 × 1600 | Scrolled Sync Center (`Kursor perubahan cloud: 13 dari 13`, `Pemeriksaan cloud terakhir: 21/12/2026 09:43 WIB`) |

## 4. Remaining Boundaries

- **M6C** (manual conflict comparison UI `/account/sync/conflicts/:id`, `accept_remote` RPC, uniqueness remapping, tombstone restoration, `.pull-conflicts/` review UI) has not started.
- **M6D** (background scheduling, realtime triggers, retention design) and **M7** (physical-device acceptance & production release sign-off) remain pending; production and release builds keep M6A push and M6B pull unconditionally disabled.
