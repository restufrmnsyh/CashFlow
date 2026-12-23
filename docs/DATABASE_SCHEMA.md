# Database specification

Authoritative Drift/SQLite and Supabase PostgreSQL contract. **Local Drift/SQLite schema v1 is implemented under `mobile/lib/core/database/` (M2A, unchanged in M5–M6C); cloud PostgreSQL foundation migrations, forced RLS, and least-privilege grants (`20261208000001`, `20261208000002`) are verified on disposable local PostgreSQL 17 and hosted `cashflow-staging` (M5A); the additive M6A transactional push RPC & server-side allowlist migration (`20261216000001_m6a_sync_push_rpc.sql`) passed development sign-off on local PG 17, hosted `cashflow-staging`, and Android API 30 (`cf8eeeb`, 18 December 2026); the additive M6B read-only pull RPC migration (`20261218000001_m6b_sync_pull_rpc.sql`) passed development sign-off on local PG 17 (`d8df2de`), hosted `cashflow-staging`, and native Android API 30 (`163bef6`, 21 December 2026); the additive M6C conflict-resolution RPC migration (`20261221000001_m6c_sync_conflict_resolution.sql`) passed development sign-off on local PG 17 (`c353ce2`), hosted `cashflow-staging`, and native Android API 30 (23 December 2026; M6D has not started and production release sign-off remains pending; no production database exists).** Financial semantics are defined in [BUSINESS_RULES](BUSINESS_RULES.md), replication in [SYNC_SPECIFICATION](SYNC_SPECIFICATION.md), M2A inventory in [M2A_DATABASE](M2A_DATABASE.md), M5A cloud foundation in [M5A_SUPABASE_FOUNDATION](M5A_SUPABASE_FOUNDATION.md), M6A server push protocol in [M6A_SERVER_PROTOCOL_PUSH_SYNC](M6A_SERVER_PROTOCOL_PUSH_SYNC.md), M6B pull/replay in [M6B_INITIAL_REPLAY_INCREMENTAL_PULL](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md), M6B staging/Android evidence in [M6B_ANDROID_HOSTED_VERIFICATION](M6B_ANDROID_HOSTED_VERIFICATION.md), M6C conflict resolution in [M6C_CONFLICT_RESOLUTION](M6C_CONFLICT_RESOLUTION.md), and M6C staging/Android evidence in [M6C_ANDROID_HOSTED_VERIFICATION](M6C_ANDROID_HOSTED_VERIFICATION.md).

## Types, keys and common fields

| Logical type | Drift / SQLite | PostgreSQL |
|---|---|---|
| UUID | validated lowercase UUID TEXT | uuid |
| Money / revision / sequence | IntColumn / INTEGER | bigint |
| Instant | INTEGER UTC epoch milliseconds | timestamptz, millisecond precision |
| Local date | canonical YYYY-MM-DD TEXT | date |
| Boolean | INTEGER, CHECK in (0,1) | boolean |
| Enum | TEXT + CHECK allowlist | text + CHECK allowlist |
| Payload | canonical JSON TEXT | jsonb |

Generate entity and operation UUIDs locally using a collision-resistant UUID generator. `user_id` is the verified Supabase Auth UUID, not an arbitrary client identity. Debug-only fixture identities must not be accepted by cloud RPCs. Names are trimmed, 1–80 characters; notes <=500; enum values below are storage values, not UI translations.

Every domain root (`profiles`, `wallets`, `categories`, `transactions`, `transfers`, `budgets`, `safe_to_spend_configs`) has the following **NOT NULL unless marked nullable** fields:

| Column | Type / rule |
|---|---|
| id | UUID primary key |
| user_id | UUID; cloud FK auth.users(id) ON DELETE RESTRICT |
| created_at | Instant; client provisional offline, canonical server time on acceptance |
| updated_at | Instant; canonical server mutation time; never an incremental cursor |
| deleted_at | nullable Instant; versioned tombstone where supported |
| version | integer >=0 locally, >=1 cloud; local 0 means not yet acknowledged; server increments |

Every root additionally has UNIQUE(user_id,id) for composite ownership FKs and an index on (user_id,deleted_at). Owner/id/created_at are immutable after acceptance. Deleted financial entities retain their full payload and FKs. No hard-delete cascades. Archive fields appear only where meaningful below. Timestamps alone never decide a conflict. `version` in a dirty local row remains its last acknowledged remote version; local revisions live separately.

Domain field defaults are explicit below; nullable columns default NULL. SQLite foreign keys must be enabled on every connection. Enforce same-user references using `(user_id, foreign_id) REFERENCES parent(user_id,id)`, with RESTRICT update/delete. Do not trust a global UUID FK alone. Validate date strings as real dates, not only matching length. `occurred_on` must equal the Jakarta date of `occurred_at` and cannot precede either applicable wallet's opened_on. Local repository and server RPC enforce rules that cannot be expressed as simple CHECK constraints.

Individual monetary columns are integers in [0,1,000,000,000,000], or [1,...] where positive is specified. Computed balance/aggregate absolute cap is 1,000,000,000,000,000. Check sums before commit; do not rely on storage overflow exceptions.

## Domain roots

### profiles

Common fields plus:

| Column | Type | Rule/default |
|---|---|---|
| display_name | text | 1–80, required after profile setup |
| currency | enum | IDR only, default IDR |
| accounting_timezone | text | Asia/Jakarta only |
| appearance | enum | light or dark, default light |
| onboarding_completed_at | nullable Instant | Set only after profile and first wallet exist |

UNIQUE(user_id), index unnecessary beyond uniqueness. Owns the user preferences; email/password come from Supabase Auth, never a password column. Profile creation uses a locally generated id. A blank setup draft stays outside the domain table until a name exists. No archive UI; deleted_at reserved for eventual account erasure, which is outside MVP. One profile per UID, with duplicate offline creation reconciled as an explicit uniqueness conflict. Local writes create outbox operations.

### wallets

| Column | Type | Rule/default |
|---|---|---|
| name | text | Trimmed 1–80 |
| type | enum | cash, bank, ewallet |
| initial_balance | money | Nonnegative; default 0 |
| opened_on | date | Required, <= today |
| icon_key | enum | Canonical wallet icon allowlist: `wallet`, `bank`, `cash` |
| color_key | enum | indigo, green, red, amber |
| archived_at | nullable Instant | Hides from new choices; retains balance/history |

Index (user_id,archived_at,deleted_at). Names are not unique identities. No balance column: query derived movements. Editing initial balance is a financial correction requiring confirmation. Archive, not delete, is the product operation; reject wallet tombstones while referenced. All mutations are versioned and queued.

### categories

| Column | Type | Rule/default |
|---|---|---|
| name | text | Trimmed 1–80 |
| kind | enum | income or expense |
| icon_key | enum | Canonical category icon allowlist: `food`, `shopping`, `transport`, `briefcase`, `income`, `expense`, `transfer` |
| color_key | enum | indigo, green, red, amber |
| system_key | nullable enum | transfer_fee only; otherwise NULL |
| archived_at | nullable Instant | Retains historical references |

Index (user_id,kind,archived_at,deleted_at). Partial UNIQUE(user_id,system_key) WHERE system_key IS NOT NULL; system fee category is expense and cannot be archived/deleted/repurposed (`CHECK (system_key IS NULL OR (kind = 'expense' AND archived_at IS NULL AND deleted_at IS NULL))`). Provision it idempotently for each owner before fee-bearing transfers (client UUID, owner/system-key reconciliation on first sync). Category names need not be globally unique; UI warns on confusing duplicates. Kind immutable once used. Tombstone only when unreferenced; ordinary UI archives.

#### Canonical `icon_key` allowlists

Storage identifiers are stable lowercase protocol keys enforced by database `CHECK` constraints, never UI labels or enum ordinals. All entries map 1:1 to existing frozen vectors in `design/exports/icons/` and `CashFlowGlyph` without adding new icons.

**Wallet `icon_key` allowlist (`wallets.icon_key`):**

| Storage `icon_key` | `CashFlowGlyph` | Frozen SVG export | FigCraft reference / usage |
|---|---|---|---|
| `wallet` | `CashFlowGlyph.wallet` | `76-wallet.svg` | #4487 (`Ikon=Dompet`), e.g. E-wallet / DANA / Dompet harian |
| `bank` | `CashFlowGlyph.bank` | `71-card.svg` | #4489 (`Ikon=Kartu`), e.g. Rekening bank / BCA |
| `cash` | `CashFlowGlyph.cash` | `81-coins.svg` | #84 (`Dompet=Tunai`), e.g. Dompet Tunai |

**Category `icon_key` allowlist (`categories.icon_key`):**

| Storage `icon_key` | `CashFlowGlyph` | Frozen SVG export | FigCraft reference / usage |
|---|---|---|---|
| `food` | `CashFlowGlyph.food` | `28-food.svg` | #4491 (`Ikon=Peralatan makan`), e.g. Makanan |
| `shopping` | `CashFlowGlyph.shopping` | `34-bag.svg` | #4493 (`Ikon=Tas belanja`), e.g. Belanja |
| `transport` | `CashFlowGlyph.transport` | `36-bus.svg` | #4495 (`Ikon=Transportasi`), e.g. Transportasi |
| `briefcase` | `CashFlowGlyph.briefcase` | `4498-brief.svg` | #4497 (`Ikon=Gaji`), e.g. Gaji |
| `income` | `CashFlowGlyph.income` | `30-down.svg` | #4499 (`Ikon=Pemasukan`), e.g. Bonus / Pemasukan umum |
| `expense` | `CashFlowGlyph.expense` | `94-up.svg` | Pengeluaran umum |
| `transfer` | `CashFlowGlyph.transfer` | `32-transfer.svg` | #31 (`Kategori=move`), reserved for system `transfer_fee` (*Biaya transfer*) |

### transactions

| Column | Type | Rule/default |
|---|---|---|
| wallet_id | UUID | Same-owner FK wallets |
| category_id | UUID | Same-owner FK categories; matching kind |
| kind | enum | income or expense only |
| amount | money | Strictly positive |
| occurred_at | Instant | Effective transaction time, <= now |
| occurred_on | date | Jakarta date, validated |
| note | text | Default empty, <=500 |
| negative_balance_confirmed | boolean | Default false; required if local projected result negative |

Indexes (user_id,occurred_on,id), (user_id,wallet_id,occurred_on), (user_id,category_id,occurred_on), each filtered on deleted_at IS NULL where supported. No transfer kind, fee foreign key or duplicate posting rows. Delete is a tombstone. Category type/active eligibility and consent are checked transactionally. Existing archived references can be retained, but not newly selected. Edit/delete updates version and one entity outbox operation.

### transfers

| Column | Type | Rule/default |
|---|---|---|
| source_wallet_id | UUID | Same-owner wallets FK |
| destination_wallet_id | UUID | Same-owner wallets FK; must differ from source |
| amount | money | Strictly positive principal |
| fee_amount | money | Nonnegative, default 0 |
| fee_category_id | nullable UUID | Same-owner categories FK |
| occurred_at / occurred_on | Instant / date | Same rules as transactions; both required |
| note | text | Default empty, <=500 |
| negative_balance_confirmed | boolean | Default false |

CHECK source <> destination. CHECK `(fee_amount=0 AND fee_category_id IS NULL) OR (fee_amount>0 AND fee_category_id IS NOT NULL)`. RPC/DAO requires fee category's system_key=transfer_fee and kind=expense. Indexes (user_id,source_wallet_id,occurred_on), (user_id,destination_wallet_id,occurred_on), (user_id,occurred_on,id). A transfer and fee share one UUID, version and sync operation. Delete reverses the whole derived effect; no fee row remains behind. Transfer edit/delete has no exposed MVP route, but replication handles its tombstone consistently.

### budgets

| Column | Type | Rule/default |
|---|---|---|
| category_id | UUID | Same-owner expense category FK |
| period_start | date | First day of month |
| limit_amount | money | Strictly positive |

Partial UNIQUE(user_id,category_id,period_start) WHERE deleted_at IS NULL, in SQLite and PostgreSQL. Index (user_id,period_start,deleted_at). Check first day and category kind/eligibility. Concurrent distinct UUID creates for the same category/month return a uniqueness conflict with the existing entity, not an upsert overwrite. Delete tombstones the limit only. Spending is derived, not stored.

### safe_to_spend_configs

| Column | Type | Rule/default |
|---|---|---|
| selection_mode | enum | all_active or selected |
| planned_obligations | money | Nonnegative, default 0 |
| emergency_reserve | money | Nonnegative, default 0 |
| next_income_on | date | Required to save; past date becomes expired state |

UNIQUE(user_id) for one stable config per owner; deleting resets that same root, do not generate concurrent replacement roots. Child `safe_to_spend_wallets` has (user_id UUID, config_id UUID, wallet_id UUID), all NOT NULL, PK(user_id,config_id,wallet_id), same-owner FKs to config/wallet and index(user_id,wallet_id). No own timestamps/version: children are the root's atomic aggregate. Sync payload contains sorted wallet_ids and replaces child membership in the same transaction as root/version. For selected mode require at least one live active wallet when saving; all_active has no explicit members. Archiving elsewhere can later leave zero eligible wallets, producing a visible unconfigured state. Deleted root excludes children from calculations without physically deleting historical ownership.

## Derived views

`wallet_movements` UNION ALL: income +amount; expense −amount; transfer source −(amount+fee); transfer destination +amount. Filter tombstones. Opening balances are added once separately. For a date-specific balance, filter both movements and opening dates. `expense_events` UNION ALL: expense transactions and positive transfer fees, tagged with distinct source_kind/source_id. `activity_events` lists one transfer receipt per transfer; never show its derived fee as a duplicate primary transaction. Monthly calculations filter occurred_on and use checked integer sums. These views do not need independent cloud tables or outbox rows.

## Device-only replication tables

These live only in the account-scoped SQLite database. They have no Supabase/RLS counterpart. UUID columns remain owner-scoped even with separate files. State enum changes and JSON schemas need migrations.

### entity_sync_state

PK(user_id,entity_type,entity_id); entity_type allowlist of domain roots; entity_id UUID; local_revision INTEGER >=1; acknowledged_local_revision INTEGER >=0; server_version INTEGER >=0; remote_payload JSON nullable; remote_deleted_at Instant nullable; dirty boolean default true. Composite domain FK is enforced by the DAO because entity_type is polymorphic. Index (user_id,dirty). Remote snapshot is retained while local dirty data remains visible. Version and dirty updates are atomic with domain/outbox.

### sync_outbox

| Column | Type / rule |
|---|---|
| operation_id | UUID PK, generated once per logical command |
| user_id | UUID NOT NULL |
| entity_type / entity_id | Allowlisted text / UUID, NOT NULL |
| action | create, update, delete or accept_remote (version-checked conflict resolution; no domain mutation) |
| local_revision | INTEGER >=1, NOT NULL |
| predecessor_operation_id | nullable same-owner outbox FK |
| base_version | nullable INTEGER >=0; must be set before sealing |
| payload | JSON complete desired root snapshot, NOT NULL |
| payload_hash | nullable text SHA-256; populated on sealing |
| sealed_at | nullable Instant; thereafter payload/id/base_version immutable |
| status | waiting, ready, sending, retry, conflict, rejected, acknowledged, superseded |
| attempt_count | INTEGER >=0 default 0 |
| next_attempt_at / lease_until | nullable Instant |
| last_error_code | nullable sanitized text |
| created_at / acknowledged_at | required Instant / nullable Instant |

UNIQUE(user_id,operation_id), UNIQUE(user_id,entity_type,entity_id,local_revision). Index(user_id,status,next_attempt_at); index(user_id,entity_type,entity_id,local_revision). Additional `outbox_dependencies` has PK(user_id,operation_id,depends_on_operation_id), two same-owner outbox FKs, and no self dependency; it orders parent creation and multi-root onboarding. Never delete unacknowledged operations. A retry resends exactly the sealed envelope. New edits append successor operations. Status transitions are persisted atomically.

### sync_checkpoints

PK(user_id,stream); stream='domain'; cursor INTEGER >=0 default 0; bootstrap_high_water nullable INTEGER; initialized boolean default false; last_pull_at/last_push_at nullable Instant; created_at/updated_at required Instant. One owner-specific stream, never a global device cursor. Advance cursor only in the transaction that applies the entire returned batch. Mark initialized only after replay through the captured bootstrap high-water mark. No archive/deletion behavior except deliberate local store removal outside pending-work flows.

### sync_conflicts

id UUID PK; user_id UUID; operation_id UUID same-owner FK outbox; entity_type text; entity_id UUID; reason enum(version,deleted,unique,reference); base_version INTEGER; server_version INTEGER; local_revision INTEGER; local_payload JSON; server_payload JSON nullable; status enum(open,resolution_pending,resolved); resolution enum(local,server) nullable; resolution_operation_id UUID nullable; created_at/updated_at required Instant; resolved_at nullable Instant. All other fields NOT NULL. UNIQUE(user_id,operation_id); index(user_id,status). Store both versions durably. No automatic field merge. Resolution remains pending until accepted or a newer conflict arrives. Retain resolved evidence with bounded future retention; never log raw payloads.

## Cloud-only protocol tables

All carry NOT NULL user_id FK auth.users and RLS. No direct mobile DML. Per-user RPC transactions update these together with domain rows.

| Table | Fields and constraints | Lifecycle/index |
|---|---|---|
| sync_counters | user_id UUID PK; last_seq bigint >=0 default 0 | Provision once; row lock serializes commits for that owner |
| sync_changes | user_id UUID; seq bigint >0; entity_type text allowlist; entity_id UUID; version bigint >0; payload jsonb; deleted_at nullable timestamptz; committed_at timestamptz; PK(user_id,seq) | Full immutable root snapshots/tombstones; index from PK; retain complete history in MVP |
| sync_operation_receipts | user_id UUID; operation_id UUID; payload_hash text; outcome enum(accepted,conflict,rejected); entity_type; entity_id UUID; server_version bigint >=0; response jsonb; created_at timestamptz; PK(user_id,operation_id) | Durable deduplication; same ID/different hash rejected; retain while any retry can exist |

The journal snapshots include safe-config children. Remote `sync_conflicts` is unnecessary: each device stores its conflict, with server result in its receipt. No automatic cleanup/pruning until an explicitly designed bootstrap/receipt-retention protocol exists. Direct admin writes must use the same journal/counter protocol or be performed in a planned maintenance migration that invalidates/bootstrap-resets clients safely.

## RLS and authorization

Enable RLS on **profiles, wallets, categories, transactions, transfers, budgets, safe_to_spend_configs, safe_to_spend_wallets, sync_counters, sync_changes, sync_operation_receipts** before exposing them. Grant authenticated SELECT with `auth.uid() IS NOT NULL AND user_id = auth.uid()`. Grant no anonymous access and revoke authenticated direct INSERT/UPDATE/DELETE on these tables. Mobile mutations go through a narrow audited RPC only; this prevents bypassing versions, receipts and journal writes. Local-only tables are not uploaded as generic domain tables.

The RPC derives owner from auth.uid(), rejects missing identity and supplied owner mismatches, validates every referenced owner, locks the owner's counter, checks version/uniqueness/business rules, mutates and journals atomically. If SECURITY DEFINER is needed for revoked DML, use a dedicated least-privilege owner, fully qualified objects, fixed safe search_path, no dynamic SQL, explicit owner checks, and execute grants only to authenticated callers. A definer can bypass ordinary RLS: RLS is not a substitute for these checks. Never ship a service-role key. Test both direct REST and RPC attacks. [Supabase RLS guidance](https://supabase.com/docs/guides/database/postgres/row-level-security)

In M6A (`supabase/migrations/20261216000001_m6a_sync_push_rpc.sql`), `public.push_sync_operation(p_envelope jsonb)` is owned by the dedicated `NOLOGIN` least-privilege role `cashflow_sync_writer` (`NOINHERIT`, no `BYPASSRLS`, no `SUPERUSER`, never granted to `anon`/`authenticated`/`PUBLIC`) with `SET search_path = pg_catalog, public, cashflow_sync` and `EXECUTE` granted solely to `authenticated`. All internal validation/canonicalization/snapshot helpers live in the non-exposed `cashflow_sync` schema (`REVOKE ALL` from `PUBLIC`/`anon`/`authenticated`), and `cashflow_sync_writer` operates under `FORCE ROW LEVEL SECURITY` with owner-scoped defense-in-depth policies backed by `cashflow_sync.current_auth_uid()`, zero `DELETE` privileges on domain/counter/journal/receipt tables (only `safe_to_spend_wallets` child replacement), and zero `UPDATE` privileges on immutable `sync_changes` and `sync_operation_receipts`. Server-side rollout authorization lives in private `cashflow_sync.sync_authorized_owners` (`FORCE RLS`, empty by default, admin-only `authorize_sync_owner` / `revoke_sync_owner`).

In M6B (`supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql`, verified on local PG 17, hosted `cashflow-staging`, and native Android API 30 on 21 December 2026), `public.pull_sync_changes(p_request jsonb)` is a read-only `STABLE SECURITY DEFINER` RPC owned by the dedicated `NOLOGIN NOBYPASSRLS` role `cashflow_sync_reader` (`SET search_path = pg_catalog, pg_temp`, `EXECUTE` granted solely to `authenticated`), explicitly `REVOKE ALL`-hardened with column-scoped `SELECT` only on `cashflow_sync.sync_authorized_owners (user_id, revoked_at)`, `public.sync_counters (user_id, last_seq)`, and `public.sync_changes (user_id, seq, entity_type, entity_id, version, payload)` under owner-scoped `FORCE ROW LEVEL SECURITY` policies, single-statement `READ COMMITTED`-safe counter/journal snapshot capture, `page_size <= 200`, and a `768 KiB` wire byte cap.

In M6C (`supabase/migrations/20261221000001_m6c_sync_conflict_resolution.sql`, verified on local PG 17, hosted `cashflow-staging`, and native Android API 30 on 23 December 2026), `public.push_sync_operation(p_envelope jsonb)` is extended additively via `CREATE OR REPLACE FUNCTION` (retaining `cashflow_sync_writer` ownership, `SECURITY DEFINER`, fixed `search_path`, `FORCE RLS`, and `sync_authorized_owners` allowlist checks, with zero changes to table definitions, grants, or applied M5A/M6A/M6B migrations) to support idempotent `action = 'accept_remote'` across all 7 domain roots (`seq = null`, zero domain mutation, zero counter increment, zero `sync_changes` row when `row.version = base_version`) and explicit version-matched tombstone restoration (`action = 'update' AND deleted_at IS NULL AND version = base_version`) strictly for `transactions`, `budgets`, and `safe_to_spend_configs`.

## Cross-table validations enforced in M2B repositories (and M6 server RPC)

SQLite `CHECK` constraints and composite foreign keys enforce single-row types, integer ranges, calendar dates, enum/icon allowlists, same-owner references, and uniqueness. The following cross-table invariants cannot be expressed as standard SQLite `CHECK` constraints and **must** be validated transactionally inside M2B repositories (and mirrored in M6 server RPCs):

- `transactions.kind` must match `categories.kind` of the referenced `category_id`.
- `transfers.fee_category_id` (when `fee_amount > 0`) must reference the owner's active system fee category (`categories.system_key = 'transfer_fee' AND categories.kind = 'expense'`).
- `budgets.category_id` must reference an expense category (`categories.kind = 'expense'`).
- `transactions.occurred_on` and `transfers.occurred_on` must equal the `Asia/Jakarta` calendar date of `occurred_at`, must not be in the future, and must not precede the applicable wallet's `wallets.opened_on` (both source and destination wallets for transfers).
- `wallets.opened_on` must not be in the future (Asia/Jakarta date) and editing `opened_on` cannot place it after existing non-deleted movements.
- Newly selected wallets and categories on new transactions, transfers, budgets, or `safe_to_spend_wallets` must be non-deleted and non-archived (`archived_at IS NULL AND deleted_at IS NULL`); existing historical rows may retain archived references when editing non-reference fields.
- `categories.kind` becomes immutable once referenced by any transaction, transfer fee, or budget.
- `wallets` and `categories` cannot be tombstoned while referenced; normal product UI archives them instead.
- `profiles.onboarding_completed_at` may be set only after both a profile and at least one active wallet exist.
- `safe_to_spend_configs` in `selected` mode requires at least one live active wallet in `safe_to_spend_wallets` on save; `all_active` mode must hold zero explicit rows in `safe_to_spend_wallets`.
- Checked integer aggregation (`±1.000.000.000.000.000` cap) and explicit `negative_balance_confirmed` validation against the current local revision before commit.
- Polymorphic `entity_sync_state`, `sync_outbox`, and `sync_conflicts` `(user_id, entity_type, entity_id)` existence/ownership checks and atomic domain + outbox writes.

## Migrations and integrity

Version local schema and keep exported schema fixtures (`mobile/drift_schemas/drift_schema_v1.json`). Test migration from every supported released version, preserve pending outbox/conflict rows, enable foreign keys and run integrity/foreign-key checks after migration. Back up before destructive transformations and fail closed with recovery guidance if migration fails. Never reset a user's database to fix an exception. Use Drift's migration test tooling (`SchemaVerifier` + `stepByStep()`). [Drift migration tests](https://drift.simonbinder.eu/migrations/tests/)

Cloud migrations are reviewed files in version control, staged against a disposable Supabase environment with RLS and concurrency tests. Prefer additive, backward-compatible changes and version the sync payload. An old client receiving an unknown required schema must pause sync visibly, preserving local work. No production schema execution is authorized by M2A.
