# Bukti runtime M5C Android

Tangkapan native berasal dari APK staging `8503720` pada AVD `CashFlow_M4_QA_API_30` (Android 11, API 30, user 0). Potongan dipilih untuk memperlihatkan layar dan fixture pengujian tanpa alamat email, kredensial, OTP, atau ID akun. [Laporan Android dan hosted](../../../docs/M5C_ANDROID_HOSTED_VERIFICATION.md) · [11 capture widget headless dari Linux](../m5c/README.md)

| Bukti | Observasi |
| --- | --- |
| [Welcome onboarding](m5c-onboarding-welcome.png) | Allowlist dan pemeriksaan footprint mengizinkan onboarding. Layar menyatakan penyimpanan lokal dan cloud sync belum aktif. |
| [Validasi profil](m5c-onboarding-profile-empty.png) | Input nama yang kosong ditolak. Mata uang IDR tetap ditampilkan. |
| [Validasi dompet](m5c-onboarding-wallet-empty.png) | Nama dompet wajib. Tipe Tunai, Rekening bank, dan E-wallet terlihat. |
| [Completion](m5c-onboarding-complete.png) | Tunai QA dan saldo awal Rp500.000 tampil setelah commit SQLite. |
| [Beranda owner](m5c-beranda-after-onboarding.png) | Sapaan profil dan dompet aktual, dengan pemasukan dan pengeluaran masih Rp0. |
| [Daftar dompet fixture](m5c-wallet-fixtures.png) | Tunai QA dan Bank QA menampilkan saldo awal gabungan Rp1.500.000. |
| [Beranda setelah rekonsiliasi](m5c-reconciled-dashboard.png) | Total Rp3.347.500, pemasukan Rp2.000.000, dan pengeluaran Rp152.500. Lima item navigasi terlihat. |
| [Aktivitas fixture](m5c-reconciled-activity.png) | Dua transaksi dan satu transfer. Biaya transfer Rp2.500 terlihat pada baris transfer. |
| [Anggaran Makan QA](m5c-reconciled-budget.png) | Terpakai Rp150.000 dari Rp300.000. Biaya transfer ditampilkan di luar anggaran tersebut. |
| [Aman dibelanjakan](m5c-reconciled-safe-to-spend.png) | Batas Rp300.000 per hari, dana tersedia Rp3.000.000, dan seluruh dompet aktif dipilih. |
| [Validasi Edit profil](m5c-profile-edit-empty.png) | Nama kosong ditolak. Potongan berhenti sebelum baris email. |
| [Konfirmasi draft profil](m5c-profile-draft-dialog.png) | Back menawarkan melanjutkan pengisian atau membuang draft. |
| [Draft profil dipertahankan](m5c-profile-draft-preserved.png) | Nama fixture yang baru tetap terlihat setelah memilih **Lanjut mengisi**. |
| [Feedback penyimpanan profil](m5c-profile-saved-banner.png) | Aplikasi mengonfirmasi profil tersimpan di perangkat. |
| [Beranda setelah cold start offline](m5c-offline-cold-beranda.png) | Pengeluaran Rp25.000 bertahan. Total Rp3.322.500 dan Safe-to-Spend Rp297.500 per hari. |
| [Anggaran setelah cold start offline](m5c-offline-budget.png) | Terpakai Rp175.000 dan sisa Rp125.000, sesuai pengeluaran offline. |
| [Beranda dark mode](m5c-dark-beranda.png) | Rekonsiliasi tetap sama dalam dark mode. |
| [Quick Add dark mode](m5c-dark-quick-add.png) | Tombol tengah membuka modal Pengeluaran, Pemasukan, dan Transfer. |
| [Keamanan akun](m5c-account-security-screen.png) | Metode login email dan kata sandi dengan aksi **Ubah**. |
| [Ubah kata sandi sebelum input](m5c-change-password-empty.png) | Ketiga field masih kosong. |
| [Validasi Ubah kata sandi](m5c-change-password-empty-validation.png) | Submit kosong menunjukkan pesan pada masing-masing field. |

### Bukti hosted dan pengujian ulang

| Bukti | Observasi |
| --- | --- |
| [Banner sukses pada uji awal](m5c-hosted-initial-result.png) | Banner potongan aman yang ditemukan saat verifikasi dilanjutkan. Pengguna mengonfirmasi kata sandi saat ini sengaja salah. |
| [Konfirmasi logout dengan operasi pending](m5c-hosted-online-logout-confirmation.png) | Dialog menunjukkan 13 perubahan tersimpan sebelum logout untuk memverifikasi kredensial. |
| [Perubahan sandi sah setelah koreksi setting](m5c-hosted-policy-on-password-change.png) | Banner sukses setelah perubahan yang sah, dengan potongan layar di luar field kredensial. |
| [Recovery berhasil](m5c-hosted-recovery-success-heading.png) | Layar Kata sandi diperbarui setelah reset melalui OTP email dengan current-password policy aktif. |
| [Aksi setelah recovery](m5c-hosted-recovery-success-actions.png) | Tombol Kembali ke masuk setelah sesi recovery diterminasi. |

Hasil uji hosted yang melibatkan input sandi dicatat dari konfirmasi pengguna di laporan. Seluruh 21 tangkapan awal dipertahankan. [Temuan keamanan hosted](../../../docs/M5C_ANDROID_HOSTED_VERIFICATION.md#blocker-keamanan-hosted)

Gate development M5C selesai setelah login menggunakan sandi hasil recovery serta background/resume dan cold start akhir. Manifest tetap berisi 26 PNG. Automatic approval review menolak penyalinan dashboard akhir tambahan karena risiko nama dan saldo. Hasil akhir dicatat dalam [laporan verifikasi](../../../docs/M5C_ANDROID_HOSTED_VERIFICATION.md#sesi-akhir-setelah-recovery).
