# M5C Android & Hosted Staging Quality Gate

15 Desember 2026 (WIB) · Android 11 / API 30 · `CashFlow_M4_QA_API_30` · Android user 0

**Status akhir pengembangan.** M5C **PASSED**, milestone M5 **COMPLETE**, dan M6A **READY**. Implementasi M6 **NOT STARTED**. Production release sign-off **PENDING**. Temuan hosted awal dan batas verifikasi dipertahankan di bagian berikut.

## Baseline dan batas pengujian

Pemeriksaan awal menemukan working tree bersih. Setelah fetch, `main` dan `origin/main` berada di `85037204828c3877b7633d6014a63176b211e383` (`feat(onboarding): enable owner-scoped setup and account security`) dengan divergensi 0/0. Desain FigCraft dan ekspor beku, Drift v1 dan generated Drift, aturan finansial, dependensi, serta migrasi PostgreSQL dan RLS cocok dengan baseline sebelum M5C.

Pengguna mengotorisasi satu akun QA pada `cashflow-staging`. Build staging memakai URL dan publishable key yang sudah tersedia serta allowlist satu owner. Konfigurasi tetap lokal dan diabaikan Git. Preview dan opt-in fixture global tidak diaktifkan. Pengaturan konfirmasi email, OTP, current password, reauthentication, dan notifikasi hosted berasal dari laporan pengguna sampai masing-masing perilaku terlihat pada pengujian.

## Regresi Windows

| Pemeriksaan | Hasil aktual |
| --- | --- |
| `flutter pub get --enforce-lockfile` | Exit 0 |
| Format Dart | Exit 0, 178 file diperiksa, 0 berubah |
| Analisis statis Flutter | Exit 0, 0 temuan |
| Ownership dan bootstrap | 17/17 lulus |
| UI onboarding, profil, dan keamanan | 12/12 lulus |
| Integritas sesi | 21/21 lulus |
| Regresi offline penuh | Exit 0, 320 lulus, 11 integrasi dilewati, 0 gagal |
| E2E M4 file-backed | 3/3 lulus secara serial, tanpa direktori SQLite sementara yang tertinggal |

Run Linux Antigravity pada source checkpoint ini mencatat total **11/11 integrasi lokal lulus**, terdiri dari 9/9 integrasi GoTrue/Mailpit M5B dan 2/2 E2E lokal M5C. Suite live auth/onboarding gabungan mencatat 101/101 lulus. Hasil tersebut berasal dari stack Supabase lokal, terpisah dari verifikasi emulator dan staging hosted. [Catatan M5C Linux](M5C_ONBOARDING_ACCOUNT_SECURITY.md)

## APK staging

`flutter build apk --debug --no-pub --dart-define-from-file=../.tooling/m5c-staging.defines.json` selesai dengan exit 0, 92,22 detik wall-clock dan 85,7 detik untuk Gradle. APK lokal `mobile/build/app/outputs/flutter-apk/app-debug.apk` berukuran 220.313.093 byte, SHA-256 `96c923eb5b87504bec9e9230b93ca5b0e87ff31aff221edf2a4e09db869a9e69`.

Audit `aapt` mengonfirmasi ID `com.restufrmnsyh.cashflow`, launcher `com.restufrmnsyh.cashflow.MainActivity`, permission INTERNET, `allowBackup=false`, serta skema dan host callback `com.restufrmnsyh.cashflow://auth-callback`. Salinan APK M5B terverifikasi disimpan lokal dengan SHA-256 `bbbc28c5abf0864471722c115de434df19010c5e5523a6307d8a9a20a28d036f`.

Pemasangan `adb install --user 0 -r` berhasil. Hash APK terpasang cocok dengan output build. Paket lama `com.example.cashflow` tetap terpasang. Data aplikasi dipertahankan.

## Ownership dan hosted bootstrap

Jaringan default aktif saat cold start. Sesi staging yang tersimpan dipulihkan. Build hanya memiliki satu owner di allowlist. Status `authorizedOnboarding`, rute **Selamat datang di CashFlow**, dan keberadaan file SQLite untuk owner yang disetujui mengonfirmasi kecocokan owner tanpa mencatat identitasnya.

`authorizedOnboarding` pada source ini tercapai setelah 11 pembacaan PostgREST yang di-scope ke owner memberikan hasil kosong, termasuk domain, tombstone, journal, counter, dan receipt. Controller memeriksa owner aktif sebelum dan sesudah probe. Tidak ada riwayat remote terdeteksi pada pemeriksaan itu. Skenario PostgREST gagal dan riwayat yang memerlukan replay dicakup oleh bukti fail-closed pada suite otomatis. Pemeriksaan staging ini merupakan pengecekan footprint pada waktu uji.

Probe SQLite read-only untuk store owner yang disetujui menunjukkan schema v1, tanpa profil, dompet, transaksi, transfer, anggaran atau pending outbox sebelum onboarding. `sync_checkpoints.initialized` belum aktif. Autentikasi memerlukan 2.062 ms dan evaluasi owner termasuk kesiapan SQLite dan footprint remote memerlukan 2.650 ms. Instrumentasi existing melaporkan durasi evaluasi owner gabungan. `am start -W` melaporkan cold start 4.427 ms. Pemeriksaan log terfilter tidak mendapatkan marker crash, Keystore, atau SQLite.

## Onboarding Android

- Welcome menampilkan bahwa data tersimpan lokal dan sinkronisasi cloud belum aktif. Profil dengan nama kosong ditolak. Back saat nama sudah diketik menampilkan konfirmasi buang draft, dan **Lanjut mengisi** mempertahankan draft. Mata uang tetap IDR.
- Nama dompet kosong ditolak. Form menerima saldo awal 500.000 sebagai integer. Saat IME muncul, CTA sempat berada di luar viewport awal dan kembali terlihat setelah interaksi scroll.
- Setelah **Buat dompet**, layar completion menampilkan Tunai QA dan Rp500.000. Probe pada layar completion mendapati satu profil dengan `onboarding_completed_at`, satu dompet tunai, dua operasi pending dan satu dependensi profil terhadap operasi dompet. Jumlah pemasukan dan total transaksi tetap 0, sehingga saldo awal tidak masuk pemasukan. `sync_checkpoints.initialized` tetap false. Rollback dan idempotensi duplicate command juga memiliki bukti dari suite ownership/bootstrap.
- **Buka beranda** menampilkan sapaan dan saldo dompet aktual. Android Back lalu membuka aplikasi lagi tetap menuju Beranda dan tidak mengulang onboarding. Hirarki Welcome, validasi profil/dompet, dan completion sesuai dengan acuan FigCraft serta capture widget pada viewport yang berbeda.

## Rekonsiliasi finansial Android

Fixture masuk melalui UI normal. Bank QA memakai saldo awal Rp1.000.000. Pemasukan Gaji QA Rp2.000.000 masuk Bank QA, pengeluaran Makan QA Rp150.000 menggunakan Tunai QA, dan transfer Rp200.000 dari Bank QA ke Tunai QA memakai biaya Rp2.500. Beranda, Aktivitas, dan probe SQLite read-only menunjukkan hasil yang konsisten.

| Nilai | Hasil |
| --- | --- |
| Tunai QA | Rp550.000 |
| Bank QA | Rp2.797.500 |
| Total saldo | Rp3.347.500 |
| Pemasukan | Rp2.000.000 |
| Pengeluaran termasuk biaya transfer | Rp152.500 |

Ledger berisi dua transaksi dan satu transfer kanonis. Pokok transfer netral, biaya dihitung sekali, dan saldo awal tidak muncul sebagai transaksi. Pending outbox berisi 9 operasi sebelum anggaran dan perencanaan. Navigasi bawah tampil dengan lima item dan **Tambah** membuka Quick Add.

Anggaran Makan QA untuk Desember 2026 sebesar Rp300.000 menunjukkan terpakai Rp150.000, sisa Rp150.000, dan 50%. UI menampilkan biaya transfer Rp2.500 sebagai pengeluaran di luar anggaran kategori tersebut.

Safe-to-Spend memakai semua dompet aktif dengan saldo eligible Rp3.347.500, kewajiban Rp300.000, dan dana darurat Rp47.500. Tanggal pemasukan 25 Desember 2026 memberi 10 hari kalender dari tanggal Jakarta saat uji. Hasilnya dana tersedia Rp3.000.000 dan batas harian Rp300.000. SQLite mengonfirmasi input perencanaan tersimpan.

## Profil

**Edit profil** memuat nama fixture yang disimpan, email Auth dalam baris hanya-baca, dan IDR. Tap pada baris email tidak membuka keyboard. Nama kosong ditolak dan konfirmasi Back menawarkan **Lanjut mengisi** untuk mempertahankan draft. Penyimpanan **Restu QA Updated** menampilkan feedback lokal dan mengembalikan layar Akun. Probe read-only menunjukkan revisi profil naik dari 1 ke 2 dan jumlah operasi pending dari 11 ke 12, dengan saldo serta aktivitas ledger tetap sama. Sapaan Beranda memakai nama depan, yang tetap **Restu** pada perubahan fixture ini.

## Returning owner offline

**Lulus pada emulator.** Android menunjukkan `Active default network: none` dengan airplane mode aktif, Wi-Fi dan data seluler nonaktif sebelum pengeluaran offline Rp25.000, setelah simpan, hingga setelah force-stop dan relaunch. Pengeluaran disimpan melalui Quick Add. Total saldo turun dari Rp3.347.500 ke Rp3.322.500 dan pending outbox naik dari 12 ke 13 operasi. Anggaran Makan QA menunjukkan terpakai Rp175.000 dan sisa Rp125.000. Safe-to-Spend berubah menjadi Rp297.500 per hari.

Cold start offline membuka kembali Beranda owner yang telah menyelesaikan onboarding. Profil revisi 2, dua dompet, tiga transaksi, satu transfer, anggaran, konfigurasi Safe-to-Spend, serta 13 operasi pending tetap tersedia. Snapshot read-only yang sama cocok setelah jaringan kembali aktif. Android belum memiliki inisialisasi replay cloud (`sync_checkpoints.initialized = false`), dan status cloud sync tetap belum aktif.

Cold start offline mencatat `am start -W` 2.659 ms. Beranda terverifikasi dalam batas atas 7.898 ms sejak perintah start, termasuk overhead pemeriksaan UI. Bootstrap auth memakai sesi tersimpan dan melaporkan `authenticated` dalam 794 ms. Kesiapan owner SQLite terlapor 602 ms dengan `cloudInitialized=false`. Bukti expired-JWT `offlineReturningOwner` tetap berasal dari run lokal Antigravity.

## Startup dan tampilan native

| Run API 30 | ADB `WaitTime` | Auth | Owner | Layar terverifikasi |
| --- | ---: | ---: | ---: | --- |
| Cold start setelah update APK | 4.427 ms | 2.062 ms | 2.650 ms, termasuk footprint | Sampel pada sekitar 7,7 detik masih indigo. Welcome terlihat kemudian. Waktu frame pertama tidak terukur pada run ini. |
| Cold start offline setelah pengeluaran | 2.659 ms | 794 ms | 602 ms | Beranda terverifikasi dalam 7.898 ms |
| Cold start online setelah rekoneksi | 1.910 ms | 664 ms | 361 ms | Beranda terverifikasi dalam 5.102 ms |
| Background/resume online | 140 ms (HOT) | — | — | PID sama dan saldo serta rute Beranda tetap konsisten |

Durasi Beranda adalah batas atas dari perintah ADB hingga pemeriksaan UI. Instrumentasi existing mencatat kesiapan owner dan footprint dalam satu durasi pada akun pre-onboarding. Ketiga run cold start selesai tanpa timeout ADB. Marker crash, SQLite closed-handle, Keystore, dan overflow yang dicari tidak muncul pada proses yang diperiksa.

Onboarding, profil, dompet, Aktivitas, Anggaran, Safe-to-Spend dan Keamanan ditinjau dalam light mode pada viewport emulator 480 × 800. Beranda dan Quick Add juga ditinjau dalam dark mode, lalu mode semula dipulihkan. **Beranda, Anggaran, Tambah, Aktivitas, Akun** berada pada lima slot navigasi. **Tambah** membuka modal berisi Pengeluaran, Pemasukan, dan Transfer, dan Android Back menutup modal. Layout responsif, text scaling 200%, dan coverage lintas tema untuk seluruh onboarding memiliki bukti tambahan dari suite UI/headless Linux.

## Keamanan akun dan status hosted

Layar **Keamanan akun** menunjukkan metode login email dan kata sandi. Aksi **Ubah** membuka formulir aktif. Submit dengan ketiga field kosong menampilkan validasi untuk kata sandi saat ini, kata sandi baru, dan konfirmasi. Ikon visibilitas dan petunjuk delapan karakter tersedia. Pengujian native untuk isi field dilakukan melalui input langsung pengguna. Sebelum pengujian hosted, marker session dan lifecycle tersedia, marker PKCE serta termination barrier kosong, dan app process memiliki tiga descriptor untuk file SQLite owner yang disetujui.

| Skenario pada penghentian uji awal, sebelum koreksi dashboard | Hasil historis |
| --- | --- |
| Current password salah ditolak oleh GoTrue | **Gagal.** Aplikasi melaporkan perubahan kata sandi berhasil setelah challenge OTP, walaupun pengguna mengonfirmasi kata sandi saat ini masih sengaja salah. |
| Password change dengan kata sandi saat ini yang benar | Dihentikan setelah temuan keamanan. Status kredensial baru belum diverifikasi melalui login terpisah. |
| Challenge reautentikasi dan email | Challenge dan cooldown tampil. Pengguna mengonfirmasi kode diterima melalui email. Sender display name dan notifikasi perubahan kata sandi belum diverifikasi. |
| Regresi Lupa Kata Sandi setelah kebijakan current password | Dihentikan sebelum eksekusi. |
| Logout dengan pending outbox, Android Back, dan login ulang owner yang sama | Dihentikan sebelum eksekusi. Baseline uji berisi 13 operasi pending. |
| Cross-owner hosted pada Android | Di luar izin akun tunggal ini. Bukti Owner A/B tetap berasal dari suite otomatis dan stack lokal. |

Saat challenge reautentikasi tampil, sesi tetap aktif di proses yang sama. Probe read-only masih menemukan tiga descriptor SQLite untuk owner yang disetujui, saldo Rp3.322.500, revisi profil 2, serta 13 operasi outbox pending. Marker sesi dan lifecycle tersedia, sedangkan marker PKCE dan termination barrier kosong.

### Blocker keamanan hosted

Pada satu uji terkontrol dengan akun staging yang diotorisasi, pengguna mengonfirmasi dua hal. Nilai kata sandi saat ini masih sengaja salah ketika submit terakhir, dan aplikasi menampilkan **Kata sandi berhasil diperbarui** setelah kode email diterima dan dimasukkan. Hasil yang dipersyaratkan adalah penolakan terhadap kata sandi saat ini yang salah. Pesan sukses muncul pada jalur UI setelah panggilan provider selesai tanpa kegagalan yang dilaporkan oleh adapter.

Dokumentasi Supabase menyatakan bahwa pemeriksaan kata sandi saat ini berlaku ketika setting terkait aktif. Status efektif setting pada proyek staging dan penyebab perilaku ini belum diverifikasi. Pemeriksaan lanjutan yang relevan adalah konfirmasi read-only atas setting efektif dan metadata audit Auth untuk percobaan tersebut. [Supabase Password Security](https://supabase.com/docs/guides/auth/password-security#require-current-password-when-changing-password)

Pengujian dihentikan pada hasil tersebut. Snapshot ledger dan secure storage di atas diambil sebelum submit terakhir. Retensi data dan status kredensial setelahnya belum diperiksa. Sumber aplikasi dan konfigurasi hosted dipertahankan.

**Keputusan pada uji awal.** Regresi Windows, build, bootstrap, onboarding, rekonsiliasi finansial, profil, dan returning-owner offline tetap lulus. **M5C development sign-off terblokir pada uji awal.** Production release sign-off tetap terbuka. M6 belum dimulai.

### Pengujian ulang setelah koreksi konfigurasi hosted

Pengguna melaporkan bahwa **Require current password when updating** ternyata OFF saat uji awal, lalu mengaktifkan dan menyimpan pengaturan tersebut melalui dashboard. **Secure password change** tetap ON menurut konfirmasi pengguna. Hasil uji awal dipertahankan sebagai bukti historis. Hasil penegakan setelah perubahan konfigurasi tercatat pada uji ulang di bawah.

APK terpasang pada emulator tetap cocok dengan hash checkpoint `8503720`. Pemeriksaan read-only setelah uji awal memastikan banner sukses masih terlihat, sesi aman tersedia, dan terdapat tiga descriptor SQLite untuk owner QA yang disetujui. Ledger tetap berisi dua dompet, tiga transaksi, satu transfer kanonis dan saldo Rp3.322.500. Revisi profil tetap 2, pending outbox tetap 13, dan cloud bootstrap belum initialized.

Konfirmasi logout normal menampilkan 13 perubahan tersimpan. Setelah logout, marker sesi, PKCE, lifecycle dan termination barrier kosong, dan jumlah descriptor SQLite owner turun menjadi nol. Pembacaan read-only sesudah logout menunjukkan saldo, jumlah record, revisi profil dan semua 13 operasi pending tetap tersedia. Android Back memindahkan fokus dari aplikasi. Setelah force-stop, cold start membuka Welcome tanpa sesi atau descriptor owner, lalu layar Masuk dibuka melalui UI.

Pengguna berhasil login langsung setelah logout, dan Beranda terbuka tanpa mengulang onboarding. Bootstrap owner mencatat `cloudInitialized=false` dan siap dalam 297 ms. Pemeriksaan read-only menemukan marker sesi dan lifecycle, tiga descriptor file SQLite owner yang sama, saldo Rp3.322.500, revisi profil 2, dan 13 operasi pending. PKCE serta termination barrier tetap kosong. Layar **Ubah kata sandi** dibuka untuk satu uji ulang terhadap kata sandi saat ini yang sengaja salah.

**Uji penolakan setelah setting ON lulus.** Pengguna mengonfirmasi pesan **Kata sandi tidak sesuai** muncul di bawah kolom **Kata sandi saat ini**. Posisi itu cocok dengan pemetaan `CurrentPasswordIncorrectFailure` dari hasil provider. Validasi konfirmasi lokal memakai pesan berbeda, **Konfirmasi kata sandi tidak cocok**. Tidak ada sukses update atau challenge OTP yang dilaporkan pada percobaan ini. Probe read-only mengonfirmasi proses, sesi, descriptor owner, saldo, revisi profil, dan 13 operasi pending tetap sama.

Pada perubahan sah setelahnya, banner **Kata sandi berhasil diperbarui** terlihat di **Keamanan akun**. Probe read-only mengonfirmasi proses dan sesi tetap aktif, tiga descriptor SQLite owner yang sama tersedia, serta saldo Rp3.322.500, dua dompet, tiga transaksi, satu transfer, revisi profil 2 dan 13 operasi pending tetap utuh. PKCE dan termination barrier kosong. Cloud bootstrap tetap `false`.

Perubahan sah dilakukan tak lama setelah login ulang. Tidak ada challenge tambahan yang dilaporkan pada sesi baru ini. Bukti pengiriman dan penerimaan kode pada sesi lama tetap tercatat sebagai uji terpisah. **Pengguna mengonfirmasi notifikasi perubahan kata sandi diterima melalui Gmail** pada uji perubahan sah. Nama tampilan pengirim belum dilaporkan. Uji login dengan kata sandi sebelum dan sesudah perubahan serta regresi recovery masih dalam cakupan pengujian.

**Status blocker current-password.** Skenario yang gagal saat setting OFF lulus setelah koreksi dashboard dan login baru. Blocker awal ditutup untuk jalur yang diuji. Uji gabungan setting ON dengan sesi di luar recent-login window belum dilakukan. Hasil kredensial, recovery, serta sesi akhir tercatat di bawah.

### Logout setelah perubahan sah

Logout normal dengan 13 operasi pending membersihkan marker sesi, PKCE, lifecycle dan termination barrier. Descriptor SQLite owner menjadi nol. Pembacaan read-only sesudah logout menunjukkan saldo Rp3.322.500, revisi profil 2, ledger, budget, konfigurasi Safe-to-Spend, dan 13 operasi pending tetap sama. Android Back memindahkan fokus dari CashFlow. Cold start online (ADB `WaitTime` 2.965 ms) tetap membuka Welcome tanpa sesi atau handle owner.

**Penolakan kata sandi sebelumnya lulus.** Pengguna melakukan satu percobaan login menggunakan kata sandi sebelum perubahan terakhir dan melaporkan pesan **Email atau Kata Sandi Tidak Sesuai**. Pemeriksaan read-only sesudahnya menunjukkan marker sesi, PKCE, lifecycle dan termination barrier tetap kosong serta nol descriptor SQLite owner pada proses aplikasi. Ledger tetap utuh dengan saldo Rp3.322.500, revisi profil 2 dan 13 operasi pending.

**Login dengan kata sandi terbaru lulus.** Pengguna mengonfirmasi Beranda terbuka setelah login. Pemeriksaan read-only menemukan sesi dan lifecycle tersedia, tiga descriptor SQLite untuk owner QA yang sama, saldo Rp3.322.500, revisi profil 2, dan seluruh 13 operasi pending. Onboarding tetap selesai. Dua dompet, tiga transaksi, satu transfer, anggaran terpakai Rp175.000 dan konfigurasi Safe-to-Spend tetap tersedia. Cloud bootstrap tetap false, dan tidak ada marker error runtime yang terdeteksi pada pemeriksaan.

### Regresi pemulihan sandi hosted

Setelah login terbaru diverifikasi, logout normal kembali membersihkan sesi, PKCE dan lifecycle serta menutup seluruh descriptor SQLite owner. Layar **Lupa kata sandi?** dibuka melalui tautan Login. Pengguna mengirim permintaan recovery melalui UI dan mengonfirmasi kode diterima melalui Gmail. Probe read-only saat recovery pending menunjukkan marker sesi kosong, marker PKCE dan lifecycle tersedia, serta nol descriptor SQLite owner. Recovery tetap menutup financial shell.

**Reset sandi recovery lulus setelah current-password policy diaktifkan.** Pengguna memasukkan kode dan kata sandi baru langsung di aplikasi dan mengonfirmasi layar **Kata sandi diperbarui**. Layar tersebut juga teramati pada emulator. Form recovery meminta OTP dan sandi baru beserta konfirmasi, tanpa sandi sebelumnya. Probe read-only sesudah reset menunjukkan sesi, PKCE, lifecycle dan termination barrier kosong, serta nol descriptor SQLite owner. Sesi recovery diterminasi, dan ledger tetap berisi saldo Rp3.322.500, dua dompet, tiga transaksi, satu transfer, revisi profil 2 dan 13 operasi pending. Cloud bootstrap tetap false.

Tombol **Kembali ke masuk** membuka Login. Pengguna berhasil login menggunakan kata sandi hasil reset. Probe read-only menemukan kembali sesi dan lifecycle, tiga descriptor file SQLite owner QA yang sama, serta ledger dan 13 operasi pending yang utuh. PKCE dan termination barrier tetap kosong. Onboarding tidak diulang.

### Sesi akhir setelah recovery

Background melalui Android Home memindahkan fokus keluar aplikasi. Resume HOT memakai PID yang sama dengan ADB `WaitTime` 149 ms (round-trip host 318 ms). Force-stop menutup proses. Cold start online kemudian memakai PID baru, dengan ADB `WaitTime` 3.214 ms (round-trip host 3.324 ms). Beranda terverifikasi dalam batas atas 8.752 ms, termasuk overhead pemeriksaan UI dan pengambilan tangkapan kerja.

Auth bootstrap selesai dalam 854 ms dan kesiapan owner dalam 495 ms, dengan `cloudInitialized=false`. Marker crash, SQLite closed-handle, Keystore dan overflow yang dicari tidak ditemukan pada log proses akhir. Session dan lifecycle tersedia di secure storage, sementara PKCE dan termination barrier kosong.

| Data sesudah cold start terakhir | Hasil aktual |
| --- | --- |
| Dompet | 2, Tunai QA Rp525.000 dan Bank QA Rp2.797.500 |
| Total saldo | Rp3.322.500 |
| Pemasukan dan pengeluaran | Rp2.000.000 dan Rp177.500 |
| Ledger | 3 transaksi dan 1 transfer kanonis |
| Profil | Fixture yang diperbarui, revisi 2 |
| Anggaran Makan QA | Limit Rp300.000, terpakai Rp175.000, sisa Rp125.000 |
| Safe-to-Spend | Kewajiban Rp300.000, cadangan Rp47.500, pemasukan 25 Desember 2026. Rp297.500 per hari pada 15 Desember 2026 |
| Outbox | 13 operasi pending |
| Cloud bootstrap dan sync | Initialized=false, sinkronisasi cloud tetap disabled |

### Keputusan akhir dan remaining limitations

| Gate | Keputusan |
| --- | --- |
| M5A | **COMPLETE** |
| M5B development gate | **PASSED** |
| M5C development gate | **PASSED** |
| M5 development milestone | **COMPLETE** |
| M6A readiness | **READY** |
| M6 implementation | **NOT STARTED** |
| Production release sign-off | **PENDING** |

Penolakan kata sandi saat ini yang salah setelah koreksi dashboard, perubahan sandi sah, notifikasi Gmail, penolakan kata sandi sebelumnya, login terbaru, recovery tanpa sandi lama, cleanup sesi recovery, dan pemulihan sesi serta data setelah cold start sudah lulus. Tidak ditemukan blocker keamanan baru pada rangkaian akhir.

Batas yang tetap terbuka mencakup kombinasi current-password policy ON dengan challenge pada sesi di luar recent-login window, native hosted cross-owner QA di luar otorisasi akun tunggal, nama tampilan pengirim Gmail, controlled hosted token refresh dan explicit remote revocation, serta TalkBack fisik dan predictive Back pada Android lebih baru. Wrong signup OTP hosted dan restart native di antara verifikasi OTP recovery dan update password tetap memakai batas bukti M5B. UI recovery menggabungkan verifikasi dan update dalam satu submit, dengan bukti fault injection dan integrasi lokal untuk checkpoint di antaranya.

Latensi startup emulator dan optimasi artefak release tetap menjadi observasi performa untuk M7. APK debug M5C berukuran 220.313.093 byte dibanding APK debug M5B 220.194.342 byte. Ukuran dan durasi debug yang dicatat memerlukan pengukuran build release pada perangkat target.

Automatic approval review menolak penyalinan tangkapan dashboard akhir tambahan karena risiko memuat nama dan saldo. Tangkapan tambahan tersebut tidak disalin ke direktori bukti. Hasil cold start akhir dicatat dalam laporan ini, dan 26 tangkapan yang sudah tersedia tetap dipertahankan.

[Manifest 26 tangkapan Android native](../design/implementation/m5c-runtime/README.md) · [11 tangkapan widget headless](../design/implementation/m5c/README.md)
