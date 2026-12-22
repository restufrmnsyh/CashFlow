# Flutter navigation specification

Implementation status: M1A–M4S implement the four live repository-backed branch screens, root Quick Add modal, and full local financial CRUD/detail routes. M5B implements the authentication routes (`/boot`, `/auth/welcome`, `/auth/login`, `/auth/register`, `/auth/verify`, `/auth/forgot`, `/auth/reset`), fail-closed password recovery and session-revocation guards, and the `#2392` logout confirmation sheet with deterministic owner-DB teardown. M5C implements the fail-closed ownership/bootstrap gate (`ownerStoreLoading`, `onboardingRequired`, `authorizedOnboarding`, `onboardingComplete`), production onboarding routes (`/onboarding`, `/onboarding/profile`, `/onboarding/wallet`, `/onboarding/complete`), live Edit Profile (`/account/profile`), and Account Security / Change Password (`/account/security`, `/account/security/password`) while keeping email change, Google Sign-In, MFA, and account deletion deferred with zero dead CTAs. M6A (`cf8eeeb`, 18 December 2026) wires live `/account/sync` (`SyncCenterScreen`) for explicit opt-in manual push; M6B (`163bef6`, 21 December 2026 — development sign-off PASS on local PG 17, hosted `cashflow-staging`, and native Android API 30) wires `OwnerBootstrapController._evaluateCloudOwner` and `SplashBootScreen` replay progress for opt-in initial cloud replay & incremental pull while blocking offline uninitialized owners; and M6C (local verification PASS, 22 December 2026; hosted deployment & Android QA pending) wires the strictly UUID-validated, owner-scoped `/account/sync/conflicts/:id` route (`SyncConflictScreen`, `#2359`) returning a neutral unavailable screen on invalid/missing/foreign IDs, tappable conflicts and `.pull-conflicts/` evidence panel on `/account/sync`, and the gated `"Tersinkron"` status. [M5B authentication](M5B_AUTHENTICATION.md) · [M5C onboarding & account security](M5C_ONBOARDING_ACCOUNT_SECURITY.md) · [M6A server protocol & push sync](M6A_SERVER_PROTOCOL_PUSH_SYNC.md) · [M6B initial replay & incremental pull](M6B_INITIAL_REPLAY_INCREMENTAL_PULL.md) · [M6C conflict resolution](M6C_CONFLICT_RESOLUTION.md) · [M1B routes and limits](M1B_IMPLEMENTATION.md). The full route map and real owner/auth/data guards below remain the contract through M7.

Translate the existing native prototype, do not create 90 separate Flutter routes for its representative states. IDs below are FigCraft layer IDs. [PROTOTYPE_FLOW](PROTOTYPE_FLOW.md) preserves presenter evidence; [DESIGN_FREEZE](DESIGN_FREEZE.md) records current inspection limits.

## Shell and guards

Use `StatefulShellRoute.indexedStack` with four independent navigator keys: Beranda `/home`, Anggaran `/budget`, Aktivitas `/activity`, Akun `/account`. The five visible items are equally distributed; the middle Tambah is an action, not a branch. Map visual indices 0,1,3,4 to branch indices 0,1,2,3. Tab switches preserve each branch stack/scroll; tapping the selected tab may return to its branch root. Preserve UI theme across switches. [GoRouter stateful shell API](https://pub.dev/documentation/go_router/latest/go_router/StatefulShellRoute-class.html)

Guard order: bootstrap/session unknown -> `/boot`; unauthenticated -> `/auth/welcome` or login; authenticated but initial cloud replay not complete -> bootstrap loading/offline retry; initialized owner missing profile/first wallet/onboarding completion -> onboarding; otherwise requested authorized route or `/home`. Never show another user's shell while guards resolve. A previously initialized offline owner may enter its store even if remote refresh is pending. Auth failures stop cloud work, not erase the local DB.

On login/onboarding success, replace auth/setup navigation with shell. On logout dispose owner navigation and replace root with `/auth/login`; Android Back cannot reopen financial views. Deep links resolve parameters through an owner-scoped repository. Missing/deleted/foreign-owned IDs produce a neutral unavailable view with Back, never another user's information. Allowlist deferred return destinations; never put tokens, email addresses or drafts in route URLs.

## Route map

Names are proposed stable GoRouter names; paths are the implementation contract. Nested detail/edit routes retain their owner and parent. Shared focused routes use the root navigator above the shell and keep a typed origin so Back returns to the correct tab/detail.

| Name | Path | FigCraft reference / behavior |
|---|---|---|
| boot | /boot | Splash #1252 / saved session #4626; loading guard |
| welcome | /auth/welcome | #1254 |
| login | /auth/login | #1262; error/visibility/loading variants inline |
| register | /auth/register | #1270 |
| verifyEmail | /auth/verify | #1278; pending email in controller memory |
| forgotPassword | /auth/forgot | #1286; sent state #1358 |
| resetPassword | /auth/reset | #1294; only valid recovery context; success #1366 |
| onboardingWelcome | /onboarding | #1406; registration success #1350 precedes setup |
| onboardingProfile | /onboarding/profile | #1414, validation #1438 |
| onboardingWallet | /onboarding/wallet | #1422, validation #1446 |
| onboardingComplete | /onboarding/complete | #1430; completion commits once |
| home | /home | #251, mirror #590 |
| budget | /budget | #282, mirror #621; selected month as YYYY-MM query |
| activity | /activity | #313, mirror #652; filters in branch controller |
| account | /account | #344, mirror #683 |
| newTransaction | /transactions/new?kind=expense or income | #2009 / #2017 |
| transactionDetail | /transactions/:id | #2025 |
| editTransaction | /transactions/:id/edit | #2033; preload owner record |
| wallets | /wallets | #2066 |
| newWallet | /wallets/new | #2074 |
| walletDetail | /wallets/:id | #2082 |
| editWallet | /wallets/:id/edit | #2090 |
| newTransfer | /transfers/new | #2115 |
| reviewTransfer | /transfers/review | #2123; requires typed unsaved draft, not an ID |
| transferDetail | /transfers/:id | #2131; success #4630 is local confirmation state |
| manageBudgets | /budget/manage | #2156; within Anggaran branch |
| newBudget | /budget/new | #2164 |
| budgetDetail | /budget/:id | #2180; reached/over-limit #2204 |
| editBudget | /budget/:id/edit | #2172 |
| safeToSpend | /safe-to-spend | #2221; deficit #2237, unconfigured #2245, expired #2253 |
| editSafeToSpend | /safe-to-spend/edit | #2229 |
| categories | /categories?kind=expense or income | #2262 / #2270 |
| newCategory | /categories/new | #2278 |
| editCategory | /categories/:id/edit | #2286 |
| editProfile | /account/profile | #2368 |
| security | /account/security | #2384 |
| changePassword | /account/security/password | #2376; provider capability/recent auth guard |
| about | /account/about | #2400 |
| syncCenter | /account/sync | #2311 / #2319 / #2327 / #2335 / #2343 / #2351 |
| syncConflict | /account/sync/conflicts/:id | #2359; local conflict UUID, owner checked |

Register static `new`/`review` paths before `:id` where matching could be ambiguous. UUIDs are parsed and validated, never treated as arbitrary database filters. Month query values validate year/month. Filters reference stable owner IDs; an archived/deleted selection is displayed clearly or removed with notice.

## Modals, forms and Back

Quick Add is a root `showModalBottomSheet` over the selected branch, references #1107/#1153/#1061 and component #217. Pengeluaran/Pemasukan/Transfer dismiss it and push a focused form. Store origin as a typed route context; Cancel returns there. Outside tap, close, Android Back and downward drag dismiss the sheet before navigating the underlying branch. There is no separate FAB.

Wallet/category/date/type/color/icon/theme/filter choices use native modal sheets. Theme applies semantic tokens immediately and persists the preference. Month/date pickers must be real accessible controls; prototype #2812 and #2408 section are examples. Snackbar dismissal never navigates.

Delete transaction (#2041), delete budget (#2188), archive wallet (#2098), archive category (#2294), negative balance (#2147), unsaved draft (#2427/#2480), and logout (#2392) are modal confirmations or focused dialogs, not durable app destinations. Cancel, outside tap and Back are non-destructive. Saving/deleting uses a disabled/loading submit state to prevent duplicate commands. Confirmation previews the exact current draft/revision; stale confirmation revalidates.

Dirty form Back/Cancel invokes a pop guard and offers `Lanjut mengisi` or `Buang perubahan`. Preserve the draft while the guard is open. Save returns a typed result and correct saved-detail/list destination; reactive repositories refresh totals. Edit forms load the existing amount, wallet, category, date and note before enabling Save. Raw FigCraft editor exports show default variable values; they are not instructions to initialize an edit form empty.

Android Back: dismiss keyboard first where platform behavior requires it, then top modal, then nested route, then shell root/exit. Preserve tab histories; do not synthesize a fifth Add history. GoRouter implementation must test predictive Back/pop guard behavior on the pinned Flutter version. Authentication/setup completion uses replacement so Back does not revisit a submitted form.

## States, provider flows and prototype limits

Empty inputs, invalid email, incorrect password, loading, auth failure, no internet and success are view states, not user-addressable URLs. Display inline validation while retaining input. A bootstrap DB/open error has retry/recovery guidance; do not silently start an empty database. A missing entity view offers a safe return. Error messages must not expose foreign IDs or tokens.

Supabase auth/recovery and Google callbacks enter a validated callback handler which resolves the session before routing. Configure actual OTP templates/deep links to match the final six-digit verification/recovery design where supported; provider setup and end-to-end email tests are M5 work. Recovery must not grant normal app access before password update. Google picker screenshots are illustrative, not a custom replacement for provider consent. Hide Google entry points in a release where that integration is deferred; never leave a nonfunctional button.

The test-only sync scenario selector #4647 is not a production route. Historical error/after-delete frames model UI states. FigCraft supports example actions, conditions, overlays and theme changes; it does not clear presenter history, implement a ledger, invoke Android Back, authenticate or synchronize. Flutter must implement those behaviors, not emulate prototype limitations.
