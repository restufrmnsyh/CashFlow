# Implementation roadmap

M0 was completed on 2 December 2026. M1–M7 are pending. The Phase 5 specifications describe the design-freeze baseline. This roadmap records subsequent implementation and verification.

## M0: Flutter environment and project setup

**Objective:** establish a reproducible Android development environment. **Dependencies:** approved [design freeze](DESIGN_FREEZE.md) and project documentation.

Tasks: inspect existing repository before scaffolding `mobile/`; install/verify a supported Flutter stable/Dart toolchain and Android SDK; run doctor; select compatible package versions; record them; initialize Git only if absent; ignore build output, local environment secrets and signing files; create an empty Android app and basic CI/check commands. Choose an application identifier before external OAuth configuration. Do not create Supabase production resources.

**Expected output:** app shell launches on an emulator/device, pinned dependency lockfile, documented toolchain and run commands. **Acceptance:** another developer can reproduce the build without private credentials. **Tests:** stock smoke test, format, analyze, debug Android build and launch.

- [x] Toolchain and Android license status verified and recorded.
- [x] Android scaffold, app package lockfile and Git ignore rules reviewed.
- [x] Smoke checks and device launch verified on the Android 11 emulator.

M0 uses Flutter stable 3.50.1, Dart 3.14.0, JDK 22.0.2 and Git 2.47.1.windows.1. The Android SDK uses API 36, build-tools 36.0.0 and command-line tools 22.0. `mobile/lib/app/` owns the baseline widget, with `core/`, `shared/` and `features/` reserved for the documented modules. The root Git repository ignores SDKs, credentials, machine configuration, signing files, databases and generated output. The provisional application ID is `com.example.cashflow`.

All nine requested runtime packages and three named development packages resolved with stable versions. The [root setup instructions](../README.md#android-development) list each resolved version and command. The [application lockfile](../mobile/pubspec.lock) includes transitive versions. The app starts with a single CashFlow label. Its smoke test pumps that same widget.

The machine initially had Java and Git. Flutter and the Android SDK were installed under the ignored `.tooling/` directory. Git trusts this project path in the current user's configuration because sandbox initialization assigned a different owner to `.git`. The freeze checksum still matches, and the repository has no configured remote. All requested project documents were present. The design-only status in the freeze record describes Phase 5.

The requested format, analysis and widget checks passed. The first cold debug build failed while closing Kotlin incremental caches for two plugins. The retry uses a same-volume Pub cache, a 2 GiB Gradle heap and two workers. Android SDK Manager recorded acceptance of the standard Android SDK license. Doctor also reports seven other package licenses outstanding and a missing Visual Studio desktop workload.

Verification on 2 December 2026 used `flutter pub get --enforce-lockfile`, `dart format --output=none --set-exit-if-changed lib test` (three files, zero changes), `flutter analyze` (zero issues) and `flutter test` (one smoke test passed). The final `flutter build apk --debug --no-pub` exited successfully in 35.6 seconds. An earlier retry produced the APK but was interrupted before Gradle exited. The final artifact is 168,964,853 bytes with SHA-256 `1eb47dfac51be3a2941418fce38c7cfd7a79bc52d192912b48eba5f8cb128a2a`. Android's packaging tool confirmed the CashFlow label and `com.example.cashflow.MainActivity` launcher.

Device verification used the standard emulator with host graphics, AOSP Android 11 (API 30), x86_64. The headless API 35 guest failed to complete boot, and headless API 30 did not respond reliably to ADB. On the standard API 30 guest, `flutter devices` listed `emulator-5584`, `flutter run` installed the built debug APK, and Android reported `com.example.cashflow/.MainActivity` resumed. UI Automator found the CashFlow label. The emulator was stopped after verification. Testing on physical hardware remains part of the later device checklist. M1 can proceed.

## M1: App foundation, design system and navigation

**Objective:** build semantic light/dark UI and four-branch navigation. **Dependencies:** M0.

Tasks: import Inter with license; implement [tokens](DESIGN_TOKENS.md), shared buttons/inputs/nav/rows/dialogs; configure Riverpod dependencies and GoRouter shell; create representative empty/loading/error/offline states; add centered modal Quick Add; implement keyboard/Back/draft protection and appearance persistence behind a debug fixture. Build screen composition incrementally against exports; no hardcoded credentials or mock success in release.

**Expected output:** navigable visual shell matching native design. **Acceptance:** correct five labels, no FAB/fifth branch, state retained per tab, both themes readable, touch targets >=48. **Tests:** theme/widget comparisons, modal dismissal, independent branch stacks, unsaved Back, text scaling and focus semantics.

- [ ] Reusable components and theme mappings reviewed.
- [ ] Shell/Quick Add and guards have navigation tests.
- [ ] Screenshot differences and accessibility limits recorded.

## M2: Drift database and repository foundation

**Objective:** persist correct owner-scoped data atomically. **Dependencies:** M1 and [schema](DATABASE_SCHEMA.md).

Tasks: implement local domain tables, replication metadata, outbox/checkpoint/conflict tables and indexes; enable FKs; implement integer/date parsing and checked arithmetic; repository transactions; derived balance/expense views; migration harness and fixture factories; inject a debug-only fixed owner and clock. Include outbox creation now, even though networking waits until M6.

**Expected output:** local repositories with reactive queries and migration tests. **Acceptance:** no partial domain/outbox commits; owner predicates everywhere; local revisions and stable UUIDs; restart retains data. **Tests:** in-memory and file-backed Drift tests, FK/unique/range failures, rollback injection, migrations, deterministic sample reconciliation.

- [ ] Tables/constraints and financial views match specs.
- [ ] Atomic outbox and rollback tests pass.
- [ ] File reopen and cross-owner rejection tested.

## M3: Wallets, categories, transactions and transfers

**Objective:** complete daily recording offline. **Dependencies:** M2.

Tasks: wallet creation/detail/edit/archive; category type/name/icon/color/archive; income/expense create/edit/delete; integer currency entry and date selection; transfer review/confirmation with canonical fee; negative-balance consent; local-save feedback and durable pending count. Connect all screens to repositories, load edit values from records and handle stale revisions. Keep transfer edit/delete out of the product UI unless approved separately.

**Expected output:** usable offline financial journal. **Acceptance:** balances match accounting rules, archives preserve history, duplicate submit is idempotent, interrupted writes cannot produce a half transfer. **Tests:** [business vectors](BUSINESS_RULES.md), edit/delete reversal, archive reference rules, double taps, storage failure and process restart.

- [ ] Core CRUD and confirmations implemented with no network dependency.
- [ ] Transfer and fee counted exactly once.
- [ ] History and local persistence verified after restart.

## M4: Dashboard, budget, activity and Safe-to-Spend

**Objective:** derive trustworthy financial summaries. **Dependencies:** M3.

Tasks: dashboard totals and horizontal wallets; balance masking; monthly category budgets and unique constraints; threshold states; searchable/filterable grouped activity with stable IDs; Safe-to-Spend config/calculation/expired/deficit states; selected wallet archive handling; local-midnight refresh and empty views.

**Expected output:** complete local-first MVP behind debug identity. **Acceptance:** reference fixture reconciles; no floating point; months and integer rounding correct; archived balances do not vanish. **Tests:** date boundaries, unbudgeted expenses and fee categories, 80/100/over-limit budgets, query filters, safe-day zero/negative/remainder, both themes.

- [ ] Dashboard/history/budget queries agree with ledger.
- [ ] Safe-to-Spend edge cases and midnight refresh tested.
- [ ] End-to-end offline recording/review journey works.

## M5: Authentication and Supabase integration

**Objective:** replace debug identity with real owner-scoped accounts. **Dependencies:** stable M0–M4.

Tasks: configure a disposable Supabase environment; implement email/password, verification/recovery, profile and onboarding guards; secure supported session persistence; account database isolation; password-change reauthentication; staging migration/RLS tests; provider callback setup. Verify actual email-code templates or supported recovery link flow before freezing integration details. Ensure onboarding cannot overwrite existing cloud data. Do not enable cloud financial writes until M6.

**Expected output:** real authentication and tested ownership boundary. **Acceptance:** no service-role key in mobile; debug identity impossible in release; different UID sees no old data; existing offline owner retains local access appropriately; fresh login requires network. **Tests:** validation, expiration/revocation, recovery replay/expiry, logout/back reset, account switch during requests and malicious direct/RPC ownership access.

M5 is an integration milestone, not a claim that M6 bootstrap already works. While cloud financial replication is disabled, test identity against isolated staging fixtures. Before enabling accounts with existing remote financial data, implement and test M6's initial replay gate; do not route such an account into empty-wallet onboarding as a temporary shortcut.

Google Sign-In can be a separate follow-up after email flows pass; when deferred, hide its release CTA and record the scope change. Provider console setup, signing fingerprints and device OAuth tests are real dependencies, not a one-line task.

- [ ] Email and recovery flows verified with staging provider.
- [ ] RLS/RPC isolation tests pass; secrets scan completed.
- [ ] Session lifecycle and onboarding ownership tested.
- [ ] Google availability/defer decision recorded truthfully.

## M6: Offline-first synchronization

**Objective:** add recoverable cloud replication without data loss. **Dependencies:** M5 plus stable local mutation/outbox behavior.

Implement in this order: (1) server counter/receipt/journal and versioned RPC, (2) local sealing/dependencies/retries, (3) initial and incremental pull, (4) acknowledgements with concurrent local edits, (5) tombstones and manual conflicts, (6) UI status mapping, (7) adversarial multi-client tests. Use manual foreground sync initially. No silent LWW, unprotected REST upsert or timestamp-only cursor.

**Expected output:** safely restartable manual sync, durable conflict handling and accurate cloud status. **Acceptance:** duplicates have one effect; concurrent commits never disappear; rejected/conflicted records remain recoverable; a lost response does not duplicate payments; switching accounts cannot apply a stale response to the wrong DB. **Tests:** every sync/concurrency/isolation case in [TESTING](TESTING.md), including two real staging clients and fault injection.

If the deadline is short, keep cloud features disabled rather than shipping partial conflict protection. Background jobs, realtime, automatic scheduling, receipt/journal pruning and scalable snapshot bootstrap remain deferred. Do not claim multi-device readiness until the gate passes.

- [ ] Server atomicity, idempotency and reliable cursor verified.
- [ ] Local worker recovery and initial pull verified.
- [ ] Manual conflict/tombstone flows preserve all evidence.
- [ ] Failure/concurrency/isolation suite and staged two-device test pass.

## M7: Testing, UI polish and Android build

**Objective:** release a tested Android artifact for the implemented scope. **Dependencies:** M0–M5; M6 mandatory for cloud-enabled release.

Tasks: run all relevant test suites; compare main/auth/supporting screens against exports; check narrow phones, large fonts, keyboard, TalkBack, offline/restart, timezone boundaries, animations and Android Back; profile real performance before optimizing; verify migrations and restore paths; remove debug controls; document deferred features; configure secure release signing outside source; build and install a release candidate.

**Expected output:** versioned Android build, reproducible instructions and truthful release checklist. **Acceptance:** no critical financial/isolation/data-loss defects; no dead visible controls; no secrets; design regressions resolved; installation and offline journeys pass on a physical device. **Tests:** unit/DB/repository/widget/navigation/auth plus sync if enabled; device checklist in TESTING; format/analyze/build.

- [ ] Relevant automated suites and static analysis pass.
- [ ] Physical Android acceptance evidence recorded.
- [ ] Deferred cloud/Google features hidden or honestly unavailable.
- [ ] Release artifact/version/signing handling documented.
- [ ] Known issues assessed; no critical release blocker remains.
