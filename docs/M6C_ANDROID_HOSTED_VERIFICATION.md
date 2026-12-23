# M6C — Android and Hosted Staging Verification

**Status:** **M6C development sign-off PASS (23 December 2026); M6D (background/realtime sync) and M7 (production release sign-off) remain pending.**

Hosted `cashflow-staging` migration deployment (`HOSTED_DEPLOY_PASS`) and native Android staging QA (`ANDROID_QA_PASS`) verified the additive M6C conflict-resolution migration, the unlocked **`"Tersinkron"`** status gate when M6A + M6B + M6C are enabled with zero pending/conflict/rejected/pull-conflict items, offline honest failure and idempotent refresh recovery, and fail-closed conflict route guards against the untouched 13-op QA fixture. **M6D** has not started, and **M7** production release sign-off remains pending. [M6C local implementation & two-client E2E report](M6C_CONFLICT_RESOLUTION.md) · [Reviewed native captures](../design/implementation/m6c-runtime/README.md) · [JSON manifest](../design/implementation/m6c-runtime/manifest.json)

## 1. Hosted `cashflow-staging` Deployment (`HOSTED_DEPLOY_PASS`)

Target project: `cashflow-staging` (project ref `ccbskebmstxblwzcgaua`, PostgreSQL `17.12`).

| Check | Verified result |
| --- | --- |
| Pre-deploy logical backup | Custom-format PostgreSQL 17.12 backup verified at **218,387 bytes** / **175 TOC entries** in local non-committed scratch storage and removed cleanly after verification. |
| Additive migration | `supabase/migrations/20261221000001_m6c_sync_conflict_resolution.sql` applied cleanly (exact `5` migrations total: M5A `20261208000001`, `20261208000002`, M6A `20261216000001`, M6B `20261218000001`, M6C `20261221000001`). |
| Security & least-privilege probes | Private helper `cashflow_sync.handle_accept_remote` verified non-exposed and denied to client roles (`anon`/`authenticated`/`PUBLIC`); live read-only role denial probes passed. |
| QA fixture preservation | Untouched: `1` active QA owner in `cashflow_sync.sync_authorized_owners`, `13` accepted receipts, `13` contiguous journal rows (`seq 1..13`), owner counter `13`, and `12` root entities. |

## 2. Native Android Staging QA (`ANDROID_QA_PASS`)

- **Device / Emulator:** `CashFlow_M0_API_30` (Android 11 / **API 30**, `x86_64`, `-gpu host`, `sys.boot_completed=1`, captured at `960 × 1600` px).
- **Build & baseline:** Debug staging APK only (`mobile/build/app/outputs/flutter-apk/app-debug.apk`, built from `c353ce2cbc08c76075199394c585f8347835f59e`); no release or production build was created. Clean install + `pm clear com.restufrmnsyh.cashflow` verified empty storage (`FRESH_EMPTY_DB`) before sign-in.
- **Exact `--dart-define` flags (values redacted):**
  - `CASHFLOW_ENV=staging`
  - `SUPABASE_URL=<redacted>`
  - `SUPABASE_PUBLISHABLE_KEY=<redacted>`
  - `CASHFLOW_M6A_ENABLE_STAGING_PUSH=true`
  - `CASHFLOW_M6A_AUTHORIZED_STAGING_OWNER_IDS=<redacted>`
  - `CASHFLOW_M6B_ENABLE_STAGING_PULL=true`
  - `CASHFLOW_M6B_AUTHORIZED_STAGING_OWNER_IDS=<redacted>`
  - `CASHFLOW_M6C_ENABLE_STAGING_CONFLICT_RESOLUTION=true`
  - `CASHFLOW_M6C_AUTHORIZED_STAGING_OWNER_IDS=<redacted>`

### Scenario Results (Strictly Read-Only Against the 13-Op QA Fixture)

| Scenario | Verdict | Verified observations |
| --- | --- | --- |
| **A. Initial replay & financial reconciliation** | **PASS** | Signed in from cleared empty SQLite DB; replay completed through `13 / 13` (`cursor=13`, `bootstrap_high_water=13`, `initialized=1`, `last_pull_at=2026-12-23T08:37:19+07:00`) and landed directly on **Beranda**. Read-only SQLite + UI inspection confirmed all `12` entities (`entity_sync_state=12`, `dirty=0`), `0` pending outbox ops, `0` conflicts, and `0` `.pull-conflicts/` evidence files. |
| **B. M6C `"Tersinkron"` status gate & Sync Center UI** | **PASS** | Primary status displays **`"Tersinkron"`** (`Kursor 13 • 23/12/2026 08:37 WIB`) with M6C copy (`"Seluruh catatan perangkat dan cloud telah selaras tanpa perubahan tertunda maupun konflik."`) and zero leftover M6B-only `"Penyelesaian konflik penuh tersedia pada M6C."` placeholder copy. Light & dark modes passed with crisp contrast and zero overflow. Under airplane mode (`Active default network: none`), cold-start kept the recovered ledger readable offline (`Beranda Rp3.322.500`) and tapping `"Perbarui data cloud"` failed honestly (`"Sinkronisasi gagal sementara"` / `"Gagal mengambil perubahan cloud. Periksa koneksi dan coba lagi."`) leaving `cursor=13` and `outbox=0`. Restoring network + manual refresh completed idempotently (`"Perubahan cloud selesai diperiksa. Operasi diunggah: 0."`), returning cleanly to **`"Tersinkron"`** (`23/12/2026 08:39 WIB`, `13 dari 13`, `0` duplicates, `0` pending). |
| **C. Conflict route fail-closed guard** | **PASS** | External `VIEW` intent targeting `/account/sync/conflicts/<missing-uuid>` was rejected fail-closed at the Android Intent boundary (`unable to resolve Intent`, since `AndroidManifest.xml` exposes only the exact PKCE `auth-callback` host). Cold-start launch with `--es route "/account/sync/conflicts/<missing-uuid>"` was intercepted fail-closed by the auth/bootstrap guard back to **Beranda** with zero crashes (`AndroidRuntime:E` empty, zero Dart exceptions). In-app missing/foreign/invalid conflict UUID handling on `SyncConflictScreen` remains verified in `mobile/test/features/synchronization/m6c_conflict_resolution_test.dart`. |
| **D. Sanitized screenshot evidence** | **PASS** | All 5 PNG captures archived under `design/implementation/m6c-runtime/` with verified zero EXIF/tEXt/iTXt/zTXt/tIME metadata and zero personal email, tokens, keys, or UUIDs. |

### Reconciled On-Device Financial Totals

| Financial metric | Reconciled Android UI & SQLite |
| --- | ---: |
| Tunai QA | Rp525.000 |
| Bank QA | Rp2.797.500 |
| Total saldo | Rp3.322.500 |
| Pemasukan (`Des 2026`) | Rp2.000.000 |
| Pengeluaran (`Des 2026`) | Rp177.500 |
| Budget Makan QA | Rp175.000 / Rp300.000 (`58,3%`, sisa Rp125.000; unbudgeted Rp2.500) |
| Safe-to-Spend (23 Dec 2026) | `Sisa 2 hari` (23→25 Des 2026), batas harian Rp1.487.500 |

- **Post-QA integrity:** `12` root entities, `entity_sync_state=12` (`dirty=0`), `0` pending outbox ops (`sync_outbox=0`, `outbox_dependencies=0`), `0` conflicts (`sync_conflicts=0`), `0` `.pull-conflicts/` evidence files, `last_push_at=null`, and `0` unintended hosted mutations.
- **Two-client conflict execution boundary:** Live two-client conflict resolution (`keep_local`, `accept_remote` zero server bump, `transactions`/`budgets` tombstone restore, distinct-ID `unique` budget collision + `.pull-conflicts/` automatic cleanup, and cross-owner isolation) is verified against real disposable PostgreSQL 17 + GoTrue + PostgREST + file-backed SQLite clients in [`m6c_two_client_conflict_e2e_test.dart`](../mobile/test/features/synchronization/m6c_two_client_conflict_e2e_test.dart) so the live `cashflow-staging` 13-op QA fixture remains clean and unmodified.

## 3. Sanitized Evidence Archive

Archived under [`design/implementation/m6c-runtime/`](../design/implementation/m6c-runtime/README.md) with checksums in [`manifest.json`](../design/implementation/m6c-runtime/manifest.json):

| Capture | Dimensions | Verified content |
| --- | --- | --- |
| [01-beranda-light.png](../design/implementation/m6c-runtime/01-beranda-light.png) | 960 × 1600 | Beranda light mode (`Rp3.322.500`, `Tunai QA Rp525.000`, `Bank QA Rp2.797.500`, `Des 2026`) |
| [02-sync-center-tersinkron-light.png](../design/implementation/m6c-runtime/02-sync-center-tersinkron-light.png) | 960 × 1600 | Sync Center light mode (`Tersinkron`, `Kursor 13 • 23/12/2026 08:37 WIB`, M6C copy, `0` pending/conflicts) |
| [03-sync-center-tersinkron-dark.png](../design/implementation/m6c-runtime/03-sync-center-tersinkron-dark.png) | 960 × 1600 | Sync Center dark mode (`Tersinkron`, high contrast, zero overflow) |
| [04-sync-center-offline.png](../design/implementation/m6c-runtime/04-sync-center-offline.png) | 960 × 1600 | Sync Center with airplane mode active (honest network error banner, `0` pending) |
| [05-sync-center-after-refresh.png](../design/implementation/m6c-runtime/05-sync-center-after-refresh.png) | 960 × 1600 | Sync Center after network restore & idempotent manual pull returning to `Tersinkron` (`08:39 WIB`) |

## 4. Remaining Boundaries

- **M6D** (background sync scheduling, realtime triggers, journal/receipt retention design) has **not started**.
- **M7** (physical Android device acceptance, TalkBack, predictive Back, release signing, and production release sign-off) remains **pending**; production and release builds keep M6A push, M6B pull, and M6C conflict resolution unconditionally disabled.
