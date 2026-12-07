# Post-M3 Android runtime evidence

7 Desember 2026. Commit `c82c2e0663c1866bd14abcd69f88a51536f09595`; API 30, profil QA user 10. Capture ADB asli, tanpa editing. **Bukti parsial; bukan sign-off perjalanan finansial.**

| File | Observasi |
|---|---|
| [01-wallet-list.png](01-wallet-list.png) | Database QA kosong: Rp0, 0 dompet; 480×800, 240 dpi |
| [02-current.png](02-current.png) | Form dompet, validasi nama kosong dan keyboard; 390×844, 160 dpi |
| [03-observed-state.png](03-observed-state.png) | State QA Budget/Rp1.000.000 dan snackbar lokal; bukan baseline BCA yang diminta |
| [04-account-after-restart.png](04-account-after-restart.png) | Capture transien sebelum stream akun selesai; tidak digunakan sebagai bukti pending final |
| [05-wallet-after-restart.png](05-wallet-after-restart.png) | Record Budget/Rp1.000.000 bertahan setelah force-stop/relaunch |
| [06-account-settled.png](06-account-settled.png) | Setelah stream settle: 1 dompet, 1 tertunda |

Detail batas bukti, temuan, usulan perbaikan dan pemeriksaan yang belum selesai: [M3_ANDROID_VERIFICATION.md](../../../docs/M3_ANDROID_VERIFICATION.md). Tidak ada klaim bahwa skenario Rp7.647.500 dan 8 outbox sudah lulus pada perangkat.

## Bukti M3 Stabilization

Capture `m3s-*` berasal dari APK stabilisasi API 30 pada viewport 390×844. Akun, wallet, kategori dan nominal di bawah berasal dari fixture identitas debug atau input QA dalam profil terisolasi. Hasil run awal pada tabel sebelumnya dipertahankan.

| Bukti | Capture |
|---|---|
| Form dan saldo awal wallet | [BCA](m3s-add-bca.png), [DANA](m3s-add-dana.png), [saldo awal gabungan](m3s-wallets-created.png) |
| Kategori uang keluar | [Form Makanan](m3s-categories.png), [record Makanan terverifikasi](m3s-categories-verified.png) |
| Detail transaksi | [Pemasukan Rp6.500.000](m3s-pemasukan-detail.png), [pengeluaran Rp350.000](m3s-pengeluaran-detail.png) |
| Transfer Rp200.000 dan fee Rp2.500 | [Review](m3s-transfer-review-fee.png), [detail](m3s-transfer-detail.png) |
| Sebelum force-stop | [Wallet List](m3s-wallets-before-restart.png), [BCA](m3s-bca-before-restart.png), [DANA](m3s-dana-before-restart.png), [8 tertunda](m3s-account-before-restart.png) |
| Sesudah buka ulang | [Wallet List](m3s-wallets-after-restart.png), [BCA](m3s-bca-after-restart.png), [DANA](m3s-dana-after-restart.png), [8 tertunda](m3s-account-after-restart.png) |
| UX | [Keyboard](m3s-keyboard.png), [perlindungan draft](m3s-dirty-draft.png), [tema gelap](m3s-wallets-dark.png) |
| Safety di user 12 | [Form tanpa fee](m3s-transfer-form-no-fee.png), [review tanpa fee](m3s-transfer-review-no-fee.png), [detail tanpa fee](m3s-transfer-detail-no-fee.png), [form transfer yang dibatalkan](m3s-transfer-form-negative.png), [review](m3s-transfer-review-negative.png), [konfirmasi saldo negatif](m3s-negative-confirmation.png) |
| Data safety terpisah | [Form BCA](m3s-safety-add-bca.png), [form DANA](m3s-safety-add-dana.png), [detail pengeluaran](m3s-safety-pengeluaran-detail.png), [detail pemasukan](m3s-safety-pemasukan-detail.png), [kategori diarsipkan](m3s-safety-archived-category.png) |
| Persetujuan berhasil di user 12 | [Pengeluaran dengan proyeksi −Rp100.000](m3s-safety-negative-expense.png) |

Perbandingan dengan export wallet, kategori, transaksi dan transfer memperlihatkan struktur informasi dan semantic color yang konsisten. Perbedaannya mencakup system insets Android, posisi tombol, tinggi kartu, tanggal buka pada form wallet dan rincian fee serta penyimpanan lokal di review/detail. Snackbar simpan sempat menutupi CTA bawah saat otomasi. Nilai, tanggal, dan jumlah record berbeda karena data QA. Bukti ini mendokumentasikan runtime pada emulator. [Hasil rekonsiliasi dan pemeriksaan](../../../docs/M3_STABILIZATION.md)
