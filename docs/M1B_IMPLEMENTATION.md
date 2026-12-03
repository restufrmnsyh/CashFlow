# M1B implementation and visual review

Implementation date: 3 December 2026. M1B builds on the committed M1A foundation (`aadd2d3`); it does not change the frozen design or introduce production finance, identity or networking. Verification results are recorded in [TASKS](TASKS.md). Native implementation captures live in [design/implementation/m1](../design/implementation/m1/README.md).

## Implemented UI

| Feature | Components and behavior |
|---|---|
| Beranda | Greeting/profile action, balance masking, income/expense summary, horizontally scrolling wallet rail, Safe-to-Spend link and recent transactions with an Activity link |
| Anggaran | Month selector, total/remaining budget, aggregate spending progress, three category budgets, exact 80%/100% thresholds, reached/exceeded and empty-period states, manage/detail entry points |
| Aktivitas | Search, grouped history, date/wallet/category/type filters, income/expense/transfer styling, clearable empty results and empty history |
| Akun | Profile, wallet/category entries, truthful local/offline sync indicator, persistent appearance, security/about entries and preview logout confirmation |
| Quick Add | Three choices, close/scrim/drag/Back dismissal, originating branch retention and modal dismissal before focused form navigation |
| Form previews | Integer amount, wallet selection, note, transfer destination/fee fields, keyboard scrolling and dirty Back/Cancel confirmation; Save is explicitly unavailable |

Main views use the existing semantic light/dark themes and bundled Inter. Reusable view data stays in `shared/models/finance_view_data.dart`. Financial amounts remain integers; only layout metrics and progress-bar painting use floating-point values. `core/utils/rupiah.dart` groups integer digits without converting money to double.

## Files and responsibilities

Paths below are relative to `mobile/`.

| Path | Responsibility |
|---|---|
| `lib/app/preview/financial_fixture.dart` | Compile-time/build-policy/session gated deterministic fixtures and debug scenarios |
| `lib/app/preview/preview_states.dart` | Shared loading, empty and retryable-error compositions |
| `lib/app/preview/development_destination.dart` | Clearly labelled future-feature destination and debug scenario controls |
| `lib/app/foundation_screens.dart`, `lib/app/navigation_shell.dart` | Retained bootstrap/unavailable handling; Quick Add destination dispatch |
| `lib/app/cashflow_app.dart` | Theme-aware native status/navigation bar styling |
| `lib/core/routing/app_router.dart` | Four branch screens, focused routes and validated fixture IDs |
| `lib/core/utils/rupiah.dart` | Exact integer IDR display |
| `lib/shared/models/finance_view_data.dart` | Immutable UI models and preview enums; no repository or database types |
| `lib/shared/widgets/cashflow_icon.dart` | Editable native vector paths transcribed from frozen SVG exports |
| `lib/shared/widgets/finance_widgets.dart`, `screen_layout.dart` | Category icon, transaction row, filter chip and shared responsive page sections |
| `lib/shared/widgets/bottom_navigation.dart`, `inputs.dart`, `overlays.dart`, `quick_add.dart` | Existing foundation controls adapted to final compositions |
| `lib/features/dashboard/presentation/` | Home screen, balance/summary/wallet/Safe-to-Spend cards |
| `lib/features/budgets/presentation/` | Budget composition and integer threshold/progress helpers |
| `lib/features/activity/presentation/` | Fixture search, filters and grouped Activity composition |
| `lib/features/settings/presentation/` | Account, profile/settings rows, sync indicator and persisted appearance selector |
| `lib/features/transactions/presentation/draft_preview_screen.dart` | Expense/income/transfer draft demonstration; no writes |
| `test/financial_fixture_test.dart` | Aggregate reconciliation, integer display, budget boundaries, filters and fixture restrictions |
| `test/main_screens_test.dart` | Screen matrix, masking/scrolling, filters, states, theme and logout |
| `test/draft_navigation_test.dart` | Each Quick Add choice from every branch, dirty guard, Back/Cancel and keyboard |
| `test/navigation_test.dart`, `test/flutter_test_config.dart` | Preserved M1A navigation coverage using real screen actions and local Inter in tests |

No dependency, Android SDK, Gradle configuration, database schema or production resource changes are needed for M1B.

Final verification: locked dependency resolution passed; all 45 Dart files are formatted; analysis found zero issues; all 51 tests passed. The final debug APK built successfully in 20.6 seconds and launched on the existing API 30 emulator. Fifteen unedited Android captures were reviewed: twelve main/modal theme comparisons plus three keyboard/dirty-draft evidence images. Native appearance persisted through restart, and native Back/continue/Cancel/discard returned to the originating Activity branch. Original emulator display settings and system appearance were restored. No Dart exception, RenderFlex overflow or fatal Android runtime failure matched the inspected runtime log. EGL startup diagnostics are recorded separately in the screenshot review.

## Fixture contract

The baseline accounting date is 24 November 2026 in the design's Indonesian context. Total balance is Rp5.245.000; income Rp6.500.000; expenses Rp1.255.000; monthly budget Rp2.150.000; remaining Rp895.000; daily allowance Rp84.000. Wallets are BCA Rp2.450.000, DANA Rp1.295.000 and Tunai Rp1.500.000.

The visible list deliberately follows the five frozen representative rows: lunch Rp35.000 and transfer Rp200.000 on 24 November, shopping Rp185.000 and transport Rp24.000 on 23 November, and salary Rp6.500.000 on 1 November. Beranda shows its first three rows. This visible subset is not a complete ledger and should not be summed to infer the displayed monthly expense. Separate reconciliation entries in the fixture complete the documented October/November arithmetic; they are tested but are not rendered as additional design rows. No extra debit/credit transaction legs are created for transfers, and the baseline has no fees.

Budget usage is food Rp520.000/Rp600.000, shopping Rp385.000/Rp700.000 and transport Rp350.000/Rp850.000. Scenario limits of Rp520.000 and Rp400.000 demonstrate 100% and 130% food usage, with corresponding aggregate budgets updated. The allowance test uses Rp3.405.000 obligations, Rp1.000.000 reserve and ten days to 4 December.

Fixtures require `kDebugMode`, debug build policy and the preview session. Restrictive release/profile policies expose no fixture data and cannot enter the shell. These are debug-process policy tests, not acceptance tests of a signed release APK. The main composition has no intrusive preview banner; profile semantics, future destinations and form copy identify development behavior. The About development destination exposes empty/loading/error/offline/reached/exceeded scenarios. Error Retry returns to the standard fixture; an offline banner never claims cloud success.

## Navigation and limits

The five equal visual items remain Beranda, Anggaran, Tambah, Aktivitas and Akun over four indexed-stack branches. Tambah remains a modal action; no FAB or fifth history exists. Branch stacks, main scrolling, wallet rail position and local search/masking state survive tab changes.

Implemented focused previews are `/transactions/new?kind=expense|income` and `/transfers/new`. A typed `QuickAddOrigin` preserves return context without putting draft data in a URL. A dirty in-memory draft asks whether to continue or discard. Save stays disabled, and no local/cloud mutation or successful transaction notification is possible.

Other links intentionally open labelled development destinations: wallet list/detail, category list, Safe-to-Spend, profile/security/sync, budget manage/detail, transaction/transfer detail and About. Only known fixture IDs and supported transaction kinds are accepted. Real owner-scoped lookups, UUID validation and auth/setup routes remain later milestones. `/budget/manage` and `/account/about` remain branch-nested to preserve M1A stack regression coverage.

The visible Activity chips remain Tanggal, Dompet and Kategori. The category sheet includes transaction-type choices, preserving the reference's three-chip arrangement while supporting combined type/category filtering. Search and filters operate only on visible deterministic rows. The month picker demonstrates October/November/December; only November has budget data.

Appearance uses M1A's device-local `system/light/dark` preference and serialized writes. Logout explicitly confirms ending the preview session, clears protected routes and returns to the unavailable-auth boundary. It does not simulate a real logout protocol or delete financial data.

## Deferred work

M2 introduces owner-scoped Drift repositories, schema/migrations and atomic outbox writes. M3/M4 replace illustrative fixtures with validated financial entry and derived queries. M5/M6 own real authentication, account lifecycle and safe sync. Future form fields, management/detail screens and actual financial success are deliberately unavailable here. Physical-device TalkBack, newer-API predictive Back, signed-release testing and performance measurements remain M7 gates. Reconcile the future profile schema's light/dark-only field with the existing device-local system preference before integrating it; M1B does not change that schema.
