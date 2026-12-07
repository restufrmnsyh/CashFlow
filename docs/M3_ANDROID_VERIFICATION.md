# Post-M3 Android verification

Catatan historis untuk run awal pada baseline `c82c2e0`. Perbaikan, hasil regresi Windows dan verifikasi Android setelah stabilisasi dicatat terpisah. [M3 Stabilization](M3_STABILIZATION.md)

Tanggal: 7 Desember 2026 (Asia/Jakarta). **Status: belum lulus; M4 belum direkomendasikan.** Ini adalah hasil pemeriksaan aktual dan runtime awal, bukan sign-off seluruh perjalanan finansial Android.

## Baseline dan keamanan Git

- Commit diuji: `c82c2e0663c1866bd14abcd69f88a51536f09595`.
- Sebelum perubahan: working tree bersih, branch `main`, origin `https://github.com/restufrmnsyh/CashFlow.git`.
- `git fetch origin` berhasil; `git rev-list --left-right --count HEAD...origin/main` menghasilkan `0 0`. Pull tidak diperlukan.
- Tidak melakukan reset, clean, merge, rebase, commit atau push. Source aplikasi, schema, dependency dan frozen design tidak diubah dalam verifikasi ini.

## Environment dan hasil command

Flutter stable 3.50.1, Dart 3.14.0, JDK 22.0.2, Android API 36/build-tools 36.0.0. SDK lama dipertahankan; `PUB_CACHE=D:/Iseng/CashFlow/.tooling/pub-cache`. AVD yang digunakan: `CashFlow_M0_API_30`, Android 11/API 30 x86_64, host graphics, port 5584, RAM 1536 MiB.

| Pemeriksaan | Hasil aktual |
|---|---|
| `flutter --version`, `dart --version` | Berhasil; versi di atas |
| `flutter doctor -v` | Menemukan lisensi paket Android yang belum diterima dan Visual Studio desktop belum tersedia; tidak menghalangi build Android ini |
| `flutter devices` sebelum AVD dinyalakan | Windows, Chrome, Edge; belum ada Android |
| ADB setelah AVD dinyalakan | `emulator-5584` dapat diakses; boot selesai |
| `flutter pub get --enforce-lockfile` | Exit 0; lockfile tetap |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0; 116 files, 0 changed |
| `flutter analyze --no-pub` | Exit 0; no issues, 229 detik |
| `flutter test --no-pub` | **Exit 1; 155 passed, 1 failed** |
| Ulang hanya `test/features/transfers/e2e_local_financial_journey_test.dart` | **Exit 1; kegagalan cleanup yang sama** |
| `flutter build apk --debug --no-pub` | Exit 0; Gradle 126.4 detik |
| ADB install dan `am start` | Berhasil pada profil QA Android user 10 |

APK: `mobile/build/app/outputs/flutter-apk/app-debug.apk`, 200.546.264 bytes. SHA-256: `5f3ab305b3ff605a9b560e84c92fb5dab9a2e91a44d98ead82e52e2572dcc24a`.

`git diff --exit-code` memverifikasi lockfile, generated `app_database.g.dart`, schema `.drift`, snapshot v1 dan konfigurasi Android tidak berubah. Ini pemeriksaan konsistensi terhadap commit, bukan klaim regenerasi Drift. SHA-256 FigCraft tetap `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`.

## Temuan sebelum M4

### 1. Persetujuan saldo negatif tidak terikat ke saldo yang ditampilkan

**Temuan inspeksi kode, belum direproduksi melalui race pada perangkat.** `transfer_review_screen.dart` menampilkan `failure.projectedBalance`, lalu mengirim ulang dengan `negativeBalanceConfirmed: true`. `transfer_repository.dart` menghitung saldo terkini, tetapi meminta konfirmasi hanya ketika `projectedSource < 0 && !command.negativeBalanceConfirmed`. Command tidak membawa expected balance atau snapshot saldo yang disetujui. Jalur transaksi juga memakai boolean serupa.

Akibatnya, saldo yang berubah selama dialog terbuka dapat menghasilkan proyeksi negatif berbeda dan tetap diterima dengan persetujuan lama. Menghitung ulang saldo belum sama dengan memvalidasi persetujuan atas saldo tersebut.

Usulan: bawa konteks persetujuan (wallet dan saldo/proyeksi atau revisi ledger yang relevan) bersama command; bandingkan di dalam transaksi atomik sebelum menulis domain/outbox; perubahan kondisi harus meminta persetujuan baru. Tambahkan tes perubahan saldo saat dialog terbuka untuk create/edit/delete/transfer yang terdampak. Identitas command tetap stabil untuk retry identik. **Belum diterapkan; penyebab dan usulan dilaporkan terlebih dahulu sesuai scope pengguna.**

### 2. Cleanup E2E SQLite gagal di Windows

Kedua eksekusi menghasilkan `PathAccessException`, `Deletion failed`, `errno = 32`, pada penghapusan direktori sementara `cashflow_m3c_e2e_*` di `e2e_local_financial_journey_test.dart:39`. File masih dipakai proses lain. Log tidak menunjukkan assertion rekonsiliasi gagal, tetapi keseluruhan tes tetap gagal dan tidak boleh dihitung lulus.

Kandidat penyebab: `ownerDatabaseProvider` memanggil `unawaited(database.close())` saat dispose, sedangkan teardown E2E juga memanggil close secara terpisah. Perlu memastikan satu completion penutupan handle/stream selesai sebelum penghapusan direktori. Usulan: teardown deterministik dengan penutupan yang benar-benar di-await dan tes close/reopen Windows; jangan mengatasi dengan reset database atau mengabaikan error cleanup. Belum mengubah source/test.

## Runtime aktual dan isolasi

Profil Android baru **user 10, CashFlow-M3-QA** dibuat untuk memisahkan storage aplikasi dari user 0. Tidak ada `pm clear`, uninstall, penghapusan database, atau penghapusan data pengguna. Instalasi APK memperbarui paket aplikasi di emulator, sementara storage per-user tetap terpisah.

Setelah pemeriksaan, override ukuran/density layar di-reset ke 480×800/240 dpi dan profil aktif dikembalikan ke user 0. Profil QA 10 beserta record uji dipertahankan untuk investigasi berikutnya. Tidak ada perubahan source aplikasi, commit atau push; perubahan repository hanya laporan, pembaruan pembuka TASKS dan screenshot.

- Startup aplikasi dan navigasi Akun → Dompet berhasil.
- Daftar dompet awal menampilkan Rp0 dan 0 dompet aktif; tidak ada pesan gagal membuka database.
- Form dompet menampilkan keyboard dan validasi nama kosong.
- State QA kemudian berisi dompet **Budget**, saldo Rp1.000.000, serta pesan tersimpan lokal. State ini berbeda dari input skenario BCA yang direncanakan; asal perubahan input tidak dapat dipastikan dari jejak otomasi. Pengguna menyatakan tidak menyentuh emulator. Karena itu, record ini **tidak dipakai sebagai baseline rekonsiliasi yang diminta** dan tidak dihapus.
- Force-stop `--user 10`, lalu launch tanpa menghapus data: dompet Budget/Rp1.000.000 tetap terlihat. Setelah stream akun selesai memuat, tampil **1 dompet / 1 tertunda**. Capture akun pertama sesaat setelah restart masih menampilkan Lokal sebelum stream selesai; capture settled merekam nilai akhir.
- Log yang diperiksa tidak menampilkan crash Dart atau error inisialisasi database. Ada diagnostik EGL `Success (12288)` seperti environment sebelumnya. Ini bukan bukti seluruh flow bebas crash/overflow.

Hasil runtime baru membuktikan startup, tampilan database kosong, rendering form/validasi, persistence satu record dan pending count setelah restart. Tidak membuktikan perjalanan finansial lengkap di perangkat.

## Rekonsiliasi dan cakupan yang belum selesai

Baseline target tetap BCA Rp6.947.500, DANA Rp700.000, total Rp7.647.500, income Rp6.500.000, expense Rp352.500, dan 8 pending operations dari database kosong. **Belum diverifikasi pada Android.** Assertion fixture di tes host bukan pengganti bukti native tersebut.

Belum dituntaskan pada Android: create/edit/archive dompet dan kategori sesuai skenario terkendali; income/expense create/edit/delete; transfer tanpa/dengan biaya; detail transaksi/transfer; reactive saldo setelah mutasi; persistence seluruh baseline; Quick Add dari empat cabang; Back/Cancel/dirty draft seluruh form; light/dark M3; negative balance dan perubahan saldo saat konfirmasi; duplicate submission dan Back detail tanpa kembali ke review.

Keputusan: build/install/startup berhasil, tetapi **verifikasi Post-M3 masih parsial dan sign-off M4 tertahan** oleh temuan di atas serta matriks native yang belum selesai. Tidak memulai M4 dan tidak menambahkan fitur.

## Bukti screenshot

Lihat [manifest screenshot](../design/implementation/m3-runtime/README.md). Screenshot dibaca dan ditinjau; daftar dompet dibandingkan dengan frozen `2066-daftar-dompet.png`. Struktur, warna utama dan hierarchy konsisten secara umum. Tinggi header, posisi CTA/system insets, data kosong/satu record, border row dan keyboard berbeda dari contoh tiga dompet pada export; tidak mengklaim pixel-perfect. Screenshot prioritas transaksi/transfer/kategori belum tersedia.
