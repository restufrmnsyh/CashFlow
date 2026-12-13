# M5B Stabilization

Baseline `8919d64fcfb4c0b61ee616eb48d3e2a4175ec7fb`. Audit Post-M5B awal mencatat 250 tes lulus, 1 skipped dan 6 kegagalan regresi keamanan. [Laporan awal dan bukti](M5B_ANDROID_VERIFICATION.md)

## M5BS.1 · Konfigurasi dan isolasi preview

Resolver menyimpan target pada hasil invalid dan missing. Target yang tidak dikenali memiliki nilai target kosong dan hasil invalid. Konfigurasi hosted eksplisit yang invalid menampilkan pesan Indonesia di route boot, mempertahankan owner kosong, dan mencegah pembuatan database. Preview memerlukan build debug, target local, opt-in `CASHFLOW_DEBUG_PREVIEW=true`, serta ketiadaan konfigurasi real auth. Profile dan release tetap ditutup oleh gate compile-time.

Perubahan ini mengatasi fallback sebelumnya yang mengartikan seluruh konfigurasi di luar `SupabaseConfigReady` sebagai izin memakai identitas debug. Harness tes finansial sekarang meminta preview secara eksplisit. Pengujian aksesibilitas auth membatalkan recovery melalui jalur normal sebelum mencoba login.

## M5BS.2 · Validasi kunci klien

Resolver menerima format `sb_publishable_` dengan suffix URL-safe dan menolak kunci kosong untuk real auth, placeholder, input malformed dan JWT legacy. Staging hanya menerima origin HTTPS proyek CashFlow yang ditetapkan. Production menolak host staging. Aplikasi dan rerun Supabase CLI lokal dapat memakai publishable key modern, sehingga resolver Flutter tidak perlu mendukung legacy anon JWT. Kesesuaian format mengizinkan penggunaan konfigurasi client. Supabase tetap memverifikasi public key dan autentikasi pengguna. [Dokumentasi kunci Supabase](https://supabase.com/docs/guides/getting-started/api-keys)

Denylist sebelumnya tidak memahami format input atau klaim role terenkode. Tes lama mempertahankan fixture JWT sintetis tanpa kredensial administratif, serta kontrol untuk secret prefix dan penolakan staging pada production.

## M5BS.3 · Recovery dan integritas metadata

Secure storage membedakan metadata absen, sesi normal untuk owner yang tercatat, recovery pending atau terverifikasi, dan terminasi. JSON tidak valid serta secure-storage read failure menghasilkan error yang aman. Bootstrap memeriksa status durable sebelum meminta GoTrue memulihkan sesi. Kredensial lama yang tidak memiliki penanda sesi dibersihkan dan membutuhkan login ulang. Riwayat lokal, metadata returning owner dan outbox tetap tersedia setelah autentikasi ulang.

Marker recovery harus berhasil ditulis sebelum pertukaran OTP. Metadata verified disimpan sebelum perubahan password. Bila proses terputus saat marker masih pending tetapi ada kredensial, atau owner tidak cocok, sesi diperlakukan sebagai ambigu dan dijadwalkan untuk dibersihkan tanpa memberi owner akses. Metadata recovery yang valid mempertahankan route reset ketika restart. Event signedIn dan tokenRefreshed tidak menyelesaikan recovery. Returning owner dengan penanda normal dan owner yang cocok tetap dapat menggunakan penyimpanan lokal ketika jaringan gagal.

Penyimpanan otomatis session JSON dari Supabase Flutter dinonaktifkan. Adapter menjadi penulis kredensial dengan antrean yang dihentikan dan ditunggu saat terminasi. Pada SDK GoTrue yang terkunci, refresh yang sedang berlangsung melewati pemeriksaan versi sesi sebelum dapat menerbitkan hasil setelah sign-out. Callback predicate tetap terhubung. Sesi dari recovery tetap memerlukan metadata durable untuk dinilai. Pilihan ini perlu diuji ulang terhadap Supabase GoTrue dan Mailpit nyata serta Android dengan sesi aktif.

## M5BS.4 · Logout dan cleanup

Controller mengosongkan identitas owner dan menutup rute, menulis barrier di device preferences dan marker terminasi di penyimpanan terenkripsi, lalu menunggu penutupan SQLite. Kedua penyimpanan barrier terpisah dan diperiksa saat bootstrap. Adapter menghentikan sesi SDK, menghapus session JSON dan verifier PKCE, lalu membaca ulang kedua slot untuk verifikasi. Penghapusan metadata termasuk status PKCE dilakukan setelah hasil lokal aman. Barrier device dihapus terakhir dan kegagalan mempertahankan error atau jalur retry.

Akses lokal yang diblokir, kredensial lokal yang telah dibersihkan, revokasi server dan kegagalan cleanup memiliki hasil terpisah. Jika salah satu penghapusan gagal, adapter melaporkan `localCleared: false`. Jika credential sudah bersih tetapi metadata belum selesai, hasil tetap membawa `cleanupFailure`. Logout offline tetap menutup akses lokal saat revokasi remote belum berhasil. Kebijakan ini menghindari reset global secure storage dan mempertahankan DB pemilik. Jika kedua upaya menyimpan barrier gagal bersamaan, controller tetap mencoba menghapus kredensial dan menahan akses selama proses hidup. Skenario perangkat kehilangan kemampuan menulis kedua store lalu kehilangan daya sebelum penghapusan tidak memiliki jaminan durabilitas yang dapat diberikan aplikasi.

## M5BS.5 · Verifikasi Windows

| Pemeriksaan | Hasil |
| --- | --- |
| `flutter pub get --enforce-lockfile` | Exit 0. Lockfile tetap sama |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0, 164 file, 0 perubahan |
| `flutter analyze --no-pub` | Exit 0, 0 temuan |
| Regresi terfokus auth, navigasi, SQLite close dan NegativeBalanceConsent | **77 lulus**, exit 0 |
| `flutter test --no-pub --reporter expanded` | **284 lulus, 1 skipped**, exit 0 |
| M4 file-backed E2E | **3/3**, masing-masing exit 0 dengan 0 direktori sementara baru |
| GoTrue dan Mailpit nyata | Docker tidak tersedia. Bukti sebelum perubahan tetap historis dan perlu rerun setelah perubahan |

Semua 250 tes baseline dipertahankan. File audit dipindah ke `post_m5b_security_qa_test.dart` dan 11 kasus lama ikut suite default, bersama 9 kasus konfigurasi tambahan, 13 fault-injection, dan 1 tes cold-start SDK. Kegagalan fault mencakup marker sebelum atau setelah OTP, metadata hilang/rusak, gagal baca, mismatch owner, event recovery beruntun, password sudah diubah ketika logout terputus, cancellation, backend remote yang tidak terverifikasi, dan kegagalan hapus session/PKCE/metadata. Isolasi owner, DB close, outbox dan ledger tetap diuji melalui tes file-backed yang ada. [Kontrak konfigurasi](../mobile/test/features/auth/post_m5b_security_qa_test.dart) · [Fault injection](../mobile/test/features/auth/m5b_session_integrity_test.dart)

### Cold start SDK

APK staging pertama berhenti pada layar error sesi. Log diagnostik debug menunjuk AssertionError saat inisialisasi klien. Tes Flutter yang memakai singleton SDK asli tanpa akses jaringan mereproduksi assertion. Kode sebelumnya mengakses Supabase.instance untuk memeriksa isInitialized sebelum memanggil Supabase.initialize. SDK menolak akses tersebut pada build debug. Adapter sekarang langsung menunggu hasil inisialisasi idempoten dan memakai client dari hasil itu. Tes reproduksi berubah dari exit 1 menjadi exit 0, lalu suite Windows, E2E, dan build staging diulang.

## M5BS.6 · Verifikasi Android dan hosted

APK M4 disalin sebelum build ke `.tooling/m5bs/CashFlow-M4-legacy-debug.apk` dan hash-nya cocok `4c8db3fec28cb46d29d1d810eb08b1d0d1ea8ca78acf462eb9a53c0c30cc87b0`. Publishable key staging tersedia pada file lokal yang diabaikan Git. Pengujian konfigurasi dilakukan dalam Android user QA terpisah dari user 0.

Build final `flutter build apk --debug --no-pub --dart-define-from-file=../.tooling/m5b-staging.defines.json` exit 0, Gradle 24,1 detik. APK `mobile/build/app/outputs/flutter-apk/app-debug.apk` berukuran **181.902.654 byte**, SHA-256 **`46dc307ef5e6410259357c68c129f6c77d84813e0be96fbb353eeaa60acf8519`**. Salinan staging ada di `.tooling/m5bs/CashFlow-M5BS-staging-debug.apk`. Audit APK melalui aapt mengonfirmasi ID `com.restufrmnsyh.cashflow`, launcher `com.restufrmnsyh.cashflow.MainActivity`, permission INTERNET, backup false, dan scheme/host callback `com.restufrmnsyh.cashflow://auth-callback`. Paket lama `com.example.cashflow` masih terpasang pada Android user 0. Tidak dilakukan penghapusan app data.

APK final terpasang dan berjalan pada `CashFlow_M4_QA_API_30`, Android 11/API 30, `emulator-5586`, user 0. Welcome, Login, Register, dan Lupa Kata Sandi diperiksa langsung. Android Back menutup keyboard tanpa meninggalkan Login. Ukuran tampilan emulator dikembalikan dan layar Register kosong dibuka kembali. Public endpoint auth settings staging menjawab HTTP 200 dengan public key lokal. Tidak ada akun dibuat dan tidak ada email dikirim. Invalid staging dan staging tanpa konfigurasi menampilkan error dan tidak membuka tab finansial pada user QA 10. Local debug dengan opt-in membuka Beranda pada user QA yang sama. Namespace aplikasi tetap sama pada varian uji, sementara data dipisahkan oleh user Android. Percobaan UI hierarchy yang tidak mendapat window fokus ketika baru berganti user diulang hingga aplikasi tampil.

Android menyelesaikan intent callback kosong yang cocok dan menolak resolusi intent untuk host yang berbeda. Path tambahan masih dapat mencapai Activity karena filter Android memakai scheme dan host. Dua cold start dengan callback kosong dan path tambahan berakhir di Welcome, tanpa sesi atau shell. Tes unit existing mencakup penolakan kode yang tidak memiliki konteks PKCE dan parameter token implisit. Rejection callback saat recovery aktif serta pertukaran OAuth lengkap menunggu skenario yang sesuai.

Log proses final mencatat 0 crash, 0 error bootstrap, 0 overflow, dan 0 warning Keystore pada startup yang diperiksa. Terdapat dua diagnostik EGL emulator. Session JSON, PKCE, logout, resume sesi terautentikasi dan recovery restart belum diperiksa dalam Android dengan akun nyata. Fault-injection Windows tidak dihitung sebagai pengujian hardware tersebut.

[Manifest tujuh screenshot](../design/implementation/m5b-runtime/README.md) membandingkan hierarki layar auth aktual dengan ekspor FigCraft. Input kosong pada seluruh capture auth. Registration berhenti sebelum submit untuk persetujuan serta input email, password dan OTP langsung di aplikasi.

**Keputusan.** M5BS.1–M5BS.5 lulus. M5BS.6 memverifikasi APK dan alur hosted utama hingga login setelah reset password. Pengguna mengonfirmasi kedua email OTP diterima di Gmail. Guard pemulihan pending dan penghapusan kredensial lokal terverifikasi. Gate penuh tetap terbuka untuk verifikasi yang tercantum di laporan Android, termasuk rerun GoTrue/Mailpit setelah perubahan adapter. M5C tetap pending. [Hasil hosted](M5B_ANDROID_VERIFICATION.md#hosted-qa-dengan-akun-terverifikasi)

Setelah fetch terakhir, HEAD dan origin/main tetap tepat di baseline dengan divergensi 0/0. Diff whitespace lulus dan staging index kosong. Frozen FigCraft, schema Drift v1, generated Drift, cloud migrations, dan dependency lockfile cocok dengan baseline.

## Inventaris

- Kebijakan build dan konfigurasi di `mobile/lib/app/build_mode.dart`, `app/debug_preview.dart` dan `core/config/supabase_config.dart`.
- Siklus auth, persistence, hasil logout, pesan retry dan pembersihan aman di `mobile/lib/features/auth/`.
- Tes default baru mencakup konfigurasi dan fault injection. Harness lama, fixture auth dan skenario aksesibilitas diubah untuk opt-in preview atau mengikuti rute recovery yang sah.
- Dokumen stabilisasi ini, catatan Android, handoff auth, `TASKS.md`, `TESTING.md`, README dan [manifest bukti](../design/implementation/m5b-runtime/README.md).

## Rerun integrasi GoTrue dan Mailpit (13 Desember 2026)

Pada baseline `b0422837337571c097a174b0d69e37938d11ba12`, integrasi lokal nyata terhadap PostgreSQL `17.12.0.006`, GoTrue `v2.199.0`, Mailpit `v1.31.3`, PostgREST `v16.7` dan Kong `2.8.1` (Supabase CLI `3.6.0`) dijalankan ulang tanpa mengubah `mobile/lib/`:

- **6/6** tes integrasi lokal nyata di `supabase_local_auth_integration_test.dart` lulus (**60/60** pada `test/features/auth/` saat stack lokal aktif), mencakup lifecycle penuh, rotasi refresh token dan pembaruan sesi terenkripsi, cold-start restore (termasuk expired-JWT auto-refresh lewat `SupabaseAuthAdapter.initializeAppClient`), revokasi refresh token remote independen (dibedakan dari validitas stateless JWT PostgREST), concurrent refresh + logout, stale post-logout events, offline logout nyata melalui proxy lokal tertutup, metadata recovery, restart pending/verified, pembatalan recovery dengan revokasi sesi, terminasi reset password, notifikasi lokal `password_changed` di Mailpit, serta isolasi SQLite dan outbox Owner A/B.
- Suite penuh offline mencatat **284 lulus, 6 skipped** dengan 0 temuan analisis statis dan seluruh checksum desain beku/Drift/migrasi/lockfile utuh.
- Tiga catatan hardening non-blocking (`M5B-FIN-01..03`) dan batas bukti lokal vs hosted/Android native didokumentasikan secara terpisah di [Verifikasi Final M5B](M5B_FINAL_VERIFICATION.md). M5C tetap belum dimulai.

## Final Hardening (`M5B-FIN-01..03`, 13 Desember 2026)

Pada baseline `c118baa3847c97707e5e0b823d64ca3264491fd0`, ketiga temuan diselesaikan tanpa mengubah versi dependensi (`http 1.6.0` dipromosikan dari `transitive` ke `direct main`): monotonic `_sessionGeneration` + `AuthRefreshStale` (`M5B-FIN-01`), transport-level bounded logout 5 detik via `_BoundedLogoutHttpClient` (`M5B-FIN-02`), dan `_terminateRevokedSession` + klasifikasi exception non-jaringan (`M5B-FIN-03`). Verifikasi lokal lulus **9/9** real GoTrue/Mailpit (**70/70** live auth suite), **291 lulus / 9 skipped** offline penuh, dan 0 temuan analisis. Karena source `mobile/lib/features/auth/` berubah, reverifikasi Android terarah melalui Codex diperlukan. [M5B Final Hardening](M5B_FINAL_HARDENING.md)
