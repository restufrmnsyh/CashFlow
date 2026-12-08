# Bukti Android Post-M4

Capture `adb exec-out screencap -p` dari build debug `27b8d1a3455783974a4eb87fa20da79ddf154060`, pada 8 Desember 2026. Berkas berdimensi 390 × 844 kecuali jika dicatat berbeda. Bukti kompatibilitas berasal dari `CashFlow_M0_API_30` user 11, sementara skenario baru berasal dari `CashFlow_M4_QA_API_30` user 0. Isi finansial menggunakan data QA lokal. Kartu profil Akun berada di luar layar pada capture outbox. Screenshot tidak memuat kredensial atau informasi pribadi.

## Manifest

| Capture | Pemeriksaan |
|---|---|
| [compatibility-home.png](compatibility-home.png) | Beranda memakai database M3 di profil QA user 11. |
| [compatibility-activity.png](compatibility-activity.png) | Riwayat lama dengan dua transaksi dan satu transfer berbiaya. |
| [empty-home.png](empty-home.png) | Beranda setelah instalasi pada AVD QA kosong. |
| [empty-sts.png](empty-sts.png) | Safe-to-Spend belum diatur. |
| [wallet-snackbar.png](wallet-snackbar.png) | Snackbar berhasil menyimpan BCA tetapi menutupi CTA Tambah dompet. |
| [pemasukan-detail.png](pemasukan-detail.png) | Gaji Rp6.500.000 masuk ke BCA. |
| [pengeluaran-detail.png](pengeluaran-detail.png) | Makanan Rp350.000 dari BCA. |
| [transfer-form-fee.png](transfer-form-fee.png) | Nominal, dompet asal dan tujuan, serta biaya transfer sebelum simpan. |
| [transfer-review-fee.png](transfer-review-fee.png) | Konfirmasi pokok Rp200.000 dan biaya Rp2.500. |
| [transfer-detail.png](transfer-detail.png) | Detail peristiwa transfer kanonis setelah simpan. |
| [live-home.png](live-home.png) | Saldo dan ringkasan dari data yang dibuat lewat UI. |
| [activity-history.png](activity-history.png) | Tiga aktivitas bertanggal 8 Desember 2026. |
| [wallets-8.png](wallets-8.png) | Saldo BCA dan DANA sebelum anggaran dan konfigurasi. |
| [budget-food-overview.png](budget-food-overview.png) | Anggaran pertama dengan fee Rp2.500 belum dianggarkan. |
| [budget-manage.png](budget-manage.png) | Dua anggaran dan opsi pengelolaan. |
| [budget-overview.png](budget-overview.png) | Ringkasan dua anggaran, Rp352.500 terpakai, dan Rp347.500 sisa. |
| [budget-food-detail.png](budget-food-detail.png) | Makanan Rp350.000 terpakai dari Rp600.000. |
| [budget-fee-detail.png](budget-fee-detail.png) | Satu fee Rp2.500 membuka detail transfer. |
| [sts-configuration.png](sts-configuration.png) | Form semua dompet dengan kewajiban, dana darurat, dan tanggal 18 Desember. |
| [sts-detail.png](sts-detail.png) | Dana tersedia Rp2.000.000 dan Rp200.000 per hari. |
| [home-sts.png](home-sts.png) | Safe-to-Spend Rp200.000 pada Beranda. |
| [edited-expense.png](edited-expense.png) | Makanan setelah diubah menjadi Rp400.000. |
| [activity-edited.png](activity-edited.png) | Aktivitas setelah edit, jumlah peristiwa tetap tiga. |
| [reconciled-home.png](reconciled-home.png) | Saldo, pengeluaran, dan batas harian bereaksi setelah edit. |
| [reconciled-sts.png](reconciled-sts.png) | Dana tersedia Rp1.950.000 dan batas harian Rp195.000. |
| [reconciled-budget.png](reconciled-budget.png) | Sisa anggaran Rp297.500 setelah edit. |
| [wallets-12.png](wallets-12.png) | Saldo dua dompet setelah edit. |
| [persisted-home.png](persisted-home.png) | Beranda setelah force-stop dan peluncuran ulang. |
| [dark-home.png](dark-home.png) | Beranda tema gelap dengan saldo hasil edit. |
| [hidden-balance.png](hidden-balance.png) | Masking saldo, ringkasan bulanan, dan Safe-to-Spend. |
| [activity-filters.png](activity-filters.png) | Pilihan jenis transaksi dan kategori pada filter Aktivitas. |
| [activity-filtered-empty.png](activity-filtered-empty.png) | Keadaan tanpa hasil pada filter November 2026. |
| [search-before-typing.png](search-before-typing.png) | Kolom pencarian fokus dan keyboard aktif sebelum input. |
| [search-focus-lost.png](search-focus-lost.png) | Setelah memasukkan G, fokus hilang dan keyboard menutup. |
| [native-midnight.png](native-midnight.png) | Batas berubah ke Rp216.666 ketika melewati 00.00 WIB di emulator terisolasi. |
| [negative-consent.png](negative-consent.png) | Proyeksi saldo negatif sebelum persetujuan. Pengujian memilih kembali mengedit. |
| [outbox.png](outbox.png) | Indikator 12 operasi tertunda pada Akun setelah bagian profil digulir keluar. Ukuran 390 × 610. |
| [sts-deficit.png](sts-deficit.png) | Kewajiban uji melebihi saldo semua dompet dan batas harian menjadi Rp0. |
| [sts-expired.png](sts-expired.png) | Tanggal pemasukan terlewati, dengan defisit masih terlihat. |
| [sts-floor.png](sts-floor.png) | Pembagian rupiah bulat memperlihatkan sisa Rp8. |
| [budget-warning.png](budget-warning.png) | Makanan menggunakan 80% dari batas, status Mendekati batas. |
| [budget-reached.png](budget-reached.png) | Makanan mencapai tepat 100% dari batas. |
| [budget-exceeded.png](budget-exceeded.png) | Belanja melebihi batas yang dipilih. |
| [budget-restored.png](budget-restored.png) | Batas Makanan dikembalikan ke Rp600.000. |
| [expense-keyboard.png](expense-keyboard.png) | Field nominal pengeluaran fokus dengan keyboard Android terbuka. |
| [wallet-choice-dana.png](wallet-choice-dana.png) | Percobaan ulang yang berhasil mempertahankan DANA pada form setelah Terapkan. |
| [wallet-choice-reset.png](wallet-choice-reset.png) | Form kembali ke Semua dompet setelah Terapkan, meski DANA tercentang sebelumnya. |
| [wallet-carousel.png](wallet-carousel.png) | Dompet uji Tunai QA terlihat setelah carousel digeser. |
| [budget-archived-category.png](budget-archived-category.png) | Anggaran Desember mempertahankan pengeluaran historis dari kategori terarsip. |
| [wallet-choice-reset-in-sheet.png](wallet-choice-reset-in-sheet.png) | Sheet kembali ke Semua dompet setelah tree Android sempat melaporkan DANA tercentang. |

## Perbandingan dengan ekspor beku

- [Beranda beku](../../exports/main/light/251-beranda.png) dan [Beranda native](persisted-home.png) memakai hierarki kartu saldo, dompet, batas harian, dan aktivitas. Perangkat memperlihatkan status bar Android, ringkasan periode yang dapat dibuka, perhitungan aktual, dan dua dompet QA.
- [Aktivitas beku](../../exports/main/light/313-aktivitas.png) dan [riwayat native](activity-history.png) menampilkan pencarian, tiga chip, dan grup tanggal. Native menampilkan satu event transfer dengan biaya, plus hasil kosong dan filter gabungan.
- [Anggaran beku](../../exports/main/light/282-anggaran.png) dan [overview native](budget-overview.png) memakai kartu sisa dan progres kategori. [Capture anggaran pertama](budget-food-overview.png) menampilkan fee yang belum dianggarkan.
- [Safe-to-Spend beku](../../exports/safe-to-spend/light/2221-aman-dibelanjakan.png) dan [detail native](sts-detail.png) memakai kartu batas harian dan rincian perhitungan. Native menambah jumlah dompet yang diperhitungkan dan rincian pembulatan jika relevan.

Perbandingan ini meninjau hierarki, status, keterbacaan dan alur. Nilai ledger, status bar, ruang vertikal dan jumlah baris berbeda sesuai data dan perangkat. Temuan fokus pencarian dan snackbar tercatat di [laporan QA](../../../docs/M4_ANDROID_VERIFICATION.md).

## Bukti M4 Stabilization

16 capture Android baru mempertahankan 50 capture historis di atas. Diuji pada AVD QA API 30 tanpa mereset storage. Semua PNG baru 390 × 844. SHA-256 APK final dan hasil regresi lengkap tercatat di [M4 Stabilization](../../../docs/M4_STABILIZATION.md).

| Capture | Pemeriksaan |
|---|---|
| [m4s-search-gaji-keyboard.png](m4s-search-gaji-keyboard.png) | Pencarian Gaji dengan fokus dan keyboard Android tetap aktif. |
| [m4s-search-empty.png](m4s-search-empty.png) | Hasil pencarian kosong dengan kolom dan keyboard tetap tersedia. |
| [m4s-sts-multi-wallet.png](m4s-sts-multi-wallet.png) | Form mempertahankan pilihan BCA dan DANA setelah Terapkan. |
| [m4s-sts-dana-picker.png](m4s-sts-dana-picker.png) | Hanya DANA dicentang ketika picker dibuka kembali. |
| [m4s-sts-dana-form.png](m4s-sts-dana-form.png) | Form menampilkan DANA setelah Terapkan. |
| [m4s-sts-dana-deficit.png](m4s-sts-dana-deficit.png) | DANA Rp700.000, dana tersedia −Rp4.947.500 dan batas Rp0. Diambil pada build sebelum perbaikan boundary semantik. APK final mengulang hasilnya pada capture persistence DANA. |
| [m4s-sts-dana-persisted-home.png](m4s-sts-dana-persisted-home.png) | Beranda masih menunjukkan defisit DANA sesudah force-stop dan relaunch. |
| [m4s-sts-dana-persisted.png](m4s-sts-dana-persisted.png) | Detail mempertahankan membership DANA setelah restart. |
| [m4s-wallet-feedback-cta.png](m4s-wallet-feedback-cta.png) | Pesan save dan CTA Tambah dompet terlihat bersamaan. |
| [m4s-wallet-feedback-next-form.png](m4s-wallet-feedback-next-form.png) | Tap segera membuka form berikutnya ketika feedback masih terlihat. |
| [m4s-sts-archived-warning.png](m4s-sts-archived-warning.png) | Status belum diatur dan peringatan dompet terpilih terarsip. |
| [m4s-sts-feedback.png](m4s-sts-feedback.png) | Feedback save konfigurasi dan hasil semua dompet Rp195.000. |
| [m4s-budget-feedback.png](m4s-budget-feedback.png) | Feedback edit anggaran dan tindakan berikutnya dapat diakses. |
| [m4s-transfer-feedback.png](m4s-transfer-feedback.png) | Transfer uji BCA ke DANA selesai dengan pesan lokal dan tombol Back. |
| [m4s-transfer-return-feedback.png](m4s-transfer-return-feedback.png) | Transfer balik DANA ke BCA mengembalikan saldo kedua dompet. |
| [m4s-persistence.png](m4s-persistence.png) | Saldo, pemasukan, pengeluaran dan Safe-to-Spend setelah relaunch. |
