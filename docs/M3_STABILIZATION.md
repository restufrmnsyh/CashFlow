# M3 Stabilization

Baseline implementasi `c82c2e0663c1866bd14abcd69f88a51536f09595`. Hasil awal Windows dan Android tetap tersedia di [Post-M3 Android verification](M3_ANDROID_VERIFICATION.md).

**M3S.1, M3S.2, dan M3S.3 selesai pada 7 Desember 2026.** Gate M4 lulus pada emulator dan suite Windows. Race persetujuan kedaluwarsa diverifikasi pada repository dan widget sesuai jalur pengujian yang diizinkan.

## BUG-001 · Persetujuan saldo negatif

Sebelumnya repository menghitung ulang saldo di dalam transaksi SQLite, tetapi boolean persetujuan dapat melewati pemeriksaan meski proyeksi berubah. Perpindahan transaksi antarwallet juga berhenti pada proyeksi negatif pertama, sehingga dialog tidak memperlihatkan semua saldo yang membutuhkan persetujuan.

`NegativeBalanceConsent` mengikat owner, operation UUID, fingerprint canonical command dan proyeksi setiap wallet yang memerlukan persetujuan. Setiap proyeksi membawa saldo saat ini, saldo setelah operasi dan snapshot pembukaan wallet serta movement aktif beserta revisi yang tersedia. Snapshot wallet mendeteksi perubahan ledger yang mempertahankan saldo bersih. Revisi entitas yang diedit juga diperiksa sebelum menampilkan persetujuan.

Repository memvalidasi konteks di dalam transaksi yang sama dan sebelum penulisan domain, sync state, outbox atau provisioning kategori fee. Jika kondisi berbeda dan proyeksi masih negatif, repository mengembalikan proyeksi baru untuk seluruh wallet terkait. Jika saldo kini cukup, validasi finansial biasa berlaku dan metadata transaksi baru atau edit mencatat bahwa persetujuan negatif tidak diperlukan. Tombstone mempertahankan metadata historis row.

Form dan detail menunggu keputusan eksplisit melalui dialog yang sama. Saldo berasal dari failure terbaru, draft tetap tersedia, dan submit kembali hanya berjalan selama handle owner yang sama masih aktif. Jika saldo kembali berubah setelah pengguna mengetuk persetujuan, dialog terbaru memerlukan ketukan baru. Tombol aksi tetap terkunci selama alur. Indikator proses hanya aktif saat repository bekerja.

### Identitas operasi

- Percobaan yang ditolak belum memiliki receipt. UI mempertahankan operation UUID untuk command yang sama ketika mengganti konteks persetujuan yang kedaluwarsa. Edit draft yang mengubah isi command memakai operation UUID baru, sesuai kontrak sebelumnya.
- Setelah commit, outbox menjadi receipt canonical untuk owner, jenis entitas, entity ID, action, payload dan revisi dasar untuk mutasi yang membawanya. Retry payload finansial yang identik tidak mengulang mutasi. Perubahan isi finansial pada UUID yang sudah dipakai ditolak.
- `negative_balance_confirmed` adalah metadata hasil validasi yang tetap ada dalam schema dan payload. Perbandingan receipt create/update mengabaikan field turunan ini karena keadaan saldo setelah commit tidak mengubah identitas command. Konteks persetujuan hanya hidup di memori dan tidak masuk ke format sinkronisasi.

Jalur yang dicakup meliputi create/edit transaksi, perpindahan wallet saat edit, penghapusan income, transfer dengan dan tanpa fee, tombstone transfer internal dan koreksi saldo awal wallet.

## BUG-002 · Penutupan SQLite pada Windows

Run awal dan pengulangan tes E2E pada baseline gagal di cleanup Windows dengan `PathAccessException` dan `errno 32`. `ProviderContainer.dispose()` memulai `database.close()` dari callback Riverpod. Implementasi awal langsung menandai handle tertutup, lalu menunggu Drift menutup query streams dan executor. Saat teardown memanggil `await database.close()` lagi, panggilan kedua langsung selesai dan direktori dapat dihapus sebelum executor melepas file.

`AppDatabase.close()` sekarang menyimpan satu Future penutupan. Semua pemanggil dapat menunggu completion yang sama, sementara `isClosed` segera memblokir penggunaan handle lama. `OwnerDatabaseManager` menunggu completion tersebut saat pindah owner, termasuk jika handle lama sudah mulai ditutup. Teardown E2E tetap memakai database berbasis file dan penghapusan direktori asli. Test siklus file, stream aktif, dispose provider, close konkuren dan pindah owner memeriksa perilaku ini.

## Verifikasi

Test terfokus pertama setelah implementasi melewati regresi repository dan lifecycle, tetapi empat widget test mengalami timeout karena indikator loading terus beranimasi saat menunggu persetujuan. Setelah indikator dipisahkan dari penguncian command, **27 test terfokus lulus**.

| Pemeriksaan Windows | Hasil |
|---|---|
| `flutter pub get --enforce-lockfile` | Lulus |
| `dart format --output=none --set-exit-if-changed lib test` | 119 file, 0 perubahan |
| `flutter analyze --no-pub` | 0 issue |
| E2E SQLite berbasis file, tiga eksekusi berturut-turut | 3/3 lulus, termasuk cleanup |
| `flutter test --no-pub` setelah regresi UI transaksi dan transfer | 167 lulus, 0 gagal. Seluruh 156 test baseline dipertahankan |
| `flutter build apk --debug --no-pub` | Lulus, Gradle 45,6 detik |
| Schema v1, generated Drift code, lockfile dan frozen exports | Tidak berubah |

APK `mobile/build/app/outputs/flutter-apk/app-debug.apk` berukuran 200.558.622 byte dengan SHA-256 `2d65ce48e1d5dad4472a50ee4615119f6273771e8480990c32a35f8048edb03d`. Frozen FigCraft SHA-256 `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` terverifikasi.

## Rekonsiliasi Android

APK debug dipasang di emulator API 30 pada profil baru **user 11**. Startup membuka database kosong dengan Rp0 dan 0 wallet. Gaji, Makanan, BCA, DANA, dua transaksi dan transfer dibuat melalui UI. Setiap input diperiksa melalui UI Automator. Saat sebuah percobaan belum tersimpan, daftar dan pending count digunakan untuk kembali ke langkah yang benar. Profil user 0 dan 10 tetap tersedia beserta datanya.

| Hasil 7 Desember 2026 | Sebelum restart | Sesudah force-stop dan buka ulang |
|---|---:|---:|
| BCA | Rp6.947.500 | Rp6.947.500 |
| DANA | Rp700.000 | Rp700.000 |
| Total saldo | Rp7.647.500 | Rp7.647.500 |
| Pemasukan Desember | Rp6.500.000 | Rp6.500.000 |
| Pengeluaran Desember | Rp352.500 | Rp352.500 |
| Transfer dan fee | Rp200.000 + Rp2.500 | Rp200.000 + Rp2.500 |
| Row transaksi, transfer, kategori fee | 2, 1, 1 | 2, 1, 1 |
| Events di riwayat dan outbox pending | 3, 8 | 3, 8 |

Wallet List, Wallet Detail dan Akun menunjukkan saldo, riwayat serta pending count. Salinan read-only SQLite beserta WAL diperiksa sesudah proses dihentikan, sebelum dan setelah relaunch. Kedua salinan menunjukkan `user_version = 1`, `integrity_check = ok`, dan tanpa pelanggaran FK. Nilai Beranda, Anggaran, dan Aktivitas masih fixtures M1 dan tidak dipakai untuk rekonsiliasi. Back dari detail transfer kembali langsung ke Akun. [Bukti Android](../design/implementation/m3-runtime/README.md)

## Pemeriksaan safety

- Quick Add dibuka dari Beranda, Anggaran, Aktivitas dan Akun. Back menutup modal dan mempertahankan cabang asal. Form pengeluaran menampilkan keyboard numerik. Setelah Back dan Lanjut mengisi, Rp25.000 tetap ada. Batal dan Buang perubahan mengembalikan Akun dengan 8 tertunda. Wallet List diperiksa dalam mode terang dan gelap.
- Pada profil terpisah **user 12**, transfer Rp200.000 tanpa fee dengan dua ketukan menambah satu operasi. BCA menjadi Rp800.000, DANA Rp700.000, dan total tetap Rp1.500.000. Pembatalan transfer yang akan menghasilkan −Rp100.000 mempertahankan nilai itu dan jumlah pending.
- User 12 juga memverifikasi pengeluaran Rp50.000, edit menjadi Rp75.000, dan hapus mengembalikan saldo BCA ke Rp800.000. Edit dan arsip wallet mempertahankan saldo dan riwayat transfer. Edit dan arsip kategori menampilkan nama baru di bagian kategori diarsipkan. Pemasukan Rp100.000 pada DANA diubah ke Rp120.000, kemudian dihapus. DANA kembali ke Rp700.000 dan Akun menampilkan 15 tertunda.
- Persetujuan pengeluaran Rp800.000 pada DANA menampilkan proyeksi −Rp100.000. Setelah pengguna menyetujui, saldo tersebut terlihat pada daftar. Inspeksi SQLite user 12 mengonfirmasi satu pengeluaran aktif dengan metadata persetujuan, dua tombstone, satu transfer tanpa fee, 17 outbox, dan hasil pemeriksaan integritas yang bersih.
- Race perubahan saldo saat dialog terbuka diuji secara deterministik pada repository dan widget dengan mutasi ledger kedua. Race tersebut belum diuji langsung melalui perangkat.

Dalam otomasi, snackbar terkadang menutupi CTA bawah. Validasi halaman, record dan pending count mendeteksi langkah yang belum diterapkan. Aplikasi dibuka ulang pada profil QA yang sama saat diperlukan, lalu dilanjutkan dari state yang terverifikasi. Satu capture detail pengeluaran sempat menggunakan nama yang sama di dua profil. Capture safety dipisahkan dan detail baseline diambil ulang dari record Makanan Rp350.000 di user 11. Setelah selesai, emulator kembali ke user 0, 480×800 dan 240 dpi. Profil QA 10, 11 dan 12 beserta data masing-masing dipertahankan.

Pengujian dilakukan pada API 30. Race concurrent native, TalkBack fisik, dan predictive Back pada API yang lebih baru belum dijalankan. Scope M4 tetap pending. Tidak ada commit atau push.

Log runtime tidak menunjukkan crash CashFlow, RenderFlex overflow atau kegagalan inisialisasi SQLite pada flow yang dijalankan. Android mencatat satu exception pada proses `com.android.launcher3` saat density QA dikembalikan. Stack trace menunjuk ke posisi ikon di luar batas `CellLayout`. Pemeriksaan finansial dan integritas SQLite telah selesai sebelum perubahan display tersebut.

Pemeriksaan Git akhir menemukan `main` dan `origin/main` tetap di `c82c2e0` dengan selisih 0/0. `git diff --check` lulus dan tidak ada file di staging area.

## Inventaris

- Database dan domain inti: `app_database.dart`, `owner_database_manager.dart`, `atomic_mutation_writer.dart`, `financial_failure.dart`, dan `negative_balance_consent.dart`.
- Wallet: `wallet_models.dart`, `wallet_repository.dart`, `wallet_controllers.dart`, dan `wallet_form_screen.dart`.
- Transaksi: `transaction_models.dart`, `transaction_repository.dart`, `transaction_controllers.dart`, `transaction_form_screen.dart`, dan `transaction_detail_screen.dart`.
- Transfer: `transfer_models.dart`, `transfer_repository.dart`, `transfer_controllers.dart`, dan `transfer_review_screen.dart`.
- Dialog bersama: `shared/widgets/entity_pickers.dart`.
- Pengujian: `negative_balance_consent_test.dart`, `close_completion_test.dart`, `transaction_management_test.dart`, `transfer_management_test.dart`, `transaction_safety_a11y_test.dart`, dan `transfer_safety_a11y_test.dart`.
- Handoff: README, TASKS, TESTING, laporan verifikasi awal, laporan M3S ini, dan manifest serta capture di `design/implementation/m3-runtime/`.
