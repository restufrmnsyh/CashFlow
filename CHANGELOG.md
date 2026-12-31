# Changelog

All notable milestone deliverables for **CashFlow** (`com.restufrmnsyh.cashflow`) are documented here.

## [1.0.4+6] - 2026-12-31 (`v1.0.4` — E-Wallet Live Camera Scanner & Two-Column Thermal OCR Hardening, M9D)

### Highlights (M9D)
- **E-Wallet Style Native Camera2 Scanner (`ReceiptCameraActivity.kt`, `ReceiptOcrCoordinator.kt`, `ReceiptScanScreen`):**
  - Tapping *Pindai bukti bayar* now opens a fullscreen live Camera2 viewfinder directly (with Mint Green `#65D6AF` corner framing brackets, continuous auto-focus + tap-to-focus, flashlight/torch toggle, in-camera *Galeri* button using Android Photo Picker / `ACTION_OPEN_DOCUMENT` with zero storage permission, and instant back/close dismissal without an intermediate menu).
  - Requests only the standard `CAMERA` runtime permission when needed (with a calm permission-denied fallback offering direct *Pilih dari Galeri* access and zero cloud image upload; temporary captures in `cacheDir/receipt_scan/` are deleted immediately after ML Kit OCR).
  - Fixed Riverpod 3 `autoDispose` lookup in `ReceiptScanController` by querying `categoryRepositoryProvider` and `walletRepositoryProvider` directly.
- **Two-Column Thermal Receipt OCR & `Grand Total` / `Rounding` Accuracy (`ReceiptOcrCoordinator.kt`, `indonesian_receipt_parser.dart`, `receipt_auto_categorizer.dart`):**
  - Added spatial visual-row reconstruction (`reconstructVisualRows`) in `ReceiptOcrCoordinator.kt` using ML Kit `boundingBox` coordinates so wide two-column thermal slips (e.g. `Grand Total :` left + `28.500` right) merge onto the same line left-to-right.
  - Added defense-in-depth Dart parser upgrades: split-column summary label/value block pairing, parking/footer notice exclusion (`Tarif Parkir`, `Mobil : Rp ... Motor : Rp ...` without breaking dedicated parking receipts), `Grand Total > Total > Subtotal` scoring fix, condensed thermal-font OCR digit normalization (`28.50O` / `28. 500`), and deterministic integer `Total + Rounding` reconciliation (`28.501 + (-1) = 28.500`).
  - Filtered footer parking noise out of `ReceiptAutoCategorizer` and weighted merchant-name keyword matches higher than body text. Aligned `CashFlowAppInfo.version` to `1.0.4`.
- **Signed Production R8 APK (`1.0.4+6`) & Verification:**
  - `CashFlow-v1.0.4-android-release.apk` (`101,494,623` bytes / `96.79 MB`, SHA-256 `546800cc080c29bdae52611a2e309255046454cc1477bd6dc24c67ba270ee602`, identical upload signing cert `efec2a2e...329`, `0` embedded secrets, permissions: `INTERNET`, `CAMERA`, `ACCESS_NETWORK_STATE`, `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` — `0` storage permissions).
  - Verified locally (`dart format` `219` files `0` changed, `flutter analyze --no-pub` `0` issues, `flutter test --no-pub` **`428 passed, 0 failed, 15 skipped`** incl. `17/17` `receipt_scan` unit/widget tests; `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, or hosted Supabase config) and on physical **Android 16 (API 36)** via in-place upgrade (`1.0.3+5 → 1.0.4+6`, live camera preview, flashlight, in-camera gallery UI, and `Grand Total` parsing verified, `0` crash logcat).

## [1.0.3+5] - 2026-12-30 (`v1.0.3` — Offline Excel `.xlsx` Financial Recap Export, M9C)

### Highlights (M9C)
- **Zero-Dependency Native OOXML Excel (`.xlsx`) Generator (`lib/features/reports/`):**
  - Implemented a pure-Dart PKZIP/Deflate writer (`xlsx_zip_writer.dart`) and styled two-sheet OOXML `.xlsx` builder (`excel_recap_workbook_builder.dart`) with zero new Dart packages (`pubspec.lock` untouched) and 100% offline execution.
  - **Sheet 1 (`Ringkasan`):** Period summary (total income, total expense including transfer admin fees, net cash flow, and total balance across all active + archived wallets), wallet balance breakdown, and expense/income breakdowns by category.
  - **Sheet 2 (`Riwayat Transaksi`):** Chronological ledger with frozen Brand Indigo (`#3734A8`) header, native Excel integer IDR cells formatted `"Rp"#,##0;-"Rp"#,##0;"Rp"0` (directly summable without floating-point drift), canonical transfer accounting (principal neutral, fee counted once as expense), and XML-escaped `inlineStr` cells neutralizing spreadsheet formula injection.
- **Zero-Permission Android Save & Share Bridge (`ExportFileCoordinator.kt`, `MainActivity.kt`):**
  - Added Android Storage Access Framework (`ACTION_CREATE_DOCUMENT`) for saving `.xlsx` directly to user-chosen storage and `ACTION_SEND` sharing via `FileProvider` (`cacheDir/exports/`), requiring **zero** storage permissions.
  - Fixed Riverpod 3 `autoDispose` stream deadlock in `excelExportDatasetProvider` by executing 5 owner-scoped repository & `FinancialQueryService` queries directly in parallel (verified by live Drift regression test).
- **UI Entry Points & About Version Alignment:**
  - Added a `48×48` download action in `ActivityScreen` (`Aktivitas`) and `Ekspor rekap Excel (.xlsx)` under *Keuangan* in `AccountScreen` (`Akun`), opening `showExcelExportSheet` with period chips (*Bulan ini*, *Bulan lalu*, active months, *Semua riwayat*), live integer-IDR preview, *Simpan file Excel (`.xlsx`)*, and *Bagikan (`.xlsx`)*. Aligned `CashFlowAppInfo.version` to `1.0.3`.
- **Signed Production R8 APK (`1.0.3+5`) & Verification:**
  - `CashFlow-v1.0.3-android-release.apk` (`101,396,167` bytes / `96.70 MB`, SHA-256 `1fb03f952c1dee387b6f6b4e9595d7f1eaeb6df7ec33523006284dbb775c6005`, identical upload signing cert `efec2a2e...329`, `0` embedded secrets, `0` dangerous permissions — only `INTERNET`, `ACCESS_NETWORK_STATE`, and `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`).
  - Verified locally (`dart format` `219` files `0` changed, `flutter analyze --no-pub` `0` issues, `flutter test --no-pub` **`423 passed, 0 failed, 15 skipped`** incl. `3/3` `excel_recap_export_test.dart` covering canonical IDR math, real ZIP/XML inspection, formula-injection safety, dark mode `200%` text scale, and cold Drift DB loading; `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, or hosted Supabase config) and on physical **Android 16 (API 36)** via in-place upgrade (`1.0.2+4 → 1.0.3+5`, live `.xlsx` export verified working, `0` crash logcat).

## [1.0.2+4] - 2026-12-30 (`v1.0.2` — On-Device Receipt Scanning & Auto-Categorization, M9B)

### Highlights (M9B)
- **Zero-Permission On-Device OCR & Share-to-CashFlow (`MainActivity.kt`, `ReceiptOcrCoordinator.kt`):**
  - Integrated bundled **Google ML Kit Text Recognition (`16.0.1`)** directly in native Android Kotlin (100% offline, zero API key, zero cloud image upload, zero `pubspec.lock` changes).
  - Supports three capture paths without adding any dangerous runtime permissions: system camera capture via scoped `FileProvider` cache (immediately deleted after OCR — no `CAMERA` permission), Android 13+ native Photo Picker / `ACTION_OPEN_DOCUMENT` fallback (no storage permission), and **`ACTION_SEND` `image/*`** (*Bagikan / Share ke CashFlow*) gated behind `BootstrapState.previewReady` and owner isolation.
  - Uses Android `ImageDecoder` (`ALLOCATOR_SOFTWARE`) with `ContentResolver`/`BitmapFactory` fallback on a background executor, plus complete R8 full-mode keep rules for ML Kit & Firebase `ComponentRegistrar` in `proguard-rules.pro`.
- **Indonesian Integer-IDR Receipt Parser & Local Auto-Categorizer (`lib/features/receipt_scan/`):**
  - Pure Dart `IndonesianReceiptParser` extracts integer-only Rupiah amounts (prioritizing Grand Total / Total Pembayaran over Subtotal, Tunai, Kembalian, PPN, phone numbers, and ref IDs), detects `Pengeluaran` / `Pemasukan` / `Transfer`, separates transfer principal vs admin fee without double-counting, extracts WIB dates/times (rejecting future dates), and identifies merchant/payment brands.
  - `ReceiptAutoCategorizer` prioritizes personalized matching against the owner's own recent SQLite transaction history first, then Indonesian merchant/keyword buckets matched strictly against active (non-archived) categories and active wallets.
- **Quick Add Integration & Form Pre-Fill:**
  - Added **`Pindai bukti bayar`** inside the existing *Tambah cepat* modal (`quick_add.dart`) and review screen (`/receipt-scan`, `ReceiptScanScreen`) with confidence/source badges, 1-tap kind override, expandable raw OCR text, and pre-fill handoff into `TransactionFormScreen` and `TransferFormScreen` so every financial save still commits through `AtomicMutationWriter`.
- **Signed Production R8 APK (`1.0.2+4`) & Verification:**
  - `CashFlow-v1.0.2-android-release.apk` (`101,264,919` bytes / `96.57 MB` incl. bundled multi-ABI offline ML Kit OCR, SHA-256 `087353effac7c85476e5b210efc46ca0534b06a4499d1336584bd643ae6f2b24`, identical upload signing cert `efec2a2e...329`, `0` embedded secrets, `0` dangerous permissions — only `INTERNET` + normal `ACCESS_NETWORK_STATE` from ML Kit AAR).
  - Verified locally (`dart format` `212` files `0` changed, `flutter analyze --no-pub` `0` issues, `flutter test --no-pub` **`420 passed, 0 failed, 15 skipped`** incl. `12/12` `receipt_scan` tests, `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, or hosted Supabase config) and on physical **Android 16 (API 36)** via in-place upgrade (`1.0.1+3 → 1.0.2+4`, `firstInstallTime` unchanged, live on-device OCR verified on QRIS screenshot & receipt photo, `0` crash logcat).

## [1.0.1+3] - 2026-12-29 (`v1.0.1` — Official Branding & Visual Identity Integration, M9A)

### Highlights (M9A)
- **Official "Flow Rupiah" (02C) Brand Assets (`branding/`):**
  - Precision cubic-Bezier master SVGs (`flow-rupiah-full.svg`, `flow-rupiah-mark.svg`, `flow-rupiah-monochrome-white.svg`, `flow-rupiah-monochrome-indigo.svg`; `98.96%` white IoU & `99.48%` mint IoU vs original `1254×1254` artwork), artifact-free `1024×1024` master PNGs, and GitHub light/dark README badge (`branding/readme/cashflow-logo-readme.png`) stored outside `mobile/` so master assets do not bloat the APK.
  - Aligned brand fills strictly to CashFlow design tokens (`#3734A8` Brand Indigo, `#25216F` Deep Indigo, `#65D6AF` Mint Green, `#FFFFFF` White) with official tagline *"Kendalikan arus, tentukan arah."*
- **Android Adaptive, Monochrome & Legacy Launcher Icons:**
  - Replaced all default Flutter launcher icons with Flow Rupiah adaptive icons (`mipmap-anydpi-v26/ic_launcher.xml` & `ic_launcher_round.xml`), separate `#3734A8` background (`values/colors.xml`), transparent vector foreground (`ic_launcher_foreground.xml`, `maxRadius = 31.4dp <= 33dp` safe circle), Android 13+ monochrome themed icon (`ic_launcher_monochrome.xml`), and supersampled legacy + round PNGs across `mdpi`..`xxxhdpi`.
- **Unified Branded Splash Screen (Android 12+ API, Pre-Android 12 & Flutter Bootstrap):**
  - Added Android 12+ native SplashScreen API themes (`values-v31/styles.xml`, `values-night-v31/styles.xml`) with `windowSplashScreenBackground = #3734A8` and `windowSplashScreenAnimatedIcon = @drawable/ic_splash_logo` (`288dp`, `maxRadius = 76dp <= 80dp` safe circle), matched by pre-Android 12 `launch_background.xml` (API 24–30), themed `NormalTheme` window backgrounds (`#F7F8FC` light / `#121420` dark), and updated `SplashBootScreen` displaying the Flow Rupiah mark, `CashFlow` wordmark, and tagline *"Kendalikan arus, tentukan arah."* with zero artificial delay and reduced-motion support.
- **GitHub README Product Presentation:**
  - Added centered Flow Rupiah header, tagline, Indonesian overview, verified platform/Flutter/release badges, direct APK download & SHA-256 verification links, and *Filosofi Logo* section.
- **Signed Production R8 APK (`1.0.1+3`) & Verification:**
  - `CashFlow-v1.0.1-android-release.apk` (`69,546,085` bytes / `66.32 MB`, `+0.41 MB` vs `v1.0.0`, SHA-256 `1123f75f15ce37ba6b922ef13c685eee6df37b33ef4b57675c267610028b801c`, identical upload signing cert `efec2a2e...329`, `0` embedded secrets, `0` changes to `pubspec.lock`, 5 baseline migrations, Drift schema v1, business logic, or hosted Supabase config).
  - Verified locally (`dart format` `203` files `0` changed, `flutter analyze --no-pub` `0` issues, `flutter test --no-pub` **`408 passed, 0 failed, 15 skipped`** incl. `3/3` `splash_boot_screen_test.dart`, `9/9` binary auditor regressions) and on physical **Android 16 (API 36)** via in-place upgrade (`1.0.0+2 → 1.0.1+3`, `firstInstallTime` unchanged, in-app Dark Mode preserved, launcher/App Info/Recent Apps icons verified, cold start `486 ms`, warm start `148 ms`, `0` logcat errors). Active logged-in session persistence across upgrade was not re-tested because production `auth.users` remained clean (`0` accounts); production sync allowlist remains `0` rows (Option C deny-by-default).

## [1.0.0+2] - 2026-12-29 (`v1.0.0` — Production Release, M8 Complete)

### Highlights (M8A + M8B)
- **M8A — Production Infrastructure, Atomic All-5 Deployment & Security Verification (28 December 2026):**
  - Provisioned dedicated `cashflow-production` Supabase project (`nmxgucwxxyvhghxwdmou`, PostgreSQL `17.12`, isolated from staging) and deployed all `5` verified baseline migrations atomically (`215/215` statements parity, `0 ms` intermediate exposure).
  - Passed isolated CI rehearsals M8A.3a/b/c (`395/395` pgTAP + `86/86` HTTP/concurrency), Data API hardening (`public` only, `Automatically expose new tables = OFF`), `13/13` anonymous HTTP probes denied (`401`/`42501`), `22/22` unique production Auth & SMTP smoke checks across two separate runs, and `14/14` post-cleanup SQL invariants.
- **M8B — Production Client Rollout (Option C), Hardening & GitHub Releases (29 December 2026):**
  - **Production host pinning & fail-closed config:** Hard-pinned `CASHFLOW_ENV=production` to `https://nmxgucwxxyvhghxwdmou.supabase.co` (HTTPS port `443`) with zero fallback to staging (`supabase_config.dart`).
  - **Option C controlled sync rollout:** Added compile-time `CASHFLOW_ENABLE_PRODUCTION_SYNC=true` (default `false`, fail-closed) enabling M6A–M6D atomically, with server-side owner allowlist (`cashflow_sync.sync_authorized_owners`, `0` rows deny-by-default) enforced by PostgreSQL. Authenticated non-allowlisted users land cleanly on `AuthHandoffScreen` (`Akun terverifikasi`) with clear Indonesian guidance.
  - **Environment storage isolation:** Host-namespaced production secure session, PKCE, lifecycle/recovery metadata, returning-owner record, and termination barrier (`secure_auth_storage.dart`) so staging RC state never leaks into production and is never auto-deleted.
  - **Signed production R8 APK (`1.0.0+2`):** `CashFlow-v1.0.0-android-release.apk` (`69,113,285` bytes / `65.91 MB`, SHA-256 `fad2386cf3858ae4dce801250a2c467bca6d3e9947a430537f26c7dacfeaa40b`, v2 RSA 2048-bit upload cert `efec2a2e...329`, `0` embedded secrets, `0` missing icons).
  - **Verification:** `dart format` (`202` files, `0` changed), `flutter analyze --no-pub` (`0` issues), `flutter test --no-pub` (**`405 passed, 0 failed, 15 skipped`**; `15` skipped require disposable local Supabase env vars), and physical **iQOO Z10R 5G (Android 16 / API 36)** production QA covering in-place upgrades (`1.0.0+1 → 1.0.0+2` and `1.0.0+2` over live data), staging isolation, Auth/SMTP OTP, Option C unauthorized/authorized flows, full integer-IDR financial regression, offline-first + reconnect recovery, genuine two-client M6C conflict resolution, server revocation with local data preserved, Dark theme + `200%` font scale (`0` overflow), `57/57` labeled clickable controls, and post-QA cleanup (`VerifyM8A4 14/14 PASS`, `allowlist_row_count = 0`).

### Known Limitations & Skipped Checks
- **Controlled rollout (Option C):** Cloud sync is not open to all public users; `cashflow_sync.sync_authorized_owners` remains empty (`0` rows, deny-by-default) until owners are explicitly authorized.
- **TalkBack live audio traversal:** **Skipped** by user scope in M8B.2 (not tested; structural semantic labels and `>= 48dp` targets were verified).
- **Interim SMTP & deferred features:** Uses temporary Gmail SMTP pending a custom domain; Google Sign-In, Realtime WebSockets, OS WorkManager, and journal/receipt pruning remain deferred post-MVP.

## [1.0.0+1] - 2026-12-25 (M7 Release Candidate — Staging Verified)

### Highlights (M0–M7)
- **M0 — Project & Android Foundation:** Flutter/Dart workspace, Android SDK/Gradle wrapper setup, locked dependency graph, and FigCraft `v1.0-design.5` design freeze.
- **M1 — Themes, Navigation & Visual Shell:** Semantic light/dark design tokens, Indonesian UI copy, five visual bottom-nav slots (`Beranda | Anggaran | Tambah | Aktivitas | Akun` with centered modal `Tambah`), and reusable financial components.
- **M2 — Local-First Database & Financial Integrity:** Owner-scoped Drift/SQLite schema v1, integer-only IDR accounting, `AtomicMutationWriter` (atomic domain write + durable outbox + dependencies), reactive `FinancialQueryService`, and seven owner-scoped repositories.
- **M3 — Financial Entry Flows:** Offline-first Wallets, Categories (with archive preservation), Income/Expense Transactions, and single-record Canonical Transfers with optional fee counted once as expense.
- **M4 — Summaries, Budgets & Safe-to-Spend:** Live repository-backed Beranda, Aktivitas search/filter, Monthly Budget Management, Safe-to-Spend daily allowance, and Post-M4 Android quality gate.
- **M5 — Authentication, Onboarding & Supabase Cloud Foundation:** PostgreSQL 17 cloud schema (8 domain + 3 sync metadata tables) with forced RLS, Android Keystore-backed `flutter_secure_storage` session persistence, email/password + 6-digit OTP + fail-closed recovery, owner-isolated DB teardown, 4-step local onboarding, Profile Management, and Change Password.
- **M6 — Safe Cloud Synchronization (M6A–M6D):**
  - **M6A:** Idempotent, version-checked server push RPC and durable client outbox worker.
  - **M6B:** Initial cloud replay gate and cursor-safe incremental pull RPC.
  - **M6C:** Manual conflict/tombstone resolution (`keep_local` & `accept_remote`), FigCraft comparison UI, and honest `"Tersinkron"` status gate.
  - **M6D (Option A):** Foreground auto-sync coordinator (`2s` mutation debounce, `onResume` + `30s` cooldown, reconnect recovery, persisted backoff, and clean halt/teardown guards).
- **M7 — Release Hardening, UI Polish & Physical Android Acceptance:**
  - Signed R8 release APK (`v1.0.0+1`, `65.9 MB`) with ProGuard/R8 rules for `flutter_secure_storage` and Supabase/Drift, dark native cold-start splash (`#121420`), hardened Android manifest (`allowBackup=false`, `usesCleartextTraffic=false`, `debuggable=false`, single `INTERNET` permission), and removal of user-visible milestone jargon.
  - Pre-close UI polish (`69a5a3f`): replaced top feedback bar with themed floating SnackBar (elevated `#252A3F` in dark mode, `3s` auto-dismiss, zero AppBar shift), refined `CashFlowConfirmationDialog` action hierarchy (`FilledButton` destructive vs `TextButton` secondary with `10dp` vertical / `12dp` horizontal spacing), and wired the Account `Sinkronisasi` row pill to reflect live sync state (`• Tersinkron`).
  - Verified on physical **iQOO Z10R 5G (Android 16 / API 36)** against live `cashflow-staging` and `389/389` offline Flutter tests (`0` failures, `0` static analysis issues).

### Release Boundary
- **Production environment (`CASHFLOW_ENV=production`) remains fail-closed** until a dedicated production Supabase project and Google Play release pipeline are provisioned.
