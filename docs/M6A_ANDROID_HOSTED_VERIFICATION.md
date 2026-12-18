# M6A — Android and Hosted Staging Verification

**Development sign-off: PASS, 18 December 2026.** Native Android authorization denial, authorized push, restart preservation, and hosted PostgreSQL reconciliation passed. M6B has not started. Production release sign-off is pending.

Verification used the staging debug APK from `e9d552c96a792d5cb853dc966132a88932f9ec82` on `CashFlow_M4_QA_API_30` (Android 11, API 30, user 0, package `com.restufrmnsyh.cashflow`). The installed APK checksum matched the previously verified build. The same QA account, app data, and SQLite fixture were used throughout. [Reviewed native evidence](../design/implementation/m6a-runtime/README.md)

## Hosted deployment and recovery rehearsal

The staging rollout applied `20261216000001_m6a_sync_push_rpc.sql` to `cashflow-staging` (project ref `ccbskebmstxblwzcgaua`) after the two M5A migrations. The first Android run observed the deployed server-side denial. A later authorized run confirmed that the hosted RPC could commit receipts and journal entries for the approved owner. The [rollout hardening record](M6A_HOSTED_ROLLOUT_HARDENING.md) preserves the earlier read-only migration-history check.

Antigravity's 17 December 2026 staging deployment report records the following pre-deployment rehearsal. The exact execution time was not recorded.

| Check | Reported result |
| --- | --- |
| Logical backup | Custom-format PostgreSQL 17.12 archive containing the `public` and `supabase_migrations` schemas. Creation exited 0. The 53,764-byte archive was readable with 109 TOC entries and kept in protected local scratch storage outside Git. |
| Isolated restore | Restored to `restore_test` in a disposable local PostgreSQL 17.12 Docker container using `--clean --if-exists --no-owner --no-privileges --exit-on-error`. Restore exited 0. |
| Restored contents | 11/11 public tables and 2/2 migration-history entries, `20261208000001` and `20261208000002`. |

The rehearsal covered a scoped logical backup. It excluded Auth data, Storage, project configuration, and restoration of original ownership and privileges. The original archive and execution logs were unavailable on the Windows workstation, so Codex reviewed the sanitized report without independently reproducing the rehearsal.

## Server authorization and Android denial

The hosted allowlist is deny-by-default and is independent of the Flutter staging policy. The migration starts with an empty allowlist. The administrator later activated one staging QA owner. Before any authorized push, a read-only SQL Editor check returned exactly one active owner. The one-time challenge and SHA-256 result matched the canonical owner used by the active Android session and both the M5C and M6A local authorization configurations. The owner identifier, challenge, and fingerprint are omitted from this record.

On 17 December, the locally authorized client made a manual push while the hosted allowlist was empty. The RPC returned `sync_owner_not_authorized`, and Sync Center displayed **Belum diotorisasi server**. All 13 operations stayed pending (6 ready, 7 waiting) with zero acknowledgements or permanent rejections. The denied operation returned to ready with its sealed envelope and payload hash intact. No automatic retry was observed during 35 seconds of monitoring. The denial and pending queue persisted after force-stop and cold start.

## Authorized push and PostgreSQL reconciliation

On 18 December, one manual push after the verified authorization acknowledged all 13 operations and reduced the pending queue to zero. The previously sealed operation retained its operation ID, payload, and hash. All 13 canonical payload hashes matched the hosted receipts. There were zero permanent rejections, unresolved conflicts, or new duplicate entities.

Read-only PostgreSQL reconciliation at 11:04:16 WIB matched the Android SQLite snapshot:

| Check | Result |
| --- | --- |
| Receipts | 13 accepted receipts matched the exact operation and payload hash. |
| Journal and counter | 13 matching change entries in contiguous sequence 1–13. The owner counter was 13. |
| Dependencies | All 12 dependency and predecessor relationships were fulfilled. SQLite acknowledgements and hosted journal order showed zero ordering violations. |
| Domain records | All 12 entities and their versions matched, including 1 profile, 2 wallets, 3 categories, 3 transactions, 1 canonical transfer, 1 budget, and 1 Safe-to-Spend configuration. |
| Revisions | Local profile revision and hosted profile version were both 2. Every local entity revision was fully acknowledged. |

| Financial metric | SQLite and hosted PostgreSQL |
| --- | ---: |
| Tunai | Rp525.000 |
| Bank | Rp2.797.500 |
| Total balance | Rp3.322.500 |
| Income | Rp2.000.000 |
| Expense | Rp177.500 |
| Budget Makan | Rp175.000 used of Rp300.000 |
| Canonical transfer | 1 transfer with one Rp2.500 fee, counted once as expense |

The Safe-to-Spend configuration matched across SQLite and PostgreSQL. The last successful push was recorded at 10:43:56 WIB. The local cloud checkpoint had `initialized = false` and pull cursor `0`.

## Restart, empty queue, and test boundaries

After force-stop, the online cold start completed in 2.357 seconds and restored the same authenticated session to Beranda. SQLite still showed all 13 acknowledgements, zero pending, and unchanged financial values and operation hashes. One tap on the empty queue showed **Tidak ada perubahan tertunda untuk diunggah** and left the SQLite snapshot unchanged. No CashFlow crash marker or stuck loading was observed in this run.

The 16 December disposable PostgreSQL 17, GoTrue, PostgREST, and Flutter tests were separate from these hosted and native results. Lost-ack and network-level idempotent replay evidence comes from the [local integration suites](TESTING.md#executed-m6a-hosted-rollout-security-hardening-verification-16-december-2026). The Android empty-queue check verifies a local no-op. M6B initial replay and incremental pull remain unimplemented, and production and release synchronization remain disabled.

This checkpoint contains the report and reviewed sanitized screenshots. Raw Android and hosted data, private configuration, and the scoped backup archive stayed outside Git.
