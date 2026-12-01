# CashFlow project context

Design version `v1.0-design.5` was frozen on 26 November 2026. M0 added the Android Flutter baseline under `mobile/`. Start with the [editable design](../design/CashFlow.figcraft), [freeze record](DESIGN_FREEZE.md) and [current milestone status](TASKS.md).

## Product and users

CashFlow is an Android personal finance app for Indonesian users who manually track spending across cash, bank accounts and e-wallets. The problem is fragmented balances and uncertainty about how much remains available today. The product should make recording a movement quick, preserve records without a connection, and make budget and synchronization status understandable.

Success means a user can set up a wallet, record a transaction offline, see correct balances and monthly spending immediately, and later synchronize without duplicating or silently replacing financial records. No adoption, performance or financial-return metrics have been measured yet.

## Scope

The MVP includes email/password authentication, short profile/wallet onboarding, multiple wallets, income, expenses, internal transfers with optional fees, category management, dashboard, monthly category budgets, Safe-to-Spend, searchable/filterable history, profile/settings, light/dark appearance, local persistence, and a cloud synchronization foundation. Google Sign-In is designed but can be deferred. Android, Indonesian UI and integer IDR are the only launch platform, language and currency.

Out of scope: AI financial assistant, receipt OCR, automatic bank integration, investments, forecasts, recurring transactions, savings goals, iOS release and advanced reporting. A wallet named BCA or DANA is a manually maintained account, not a bank connection.

## Journeys

1. Register online, verify email, choose a profile name, create a Tunai/Rekening bank/E-wallet wallet with an optional opening balance, enter Beranda.
2. Open centered Tambah, choose Pengeluaran/Pemasukan/Transfer, complete fields and save locally. See the new record and pending cloud status.
3. Review Anggaran or Aman dibelanjakan, inspect the calculation, adjust its inputs, return to the originating tab.
4. Review Aktivitas, filter records, edit or confirm deletion. Archive a wallet/category while retaining historical references.
5. Open Akun and Sync Center; retry pending work or explicitly choose a version when a conflict exists.

## Technical decisions

The stack uses Flutter and Dart, Riverpod for reactive state, GoRouter for navigation and Drift/SQLite for local storage. Later milestones add Supabase Auth, PostgreSQL, RLS and outbox synchronization. M0 established root Git version control and resolved compatible packages. [Toolchain and dependency versions](../README.md#android-development)

Use the feature-first structure in [ARCHITECTURE](ARCHITECTURE.md). Money, posting and rounding rules live only in [BUSINESS_RULES](BUSINESS_RULES.md); tables in [DATABASE_SCHEMA](DATABASE_SCHEMA.md); replication in [SYNC_SPECIFICATION](SYNC_SPECIFICATION.md). Other documents summarize these contracts and do not override them.

## Design and offline requirements

Preserve the indigo identity, Inter hierarchy, semantic modes, restrained surfaces and five equal navigation targets: Beranda, Anggaran, Tambah, Aktivitas, Akun. Tambah opens a modal over one of four persistent branches. It is not a floating button or fifth branch. All functional targets are at least 48 logical pixels. The horizontal wallet rail is intentional. See [DESIGN_TOKENS](DESIGN_TOKENS.md).

Once an account has successfully authenticated and its local store is initialized, financial reads and writes work offline. A fresh installation cannot authenticate or discover cloud data without a connection. Local completion never means cloud acknowledgement. Auth expiry pauses sync without deleting local changes. Owners have separate databases, provider scopes, routes and outboxes. No account can inspect another account's cached data.

## Delivery boundaries

Prioritize M0–M4 as a working local application tested with a debug-only identity fixture. M5 adds real identity; the fixture must never be enabled in release. M6 gates any claim of cloud sync. A deadline may defer Google, background scheduling, realtime subscriptions, automatic sync, cloud rollout and multi-device release. Keep unsent changes durable and the UI honest; never enable an unsafe subset of conflict/idempotency handling to meet a deadline. Email/password and local financial correctness remain core scope.

## Definition of done

An implementation milestone is done when its acceptance checks in [TASKS](TASKS.md) pass. Product release additionally requires accurate integer accounting, atomic writes/outbox, preserved history, RLS and owner isolation, validated auth/recovery, both themes, accessible error/empty/loading/offline states, Android device testing, recoverable migrations, and passing format/analyze/relevant tests. Cloud-enabled releases must pass lost-response, concurrent-writer, tombstone and conflict tests. The Phase 5 design approval is permission to begin implementation, not evidence of software readiness.
