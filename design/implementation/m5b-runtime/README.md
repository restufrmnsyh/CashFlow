# Bukti runtime Android Post-M5B

Status saat gate awal 11 Desember 2026 · **Belum ada capture APK M5B.** AVD QA API 30 berhasil boot, tetapi paket permanen belum terpasang. Publishable key staging lokal belum tersedia dan audit kontrak keamanan masih gagal. [Laporan quality gate](../../../docs/M5B_ANDROID_VERIFICATION.md)

| Cakupan runtime | Acuan desain beku | Status |
| --- | --- | --- |
| Splash, sesi tersimpan, Welcome | [Splash](../../exports/authentication/light/1252-splash.png) · [Sesi tersimpan](../../exports/authentication/light/4626-splash-sesi-tersimpan.png) · [Welcome](../../exports/authentication/light/1254-selamat-datang.png) | Capture dan perbandingan Android tertunda |
| Login, Register, Verifikasi Email | [Login](../../exports/authentication/light/1262-masuk.png) · [Register](../../exports/authentication/light/1270-daftar.png) · [Verifikasi](../../exports/authentication/light/1278-verifikasi-email.png) | Capture dan perbandingan Android tertunda |
| Handoff, Logout | Handoff terbatas M5B dan dialog logout #2392 | Capture Android tertunda |
| Lupa Password, OTP pemulihan, reset dan sukses | [Lupa](../../exports/authentication/light/1286-lupa-kata-sandi.png) · [Kode terkirim](../../exports/authentication/light/1358-kode-pemulihan-terkirim.png) · [Reset](../../exports/authentication/light/1294-atur-ulang-kata-sandi.png) · [Sukses](../../exports/authentication/light/1366-kata-sandi-diperbarui.png) | Capture dan perbandingan Android tertunda |
| Tema gelap | [Ekspor auth dark](../../exports/authentication/dark/) | Tes widget lulus. Perbandingan Android tertunda |
| Email SMTP | Pengirim, template dan enam digit OTP | Pengiriman hosted belum diuji |

Tautan mengarah ke ekspor FigCraft untuk pembanding. Saat capture aktual tersedia, simpan bukti dengan alamat email, password, OTP dan token disamarkan.

## Bukti M5B Stabilization

Ketujuh capture aktual berukuran 390 × 844 dari `CashFlow_M4_QA_API_30`. Jalur staging final berjalan pada Android user 0. Varian konfigurasi memakai user QA 10 dan data baru.

| Bukti native | Perbandingan dan hasil |
| --- | --- |
| [Welcome](m5bs-staging-welcome.png) | Hierarki logo, kartu contoh, judul dan dua CTA sesuai urutan [FigCraft Welcome](../../exports/authentication/light/1254-selamat-datang.png). Judul membungkus menjadi dua baris pada perangkat. |
| [Login](m5bs-staging-login.png) | Label, visibility password, tautan Lupa kata sandi dan CTA utama mengikuti [FigCraft Login](../../exports/authentication/light/1262-masuk.png). Google Sign-In belum tersedia. |
| [Register](m5bs-staging-register.png) | Field kosong dengan batas delapan karakter dan CTA yang sama dengan [FigCraft Register](../../exports/authentication/light/1270-daftar.png). Proses dihentikan sebelum submit. |
| [Lupa kata sandi](m5bs-staging-forgot.png) | Petunjuk, email akun dan CTA urut seperti [FigCraft Forgot](../../exports/authentication/light/1286-lupa-kata-sandi.png). Spasi vertikal berbeda karena layout native. |
| [Staging dengan konfigurasi salah](m5bs-invalid-staging.png) | Pesan proyek staging invalid. Area finansial tidak tampil. |
| [Staging tanpa konfigurasi](m5bs-missing-staging.png) | Pesan layanan autentikasi belum dikonfigurasi. Area finansial tidak tampil. |
| [Preview local opt-in](m5bs-explicit-local-preview.png) | Beranda pada user QA kosong dengan saldo Rp0. Capture ini hanya membuktikan izin preview eksplisit. |

Tidak ada email pribadi, password, OTP, token atau ID akun pada gambar. `nama@contoh.id` merupakan placeholder bawaan UI. Authenticated handoff, SMTP, restore dan recovery hosted akan memerlukan bukti terpisah.

## Hosted QA setelah stabilisasi

Tujuh screenshot di atas tetap menjadi bukti visual. Hasil QA signup, OTP, handoff, penyimpanan sesi, logout lokal dan recovery dicatat sebagai konfirmasi pengguna serta indikator read-only. Capture yang memperlihatkan identitas akun atau kredensial tidak disalin ke direktori bukti. [Laporan hosted](../../../docs/M5B_ANDROID_VERIFICATION.md#hosted-qa-dengan-akun-terverifikasi)

## Targeted Android reverification

APK staging dari `673f176` diuji pada `CashFlow_M4_QA_API_30`, Android user 0. Bukti diambil dari area layar yang hanya memuat judul, tombol atau pesan status. Area identitas akun dan field kredensial berada di luar potongan. [Laporan dan metode pengukuran](../../../docs/M5B_FINAL_ANDROID_VERIFICATION.md)

| Tangkapan | Hasil |
| --- | --- |
| [Handoff setelah cold start online](m5b-final-online-restore.png) | Sesi yang sudah ada pulih setelah update APK. |
| [Konfirmasi Keluar](m5b-final-offline-confirmation.png) | Dialog masih aktif setelah Android kehilangan default network. |
| [Welcome setelah logout offline](m5b-final-offline-signed-out.png) | Frame tanpa sesi pertama, terlihat dalam 2,429 detik dari pengiriman tap. |
| [Banner revokasi belum terkonfirmasi](m5b-final-offline-revocation-warning.png) | Pesan pada layar Masuk yang dibuka saat Android masih offline. |
| [Welcome setelah cold start offline](m5b-final-offline-cold-start.png) | Force-stop dan relaunch tetap membuka Welcome. |
| [Masuk setelah koneksi pulih](m5b-final-online-login-ready.png) | Layar siap untuk login ulang langsung oleh pengguna QA. |
| [Handoff setelah login ulang](m5b-final-online-reauthenticated.png) | Akun QA berhasil masuk kembali setelah koneksi dipulihkan. |
| [Sampel awal cold start online](m5b-final-online-cold-start-splash.png) | Bagian atas splash indigo masih terlihat setelah timeout tunggu ADB pada percobaan pertama. |
| [Handoff setelah pengulangan cold start online](m5b-final-online-cold-start-restored.png) | Sesi baru pulih setelah force-stop. Handoff teramati dalam batas atas 11,196 detik pada pengulangan. |
