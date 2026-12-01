# Design freeze

**Version:** `v1.0-design.5`  
**Review date:** 26 November 2026 (Asia/Jakarta)  
**Financial reference date:** 24 November 2026, next income 4 December 2026  
**Decision:** approved to begin Flutter implementation. No critical design/handoff blocker was identified. This is a design freeze, not approval of unimplemented software, cloud security or production release.

## Saved source and connection

[CashFlow.figcraft](../design/CashFlow.figcraft) remains the editable source. It was saved through native FigCraft MCP and reopened to verify the named version-history checkpoint. All existing screens, design variables, components and prototype connections were preserved; no layout was recreated and no design was flattened.

The registered FigCraft tool namespace was unavailable in this session. The installed FigCraft CLI successfully provided a headless MCP server over stdio: initialize, tool/command discovery, open, inspect, variable modes, native PNG/SVG exports, version checkpoint and save all worked. It was not attached to a desktop presenter. Runtime presenter replay was therefore not rerun in Phase 5.

The final reopen reported zero repair operations, 4,835 editable layers and seven pages. All seven pages matched the pre-save audit for the inspected layout, text, component and interaction properties.

`SHA-256: 2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`

## Audit result

| Check | Phase 5 evidence/result |
|---|---|
| Native inventory | 90 mobile frames, all 390 ? 844, on seven pages |
| Reuse | 61 component masters, including members of 10 variant sets; 31 top-level component families/references |
| Tokens | 315 variables in six collections; 23 semantic colors in two modes; 9 Inter text styles |
| Structure | 458 auto-layout containers; editable text/vectors/instances; no raster-image design layers |
| Navigation | All eight dashboard navigation instances preserve the same five labels and centered Add action |
| Touch targets | All 726 onClick bindings inspected; no authored click target below 48 ? 48 |
| Contrast | Resolved product text/ancestor-background pairs pass AA in both modes; observed minimum 5.19:1 |
| Layout bounds | No unintended mobile overflow found; the two wider wallet rails are intentional horizontal viewports |
| Static graph | 798 destination references (708 navigate, 90 overlay), 831 trigger bindings; no missing destination IDs |
| Reachability | All 90 mobile frames reachable in the conditional-edge graph from 34 named starts; not a proof that every predicate sequence executes |
| Screenshots | 316 native PNG exports reviewed across 18 contact sheets, plus native-size Home/Budget/Safe-to-Spend/conflict checks |
| Icons | 27 native editable-vector SVG reference exports |
| Finance | Wallet totals, income/expense net, budget totals/percentages, transfer fee arithmetic and 10-day allowance reconcile |

Evidence: [audit.json](../design/exports/audit.json), [export manifest](../design/exports/manifest.json), and [business examples](BUSINESS_RULES.md). Static contrast uses inherited fills; it is not a measurement of physical-device rendering, dynamic focus colors or all possible future variable combinations.

## Defects and changes

No confirmed visual defect required an alteration in this review. The final native change is a named version-history checkpoint; the valid design geometry remains intact. The handoff corrected an ambiguous earlier statement about a separate transfer-fee expense: one transfer row now explicitly owns principal and fee, with reporting derived once. Documentation now separates historical presenter evidence, current static inspection and future implementation tests.

The exported editor states can show default variables in an edit form or a zero-fee transfer. Native entry actions populate/cycle those variables during representative scenarios. Implement actual record-prefilled forms and reactive calculations; do not treat an editor screenshot as application state logic.

## Prototype validation

| Flow group | Current review | Prior evidence / limitation |
|---|---|
| Authentication and onboarding | Frames, destinations, validation branches and root transitions inspected | Phase 4 A/B native action replay reached Home; provider email/Google remain illustrative |
| Main navigation and Quick Add | Eight nav instances, destinations and overlays inspected | Phase 4 32 tab/close graph routes; no physical Android gestures tested |
| Expense and income | Create/detail/edit/delete, confirmation, Back and validation action bindings inspected | Phase 4 C/D native replay plus stored alternative graph checks |
| Transfers | Wallet selection, review, consent, local success and receipt paths inspected | Phase 4 E replay; fee arithmetic checked independently in Phase 5 |
| Wallets and categories | Create/edit/archive/history routes and return actions inspected | Phase 4 H replay and category branch inspection |
| Budgets | Period/create/edit/delete/duplicate/threshold states inspected | Phase 4 F replay; duplicate screen #2196 uses native Back and is not an unintended dead end |
| Safe-to-Spend | Configuration, deficit, unconfigured and expired-date paths inspected | Phase 4 G replay; current 10-day calculation verified |
| Account/settings | Profile/security/logout/theme routes and cancel behavior inspected | Phase 4 J replay; dark presenter capture retained |
| Sync/conflicts | Retry/choice/resolve/success/failure destinations inspected | Phase 4 I replay; no real cloud or database calls |

Phase 4 recorded ten A?J runs in an unsaved QA copy by executing existing controls on temporary native frame timers, plus 34 alternative graph branches, 32 navigation/Quick Add close routes and 10 dashboard/settings links. This is historical evidence in [PROTOTYPE_FLOW](PROTOTYPE_FLOW.md), not a new manual tap-through. Phase 5 performed static graph inspection and native rendering. No current executable predicate replay or desktop presenter run is claimed.

## Screen inventory

Counts include validation/result states and four dashboard mirrors. They exclude component masters, sheets/dialogs, pickers and the handoff board.

| Page | Mobile frames |
|---|---:|
| Foundations | 0 |
| Components | 0 |
| Main Screens | 4 |
| Authentication | 22 |
| Supporting Screens | 53 |
| Interactive Prototype | 5 |
| Onboarding | 6 |

| ID | Page | Mobile frame |
|---:|---|---|
| 251 | Main Screens | Beranda |
| 282 | Main Screens | Anggaran |
| 313 | Main Screens | Aktivitas |
| 344 | Main Screens | Pengaturan |
| 1252 | Authentication | Splash |
| 1254 | Authentication | Selamat datang |
| 1262 | Authentication | Masuk |
| 1270 | Authentication | Daftar |
| 1278 | Authentication | Verifikasi email |
| 1286 | Authentication | Lupa kata sandi |
| 1294 | Authentication | Atur ulang kata sandi |
| 1302 | Authentication | Masuk • kolom kosong |
| 1310 | Authentication | Masuk • email tidak valid |
| 1318 | Authentication | Masuk • kata sandi salah |
| 1326 | Authentication | Masuk • memproses |
| 1334 | Authentication | Masuk • autentikasi gagal |
| 1342 | Authentication | Masuk • tanpa internet |
| 1350 | Authentication | Pendaftaran berhasil |
| 1358 | Authentication | Kode pemulihan terkirim |
| 1366 | Authentication | Kata sandi diperbarui |
| 1374 | Authentication | Daftar • kolom kosong |
| 1382 | Authentication | Verifikasi • kode kosong |
| 1390 | Authentication | Pemulihan • kolom kosong |
| 1398 | Authentication | Atur ulang • kolom kosong |
| 1968 | Authentication | Masuk • kata sandi terlihat |
| 4626 | Authentication | Splash · sesi tersimpan |
| 2009 | Supporting Screens | Tambah pengeluaran |
| 2017 | Supporting Screens | Tambah pemasukan |
| 2025 | Supporting Screens | Detail transaksi |
| 2033 | Supporting Screens | Edit transaksi |
| 2041 | Supporting Screens | Hapus transaksi |
| 2049 | Supporting Screens | Data transaksi belum lengkap |
| 2057 | Supporting Screens | Nominal tidak valid |
| 3080 | Supporting Screens | Riwayat setelah dihapus |
| 3088 | Supporting Screens | Hasil filter aktivitas |
| 2066 | Supporting Screens | Daftar dompet |
| 2074 | Supporting Screens | Tambah dompet |
| 2082 | Supporting Screens | Detail dompet |
| 2090 | Supporting Screens | Edit dompet |
| 2098 | Supporting Screens | Arsipkan dompet |
| 2106 | Supporting Screens | Dompet setelah diarsipkan |
| 2115 | Supporting Screens | Transfer antardompet |
| 2123 | Supporting Screens | Konfirmasi transfer |
| 2131 | Supporting Screens | Detail transfer |
| 2139 | Supporting Screens | Dompet harus berbeda |
| 2147 | Supporting Screens | Konfirmasi saldo negatif |
| 4630 | Supporting Screens | Transfer tersimpan |
| 2156 | Supporting Screens | Kelola anggaran |
| 2164 | Supporting Screens | Tambah anggaran |
| 2172 | Supporting Screens | Edit anggaran |
| 2180 | Supporting Screens | Detail anggaran kategori |
| 2188 | Supporting Screens | Hapus anggaran |
| 2196 | Supporting Screens | Anggaran sudah ada |
| 2204 | Supporting Screens | Batas anggaran tercapai |
| 2212 | Supporting Screens | Anggaran setelah dihapus |
| 4581 | Supporting Screens | Anggaran periode lain |
| 2221 | Supporting Screens | Aman dibelanjakan |
| 2229 | Supporting Screens | Atur batas harian |
| 2237 | Supporting Screens | Dana tidak mencukupi |
| 2245 | Supporting Screens | Batas belum diatur |
| 2253 | Supporting Screens | Tanggal pemasukan tiba |
| 2262 | Supporting Screens | Kategori pengeluaran |
| 2270 | Supporting Screens | Kategori pemasukan |
| 2278 | Supporting Screens | Tambah kategori |
| 2286 | Supporting Screens | Edit kategori |
| 2294 | Supporting Screens | Arsipkan kategori |
| 2302 | Supporting Screens | Kategori setelah diarsipkan |
| 2311 | Supporting Screens | Tersinkron |
| 2319 | Supporting Screens | Mode luring |
| 2327 | Supporting Screens | Menunggu sinkronisasi |
| 2335 | Supporting Screens | Sedang menyinkronkan |
| 2343 | Supporting Screens | Sinkronisasi gagal |
| 2351 | Supporting Screens | Konflik terdeteksi |
| 2359 | Supporting Screens | Selesaikan konflik |
| 2368 | Supporting Screens | Edit profil |
| 2376 | Supporting Screens | Ubah kata sandi |
| 2384 | Supporting Screens | Keamanan akun |
| 2392 | Supporting Screens | Konfirmasi keluar |
| 2400 | Supporting Screens | Tentang CashFlow |
| 590 | Interactive Prototype | Beranda |
| 621 | Interactive Prototype | Anggaran |
| 652 | Interactive Prototype | Aktivitas |
| 683 | Interactive Prototype | Pengaturan |
| 4647 | Interactive Prototype | Uji kondisi sinkronisasi |
| 1406 | Onboarding | Selamat datang di CashFlow |
| 1414 | Onboarding | Profil pribadi |
| 1422 | Onboarding | Dompet pertama |
| 1430 | Onboarding | Penyiapan selesai |
| 1438 | Onboarding | Profil • nama kosong |
| 1446 | Onboarding | Dompet • nama kosong |

## Reusable component inventory

The 31 top-level families below contain 61 native component masters in total; ten families are variant sets. All masters remain editable. [audit.json](../design/exports/audit.json) lists each master, native ID and instance count.

| ID | Component family / reference | Master count |
|---:|---|---:|
| 11 | Tombol | 2 |
| 12 | Kolom / Teks | 1 |
| 16 | Kolom / Nominal | 1 |
| 19 | Filter / Pilihan | 1 |
| 24 | Status / Lokal | 1 |
| 37 | Ikon kategori | 5 |
| 68 | Transaksi | 5 |
| 84 | Kartu dompet | 3 |
| 85 | Kartu / Saldo | 1 |
| 122 | Progres anggaran | 3 |
| 123 | Bilah aplikasi | 1 |
| 126 | Android / Status | 1 |
| 216 | Navigasi bawah | 4 |
| 217 | Lembar / Tambah cepat | 1 |
| 244 | Dialog / Konfirmasi | 1 |
| 1214 | Kolom teks | 3 |
| 1241 | Navigasi / Kembali | 1 |
| 1243 | Tombol / Tautan | 1 |
| 1245 | Tombol / Google | 1 |
| 1247 | Pemisah metode | 1 |
| 2449 | Keadaan konten | 4 |
| 2450 | Memuat / kerangka | 1 |
| 2454 | Validasi | 1 |
| 2458 | Pemberitahuan luring | 1 |
| 2462 | Notifikasi berhasil | 1 |
| 2466 | Saldo / Tersembunyi | 1 |
| 2480 | Dialog / Perubahan belum disimpan | 1 |
| 2812 | Pemilih tanggal / Bulanan | 1 |
| 3037 | Filter / Transaksi | 1 |
| 4501 | Simbol dompet dan kategori | 7 |
| 4506 | Warna ikon | 4 |

## Exports

All images were rendered from native editable layers at 1?. Mobile frames export at 390 ? 844; sheets/components preserve their own bounds. Both Light and Dark are exported under each feature. SVG icons retain vectors; component-set PNGs may include native set outlines and transparent backgrounds. They are library references, not screen captures.

| Feature folder | PNG count (both modes) |
|---|---:|
| account | 10 |
| authentication | 52 |
| budgets | 20 |
| categories | 12 |
| components | 62 |
| main | 16 |
| onboarding | 12 |
| pickers | 48 |
| prototype | 18 |
| safe-to-spend | 10 |
| synchronization | 14 |
| transactions | 18 |
| transfers | 12 |
| wallets | 12 |

## Final design decisions

- Four persistent app branches with five equal visual items. Centered Tambah opens Quick Add; no separate FAB.
- Horizontal wallet rail; recognizable tappable Safe-to-Spend surface; existing indigo/Inter/light-dark language retained.
- Indonesian copy and integer IDR; sample reference fixed to 24 November 2026 rather than silently shifting daily allowance on review day.
- One canonical transfer aggregate includes fee; opening balances are not income; archiving preserves financial history.
- Local-first reads/writes and atomic outbox; cloud acknowledgement is a separate state; manual version selection for conflicts.
- Feature-first Flutter structure and the M0?M7 roadmap; no application scaffold or database migration created in this phase.

## Known limits and deferred work

No critical blocker remains for M0/local Flutter development. The following are implementation/release gates, not completed runtime capabilities:

- Native prototype inputs cycle sample values; it is not arbitrary text entry or a recomputing ledger. OAuth, email, persistence and network sync are simulated.
- FigCraft has no exposed clear-navigation-history action in the inspected interface. Flutter must replace auth/logout stacks and enforce real guards.
- Generic sheet drag and Escape model dismissal; Android directional gestures, predictive Back, TalkBack, focus order, large fonts, keyboard resizing and reduced motion require device tests.
- Static graph reachability does not guarantee every conditional sequence. Desktop presenter replay remains unavailable in this headless session; the retained Phase 4 evidence is explicit above.
- Drawn status/navigation bars are reference geometry. Reuse actual platform insets and scalable layouts, not screenshot coordinates.
- First cloud login/bootstrap, RLS, RPC authorization, idempotency, commit-order cursors, conflict persistence, migrations and owner isolation must pass staged implementation tests before cloud release.
- Google Sign-In, background/automatic sync, realtime triggers, multi-device release, log pruning and scalable snapshot bootstrap may be deferred. Hidden/unavailable release features must not leave dead controls or false cloud-success claims.
- AI, OCR, bank integration, investments, forecasts, recurring transactions, goals, iOS and advanced reporting remain outside MVP.

## Antislop delivery review

Applied the previously selected during-work review from `C:/Users/Acer/.claude/skills/antislop/SKILL.md`. Scope is the native design/handoff, not unimplemented application code. Decisions and design dials are recorded in DESIGN_TOKENS.

- **Hard gate: PASS for reviewed native design.** All exported surfaces inspected, AA text pairs checked, hit targets checked, destination IDs valid, no fabricated product statistics/testimonials; financial samples are explicitly fixtures.
- **Purpose gate: PASS.** Indigo/action hierarchy, semantic income/expense/warning colors, relevant financial icons, restrained surfaces and navigation motion each have a written purpose; no decorative gradients, glow or generic illustrations added.
- **Liveliness: PASS.** ENERGY 1 / RHYTHM 2 / MOTION 2; amount/action focal points, structural whitespace and repeated indigo financial hierarchy visible in both modes.
- **Craftsmanship: PASS for design handoff.** Existing components/variants reused, Indonesian task-specific copy retained, both themes rendered, financial examples reconciled, limitations disclosed.

Software-only keyboard semantics, real form/provider actions, runtime performance, builds and physical-device checks are not applicable to this design-only delivery and remain explicit acceptance gates in TESTING. The design review does not assert those tests passed.

## Developer entry point

Read [PROJECT_CONTEXT](PROJECT_CONTEXT.md), [ARCHITECTURE](ARCHITECTURE.md), [BUSINESS_RULES](BUSINESS_RULES.md), [DATABASE_SCHEMA](DATABASE_SCHEMA.md), [SYNC_SPECIFICATION](SYNC_SPECIFICATION.md), [NAVIGATION](NAVIGATION.md), [DESIGN_TOKENS](DESIGN_TOKENS.md) and [TESTING](TESTING.md). Start M0 in [TASKS](TASKS.md). Future agents must follow [AGENTS.md](../AGENTS.md).
