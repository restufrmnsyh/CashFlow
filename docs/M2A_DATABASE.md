# M2A — Local Database Schema & Infrastructure

Implementation date: 5 December 2026. M2A builds on the committed M1B baseline (`ccd362a`) and delivers the owner-scoped Drift/SQLite local database infrastructure (schema v1) ready for M2B repositories. It does not modify any M1 UI screens, frozen design assets, or introduce repositories, authentication, or cloud synchronization.

## Database architecture

CashFlow uses **Drift 2.35.4** + **SQLite** with `drift_flutter 0.3.1` and explicit `.drift` SQL schema files compiled with `drift_dev 2.35.3` (`fatal_warnings: true`, SQLite `json1` module enabled in `mobile/build.yaml`).

- **Single source of truth for DDL**: All 13 tables, 24 explicit indexes (including 2 partial unique indexes and 6 filtered active-row indexes), and 3 derived views are authored in `.drift` SQL files and compiled into typed Dart tables, companions, data classes, and reactive view queries in `app_database.g.dart`.
- **SQLite dynamic typing defense**: Every monetary, integer, instant, boolean, UUID, date, enum, and JSON column carries explicit SQLite `CHECK` constraints using `typeof(...)`, `GLOB`, `date(...)`, and `json_valid(...)`, rejecting `REAL`, `TEXT`, `BLOB`, out-of-range amounts, malformed UUIDs, and invalid calendar dates even through raw SQL.
- **No balance cache**: Wallet balances, monthly expenses, and activity history derive directly from ledger rows via views; `wallets` intentionally has no balance column.
- **Owner isolation at two layers**: Separate application-private SQLite file per validated `OwnerIdentity` (`owner_<uuid>.sqlite`) **and** composite same-owner foreign keys `(user_id, ref_id) REFERENCES parent(user_id, id) ON UPDATE RESTRICT ON DELETE RESTRICT`.

## File structure

Paths below are relative to `mobile/`:

| Path | Responsibility |
|---|---|
| `build.yaml` | `drift_dev` SQLite `json1` module, `fatal_warnings: true`, `schema_dir`, `test_dir`, database target |
| `lib/core/constants/cashflow_constants.dart` | Financial limits (`1_000_000_000_000` / `1_000_000_000_000_000`), canonical UUID validator, and storage enum/icon allowlists |
| `lib/core/database/database.dart` | Barrel export for database infrastructure |
| `lib/core/database/database_exceptions.dart` | Typed exceptions (`InvalidOwnerIdException`, `OwnerScopeViolationException`, `DatabaseLifecycleException`, `DatabaseIntegrityException`, `DatabaseMigrationException`) |
| `lib/core/database/owner_identity.dart` | Validated `OwnerIdentity`, safe app-private file path resolution, and compile-time/build-mode gated `DebugOwnerIdentity` |
| `lib/core/database/database_connection.dart` | Top-level SQLite PRAGMA setup (`foreign_keys = ON`, WAL, `busy_timeout`) and `CashFlowDatabaseConnection` (app-private, in-memory, file-backed) |
| `lib/core/database/app_database.dart` | Owner-scoped `AppDatabase` (`schemaVersion = 1`), fail-closed `MigrationStrategy`, reactive view streams, and `PRAGMA integrity_check` / `foreign_key_check` helpers |
| `lib/core/database/app_database.g.dart` | Officially generated Drift tables, views, companions, and schema entities |
| `lib/core/database/schema_versions.dart` | Officially generated Drift `stepByStep()` migration scaffold |
| `lib/core/database/owner_database_manager.dart` | `OwnerDatabaseFactory` implementations and single-active-owner `OwnerDatabaseManager` |
| `lib/core/database/database_providers.dart` | Riverpod providers (`activeOwnerIdentityProvider`, `ownerDatabaseFactoryProvider`, `ownerDatabaseProvider`, `requiredOwnerDatabaseProvider`) with automatic disposal |
| `lib/core/database/schema/domain_tables.drift` | 8 domain tables and 19 domain indexes |
| `lib/core/database/schema/sync_tables.drift` | 5 local sync metadata tables and 5 sync indexes |
| `lib/core/database/schema/financial_views.drift` | 3 derived financial views (`wallet_movements`, `expense_events`, `activity_events`) |
| `drift_schemas/drift_schema_v1.json` | Exported Drift v1 schema snapshot |
| `test/generated_migrations/schema.dart`, `schema_v1.dart` | Officially generated Drift `SchemaVerifier` harness for v1 |
| `test/database/database_test_fixtures.dart` | Deterministic test-only UUIDs, timestamps, and base seed helpers |
| `test/database/schema_constraints_test.dart` | Schema snapshot, 13-table/3-view/24-index existence, and SQLite constraint tests |
| `test/database/financial_views_test.dart` | Derived view accounting, tombstones, archive preservation, and reactive stream invalidation tests |
| `test/database/ownership_persistence_test.dart` | Cross-owner FK rejection, file isolation, close/reopen durability, integrity checks, and Riverpod lifecycle tests |

## Domain tables inventory (8 tables)

All 7 domain roots share `id` (UUID PK), `user_id` (UUID), `created_at` / `updated_at` (UTC epoch ms), `deleted_at` (nullable UTC epoch ms tombstone), `version` (`>= 0`, default `0`), `UNIQUE (user_id, id)`, and index `(user_id, deleted_at)`.

1. **`profiles`**: `display_name` (trimmed 1..80), `currency` (`'IDR'`), `accounting_timezone` (`'Asia/Jakarta'`), `appearance` (`'light' | 'dark'`, default `'light'`), `onboarding_completed_at` (nullable instant), `UNIQUE (user_id)`.
2. **`wallets`**: `name` (trimmed 1..80), `type` (`cash | bank | ewallet`), `initial_balance` (`0..1_000_000_000_000`, default `0`), `opened_on` (validated real date `YYYY-MM-DD`), `icon_key` (`wallet | bank | cash`), `color_key` (`indigo | green | red | amber`), `archived_at` (nullable instant). No redundant balance column.
3. **`categories`**: `name` (trimmed 1..80), `kind` (`income | expense`), `icon_key` (`food | shopping | transport | briefcase | income | expense | transfer`), `color_key` (`indigo | green | red | amber`), `system_key` (nullable `'transfer_fee'`), `archived_at` (nullable instant). System fee category cannot be income, archived, or tombstoned; partial `UNIQUE (user_id, system_key) WHERE system_key IS NOT NULL`.
4. **`transactions`**: `wallet_id`, `category_id` (same-owner FKs), `kind` (`income | expense` only), `amount` (`1..1_000_000_000_000`), `occurred_at`, `occurred_on` (validated date), `note` (`<= 500`, default `''`), `negative_balance_confirmed` (`0 | 1`, default `0`).
5. **`transfers`**: `source_wallet_id`, `destination_wallet_id` (same-owner FKs, `source <> destination`), `amount` (`1..1_000_000_000_000`), `fee_amount` (`0..1_000_000_000_000`, default `0`), `fee_category_id` (nullable same-owner FK; consistent with `fee_amount == 0` vs `fee_amount > 0`), `occurred_at`, `occurred_on`, `note`, `negative_balance_confirmed`.
6. **`budgets`**: `category_id` (same-owner FK), `period_start` (validated first-of-month `YYYY-MM-01`), `limit_amount` (`1..1_000_000_000_000`). Partial `UNIQUE (user_id, category_id, period_start) WHERE deleted_at IS NULL`.
7. **`safe_to_spend_configs`**: `selection_mode` (`all_active | selected`), `planned_obligations` (`0..1_000_000_000_000`, default `0`), `emergency_reserve` (`0..1_000_000_000_000`, default `0`), `next_income_on` (validated date), `UNIQUE (user_id)`.
8. **`safe_to_spend_wallets`**: Aggregate child table with `PRIMARY KEY (user_id, config_id, wallet_id)` and same-owner FKs to `safe_to_spend_configs` and `wallets`.

## Local synchronization metadata tables (5 tables)

Storage infrastructure only (no network workers, retries, RPCs, or conflict UI in M2A):

1. **`entity_sync_state`**: `PK (user_id, entity_type, entity_id)`, separates `local_revision` (`>= 1`) and `acknowledged_local_revision` (`<= local_revision`) from `server_version` (`>= 0`), stores `remote_payload` (JSON), `remote_deleted_at`, and `dirty` (`0 | 1`, default `1`).
2. **`sync_outbox`**: `operation_id` PK, `UNIQUE (user_id, operation_id)`, `UNIQUE (user_id, entity_type, entity_id, local_revision)`, `"action"` (`create | update | delete | accept_remote`), `predecessor_operation_id` (same-owner self FK, non-self), `base_version`, `payload` (JSON), `payload_hash` (64-char lowercase hex SHA-256), `sealed_at` (requires `base_version` and `payload_hash`), `status` (`waiting | ready | sending | retry | conflict | rejected | acknowledged | superseded`), `attempt_count`, `next_attempt_at`, `lease_until`, `last_error_code`, `created_at`, `acknowledged_at`.
3. **`outbox_dependencies`**: `PK (user_id, operation_id, depends_on_operation_id)`, non-self check, two same-owner FKs to `sync_outbox`.
4. **`sync_checkpoints`**: `PK (user_id, stream)` (`stream = 'domain'`), `cursor` (`>= 0`), `bootstrap_high_water`, `initialized` (`0 | 1`), `last_pull_at`, `last_push_at`, `created_at`, `updated_at`.
5. **`sync_conflicts`**: `id` PK, `UNIQUE (user_id, operation_id)`, `reason` (`version | deleted | unique | reference`), `base_version`, `server_version`, `local_revision`, `local_payload` (JSON), `server_payload` (nullable JSON), `status` (`open | resolution_pending | resolved`), `resolution` (nullable `local | server`), `resolution_operation_id`, `created_at`, `updated_at`, `resolved_at`, lifecycle state `CHECK`, and same-owner FKs to `sync_outbox`.

## Derived financial views (3 views)

Defined in `lib/core/database/schema/financial_views.drift` and exposed via typed Drift view queries (`watchOwnerWalletMovements`, `watchOwnerExpenseEvents`, `watchOwnerActivityEvents`) as well as custom SQL with explicit `readsFrom: {transactions, transfers}` (`watchOwnerWalletMovementRowsCustom`):

1. **`wallet_movements`**: `UNION ALL` of non-deleted income (`+amount`), expense (`-amount`), transfer source (`-(amount + fee_amount)`), and transfer destination (`+amount`). Opening balances are excluded so repositories add `wallets.initial_balance` once separately. Archived wallets remain included.
2. **`expense_events`**: `UNION ALL` of non-deleted expense transactions (`source_kind = 'transaction'`) and non-deleted fee-bearing transfers (`source_kind = 'transfer_fee'`, `fee_amount > 0`). Transfer principal is excluded; transfer fee is counted exactly once.
3. **`activity_events`**: `UNION ALL` of non-deleted transactions and non-deleted transfers, emitting exactly one canonical receipt per transfer (`event_kind = 'transfer'`, `amount`, `fee_amount`, `fee_category_id`, `destination_wallet_id`) without duplicate fee rows.

## Constraints and indexes summary

- **13 tables** (8 domain + 5 sync metadata) and **3 derived views**
- **151 `CHECK` constraints** (90 domain + 61 sync metadata) covering `typeof(...)`, monetary limits, calendar date validity (`date(col) = col`), month-start check (`substr(period_start, 9, 2) = '01'`), canonical lowercase UUID `GLOB`, JSON validity (`json_valid`), allowlists, transfer consistency, system-category protection, sealed outbox completeness, and conflict lifecycle states
- **13 composite same-owner `FOREIGN KEY` constraints** (8 domain + 5 sync metadata), all `ON UPDATE RESTRICT ON DELETE RESTRICT`
- **12 table-level `UNIQUE` constraints** (9 domain + 3 sync metadata)
- **24 explicit indexes** (19 domain + 5 sync metadata), including **2 partial unique indexes** (`uq_categories_user_system_key`, `uq_budgets_user_category_period_active`) and **6 active-row filtered indexes** (`WHERE deleted_at IS NULL`)

## Canonical `icon_key` allowlists

Documented authoritatively in [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md#canonical-icon_key-allowlists) and mirrored in `lib/core/constants/cashflow_constants.dart`:

- **Wallet `icon_key` (`wallets.icon_key`)**: `wallet` (`76-wallet.svg`), `bank` (`71-card.svg`), `cash` (`81-coins.svg`).
- **Category `icon_key` (`categories.icon_key`)**: `food` (`28-food.svg`), `shopping` (`34-bag.svg`), `transport` (`36-bus.svg`), `briefcase` (`4498-brief.svg`), `income` (`30-down.svg`), `expense` (`94-up.svg`), `transfer` (`32-transfer.svg`, used for system `transfer_fee`).

## Ownership model and database lifecycle

- `OwnerIdentity.parse(rawUserId)` validates canonical 36-character lowercase UUIDs and rejects empty strings, uppercase characters, whitespace, or path traversal segments (`InvalidOwnerIdException`).
- `OwnerIdentity.resolveDatabaseFilePath(rootDir)` maps each owner to `<appSupportDir>/cashflow_owners/owner_<uuid>.sqlite` and verifies containment inside `cashflow_owners/`.
- `AppDatabase` binds `final OwnerIdentity owner` immutably and cannot switch owners in place.
- `OwnerDatabaseManager` ensures at most one owner handle is open at a time, closing and awaiting the previous handle before opening another owner.
- `activeOwnerIdentityProvider` returns `DebugOwnerIdentity` (`00000000-0000-4000-8000-000000000001`) **only** when `kDebugMode` is true, `appBuildModeProvider == AppBuildMode.debug`, and `debugSessionProvider == DebugSession.preview`. Release and profile builds resolve to `null`; `ownerDatabaseProvider` returns `null` without opening any DB, and `requiredOwnerDatabaseProvider` throws `DatabaseLifecycleException`.
- Disposing the `ProviderContainer` or signing out closes the open `AppDatabase` handle via `ref.onDispose`.
- `profiles.appearance` strictly remains `light | dark` per database contract; M1A's device-local `system | light | dark` preference remains untouched until M5 reconciliation.

## Code generation, schema snapshots, and migration strategy

All generated artifacts are produced from `mobile/` using official Drift tooling:

```bash
cd mobile
flutter pub get --enforce-lockfile
dart run build_runner build
dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/
dart run drift_dev schema generate drift_schemas/ test/generated_migrations/
dart run drift_dev schema steps drift_schemas/ lib/core/database/schema_versions.dart
```

- **Schema version**: `1` (`AppDatabase.currentSchemaVersion`). No fictitious migration history exists.
- **Snapshot & verification**: `drift_schemas/drift_schema_v1.json` is verified in automated tests using Drift's `SchemaVerifier(GeneratedHelper())`.
- **Fail-closed migration strategy**: `onCreate` runs `m.createAll()`. `onUpgrade` delegates to generated `stepByStep()` and wraps unsupported transitions in `DatabaseMigrationException` without ever resetting or dropping user data. `beforeOpen` unconditionally runs `PRAGMA foreign_keys = ON` and executes `verifyIntegrity()` (`PRAGMA integrity_check` + `PRAGMA foreign_key_check`) after any upgrade.

## Actual verification results (5 December 2026, Linux x86_64)

Environment: Flutter 3.50.0 (stable), Dart 3.14.0, SQLite 3.50.6 (`libsqlite3.so`), Ubuntu 24.04.5 LTS.
Dependency lockfile change: promoted already-locked transitive packages `path` (`1.9.1`), `path_provider` (`2.1.6`), and `sqlite3` (`3.9.2`) to direct dependencies in `mobile/pubspec.yaml`; zero package versions changed.

| Check | Actual result |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0; zero package version changes |
| `dart run build_runner build` | Exit 0; generated `app_database.g.dart` with `fatal_warnings: true` (zero warnings) |
| `dart run drift_dev schema dump / generate / steps` | Exit 0; exported `drift_schema_v1.json`, `test/generated_migrations/`, `schema_versions.dart` |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 61 files, zero changes |
| `flutter analyze --no-pub` | Exit 0; zero issues |
| `flutter test --no-pub test/database/` | Exit 0; 18 passed, 0 failed |
| `flutter test --no-pub` (full regression suite) | Exit 0; 69 passed (51 M1 + 18 M2A), 0 failed |
| Frozen design `design/CashFlow.figcraft` SHA-256 | Unchanged: `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |

## Environment limitations & deferred Android verification

- **Android emulator / AVD**: Not installed in the Antigravity Linux VM; runtime emulator testing is deferred to local Windows workstation / physical Android device.
- **Android NDK / CMake / build-tools 36.0.0**: Not preinstalled in `/opt/android-sdk` (`build-tools` stops at `35.0.0`); `flutter build apk --debug` is deferred to local workstation verification per M2A instructions.

## Validations deferred to M2B (Repositories & Financial Integrity)

As documented in [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md#cross-table-validations-enforced-in-m2b-repositories-and-m6-server-rpc), M2B repositories must enforce transactionally:

- Matching `transactions.kind == categories.kind`, expense-only `budgets.category_id`, and `transfers.fee_category_id` pointing to `system_key = 'transfer_fee'`.
- `occurred_on` matching `Asia/Jakarta` calendar date of `occurred_at`, rejecting future movement dates, and `occurred_on >= wallets.opened_on`.
- Blocking new selection of archived/deleted wallets and categories while retaining archived references on existing history.
- Immutability of `categories.kind` once referenced; preventing tombstones on referenced wallets/categories.
- Checked integer aggregation (`±1_000_000_000_000_000`), negative-balance confirmation freshness, Safe-to-Spend `selected` vs `all_active` membership rules, and `onboarding_completed_at` preconditions.
- Atomic domain mutation + `entity_sync_state` + `sync_outbox` + `outbox_dependencies` writes with idempotent operation UUIDs and rollback verification.

## Known issues

- None for M2A scope. No critical database integrity, isolation, or codegen blockers exist.

## Instructions for M2B

1. Inject `AppDatabase` via `requiredOwnerDatabaseProvider` (or `AppDatabase.inMemory` / `AppDatabase.forFile` in tests) alongside an injectable `Clock` and UUID generator.
2. Implement pure integer parsing, Jakarta date-only utilities, and checked arithmetic under `lib/core/utils/` and typed domain/storage errors under `lib/core/errors/`.
3. Implement feature repositories and an atomic outbox writer that commits domain changes, `entity_sync_state`, `sync_outbox`, and `outbox_dependencies` inside one `db.transaction(...)`.
4. Provision the owner's `transfer_fee` system category idempotently before fee-bearing transfers.
5. Reconcile the October/November `BUSINESS_RULES.md` seed dataset against real Drift repositories and derived views in both in-memory and file-backed tests.
