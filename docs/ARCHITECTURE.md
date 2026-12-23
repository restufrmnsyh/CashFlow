# Architecture specification

M0 established the application entry point and module directories. M1A adds themes, shared UI, Riverpod device preferences/bootstrap and the four-branch GoRouter shell. M1B composes four main screens and guarded form previews; [its inventory](M1B_IMPLEMENTATION.md) records implemented files and limits. M2A implements the owner-scoped Drift/SQLite schema v1 ([M2A_DATABASE](M2A_DATABASE.md)) and M2B implements financial domain utilities, typed errors, `AtomicMutationWriter`, `FinancialQueryService`, all seven feature repositories, and Riverpod repository providers ([M2B_REPOSITORIES](M2B_REPOSITORIES.md)). M3–M4 replace preview fixtures with live local repositories across Beranda, Anggaran, Aktivitas, Safe-to-Spend, wallets, categories, transactions, and transfers; M5 implements Supabase Auth, owner isolation, onboarding ownership, profile management, and account security; M6A–M6D implement the opt-in push/pull synchronization engine (`lib/core/sync/`, `lib/features/synchronization/`) including `OutboxStore`, `PullStore`, `ConflictResolutionStore`, `PullConflictEvidenceStore`, serialized `SyncPushWorker`, `SyncAutoCoordinator`, `ConflictResolutionController`, and FigCraft `#2351`/`#2359` conflict comparison UI ([M6C_CONFLICT_RESOLUTION](M6C_CONFLICT_RESOLUTION.md), [M6D_AUTO_SYNC](M6D_AUTO_SYNC.md)). `shared/models/finance_view_data.dart` defines UI view models without repository/Drift types. Screen state owns masking, scrolling, filters and unsubmitted drafts; only the existing appearance preference is persisted. See [project scope](PROJECT_CONTEXT.md), [schema](DATABASE_SCHEMA.md) and [sync protocol](SYNC_SPECIFICATION.md).

## Structure

```text
mobile/
  lib/
    app/                    # bootstrap, app widget, session coordination
    core/
      theme/                # semantic tokens and ThemeExtension
      routing/              # GoRouter, guards, navigator keys
      constants/            # currency, limits, locale
      database/             # Drift tables, DAOs, migrations
      errors/               # typed validation/storage/auth/sync failures
      utils/                # integer formatting and date-only helpers
      sync/                 # outbox worker, cursors, conflicts, remote adapter
    shared/
      widgets/              # proven cross-feature components
      providers/            # DB, session and repository dependencies
    features/
      auth/
      onboarding/
      dashboard/
      wallets/
      transactions/
      transfers/
      budgets/
      categories/
      safe_to_spend/
      activity/
      settings/
      synchronization/
    main.dart
```

Inside a feature, use `presentation/` for views/widgets, `application/` for controllers and workflows, `domain/` for meaningful rules/value objects, and `data/` for repository/adapters. Do not create four empty layers or a use-case class for each trivial getter. A pure calculation can be a Dart function. Share only demonstrated common behavior. Keep database table classes out of widgets and provider SDK classes out of financial rules.

## Ownership and data flow

| Responsibility | Owner |
|---|---|
| Focus, visibility, unsubmitted draft | Screen/controller; no cloud writes |
| Domain validation, financial calculations | Pure domain functions plus transactional repository rechecks |
| Atomic persistence, projections | Drift DAOs and feature repositories |
| UI subscriptions and dependency overrides | Riverpod providers scoped to session |
| Routing and destructive session reset | App session coordinator and GoRouter |
| Network/auth status | Auth adapter; separate from durable-data state |
| Push/pull/conflict protocol | Core sync engine; UI observes its persisted state |

UI submits a typed command with an entity UUID, operation UUID and expected local revision. The repository revalidates selected owners, active references, ranges and balances inside one database transaction. It changes the domain row, increments local revision, writes its outbox entry and updates any local metadata in that same transaction. Commit produces a reactive query update and `Tersimpan di perangkat` feedback. Failure rolls back everything and keeps the draft.

The sync worker subsequently seals and sends the operation using its server base version. On acknowledgement, another local transaction records the receipt/version, updates the remote shadow and outbox status, and applies the returned canonical payload only if no newer local edit exists. Pull batches update clean records or create explicit conflicts. Neither an HTTP start nor a successful local commit clears pending status. Repositories read local views even while remote work is underway.

Drift's transaction API provides atomic groups and delays stream notifications until completion. Await every statement inside the transaction. [Drift transaction documentation](https://drift.simonbinder.eu/dart_api/transactions/)

## Providers and repositories

Use providers for the account-scoped DB, repositories, clock, money formatter, auth adapter and sync coordinator. Parameterized providers expose wallet detail, month/category budgets and history filters. Application controllers return typed results and disable duplicate submission while a command is active. Persistent data survives widget disposal; transient drafts do not become ledger entries until Save.

Inject the clock and ID generator in tests. Invalidate and dispose the entire owner-scoped provider container before opening a different account. Avoid global cached lists, static auth state and network requests in widget build methods. Providers support both reactive data and dependency substitution. [Riverpod providers](https://riverpod.dev/docs/concepts2/providers)

Repository contracts should expose `watch...`, `get...`, and explicit mutations (`createExpense`, `editTransaction`, `archiveWallet`, `confirmTransfer`). A shared database transaction boundary may span features; a transfer must never be two independently committed repository calls. Do not hide remote sync inside a local `save` method or expose a generic unrestricted table-write service to presentation code.

## Derived state and errors

Balances, budget usage, dashboard totals and Safe-to-Spend derive from local records. Start without a balance cache. Queries use indexed owner/date/wallet/category columns. Optimize only after measurements; any future cache must be updated and reconciled in the same transaction as source rows.

Error classes distinguish validation, missing/archived reference, stale local revision, storage failure, authentication required, retriable network failure, rejected operation and conflict. Map them to Indonesian copy. A conflict is durable unresolved work, not a generic retry loop. Keep raw tokens, passwords, personal notes and amounts out of logs.

## Auth, boot and lifecycle

Bootstrap resolves saved identity and opens only its store; route loading until identity and DB are known. First cloud login replays owned cloud data before deciding whether onboarding is needed. Returning offline sessions can use their initialized store; server authorization is still required for cloud calls. Android background work is a later optimization, never a correctness dependency.

On logout, cancel and await any active `SyncPushWorker` via `ActiveSyncWorkerTracker` before closing SQLite, persist/close the store (and deterministically invalidate `ownerDatabaseProvider` via `ActiveDatabaseTracker` so immediate same-owner re-login always opens a fresh handle), clear in-memory secrets and owner providers, remove secure session tokens, and replace the navigation stack. Preserve unsent records in the same owner's inaccessible store. Reauthentication as that same UID restores access. A successful logout is not a local-data deletion operation.

M0–M4 use dependency-injected debug fixtures, not a hidden production guest mode. M5 uses Supabase's supported token persistence/refresh, password update/reauthentication, and redirect flows, verified against configured provider behavior. Do not roll custom password storage or token encryption. Sessions and access-token expiry are distinct from local data ownership, and M5C separates local onboarding initialization (`OwnerBootstrapController` + atomic `DriftProfileRepository.completeInitialOnboarding`) from M6 initial cloud replay (`sync_checkpoints.initialized`), staying fail-closed by default in staging and unconditionally denying local-onboarding bypass in `production` and `AppBuildMode.release`. M6A (`cf8eeeb`, 18 December 2026) adds the versioned push protocol (`lib/core/config/sync_push_policy.dart`, `lib/core/sync/sync_crypto.dart`, `lib/core/sync/sync_protocol.dart`), `OutboxStore`, socket-cancellable `SupabaseSyncPushTransport` (`SyncAccessTokenSource` backed by `SupabaseAuthAdapter`), serialized `SyncPushWorker`, `SyncCenterController`, and honest `/account/sync` UI (`lib/features/synchronization/`). M6B (local verification PASS, 20 December 2026; hosted deployment & Android QA pending) extends the same serialized worker and transport with `SyncPullProtocol` (`lib/core/sync/sync_pull_protocol.dart`), atomic `PullStore` (with Drift stream invalidation, archived-wallet returning-owner support, dirty-conflict preservation, and owner-private `.pull-conflicts/` evidence), separate fail-closed `syncPullPolicyProvider` (`CASHFLOW_M6B_*`), `OwnerBootstrapController._evaluateCloudOwner`, and `AuthController.handleObservedSessionRevocation`, remaining fail-closed in `production` / `AppBuildMode.release` and never emitting global `Tersinkron` until M6C conflict resolution is complete. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions) · [M5C onboarding & account security](M5C_ONBOARDING_ACCOUNT_SECURITY.md) · [M6A server protocol & push sync](M6A_SERVER_PROTOCOL_PUSH_SYNC.md) · [M6B initial replay & incremental pull](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md)
