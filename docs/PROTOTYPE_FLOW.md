# CashFlow Android prototype

[Editable FigCraft file](../design/CashFlow.figcraft) · [Presenter screenshots](../design/previews/phase-4/)

Open the page and starting frame listed below, then use Present in FigCraft. Start a fresh presentation for each independent scenario. On a form, tap the field to supply or cycle its sample value. Wallets, categories, dates, filters and account choices use native selection controls. All monetary examples are in Indonesian rupiah.

## Starting points and native test record

| Flow | Page and starting frame | What to exercise | Verified destination |
|---|---|---|---|
| **A · New User Onboarding** | Authentication / Selamat datang (#1254) | Buat akun → Daftar → Verifikasi email → Profil → Dompet → Beranda | Beranda (#251) |
| **B · Returning User Login** | Authentication / Splash (#1252) | Splash → Masuk → Beranda | Beranda (#251) |
| **C · Add Expense** | Interactive Prototype / Beranda (#590) | Beranda → Tambah → Pengeluaran → Aktivitas | Aktivitas (#652) |
| **D · Add Income** | Interactive Prototype / Aktivitas (#652) | Aktivitas → Tambah → Pemasukan → Aktivitas | Aktivitas (#652) |
| **E · Transfer Between Wallets** | Interactive Prototype / Anggaran (#621) | Anggaran → Tambah → Transfer → Konfirmasi → Bukti transfer | Detail transfer (#2131) |
| **F · Budget Management** | Main Screens / Anggaran (#282) | Anggaran → Kelola anggaran → Tambah anggaran | Anggaran (#282) |
| **G · Safe-to-Spend Configuration** | Supporting Screens / Aman dibelanjakan (#2221) | Aman dibelanjakan → Atur perhitungan → Simpan | Aman dibelanjakan (#2221) |
| **H · Wallet Management** | Supporting Screens / Daftar dompet (#2066) | Dompet saya → Tambah dompet → Simpan → Dompet saya | Daftar dompet (#2066) |
| **I · Offline Synchronization** | Interactive Prototype / Uji kondisi sinkronisasi (#4647) | Pilih kondisi → Pusat sinkronisasi → Periksa hasil | Tersinkron (#2311) |
| **J · Account and Settings** | Interactive Prototype / Pengaturan (#683) | Akun → Tampilan, profil, keamanan, atau keluar | Pengaturan (#683) |

The unauthenticated Splash in Flow B leads to Masuk. The separate **Contoh · Splash dengan sesi tersimpan** start leads directly to Beranda. Flow A starts at Welcome so registration is one action away. Flow I starts at a test-only condition selector on the Interactive Prototype page; the selector is outside the product navigation.

## Navigation and button specification

| Entry or control | Destination or behavior | Back, validation or feedback |
|---|---|---|
| Beranda / Anggaran / Aktivitas / Akun | Switch to the corresponding dashboard in the same main-screen set. The active tab is highlighted. | Each tab is 78 × 64. Pressing the active tab leaves it selected. |
| Centered Tambah | Open Tambah cepat over the current tab with a dimmed background. Pengeluaran, Pemasukan and Transfer open their focused forms. | Close, outside tap, Escape or drag on the top handle dismisses the sheet. A discarded Quick Add draft returns to the tab that opened it. |
| Welcome / Masuk / Daftar | Welcome offers login and registration. Returning login proceeds through Sedang masuk to Beranda. Registration verifies email, shows success, and enters onboarding. Google account selection uses the shared success screen. | The eye toggles a populated password. Registration and verification offer required-field feedback. Separate examples cover invalid email, wrong password, offline and failed login. |
| Lupa kata sandi | Submit email → email sent → recovery code and new password → password updated → Masuk. | Change the email, return to login, or correct missing values. |
| Onboarding | Atur profil → name and IDR → first wallet → completion → the existing Beranda. | Back moves to the prior setup step. Wallet types are Tunai, Rekening bank and E-wallet. A zero opening balance is valid. |
| Home avatar, Dompet saya, wallet card | Avatar opens Akun. Lihat dompet opens the wallet list. A wallet card opens that wallet’s detail. | The wallet rail scrolls horizontally. Detail remembers its entry context. |
| Balance eye, Safe-to-Spend, recent row, Lihat semua | Mask or reveal the balance; open the daily allowance; open the matching transaction or transfer; open Aktivitas. | The dashboard remains selected while its Quick Add sheet is open. |
| Expense / income form | Enter an amount, pick wallet and category, select date/time, optionally add a note and save. | A missing choice or zero amount opens validation. A successful new record appears in Aktivitas with **Transaksi tersimpan di perangkat**. |
| Activity search / filters | Tap the search field to cycle a query. Makan siang matches; Apotek produces an empty result. Choose date, wallet, category or transaction type. | Hapus semua filter restores the list. Saved and removed rows use representative presentation state. |
| Activity row → detail | Edit transaksi saves to the updated detail. Hapus transaksi requires confirmation and returns to Aktivitas. Transfer rows open a transfer receipt. | Batal leaves the record intact. Back on detail uses its recorded source. |
| Wallet list / detail | Add wallet → choose type, name, icon, color and opening balance → save to the list. Edit wallet → save to detail. | Archive confirmation removes the wallet from active choices and returns to the list. Historical transactions retain their wallet references. |
| Transfer | Select or swap wallets, change amount/fee/date/note, review, confirm, see local success, then open Detail transfer. | Identical wallets are blocked. Insufficient funds show the projected balance and a separate explicit negative-balance consent action. |
| Anggaran | Kelola anggaran → Tambah anggaran → save to Anggaran. The period selector offers three example months. A category opens usage and related transactions. | Edit saves to detail. Confirmed deletion returns to Anggaran. A second budget for an occupied category/month is rejected. |
| Safe-to-Spend | Open Aman dibelanjakan → Atur perhitungan → change selected wallets, obligations, reserve or income date → save to the applicable detail. | Examples cover unconfigured, deficit and zero remaining days. Negative available funds and zero days both yield Rp0. |
| Account rows | Profile → Edit profil; Dompet → wallet list; Kategori → income/expense categories; Sinkronisasi → sync center; Tampilan → light/dark selection; Keamanan → security and password form; Tentang → app info. | Appearance changes the semantic theme mode and dismisses the sheet. Logout warns about unsent changes. Confirm → Masuk; Batal → originating Akun tab. |
| Sync and conflict | Local changes wait on the device. Retry reaches syncing, then success, failure or conflict depending on the representative case. Select the device or cloud version before applying a resolution. | No version is selected by default. Acknowledged cloud success shows **Data berhasil disinkronkan**. Retry after the simulated server fault succeeds. |

## Financial and validation examples

- **Transfers.** With BCA at Rp2.450.000, transferring Rp200.000 to DANA with a Rp2.500 fee debits Rp202.500, leaves BCA at Rp2.247.500 and credits DANA to Rp1.495.000. Only the fee is an expense. Transferring Rp3.000.000 with the same fee projects −Rp552.500 and requires additional consent.
- **Budget boundaries.** November spending on Makanan is Rp520.000. In Edit anggaran, tap the limit to cycle Rp600.000 → Rp650.000 → Rp520.000 → Rp400.000. Saving illustrates 87% (rounded), exactly 80%, exactly 100% and 130%. Warning begins at 80%; the limit is reached at 100%.
- **Daily allowance.** Rp5.245.000 − Rp3.405.000 − Rp1.000.000 = Rp840.000. Over ten days the daily limit is Rp84.000. Using BCA alone yields a Rp1.955.000 deficit. On the income date, show Rp0 until a future date is supplied, without dividing by zero.
- **Drafts.** A changed focused form offers Lanjut mengisi or Buang perubahan when leaving. An unchanged Quick Add form returns to its opening tab. Local-save snackbars are dismissible. A successful local write sets pending synchronization independently of cloud acknowledgement.

## Transitions and input

| Interaction | Native FigCraft setting |
|---|---|
| Main tabs | Dissolve, 120 ms, ease out. |
| Forward navigation | Horizontal push left, 225 ms. |
| Back / cancel | Reverse push right, 200 ms; confirmation surfaces use dissolve. |
| Bottom sheet | Bottom-center overlay, move in toward the top, 220 ms. Dismiss using move out toward the bottom, 200 ms. |
| Confirmation dialog | Dissolve, 160–170 ms. |
| Snackbar / field change | Bound visibility, text and variants. A timer clears supported feedback on the receiving frame. No independent snackbar slide is assumed. |

## Evidence and limitations

The final file has **90** mobile frames at 390 × 844 across seven pages. This includes validation states, four existing dashboard mirrors, and the sync scenario selector. It excludes sheets, component masters and the handoff board. Inspection found **798 stored destination references** (708 navigate and 90 open-overlay) and **831 trigger bindings**. A conditional may reference several destinations. Text changes, mode changes, dismissals and Back can have a trigger without a destination ID. There are no dangling destination IDs. Every mobile frame is reachable from a named presentation start or an authored path.

For A–J, an unsaved QA copy ran the existing controls’ action lists on temporary frame timers in the native presenter. The current frame, frame history and endpoint were inspected; the copy was discarded. This exercises native navigation and state transitions without a manual finger tap on every control. The separate interaction-graph checks replayed the stored predicates, assignments, overlay stack, and destinations. They covered 34 additional branches, 32 tab-switch/Quick-Add-close routes and 10 dashboard/settings links. Outside-tap dismissal was checked as a native overlay setting. Physical Android Back, swipe velocity, TalkBack and OS OAuth were not device-tested.

| Presenter capture | What is visible |
|---|---|
| [Quick Add](../design/previews/phase-4/Quick-Add.png) | Dimmed Anggaran under the bottom sheet. |
| [Income saved](../design/previews/phase-4/Income-Local-Save.png) | New income, active Aktivitas and local-save feedback. |
| [Transfer detail](../design/previews/phase-4/Transfer-Detail.png) | Rp2.500 fee, source debit and projected balance. |
| [Budget saved](../design/previews/phase-4/Budget-Saved.png) | Added category on Anggaran. |
| [Wallet saved](../design/previews/phase-4/Wallet-Saved.png) | Newly added fourth wallet. |
| [Cloud success](../design/previews/phase-4/Cloud-Synced.png) | Cloud acknowledgement and zero pending changes. |
| [Account in dark mode](../design/previews/phase-4/Account-Dark.png) | Saved profile and active Gelap mode. |

FigCraft supplies a generic drag trigger on the sheet handle; it does not expose a directional or velocity threshold in the inspected command schema. Escape and visible Back controls model Android Back. There is no exposed action to clear the presenter’s navigation history. Completion and logout route to the correct root, but a presenter-history command can revisit earlier frames. Use a new presentation to reset the sample session.

Form fields cycle supplied values. The Google picker, email codes, device data, retry outcomes and conflict payloads are examples. The prototype does not send email, authenticate against a provider, write a database or contact a cloud service. New or edited records illustrate the requested routes; the file is not a general ledger and does not recompute every dashboard aggregate for arbitrary sequences of edits. The distinction matters when repeating multiple scenarios in one presentation.

## Flutter implementation notes

1. Preserve a navigator stack per dashboard tab. Model Tambah as a modal route over the active branch. Return typed results from create/edit/archive routes and let the owning view refresh.
2. Replace the auth stack after successful onboarding or logout. Connect the illustrative Google and email steps to an authentication provider. Validate on submission and expose field errors to accessibility services.
3. Keep amounts as integer rupiah. Commit financial changes and their outbox atomically. One canonical transfer row stores principal and optional fee. Derived views produce its debit, credit and fee expense; do not create a separate fee transaction. Archive using stable IDs so historical references remain resolvable. See [BUSINESS_RULES](BUSINESS_RULES.md) and [DATABASE_SCHEMA](DATABASE_SCHEMA.md).
4. Recompute period budgets and daily allowances from local records. Enforce category/month uniqueness and explicit negative-balance consent inside the data transaction. Handle zero days before division.
5. Persist local changes and an outbox together. Distinguish queued, transmitting, failed, conflict and acknowledged records. Retry idempotently. Require an explicit version choice on conflicts.
6. Implement native text entry, date/time and amount formatting, focus handling, Android Back, directional drag dismissal and accessible labels. Honor the platform’s reduced-motion preference and FigCraft’s theme tokens. Verify on-device transitions and touch targets before shipping.

## Screen inventory

| Page | Mobile frames | Other content |
|---|---:|---|
| Foundations | 0 | Light/dark palettes, Inter styles and dimension boards. |
| Components | 0 | 61 component masters in total, including members of 10 variant sets. |
| Main Screens | 4 | Original dashboards and their supporting overlay frames. |
| Authentication | 22 | Auth screens, errors, recovery, alternate Splash and account-selection overlays. |
| Supporting Screens | 53 | Nine module sections, native pickers, confirmations and the scope note. |
| Interactive Prototype | 5 | Four dashboard mirrors, four overlay frames and the sync test selector. |
| Onboarding | 6 | Four setup stages and two validation states. |

### Main Screens

**Mobile frames**  
Beranda (#251) · Anggaran (#282) · Aktivitas (#313) · Pengaturan (#344)

**Sheets, dialogs and reference boards**  
Tambah cepat (#1107) · Konfirmasi keluar (#1135) · Pilihan tampilan (#1143) · Batas harian (#1221)

### Authentication

**Mobile frames**  
Splash (#1252) · Selamat datang (#1254) · Masuk (#1262) · Daftar (#1270) · Verifikasi email (#1278) · Lupa kata sandi (#1286) · Atur ulang kata sandi (#1294) · Masuk • kolom kosong (#1302) · Masuk • email tidak valid (#1310) · Masuk • kata sandi salah (#1318) · Masuk • memproses (#1326) · Masuk • autentikasi gagal (#1334) · Masuk • tanpa internet (#1342) · Pendaftaran berhasil (#1350) · Kode pemulihan terkirim (#1358) · Kata sandi diperbarui (#1366) · Daftar • kolom kosong (#1374) · Verifikasi • kode kosong (#1382) · Pemulihan • kolom kosong (#1390) · Atur ulang • kolom kosong (#1398) · Masuk • kata sandi terlihat (#1968) · Splash · sesi tersimpan (#4626)

**Sheets, dialogs and reference boards**  
Google • pilih akun tersimpan (#1454) · Google • pilih akun baru (#1455) · Kode dikirim ulang (#1829) · Kode dikirim ulang (#1834)

### Supporting Screens

**01 · Transaksi**  
Tambah pengeluaran (#2009) · Tambah pemasukan (#2017) · Detail transaksi (#2025) · Edit transaksi (#2033) · Hapus transaksi (#2041) · Data transaksi belum lengkap (#2049) · Nominal tidak valid (#2057) · Riwayat setelah dihapus (#3080) · Hasil filter aktivitas (#3088)

**02 · Dompet**  
Daftar dompet (#2066) · Tambah dompet (#2074) · Detail dompet (#2082) · Edit dompet (#2090) · Arsipkan dompet (#2098) · Dompet setelah diarsipkan (#2106)

**03 · Transfer**  
Transfer antardompet (#2115) · Konfirmasi transfer (#2123) · Detail transfer (#2131) · Dompet harus berbeda (#2139) · Konfirmasi saldo negatif (#2147) · Transfer tersimpan (#4630)

**04 · Anggaran**  
Kelola anggaran (#2156) · Tambah anggaran (#2164) · Edit anggaran (#2172) · Detail anggaran kategori (#2180) · Hapus anggaran (#2188) · Anggaran sudah ada (#2196) · Batas anggaran tercapai (#2204) · Anggaran setelah dihapus (#2212) · Anggaran periode lain (#4581)

**05 · Aman dibelanjakan**  
Aman dibelanjakan (#2221) · Atur batas harian (#2229) · Dana tidak mencukupi (#2237) · Batas belum diatur (#2245) · Tanggal pemasukan tiba (#2253)

**06 · Kategori**  
Kategori pengeluaran (#2262) · Kategori pemasukan (#2270) · Tambah kategori (#2278) · Edit kategori (#2286) · Arsipkan kategori (#2294) · Kategori setelah diarsipkan (#2302)

**07 · Sinkronisasi**  
Tersinkron (#2311) · Mode luring (#2319) · Menunggu sinkronisasi (#2327) · Sedang menyinkronkan (#2335) · Sinkronisasi gagal (#2343) · Konflik terdeteksi (#2351) · Selesaikan konflik (#2359)

**08 · Akun**  
Edit profil (#2368) · Ubah kata sandi (#2376) · Keamanan akun (#2384) · Konfirmasi keluar (#2392) · Tentang CashFlow (#2400)

**Sheets, dialogs and reference boards**  
Tambah cepat (#1061) · Konfirmasi keluar (#1089) · Pilihan tampilan (#1097) · Pilih periode anggaran (#4589) · Pilih dompet (#2409) · Kategori pengeluaran (#2410) · Kategori pemasukan (#2411) · Pilih tanggal dan waktu (#2412) · Dompet asal (#2413) · Dompet tujuan (#2414) · Jenis dompet (#2415) · Pilih ikon (#2416) · Pilih warna (#2417) · Kategori anggaran (#2418) · Periode anggaran (#2419) · Saldo dompet terpilih (#2420) · Tanggal pemasukan (#2421) · Jenis kategori (#2422) · Filter transaksi (#2423) · Filter dompet (#2424) · Filter kategori (#2425) · Filter tanggal (#2426) · Buang perubahan? (#2427) · Tanggal dan waktu transfer (#2428) · Cari transaksi (#4531) · Catatan implementasi dan pengujian (#4544)

### Interactive Prototype

**Mobile frames**  
Beranda (#590) · Anggaran (#621) · Aktivitas (#652) · Pengaturan (#683) · Uji kondisi sinkronisasi (#4647)

**Sheets, dialogs and reference boards**  
Tambah cepat (#1153) · Konfirmasi keluar (#1181) · Pilihan tampilan (#1189) · Batas harian (#1234)

### Onboarding

**Mobile frames**  
Selamat datang di CashFlow (#1406) · Profil pribadi (#1414) · Dompet pertama (#1422) · Penyiapan selesai (#1430) · Profil • nama kosong (#1438) · Dompet • nama kosong (#1446)

The two legacy logout/day-limit overlays on each dashboard page, the three supporting overlay specimens and the implementation-note board remain as Phase 1–3 references. They are outside the A–J runtime paths. The original and mirror dashboard frames retain their own page IDs and active-state artwork.

## Design system audit

The document reuses nine Inter text styles, the original spacing and touch-target foundations, and the 61 masters / 10 variant sets on Components. The navigation library has four active-tab variants and a single centered Tambah control in each. The variable collections are listed below; only CashFlow Theme has separate light and dark modes.

| Collection | Variables | Modes |
|---|---:|---|
| CashFlow Theme | 24 | Light, Dark |
| Dimensions | 13 | Default |
| Prototype | 1 | Default |
| Alur akun | 22 | Default |
| Simulasi pengelolaan | 194 | Default |
| Navigation prototype | 61 | Default |

## Supplemental test cases

- Signed-in splash: passed (stored interaction graph).
- New Google account: passed (stored interaction graph).
- Returning Google account: passed (stored interaction graph).
- Password recovery: passed (stored interaction graph).
- Empty registration: passed (stored interaction graph).
- Missing profile name: passed (stored interaction graph).
- Missing wallet name: passed (stored interaction graph).
- Balance hidden and visible: passed (stored interaction graph).
- Sheet Close: passed (stored interaction graph).
- Sheet Escape: passed (stored interaction graph).
- Sheet handle drag: passed (stored interaction graph).
- Invalid amount: passed (stored interaction graph).
- Missing wallet or category: passed (stored interaction graph).
- Unsaved form keep: passed (stored interaction graph).
- Unsaved form discard: passed (stored interaction graph).
- Empty search and reset: passed (stored interaction graph).
- Filtered empty state: passed (stored interaction graph).
- Edit transaction: passed (stored interaction graph).
- Delete transaction: passed (stored interaction graph).
- Archive wallet: passed (stored interaction graph).
- Equal transfer wallets: passed (stored interaction graph).
- Negative balance consent: passed (stored interaction graph).
- 80% budget warning: passed (stored interaction graph).
- 100% limit reached: passed (stored interaction graph).
- Duplicate budget: passed (stored interaction graph).
- Delete budget: passed (stored interaction graph).
- Zero-day allowance: passed (stored interaction graph).
- Deficit allowance: passed (stored interaction graph).
- Retry synchronization: passed (stored interaction graph).
- Conflict needs a selection: passed (stored interaction graph).
- Conflict resolved explicitly: passed (stored interaction graph).
- Cancel logout: passed (stored interaction graph).
- Confirm logout: passed (stored interaction graph).
- Light / dark / light: passed (stored interaction graph).



## Phase 5 final review, 26 November 2026

The source was reopened through the installed FigCraft CLI headless MCP bridge, inspected and saved as `v1.0-design.5`. The 90-frame inventory, 61 component masters, 10 variant sets, 798 destination references and 831 trigger bindings remain. Current checks found no missing destinations or unreachable mobile frames in the static conditional-edge graph. All 316 light/dark references were visually reviewed; 27 SVG icons were exported. No confirmed visual defect required geometry changes.

The A?J presenter and alternative-branch results above are retained Phase 4 evidence. Phase 5 did not rerun the desktop presenter or real authentication/cloud operations. Current static inspection is not a manual tap-through. See [DESIGN_FREEZE](DESIGN_FREEZE.md) for complete review scope and [NAVIGATION](NAVIGATION.md) for production routing. The authoritative accounting model is [BUSINESS_RULES](BUSINESS_RULES.md): a single transfer record owns its fee, with derived reporting and no additional fee transaction.
