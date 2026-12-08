# Post-M4 Android Quality Gate

Tanggal pengujian 8 Desember 2026 (WIB). Baseline `27b8d1a3455783974a4eb87fa20da79ddf154060` (`main`). Saat pemeriksaan awal, working tree bersih dan `HEAD...origin/main` bernilai `0 0` setelah fetch. Checkpoint M4A `d5c0b7e`, M4B `8190aa2`, dan M4C `27b8d1a` tersedia.

## Environment dan regresi Windows

Windows 11 26H2 (build `26300.9974`), Flutter stable 3.50.1, Dart 3.14.0, Android SDK dan build-tools 36.0.0, emulator 37.3.10.0, serta JDK 22.0.2. Flutter, Android SDK, dan `PUB_CACHE` (`.tooling/pub-cache`) tetap pada drive D. Pemeriksaan awal `flutter devices` mendeteksi Windows, Chrome, dan Edge. ADB mendeteksi emulator API 30 setelah dinyalakan. `flutter doctor -v` melaporkan sebagian lisensi Android dan Visual Studio belum tersedia. Build Android keluar dengan kode 0 menggunakan toolchain yang terpasang.

| Perintah | Hasil aktual pada Windows |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0, lockfile tetap |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0, 138 file, 0 perubahan |
| `flutter analyze --no-pub` | Exit 0, 0 temuan |
| `flutter test --no-pub` | Exit 0, 225 lulus, 0 gagal |
| Tes terfokus dalam satu run serial | Exit 0, 39 lulus, termasuk consent, concurrent close, persistence transaksi/dompet, M3 E2E, Safe-to-Spend dan lifecycle |
| Final M4 file-backed E2E, tiga run terpisah | 3/3 exit 0, masing-masing 1 tes lulus, 0 direktori sementara M4 baru tertinggal pada setiap run |

Dua percobaan awal menjalankan perintah tes saat suite penuh masih berlangsung. Flutter tidak dapat mengganti `build/native_assets/windows/sqlite3.dll` yang sedang dipakai sehingga kedua percobaan berhenti sebelum tes berjalan. Ketiga pengulangan M4 kemudian berjalan satu per satu sampai selesai. Harness M4 memanggil penutupan database dan penghapusan direktori sementara dengan `await`. Tes gagal jika cleanup gagal.

Review lifecycle mencakup `NegativeBalanceConsent`, `AppDatabase.close()`, serialisasi `OwnerDatabaseManager`, dependensi `readsFrom` dari query Drift, dan pembatalan stream Dashboard, Aktivitas, Anggaran, serta Safe-to-Spend. Tes gabungan melaporkan peringatan Drift tentang beberapa objek database pada proses tes. Isolasi owner, cleanup, close/reopen, dan rekonsiliasi lulus. Peringatan itu sendiri tidak membuktikan dua database berbagi executor. Tidak ada deadlock, concurrent modification, atau timeout yang teramati dalam run serial ini.

## APK debug dan kompatibilitas M3

- `flutter build apk --debug --no-pub` exit 0. Durasi dinding 1 menit 48,956 detik, termasuk 105,3 detik Gradle.
- `mobile/build/app/outputs/flutter-apk/app-debug.apk`, 200.708.036 byte. SHA-256 `f569b2918a2a8885b511278621f406bda5adf26740dfa5e57e769280d6411c7c`. APK tersimpan di output lokal yang diabaikan Git.
- `CashFlow_M0_API_30` (`emulator-5584`, Android 11/API 30 x86_64) memiliki empat profil (user 0, 10, 11, 12), sama dengan batas emulator. User 11 digunakan untuk kompatibilitas. APK M4 dipasang dengan `adb install --user 11 -r`.
- UI Beranda, Aktivitas, dan Akun membaca BCA Rp6.947.500, DANA Rp700.000, total Rp7.647.500, pemasukan Rp6.500.000, pengeluaran Rp352.500, dan 8 operasi tertunda. Snapshot SQLite sebelum dan sesudah memiliki SHA-256 yang sama (`089f389f209477fdb9789e8a753626f8298e0b0a261cf41747cb447b6baaedff`). Keduanya memuat 2 transaksi, 1 transfer Rp200.000 dengan fee Rp2.500, 3 aktivitas, 13 tabel, dan 3 view. `user_version=1`, `integrity_check=ok`, `foreign_key_check` kosong.
- Semua profil asli dipertahankan. Setelah pemeriksaan, ukuran dan density override dipulihkan, user aktif dikembalikan ke 0. Skenario kosong menggunakan AVD terpisah `CashFlow_M4_QA_API_30` (`emulator-5586`) dengan image API 30 yang sudah terpasang. Tidak ada reset storage atau uninstall.


## Skenario finansial native dan anggaran

Pada AVD QA terpisah, Beranda awal Rp0 tanpa dompet dan aktivitas. Anggaran dan Safe-to-Spend juga menampilkan kondisi kosong. Data dibentuk melalui UI pada 8 Desember 2026, periode akuntansi Desember 2026 `Asia/Jakarta`. BCA dibuka dengan Rp1.000.000 dan DANA Rp500.000. Gaji Rp6.500.000, Makanan Rp350.000, dan transfer BCA ke DANA Rp200.000 dengan fee Rp2.500 disimpan dan dibuka kembali dari detail.

Beranda, Aktivitas, daftar dan detail dompet, serta indikator Akun cocok dengan snapshot `native-baseline`. BCA Rp6.947.500, DANA Rp700.000, total Rp7.647.500, pemasukan Rp6.500.000, pengeluaran Rp352.500, tiga aktivitas, dan delapan operasi tertunda. Beranda dan Aktivitas berasal dari ledger kosong yang diisi melalui UI. Nama dan email contoh masih muncul di Akun dari fixture profil UI, sedangkan jumlah dompet dan operasi tertunda berasal dari penyimpanan lokal. Bukti publik menyembunyikan kartu profil tersebut.

| Anggaran Desember 2026 | Batas | Terpakai | Sisa | Utilisasi overview | Belum dianggarkan |
|---|---:|---:|---:|---:|---:|
| Makanan | Rp600.000 | Rp350.000 | Rp250.000 | 58,3% | Rp2.500 |
| Makanan dan Biaya transfer | Rp700.000 | Rp352.500 | Rp347.500 | 50,4% | Rp0 |

Kategori Makanan menunjukkan 58%. Detail Biaya transfer menunjukkan satu baris, Rp2.500 terpakai dari Rp100.000, Rp97.500 sisa. Baris tersebut membuka detail transfer kanonis Rp200.000. Setelah kedua anggaran disimpan, Beranda tetap menampilkan Rp7.647.500 dan pengeluaran Rp352.500.

## Safe-to-Spend, reaktivitas dan persistence

Konfigurasi awal memilih semua dompet aktif, kewajiban Rp4.647.500, dana darurat Rp1.000.000 dan pemasukan berikutnya 18 Desember 2026. Hasil terverifikasi di formulir, detail dan Beranda. Saldo terpilih Rp7.647.500, dana tersedia Rp2.000.000, sisa 10 hari, dan batas harian Rp200.000. Pemasukan, pengeluaran, dan saldo ledger tetap sama setelah konfigurasi disimpan. Akun menunjukkan 11 operasi tertunda.

Perubahan satu transaksi Makanan dari Rp350.000 ke Rp400.000 diverifikasi pada detail transaksi dan di Beranda, Aktivitas, Anggaran, detail dompet, Safe-to-Spend, serta Akun sebelum force-stop. Pemeriksaan SQLite dan layar sesudah force-stop serta relaunch memberikan hasil berikut.

| Metrik | Sebelum edit | Setelah edit dan setelah relaunch |
|---|---:|---:|
| BCA | Rp6.947.500 | Rp6.897.500 |
| DANA | Rp700.000 | Rp700.000 |
| Total saldo | Rp7.647.500 | Rp7.597.500 |
| Pemasukan | Rp6.500.000 | Rp6.500.000 |
| Pengeluaran | Rp352.500 | Rp402.500 |
| Makanan terpakai / sisa | Rp350.000 / Rp250.000 | Rp400.000 / Rp200.000 |
| Total batas / terpakai / sisa | Rp700.000 / Rp352.500 / Rp347.500 | Rp700.000 / Rp402.500 / Rp297.500 |
| Dana tersedia, sisa 10 hari | Rp2.000.000 | Rp1.950.000 |
| Batas per hari | Rp200.000 | Rp195.000 |
| Aktivitas kanonis | 3 | 3 |
| Operasi tertunda | 11 | 12 |

Snapshot read-only `native-edited` dan `native-relaunched` menyimpan persis dua anggaran dan konfigurasi `all_active` dengan nilai dan tanggal semula. Keduanya menunjukkan `user_version=1`, 13 tabel, tiga view turunan, `integrity_check=ok`, tanpa pelanggaran FK, dua transaksi, dan satu transfer. Fee Rp2.500 tercatat satu kali dalam total pengeluaran. Mutasi edit menambah tepat satu operasi outbox.

## Tanggal Jakarta dan lifecycle

Tes clock deterministik melintasi 00.00 WIB dengan hasil 10 → 9 hari dan batas Rp84.000 → Rp93.333 (sisa pembulatan Rp3). Simulasi lifecycle background–resume menggeser hari lagi dan menghasilkan Rp105.000 untuk delapan hari. Tes konversi UTC meliputi kedua sisi batas Jakarta. Kode `JakartaTodayController` membatalkan timer lama saat menjadwalkan ulang dan dari `ref.onDispose`. `CashFlowApp` membuang `AppLifecycleListener` pada dispose. Suite widget selesai tanpa laporan timer tertunda. Pada AVD QA, timezone diubah sementara dari Asia/Bangkok ke America/Los_Angeles. Perangkat menunjukkan 7 Desember pukul 22.11, sementara aplikasi memakai 8 Desember Jakarta. Dengan jam emulator disetel mendekati 00.00 WIB, kartu Beranda berubah dari 10 hari dan Rp195.000 ke 9 hari dan Rp216.666 tanpa restart saat pergantian. Detail menampilkan sisa pembulatan Rp6. Saat app di-background, waktu dikembalikan ke waktu aktual. Saat app di-resume, batas kembali ke Rp195.000. Setelah pengujian, waktu aktual, Asia/Bangkok, auto time 1, dan auto timezone 1 dipulihkan. Jam dan zona waktu Windows tetap sama.

## Pemeriksaan interaksi Android

- Beranda menutupi total, ringkasan bulanan, saldo kartu dompet dan batas harian, termasuk deskripsi aksesibilitasnya. Toggle bertahan saat pindah ke Akun lalu kembali. Nilai transaksi pada daftar terbaru tetap terlihat sesuai implementasi. Mengubah ringkasan ke November menampilkan pemasukan dan pengeluaran Rp0 dengan saldo total tetap, lalu Desember memulihkan ringkasan ledger. Tombol Lihat semua membuka Aktivitas. Baris Makanan dan Transfer membuka detail yang sesuai.
- Filter bulan November menghasilkan filtered empty. Filter Hari ini, BCA dan tipe Transfer menghasilkan satu transfer dengan fee. Kombinasi tetap aktif saat pindah tab, lalu Hapus filter mengembalikan ketiga aktivitas. Kombinasi tipe Pengeluaran dan kategori Makanan menampilkan satu pengeluaran.
- Tema terang dan gelap ditinjau pada Beranda. Quick Add dari Beranda, Anggaran, Aktivitas, dan Akun menampilkan Pengeluaran, Pemasukan, Transfer. Android Back menutup sheet dari keempat cabang. HOME membawa task ke launcher, lalu resume mengembalikan perhitungan tanpa perubahan ledger.
- Form pengeluaran menerima input dengan keyboard Android, dan dapat dilanjutkan setelah keyboard ditutup. Pengeluaran uji Rp8.000.000 menampilkan proyeksi BCA −Rp1.102.500 dan membutuhkan persetujuan. Kembali mengedit mempertahankan input. Batal membuka proteksi draf dan Buang perubahan mengembalikan layar tanpa penambahan transaksi atau pending outbox.
- Setelah baseline 12 operasi direkam, empat penyimpanan Safe-to-Spend menguji defisit (−Rp1.402.500, batas Rp0), tanggal terlewati dengan defisit tetap terlihat, pembagian Rp1.949.998 untuk sepuluh hari (Rp194.999, sisa Rp8), dan pemulihan konfigurasi semula. Ledger tetap Rp7.597.500 dan Akun menunjukkan 16 operasi tertunda. Prefill, Lanjut mengisi dan Buang perubahan terverifikasi tanpa menambah operasi. Peringatan dompet terarsip sudah dicakup suite deterministik, sementara jalur native tertahan oleh M4-QA-03.
- Uji tambahan anggaran mengubah batas Makanan dengan pengeluaran Rp400.000. Rp500.000 menghasilkan peringatan 80%, Rp400.000 mencapai 100%, dan Rp300.000 melampaui batas (133%). Batas Rp600.000 dipulihkan dan tampil Aman (67%). Percobaan anggaran kedua untuk kategori serta bulan yang sama ditolak. Dua tap cepat pada Simpan anggaran November mencatat satu anggaran dan menaikkan outbox satu operasi (20 → 21).
- Pada periode November, anggaran uji Makanan dihapus melalui dialog dan dibuat kembali setelah layar kosong terverifikasi. Perpindahan kembali ke Desember mempertahankan Rp700.000 batas, Rp402.500 terpakai, dan Rp297.500 sisa. Ledger tetap Rp7.597.500 dan outbox menjadi 23 setelah operasi uji anggaran itu.
- Carousel bergeser 38 px dan memperlihatkan seluruh kartu Tunai QA Rp0. Dompet uji itu kemudian diarsipkan dan keluar dari carousel. Pengarsipan kategori Makanan pada AVD QA mempertahankan Rp400.000 dan satu transaksi terkait pada detail anggaran. Dua tindakan arsip dan satu pembuatan dompet menambah tiga operasi setelah baseline uji anggaran (23 → 26).

## Cakupan lanjutan

TalkBack tidak terpasang pada AVD API 30 yang diuji. Predictive Back pada API terbaru dan penggunaan perangkat fisik belum diverifikasi. Pemeriksaan keyboard, Back biasa, tema, serta status yang dilaporkan di atas dilakukan langsung pada emulator.

## Temuan dan keputusan

### M4-QA-01 · Pencarian Aktivitas kehilangan fokus saat mengetik

**Severity tinggi, blocker untuk sign-off runtime.** Di Aktivitas dengan ledger terisi, sentuh kolom pencarian dan ketik `Gaji` melalui input Android. Kolom semestinya tetap fokus, menerima kata lengkap, dan memperbarui hasil. Percobaan pertama berhenti di `G`. Pengulangan dengan satu karakter mengonfirmasi `focused=true` sebelum input dan `focused=false` setelah `G`, dengan keyboard yang menutup. Hasil satu karakter sendiri cocok, yaitu Gaji.

Dari kode, `ActivityScreen.onChanged` memperbarui `activityFilterProvider` pada setiap karakter. `activityHistoryProvider` mengawasi seluruh filter dan membentuk ulang stream. Cabang loading `ActivityScreen` mengganti isi layar dan tidak memasang search field. Temuan ini konsisten dengan hilangnya fokus saat reload. Usulan perbaikan adalah menjaga kontrol pencarian tetap terpasang ketika hasil memuat ulang, serta memisahkan query teks dari parameter yang membuka ulang stream SQLite. Tambahkan regresi yang mengirim karakter secara bertahap dan memeriksa fokus, keyboard, serta hasil antar-input. Tes saat ini memakai `tester.enterText` untuk satu kata utuh. Tidak ada mutasi ledger atau outbox dari reproduksi.

### M4-QA-02 · Snackbar dapat menutupi CTA di bawah layar

**Severity sedang.** Pada daftar dompet lebar 390 dp, simpan BCA dan coba langsung menambah dompet lagi. Banner “Dompet tersimpan di perangkat.” menutupi CTA “Tambah dompet”. UI Automator masih melaporkan tombol sebagai clickable, tetapi sentuhan pada pusatnya mengenai overlay. Satu percobaan “Tutup” meninggalkan action nonaktif sementara banner masih tampil. Banner transfer juga menutupi sebagian tombol Kembali. Kandidat penyebabnya adalah snackbar global `floating` yang tetap tampil setelah navigasi di atas area CTA. Validasi posisi dan lifecycle dismissal pada route baru, serta tambahkan tes CTA segera setelah save. Restart aplikasi QA setelah memverifikasi data sukses dipakai sebagai jalan lanjut. BCA bertahan dengan saldo awal benar dan hanya satu operasi tertunda.

### M4-QA-03 · Pemilihan satu dompet Safe-to-Spend kadang hilang

**Severity tinggi untuk perhitungan per dompet.** Dari konfigurasi Semua dompet, buka Saldo dompet, pilih hanya DANA, lalu tekan Terapkan. DANA terkonfirmasi `checked=true` pada tree Android dan BCA tidak dicentang. Sheet menutup, tetapi form tetap menampilkan “Semua dompet” alih-alih “DANA”. Dari empat percobaan, tiga kembali ke Semua dompet dan satu menampilkan DANA. Dua percobaan terakhir memakai tree yang sama untuk memvalidasi centang dan menemukan tombol Terapkan, tetapi hasilnya berbeda. Pada pengulangan terakhir, tree masih melaporkan DANA tercentang, lalu tangkapan layar sesaat setelahnya sudah menampilkan Semua dompet saat sheet masih terbuka. Seluruh percobaan berhenti sebelum Simpan. Pada angka QA, Semua dompet menghasilkan Rp195.000 per hari, sedangkan DANA saja seharusnya defisit −Rp4.947.500 dengan batas Rp0. Saldo ledger dan jumlah transaksi tidak berubah pada reproduksi ini.

Hipotesis dari kode adalah state sementara `mode` dan `selectedIds` dibuat di dalam builder luar bottom sheet. Rebuild yang melewati builder itu dapat menginisialisasi ulang pilihan sebelum hasil pop dikirim ke form. Trace callback pada build Android diperlukan untuk mengonfirmasi jalurnya. Usulan perbaikan adalah menyimpan pilihan dalam state widget yang bertahan saat rebuild dan menguji isi form tepat setelah Terapkan, termasuk perubahan metrics atau fokus di antara pilih dan terapkan.

### Lingkungan dan cakupan

Emulator GPU host mencatat pesan EGL. Keyboard AOSP `com.android.inputmethod.latin` sempat abort karena `GL errors` dan kembali berfungsi. Bukti sebelum dan sesudah M4-QA-01 memperlihatkan keyboard aktif sebelum karakter pertama, sehingga kegagalan fokus dicatat terpisah dari abort IME. Log skenario yang diperiksa mencatat 0 crash proses CashFlow, 0 error SQLite, dan 0 laporan RenderFlex overflow.

**Post-M4 Android Quality Gate belum lulus.** Regression gate Windows, kompatibilitas SQLite M3, perhitungan, reaktivitas, dan persistence lulus. M4-QA-01 dan M4-QA-03 menahan sign-off Android. M5 tetap pending. Perbaikan aplikasi memerlukan persetujuan pada tugas terpisah.

Bukti visual aktual dan perbandingan dengan ekspor FigCraft tercatat pada [manifest screenshot](../design/implementation/m4-runtime/README.md). Frozen FigCraft SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`. Schema v1, snapshot migrasi, kode Drift yang dihasilkan, dan lockfile cocok dengan checkpoint M3 Stabilization. Perubahan worktree terdiri dari dokumentasi dan screenshot QA.

## Follow-up M4 Stabilization

Hasil di atas merekam APK awal dan tetap menjadi bukti reproduksi. M4-QA-01, M4-QA-02 dan M4-QA-03 telah diverifikasi ulang di APK final. Windows dan runtime Android lulus untuk cakupan M4. [Laporan stabilisasi dan verifikasi ulang](M4_STABILIZATION.md)
