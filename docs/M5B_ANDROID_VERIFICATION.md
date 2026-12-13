# Post-M5B Authentication Quality Gate

**Hasil gate awal 11 Desember 2026 · Belum lulus.** Regresi Windows baseline lulus. Dua defect konfigurasi terkonfirmasi pada audit terfokus. Publishable key staging belum tersedia secara lokal dan verifikasi APK serta hosted auth masih tertunda. M5C belum dimulai.

Baseline `8919d64fcfb4c0b61ee616eb48d3e2a4175ec7fb` di `main` dan `origin/main`. Working tree bersih saat awal, divergensi 0/0, dan repo sudah berada pada M5B. Tidak diperlukan pull. Dokumen ini menambahkan hasil Windows dan inspeksi Android pada [handoff M5B](M5B_AUTHENTICATION.md).

## Windows dan regresi

Windows 11 26H2, Flutter 3.50.1 stable, Dart 3.14.0, Android Emulator 37.3.10.0, SDK/build-tools 36.0.0, SDK command-line tools 22.0, dan JDK Oracle 22.0.2. Flutter, Android SDK, AVD dan PUB_CACHE memakai instalasi di `D:/Iseng/CashFlow/.tooling/`. JDK memakai instalasi lama di `C:/Program Files/Java/jdk-22`. `flutter doctor -v` exit 0 dengan catatan sebagian lisensi Android belum diterima dan Visual Studio tidak terpasang. Peringatan lisensi belum terbukti memblokir build M5B. Doctor awal mendeteksi Windows, Chrome dan Edge. Pemeriksaan kedua juga mendeteksi Android API 30 setelah emulator selesai boot.

| Pemeriksaan | Hasil aktual |
| --- | --- |
| `flutter --version`, `dart --version`, `flutter devices` | Exit 0 |
| `flutter pub get --enforce-lockfile` | Exit 0. Lockfile identik dengan baseline M5B |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0. Pemeriksaan akhir 162 file, 0 perubahan |
| `flutter analyze --no-pub` | Exit 0, 0 temuan, termasuk file tes audit baru |
| `flutter test --no-pub --reporter expanded` | Exit 0, **250 lulus dan 1 skipped** |
| Auth flow, isolasi sesi, auth a11y, NegativeBalanceConsent, concurrent DB close | Exit 0, **31/31** |
| M4 file-backed E2E | **3/3** pengulangan serial exit 0. Tiap run meninggalkan 0 direktori sementara baru berawalan `cashflow_m4c_e2e_` |
| Audit keamanan Post-M5B, dijalankan terpisah | Exit 1, **5 lulus, 6 gagal** dari 11 assertions berbentuk test case |

Docker tidak ditemukan di PATH atau lokasi instalasi Windows standar. Rerun integrasi GoTrue dan Mailpit ditunda. Hasil Antigravity **1/1** tetap menjadi bukti historis integrasi lokal. **263** pemeriksaan backend lokal M5A dan **281** pemeriksaan hosted M5A juga historis. Pengujian tersebut tidak mengukur pengiriman Gmail SMTP dari APK Android ini. [M5A lokal](M5A_SUPABASE_FOUNDATION.md) · [M5A hosted](M5A_HOSTED_VERIFICATION.md)

Tes responsif mencakup 360/390 dp, skala 1×/2×, light/dark, simulasi inset keyboard dan target 48 dp. Tes auth memeriksa validasi, visibilitas password, paste OTP, cooldown, duplikasi submit, kegagalan autentikasi, guard Back/logout, refresh, server rejection dan kondisi offline dengan adapter uji. Tes file-backed membuktikan bahwa owner A dan B memperoleh file terpisah, handle lama ditutup, state UI dan rute lama diblokir, perubahan tertunda A bertahan, dan data A muncul kembali setelah login ulang sebagai A. Pengujian account switching Android dengan ledger sungguhan menunggu M5C.

## Temuan keamanan

Jalankan audit dari `mobile/` dengan `flutter test --no-pub --reporter expanded test/features/auth/post_m5b_security_qa.dart`. File dijalankan eksplisit agar hasil 250 lulus dan 1 skipped dari suite baseline tetap dapat direproduksi, sementara tes kontrak keamanan yang masih merah terlihat sebagai gate terpisah. Seluruh input audit sintetis dan tidak melakukan request jaringan atau membuka database finansial.

### M5B-QA-CANDIDATE-01 · Defect terkonfirmasi · Tinggi

**Ekspektasi.** Build debug dengan target hosted yang dipilih eksplisit dan konfigurasi invalid atau kosong menampilkan error konfigurasi, mempertahankan owner kosong, dan menutup akses shell. Debug preview hanya berlaku pada jalur pengembangan atau tes yang memang dipilih.

**Aktual.** Empat kasus terfokus memasok hasil resolver dari target `staging` dan `production`, masing-masing dengan URL invalid dan key kosong. Keempatnya menghasilkan preview aktif, owner debug aktif dan gate `previewReady`. Dua kontrol menunjukkan preview tetap mati ketika mode profile dan release disimulasikan. Guard compile-time `kDebugMode` juga terlihat di source.

**Penyebab dan dampak.** `authDebugPreviewActiveProvider` memilih preview untuk semua hasil selain `SupabaseConfigReady`. Resolver membuang konteks target ketika mengembalikan error. Auth controller kemudian memakai identitas debug bawaan dan gate menandai shell siap. Ini mematahkan isolasi build QA hosted dari jalur debug lokal. Tes tidak menunjukkan akses ke akun hosted, data antar-owner, atau bypass build profile/release.

**Rekomendasi.** Pertahankan target yang dipilih saat resolusi gagal, izinkan fixture hanya melalui jalur lokal atau tes yang eksplisit, dan tampilkan konfigurasi error dengan owner tertutup. [Tes QA](../mobile/test/features/auth/post_m5b_security_qa_test.dart) · [Provider dan controller](../mobile/lib/features/auth/application/auth_controllers.dart)

### M5B-QA-CANDIDATE-02 · Defect terkonfirmasi · Tinggi

**Ekspektasi.** Resolver menerima format publishable publik dan menolak key secret, JWT role istimewa, input malformed dan format yang tidak didukung. Production tetap menolak host staging.

**Aktual.** Fixture publishable diterima, awalan secret ditolak, dan production menolak host staging. Fixture JWT role istimewa dengan tanda tangan sintetis yang tidak sah serta string dengan format tak didukung sama-sama menghasilkan `SupabaseConfigReady`.

**Penyebab dan dampak.** Denylist menguji awalan `sb_secret_` dan teks role pada token mentah tanpa memeriksa format atau klaim terenkode. Kunci yang seharusnya ditolak dapat dikemas sebagai konfigurasi client jika salah diberikan saat build. Tes tidak memakai kredensial administratif atau membuktikan akses hosted.

**Rekomendasi.** Gunakan allowlist format publishable sebagai kontrak client. Bila kompatibilitas legacy diperlukan, putuskan secara eksplisit dan terima hanya format legacy yang didukung dengan role publik yang tepat. Jangan gunakan validasi lokal sebagai bukti autentikasi server. [Tes QA](../mobile/test/features/auth/post_m5b_security_qa_test.dart) · [Resolver](../mobile/lib/core/config/supabase_config.dart)

### Recovery metadata dan penghapusan kredensial · Risiko dari inspeksi source

Tes existing lulus untuk recovery terverifikasi dengan metadata utuh, termasuk restart, penguncian rute dan event refresh. Inspeksi menunjukkan bahwa metadata kosong dan JSON rusak sama-sama dapat dibaca sebagai `null`, sementara restore session membentuk snapshot tanpa penanda recovery bawaan. Jalur selesai dan batal menghapus metadata sebelum sign-out, sehingga kegagalan atau interupsi di antara langkah tersebut masih perlu diuji. Adapter juga mengabaikan exception penghapusan session lokal tetapi melaporkan `localCleared: true`. Temuan ini belum direproduksi pada Android. Uji fault injection dan urutan penghentian session diperlukan agar hilangnya guard atau gagalnya penghapusan membuat bootstrap menolak akses dengan aman dan status logout tetap akurat. [Metadata](../mobile/lib/features/auth/data/secure_auth_storage.dart) · [Controller](../mobile/lib/features/auth/application/auth_controllers.dart) · [Adapter](../mobile/lib/features/auth/data/supabase_auth_adapter.dart)

## Android, hosted auth dan SMTP

AVD `CashFlow_M4_QA_API_30` berhasil cold boot sebagai `emulator-5586`, Android 11/API 30, Android user **0**. Boot melampaui jendela polling pertama dan terkonfirmasi pada pemeriksaan kedua dengan `sys.boot_completed=1`. Emulator GPU host menghasilkan diagnostik EGL saat boot. APK M4 yang sudah ada tetap ber-hash `4c8db3fec28cb46d29d1d810eb08b1d0d1ea8ca78acf462eb9a53c0c30cc87b0` dan `aapt dump badging` mengidentifikasinya sebagai `com.example.cashflow`. Paket lama masih terpasang dan tidak ada clear/uninstall. Paket permanen belum terpasang.

| Pemeriksaan APK M5B | Status |
| --- | --- |
| Build exit code, path, ukuran, SHA-256 | Build staging belum dijalankan. APK di output lama adalah M4 |
| Application ID dan namespace | `com.restufrmnsyh.cashflow` terkonfirmasi dari Gradle |
| Launcher, internet, backup | `com.restufrmnsyh.cashflow.MainActivity`, `android.permission.INTERNET`, `android:allowBackup="false"` terkonfirmasi dari source |
| Intent filter | `VIEW/DEFAULT/BROWSABLE` dengan scheme `com.restufrmnsyh.cashflow` dan host `auth-callback` terkonfirmasi dari manifest |
| Startup dan layout native | Splash, Welcome, Login, Register, Forgot Password, theme, IME, app Logcat dan overflow native menunggu APK staging |
| Hosted signup dan SMTP | Belum dijalankan. Tidak ada akun QA dibuat. Penerimaan OTP, pengirim CashFlow, template HTML, salah/benar/reuse OTP dan cooldown belum terverifikasi di staging |
| Login, logout, persistence, resume dan recovery | Skenario otomatis lulus pada adapter uji. Login hosted, force-stop/relaunch, recovery OTP dan password changed notification belum diverifikasi |
| Android Keystore dan SharedPreferences | Konfigurasi source menempatkan session JSON, PKCE verifier dan metadata pada adapter secure storage. Pemeriksaan artefak read-only, verifikasi penghapusan dan bukti restart native menunggu APK staging. SQLite tidak dinyatakan terenkripsi |
| TalkBack dan predictive Back | Deferred. Tes Back widget lulus. TalkBack fisik dan predictive Back terbaru belum diperiksa |

SDK `supabase_flutter 2.18.3` menerima `detectSessionInUriPredicate: callbackValidator.isAllowedCallback` dari `initializeAppClient`. Paket yang terkunci memeriksa predicate sebelum memanggil pertukaran sesi pada stream link mobile. Tes unit existing mencakup scheme/host/path, parameter token implisit dan kode tanpa konteks PKCE. Pengiriman intent Android aktual saat cold start atau recovery belum terverifikasi. Full OAuth exchange menunggu Google Sign-In. Sebelum sign-off perlu memeriksa guard recovery setelah restart. UI saat ini mengirim verifikasi OTP dan perubahan password dalam satu submit, sehingga restart di sela keduanya memerlukan titik henti yang terkontrol. [Adapter dan wiring SDK](../mobile/lib/features/auth/data/supabase_auth_adapter.dart) · [Regresi callback](../mobile/test/features/auth/auth_flows_test.dart)

Konfigurasi klien ditemukan hanya berupa placeholder di `.env.example`. Simpan konfigurasi staging lokal pada `D:/Iseng/CashFlow/.tooling/m5b-staging.defines.json`. Path ini terverifikasi diabaikan Git. Ganti placeholder hanya dengan **publishable key publik** proyek `cashflow-staging`.

```json
{
  "CASHFLOW_ENV": "staging",
  "SUPABASE_URL": "https://ccbskebmstxblwzcgaua.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "REPLACE_WITH_PUBLIC_SB_PUBLISHABLE_KEY"
}
```

Setelah pemeriksaan keamanan lulus dan konfigurasi aktual tersedia, build dapat memakai `--dart-define-from-file=../.tooling/m5b-staging.defines.json` dari `mobile/`. Simpan salinan APK lama sebelum build menimpa output default. Pendaftaran hosted membutuhkan persetujuan pengguna. Pengguna memasukkan email, password dan OTP langsung di aplikasi.

## Bukti, batas perubahan dan M5C

[Bukti dan pemetaan ekspor beku](../design/implementation/m5b-runtime/README.md) mencatat bahwa pada gate awal belum ada screenshot runtime APK M5B atau email SMTP. Frozen FigCraft tetap ber-hash `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`. Source aplikasi, dependency lockfile, schema v1, generated Drift, ekspor desain dan migrasi Supabase tetap identik terhadap baseline audit. Perubahan terbatas pada tes QA terfokus, laporan, manifest, dan pembaruan dokumen milestone. M5C tetap pending sampai blocker keamanan dan gate staging diselesaikan.

## Follow-up M5B Stabilization

Hasil dan langkah reproduksi di atas merekam baseline awal. Seluruh 11 kasus audit masuk ke suite default dan lulus setelah perbaikan. Suite final Windows mencatat 284 lulus dan 1 skipped, 77 regresi terfokus, 0 temuan analisis dan 3/3 pengulangan M4 E2E dengan cleanup.

APK staging final berhasil dibangun, dipasang, dan dijalankan pada API 30. Layar Welcome, Login, Register dan Lupa kata sandi ditinjau, termasuk callback kosong saat cold start dan pengujian varian konfigurasi pada Android user QA terpisah. Registration masih kosong dan berhenti sebelum submit. Hosted auth, SMTP, session restore dan cleanup pada perangkat dengan akun nyata, serta recovery restart native masih tertunda. [Laporan stabilisasi](M5B_STABILIZATION.md) · [Bukti visual](../design/implementation/m5b-runtime/README.md)

## Hosted QA dengan akun terverifikasi

- Pengguna menyelesaikan pendaftaran pada Supabase staging dan menunjukkan email verifikasi diterima di Gmail. Tampilan template beridentitas CashFlow, menyebut masa berlaku 10 menit dan menampilkan kode enam digit. Nama pengirim di header dan hasil percobaan kode salah belum dikonfirmasi. Pengguna melaporkan Kirim ulang menjadi nonaktif selama hitung mundur.
- Pengguna mengonfirmasi OTP diterima oleh aplikasi melalui layar Sesi akun aktif. Handoff menampilkan batas M5C dan tidak memasuki financial shell. Bukti yang berisi data pribadi dan OTP tidak disalin ke workspace.
- Pada Android API 30 user 0, force-stop dan relaunch mengganti proses CashFlow baik saat online maupun ketika Android tidak memiliki default network. Background dan resume mempertahankan proses. Wi-Fi dan data seluler dipulihkan dan default network kembali terverifikasi.
- Pemeriksaan read-only sebelum dan sesudah pengujian menemukan slot sesi, PKCE dan lifecycle pada namespace plugin secure storage. Ketiga file SharedPreferences yang ada termasuk penyimpanan data, key, atau konfigurasi plugin. Tidak ditemukan field JSON sesi plaintext. Pemeriksaan hanya mencatat indikator keberadaan slot.
#### Logout dan login ulang

- Setelah pengujian sesi, pengguna melaporkan kembali ke layar Masuk melalui tahap logout. Android kembali memiliki default network. Pemeriksaan read-only menunjukkan slot sesi, PKCE, dan lifecycle sudah hilang. Android Back memindahkan CashFlow dari foreground. Setelah force-stop dan cold relaunch, ketiga slot tetap kosong. Pembersihan lokal terverifikasi. Revokasi server belum dikonfirmasi secara independen. Pengguna melaporkan satu percobaan dengan password salah ditolak dan password benar membuka Sesi akun aktif. Pemeriksaan read-only setelah login menemukan slot sesi dan lifecycle pada secure storage. Slot PKCE lama tidak muncul kembali.
- Percobaan logout offline tidak mencapai cleanup selama jendela tanpa jaringan. Emulator memulihkan jaringan otomatis. Pada pemeriksaan selanjutnya slot sesi, PKCE dan lifecycle sudah kosong, dan pengguna melaporkan banner revokasi tidak muncul. Hasil ini mengonfirmasi cleanup lokal, tetapi tidak membuktikan logout offline atau revokasi server. Refresh token nyata masih menunggu verifikasi.

#### Pemulihan password

- Pengguna mengonfirmasi email OTP pemulihan diterima. Saat pemulihan pending, Android mengirim callback sintetis ber-path tambahan tanpa kode atau token ke proses CashFlow yang sama. Sebelum dan sesudah callback, secure storage menunjukkan marker recovery dan PKCE tetap ada serta slot sesi tetap kosong.
- Pengguna mengonfirmasi layar Kata sandi diperbarui setelah satu submit. Pemeriksaan read-only sesudah reset menunjukkan slot sesi, PKCE, dan lifecycle sudah kosong. Pengguna melaporkan email notifikasi perubahan password belum diterima saat pemeriksaan inbox. Pengguna mengonfirmasi password lama ditolak dan password baru membuka Sesi akun aktif. Pemeriksaan read-only setelah login kembali menemukan slot sesi dan lifecycle, tanpa slot PKCE lama dan tanpa field sesi plaintext yang terdeteksi. UI memverifikasi OTP dan memperbarui password dalam satu submit. Restart di sela kedua langkah tetap deferred secara native, dengan perlindungan diuji melalui fault injection Windows.

### Status setelah login dengan password baru

Alur hosted utama selesai. Pendaftaran dan verifikasi OTP, pengiriman email signup dan recovery ke Gmail, login dengan password, perubahan password, serta penolakan password lama dan penerimaan password baru terverifikasi dari interaksi pengguna. Mesin uji mengamati slot secure storage tetap tersedia selama siklus proses online dan offline, lalu kosong setelah logout dan reset. Hasil ini memverifikasi penyimpanan dan cleanup lokal. Server revocation dan token refresh terkontrol belum diverifikasi secara independen.

Full M5B sign-off masih terbuka. Nama pengirim di header Gmail dan hasil percobaan OTP signup yang salah belum dikonfirmasi. Email notifikasi perubahan password belum diterima saat pengguna memeriksa inbox. Jendela uji logout offline berakhir sebelum cleanup terlihat. Callback ber-path tidak valid diuji saat recovery pending dan tidak menghasilkan sesi. Restart di antara OTP terverifikasi dan perubahan password memerlukan checkpoint yang belum tersedia di UI, sehingga bukti untuk kondisi ini tetap fault injection Windows. Docker tidak tersedia di workstation. Rerun GoTrue/Mailpit terhadap adapter terbaru tetap pending. M5C tidak dimulai.

## Reverifikasi Android setelah Final Hardening

APK staging dari `673f176` dipasang sebagai update dan memulihkan sesi QA. Android tetap tanpa default network dari sebelum konfirmasi logout sampai cold start dan Android Back. Welcome tampil dalam 2,429 detik sejak pengiriman tap, dan pembersihan kredensial teramati dalam 2,697 detik. Banner di layar Masuk menyatakan revokasi server belum dapat dipastikan. Slot sesi, lifecycle, dan termination barrier tetap kosong setelah cold start offline.

Setelah jaringan pulih, pengguna berhasil login ulang. Handoff dan sesi bertahan setelah background/resume dan dua cold start online. Satu cold start kembali melewati timeout ADB sebelum handoff tampil. Gate development M5B lulus dan M5C siap dimulai dengan otorisasi pengguna. Bukti GoTrue/Mailpit untuk source yang sama tersedia pada run Final Hardening Antigravity. [Hasil dan batas bukti](M5B_FINAL_ANDROID_VERIFICATION.md)
