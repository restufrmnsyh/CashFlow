# M4 Stabilization

Baseline `27b8d1a3455783974a4eb87fa20da79ddf154060`. Pengujian mengikuti waktu Asia/Jakarta pada 8 Desember 2026. [Post-M4 Android Quality Gate awal](M4_ANDROID_VERIFICATION.md) dan 50 capture historis dipertahankan.

## Reproduksi sebelum perbaikan

Eksekusi terfokus terhadap kode awal menghasilkan 9 lulus dan 3 gagal. Tes pertama mengirim perubahan input melalui koneksi IME dan menemukan 0 widget `EditableText` setelah perubahan. Tes kedua menemukan 0 target hit-test pada Tambah dompet dengan snackbar masih aktif. Tes ketiga memilih BCA, memicu perubahan theme, skala teks dan inset, lalu menunjukkan bahwa form tidak menerima BCA setelah Terapkan.

### M4S.1 · Pencarian Aktivitas

`activityHistoryProvider` sebelumnya mengamati seluruh filter. Setiap karakter mengganti subscription dan menyajikan body loading yang melepas `EditableText`. Kini provider mengamati record berisi tanggal/periode, dompet, kategori dan jenis. `activitySearchResultsProvider` menyaring grup ledger terbaru di memori dan mempertahankan urutan SQLite, kategori histori, serta nama dompet asal dan tujuan. Input dan `FocusNode` dimiliki layar dan tetap berada di posisi widget yang sama untuk data, loading, error dan hasil kosong. Listener hanya menyelaraskan controller jika teks aplikasi benar-benar berubah, sehingga cursor, seleksi dan region IME bertahan selama ketikan. Ganti owner atau logout mereset filter. Query pencarian tidak menulis domain atau outbox.

### M4S.2 · Feedback lokal

Snackbar floating pada ScaffoldMessenger melayang di atas CTA bawah. Callback Tutup mengacu pada konteks form asal yang bisa sudah dilepas setelah navigasi. `CashFlowFeedbackHost` kini menempatkan satu pesan di layout atas navigator, menyediakan area khusus di bawah status bar dan membiarkan CTA serta tombol Back menerima input. State host bertahan pada transisi biasa, berganti ketika pesan baru datang, dan dibersihkan saat owner berubah. Tombol Tutup bekerja pada host, dengan pengumuman live region dan padding sistem yang tetap diperhitungkan. Jalur save menampilkan pesan lokal setelah commit. Percobaan awal memakai MaterialBanner berbasis ScaffoldMessenger, tetapi tes mendeteksi overflow saat transisi route. Host dalam layout menghindari animasi perpindahan banner dan overlay.

### M4S.3 · Pemilih Safe-to-Spend

Builder luar dulu membuat ulang mode dan himpunan pilihan. Tes sebelum perbaikan menunjukkan pilihan hilang setelah rebuild. State picker kini memiliki satu inisialisasi per modal. Terapkan membentuk hasil bertipe dengan UUID terurut, unik dan immutable. Form menolak hasil dari owner berbeda. Picker hanya menampilkan snapshot dompet owner dan menutup jika owner berubah. Cancel, Back dan dismiss tidak mengubah draf. Jika dompet terakhir dikeluarkan dari pilihan eksplisit, Terapkan dinonaktifkan. Repository tetap memvalidasi eligibility saat save. Rumus, schema, payload outbox, dan kontrak aggregate tetap sama.

Audit terbatas menemukan bahwa filter Aktivitas menggunakan provider sebagai pemilik state. Pemilih tanggal transaksi dan transfer menyimpan draf di luar builder modal dan pemilih dompet, kategori, budget, serta periode mengembalikan pilihan langsung. Jalur tersebut tidak menunjukkan pola inisialisasi ulang yang sama.

## Regresi Windows

Flutter stable 3.50.1, Dart 3.14.0, Windows 11 dan toolchain Android lama dengan JDK 22.0.2, SDK 36 serta cache pub di drive D.

| Pemeriksaan | Hasil |
|---|---|
| `flutter pub get --enforce-lockfile` | Exit 0. Tidak ada perubahan lockfile |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0. 139 file, 0 berbeda |
| `flutter analyze --no-pub` | Exit 0, 0 issue |
| Regresi terfokus | Exit 0, 30 tes lulus |
| `flutter test --no-pub` seluruh suite | Exit 0, 230 lulus. Seluruh 225 baseline dipertahankan dan 5 tes ditambahkan |
| E2E SQLite file-backed M4 | Tiga run serial exit 0. Masing-masing lulus dan tidak menyisakan direktori sementara baru |

Tes input bertahap memeriksa fokus, IME, selection/composing dan identitas hasil provider. Ada juga pengujian paste, clear, filter gabungan, ledger berubah reaktif, pindah tab, dan logout. Empat tes feedback menguji 360/390 dp, 200%, tema terang/gelap, keyboard, pergantian pesan, CTA, Back, dan Tutup. Tes wallet melakukan tap aktual pada Tambah dompet selama feedback tersedia dan memeriksa kedua label semantik. Suite penuh juga melanjutkan aksi setelah save kategori, transaksi dan transfer dengan feedback aktif. Tes Safe-to-Spend memaksa perubahan theme, skala teks dan inset, memeriksa form setelah Apply, menguji kosong/multi/Cancel, dan mencocokkan UUID membership SQLite setelah Simpan. Tes existing rollback, duplicate command, archived wallet, timer Jakarta dan file-backed E2E ikut lulus.

Suite penuh masih mencatat peringatan Drift pada `negative_balance_consent_test.dart` ketika fixture membuat objek `AppDatabase.inMemory` kedua. Stack menunjuk pada harness in-memory dengan executor terpisah. Pengujian isolasi owner dan lifecycle tetap lulus. Konfigurasi warning global tidak diubah.

## APK debug

Build pertama untuk reproduksi runtime menghasilkan SHA-256 `55178a798cf14e40e23bd188783d57cd9058ffa1a7f0835b60e80ed18a797974`. Setelah boundary semantik ditambahkan, regresi Windows dan cleanup E2E diulang. Build final `flutter build apk --debug --no-pub` exit 0. Durasi dinding 21,683 detik, termasuk 17,6 detik Gradle. APK final di `mobile/build/app/outputs/flutter-apk/app-debug.apk`, 200.711.065 byte, SHA-256 `4c8db3fec28cb46d29d1d810eb08b1d0d1ea8ca78acf462eb9a53c0c30cc87b0`.

## Regresi Android

APK dipasang dengan `adb install --user 0 -r` pada `CashFlow_M4_QA_API_30`, Android 11/API 30, serial `emulator-5586`. Data aplikasi lama dipertahankan. Database awal memuat BCA Rp6.897.500 dan DANA Rp700.000, satu dompet uji Rp0 yang sudah diarsipkan, dua transaksi, satu transfer berbiaya Rp2.500 dan 26 pending. Konfigurasi awal semua dompet, kewajiban Rp4.647.500, cadangan Rp1.000.000 dan tanggal pemasukan 18 Desember 2026. Budget Desember terdiri dari Rp600.000 Makanan dan Rp100.000 Biaya transfer. Anggaran uji November Rp600.000 juga masih tersimpan.

### Pencarian

Lima run `Gaji` melalui input Android lulus pada pengujian pertama dan lima run lagi lulus pada APK final. Setiap karakter dari G sampai Gaji dan setiap Backspace diuji dengan dua indikator, `focused=true` pada field dan `mIsInputViewShown=true`. Pencarian Makanan, BCA, DANA dan teks tanpa hasil lulus, termasuk Hapus pencarian. Kombinasi Hari ini, BCA, jenis Pemasukan dan kueri Gaji menghasilkan satu transaksi. Kombinasi tetap aktif setelah pindah tab. Hapus filter memulihkan riwayat. Pencarian tidak menambah pending outbox pada kedua pengujian.

### Pemilih Safe-to-Spend

Sebelas kali Terapkan lulus pada pengujian pertama dan sebelas kali lagi pada APK final. DANA, BCA, dua dompet, dan Semua dompet diverifikasi tepat setelah kembali ke form. Empat percobaan memicu perubahan `wm size` 390×844 → 390×820 → 390×844 dan memeriksa ulang checkbox sebelum Terapkan. Android Back mempertahankan draf DANA yang sudah diterapkan. Membuka kembali picker menunjukkan DANA tercentang dan BCA kosong.

Satu save DANA-only menambah pending 26 → 27. Snapshot SQLite read-only menunjukkan `selection_mode=selected` dan satu membership yang bergabung ke DANA dengan FK valid. Saldo DANA Rp700.000, dana tersedia −Rp4.947.500, sisa 10 hari, dan batas Rp0. Beranda dan detail memperlihatkan hasil yang sama sesudah force-stop dan relaunch. Ledger saat itu tetap tiga aktivitas dengan pengeluaran Rp402.500. Pemasangan APK final tetap membaca membership DANA yang sama. Pengulangan picker pada APK final memakai draf dan tidak menambah operasi.

### Feedback dan pengujian lanjutan

Pada APK pertama, Tunai M4S Rp0 tersimpan dan CTA terlihat, tetapi node pesan dan Tutup hilang dari tree Android. Reproduksi semantik memandu penambahan boundary pada route content. Setelah APK final dipasang, menyimpan Tunai M4S Dua Rp0 menampilkan pesan beserta Tutup di tree. Menekan Tambah dompet segera membuka form berikutnya ketika pesan masih terlihat. Kembali membatalkan form kosong dan Tutup menghapus pesan. Outbox 27 → 29 berasal dari dua save dompet yang sukses, masing-masing satu. Form berikutnya tidak menulis record.

Pemilihan Tunai M4S Dua menghasilkan batas Rp0 dengan dana tersedia negatif. Setelah dompet tersebut diarsipkan, detail menampilkan “Semua dompet terpilih telah diarsipkan” dan menyatakan konfigurasi historis tetap tersimpan. Memulihkan Semua dompet menghasilkan Rp1.950.000 tersedia dan Rp195.000 per hari dengan feedback masih terlihat. Tunai M4S yang dibuat dalam percobaan awal juga diarsipkan agar kembali tersisa dua dompet aktif. Empat mutasi konfigurasi dan arsip menaikkan pending dari 29 menjadi 33.

Dalam detail anggaran Biaya transfer, limit sementara Rp110.000 disimpan. Pesan tetap terlihat ketika tombol Edit anggaran menerima tap berikutnya untuk mengembalikan limit ke Rp100.000. Pengeluaran fee tetap Rp2.500.

### Rekonsiliasi akhir, persistence dan lifecycle

| Metrik | Hasil akhir dari UI dan salinan SQLite |
|---|---:|
| BCA / DANA | Rp6.897.500 / Rp700.000 |
| Total saldo | Rp7.597.500 |
| Pemasukan / pengeluaran Desember | Rp6.500.000 / Rp402.500 |
| Batas / terpakai / sisa anggaran Desember | Rp700.000 / Rp402.500 / Rp297.500 |
| Safe-to-Spend semua dompet | Rp1.950.000 tersedia dan Rp195.000 per hari |
| Aktivitas kanonis | 5, terdiri dari dua transaksi dan tiga transfer |
| Pending outbox | 37 |

Dua transfer QA Rp1.000 tanpa biaya, BCA → DANA lalu DANA → BCA, digunakan untuk menguji save feedback dan Back. Tombol Kembali tetap menerima tap saat pesan tampil, dan Tutup menghapus pesan. Saldo kedua dompet kembali ke nilai awal. Kedua transfer menjelaskan 3 → 5 aktivitas kanonis. Fee agregat tetap Rp2.500 dan pengeluaran Desember tidak berubah.

Pending 26 → 37 terdiri dari tiga save konfigurasi, dua dompet Rp0 yang dibuat, dua pengarsipan dompet uji, dua edit budget (ubah dan pulihkan limit) dan dua transfer. Pemilihan draf yang dibatalkan, form lanjutan yang dibatalkan setelah save dompet, dan pencarian tidak menambah pending. Dua dompet awal tetap aktif.

Inspeksi setelah force-stop memeriksa `user_version=1`, `integrity_check=ok`, `foreign_key_check` kosong dan membership kosong pada mode semua dompet. Relaunch mempertahankan saldo, anggaran, batas harian dan pending. App Background → Resume memulihkan layar dengan ledger dan allowance yang sama. Bukti native Jakarta midnight dari [quality gate awal](M4_ANDROID_VERIFICATION.md#tanggal-jakarta-dan-lifecycle) dipertahankan. Suite final kembali menjalankan vektor deterministik Jakarta midnight dan App Resume.


## Keputusan, batas verifikasi dan Git

**M4S.1–M4S.4 selesai. Post-M4 Android Quality Gate lulus.** Pencarian, feedback, dan pemilihan dompet terverifikasi pada APK final. Pemeriksaan Android dari 14.10.39 sampai 14.27.38 WIB mencatat 0 entri crash dan 0 error SQLite atau runtime Flutter pada alur yang diuji. Sepuluh diagnostik EGL `Success (12288)` dari emulator GPU host muncul saat startup tanpa menghentikan aplikasi atau keyboard.

TalkBack pada perangkat fisik dan predictive Back pada API yang lebih baru tetap deferred. Android Back biasa, aksi Tutup, IME, dan perubahan ukuran diuji pada API 30. M5 belum dimulai dan siap dikerjakan sebagai milestone terpisah.

Bukti terdiri dari 50 PNG historis yang SHA-256-nya identik dan 16 PNG baru. Schema v1, kode Drift hasil generasi, dependency lockfile dan frozen FigCraft tetap identik. SHA-256 FigCraft `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`. Pada akhir verifikasi, patch stabilisasi dan bukti QA masih berada di working tree.

## Inventaris perubahan

- Host feedback dan integrasi app di `mobile/lib/shared/widgets/feedback.dart` dan `mobile/lib/app/cashflow_app.dart`. Pemanggil feedback diperbarui pada formulir/detail dompet, kategori, transaksi, transfer, anggaran, Safe-to-Spend, serta pemilih tampilan.
- Pencarian dan input di `mobile/lib/features/activity/application/activity_controllers.dart`, `mobile/lib/features/activity/presentation/activity_screen.dart`, dan `mobile/lib/shared/widgets/inputs.dart`.
- Pemilih dan guard form di `mobile/lib/features/safe_to_spend/presentation/safe_to_spend_pickers.dart` dan `mobile/lib/features/safe_to_spend/presentation/safe_to_spend_form_screen.dart`.
- Regresi di `mobile/test/features/activity/activity_live_test.dart`, `mobile/test/features/dashboard/m4a_safety_a11y_test.dart`, `mobile/test/features/wallets/wallet_management_test.dart`, `mobile/test/features/safe_to_spend/safe_to_spend_management_test.dart`, dan file baru `mobile/test/features/m4_feedback_test.dart`.
- Dokumen ini, `README.md`, `M4_ANDROID_VERIFICATION.md`, `TASKS.md`, `TESTING.md`, serta [manifest bukti dan PNG baru](../design/implementation/m4-runtime/README.md).
