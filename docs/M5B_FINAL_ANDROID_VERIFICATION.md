# M5B Targeted Android Reverification

13 Desember 2026 (WIB) · `cashflow-staging` · `CashFlow_M4_QA_API_30` (`emulator-5586`, Android 11 / API 30, user 0)

## Baseline Git

Pemeriksaan awal dilakukan pada working tree bersih. Setelah `git fetch origin`, `main` dan `origin/main` berada di `673f176659cc8457797c154643475a088f046242` (`fix(auth): bound logout and guard stale session operations`), dengan divergensi `0 0`. Remote menggunakan `https://github.com/restufrmnsyh/CashFlow.git`.

## Regresi Windows

| Gate | Hasil |
| --- | --- |
| `flutter pub get --enforce-lockfile` | Exit 0, lockfile dipertahankan |
| `dart format --output=none --set-exit-if-changed lib test` | Exit 0, 164 file diperiksa, 0 berubah |
| `flutter analyze --no-pub` | Exit 0, 0 temuan |
| `flutter test --no-pub test/features/auth/m5b_session_integrity_test.dart` | Exit 0, 21/21 lulus |
| `flutter test --no-pub` | Exit 0, 291 lulus, 9 integration test dilewati, 0 gagal |
| E2E M4 file-backed secara serial | 3/3 lulus, tanpa direktori SQLite sementara baru yang tertinggal pada masing-masing run |

Run Antigravity pada source checkpoint yang sama mencatat 9/9 real GoTrue/Mailpit dan 70/70 live auth, termasuk respons refresh lintas akun, logout blackhole, revocation, dan retry cleanup setelah restart. [M5B Final Hardening](M5B_FINAL_HARDENING.md)

## Integritas artefak

- Frozen FigCraft (`design/CashFlow.figcraft`), schema Drift v1, generated Drift, aturan bisnis finansial, migrasi PostgreSQL/RLS, dan `mobile/pubspec.lock` cocok dengan baseline.
- Konfigurasi `.tooling/m5b-staging.defines.json` memuat mode staging, URL proyek `https://ccbskebmstxblwzcgaua.supabase.co`, serta kunci publishable. File konfigurasi dan artefak build lokal diabaikan Git.
- APK lama dari `b042283` disalin ke `.tooling/m5b-final-android/CashFlow-prior-staging-debug.apk` sebelum rebuild. Ukuran 181.902.654 byte dan SHA-256 `46dc307ef5e6410259357c68c129f6c77d84813e0be96fbb353eeaa60acf8519`.

## APK staging Android

`flutter build apk --debug --no-pub --dart-define-from-file=../.tooling/m5b-staging.defines.json` selesai dengan exit 0. APK lokal `mobile/build/app/outputs/flutter-apk/app-debug.apk` berukuran 220.194.342 byte, SHA-256 `bbbc28c5abf0864471722c115de434df19010c5e5523a6307d8a9a20a28d036f`.

Ukuran APK debug meningkat dari 181.902.654 byte menjadi 220.194.342 byte (bertambah 38.291.688 byte, sekitar 21,1%). Observasi ukuran ini masuk lingkup optimasi build release pada M7. Gate keamanan sesi dan isolasi data lulus untuk checkpoint ini.

Audit manifest APK dengan `aapt` mengonfirmasi ID `com.restufrmnsyh.cashflow`, launcher `com.restufrmnsyh.cashflow.MainActivity`, permission `android.permission.INTERNET`, `allowBackup=false`, dan filter skema/host `com.restufrmnsyh.cashflow://auth-callback`.

`adb install --user 0 -r` selesai dengan `Success`. Slot sesi dan lifecycle tetap tersedia sebelum aplikasi pertama kali dibuka setelah update. Paket permanen dan paket lama `com.example.cashflow` tetap terpasang pada user 0. Data aplikasi dipertahankan.

## Hasil Android

| Skenario | Hasil |
| --- | --- |
| Pemulihan sesi online setelah update | **Lulus.** Panggilan pertama `am start -W` melaporkan timeout setelah 10,524 detik dengan layar masih putih pada sampel awal. Run berlanjut pada PID yang sama dan handoff **Akun terverifikasi** terlihat setelah background/resume. |
| Background/resume dan cold start online | **Lulus.** Background/resume mempertahankan PID 2424. Force-stop menghentikan proses. Cold start berikutnya membuka handoff pada PID 2542 (`am start -W` 5,983 detik). Jalur ini tetap di handoff M5B. Pemeriksaan marker crash dan Keystore untuk proses cold start menghasilkan nol kecocokan. |
| Logout offline melalui UI | **Lulus.** Default network 100 saat online. Airplane mode aktif, Wi-Fi dan data seluler nonaktif, serta Android melaporkan `Active default network: none` sebelum konfirmasi **Keluar** dan saat alur selesai. Frame Welcome pertama sudah terlihat dalam **2,429 detik** sejak pengiriman perintah tap. |
| Status revokasi server | **Belum dapat dipastikan.** Setelah Welcome, membuka **Masuk ke akun** selagi offline menampilkan banner bahwa logout lokal selesai dan pembatalan sesi di server belum dapat dipastikan. |
| Cold start offline setelah logout dan Android Back | **Lulus.** Force-stop diikuti cold start pada PID 3265 (`am start -W` 7,666 detik) menampilkan Welcome. Slot sesi tetap kosong. Android Back memindahkan fokus dari CashFlow. Default network tetap `none` selama pemeriksaan ini. |
| Koneksi dipulihkan dan login ulang | **Lulus.** Airplane mode dinonaktifkan, Wi-Fi dan data seluler kembali aktif, dan default network 103 terverifikasi. Pengguna memasukkan kredensial langsung di emulator. Handoff **Akun terverifikasi** terlihat pada instance staging untuk Android user 0. |
| Background/resume setelah login ulang | **Lulus.** Android Home memindahkan fokus dari CashFlow. Resume memulihkan handoff pada PID 3265 yang sama (`am start -W` HOT, `WaitTime` 0,770 detik). |
| Force-stop dan cold start setelah login ulang | **Lulus.** Force-stop menghentikan proses. Dua peluncuran online membuat PID baru (3898 dan 4015), lalu masing-masing memulihkan handoff dengan sesi dan lifecycle yang tersedia. |

Pengukuran memakai jam monotonic host mulai dari pengiriman tap ADB pada tombol konfirmasi. Perintah tap selesai dalam 1,277 detik. Frame pertama yang menunjukkan Welcome diambil pada jendela 1,277–2,429 detik, sehingga 2,429 detik adalah batas atas dengan overhead ADB dan pengambilan frame. Pemeriksaan storage terpisah pertama kali melihat keempat marker kosong dalam 2,697 detik. Pada 1,169 detik, marker termination barrier masih terlihat bersama slot sesi dan lifecycle. Uji Android memakai perangkat tanpa default network. Bukti pembatalan transport 5 detik pada koneksi blackhole tersedia di [M5B Final Hardening](M5B_FINAL_HARDENING.md).

### Waktu startup setelah login ulang

- Cold start pertama mengulang timeout `am start -W` dengan `WaitTime` 10,653 detik (round-trip host 11,003 detik). Potongan awal masih indigo. Potongan berikutnya, setelah jeda 2 detik untuk pengambilan sampel, menunjukkan handoff.
- Pada pengulangan, `am start -W` selesai dengan status `ok` dan `WaitTime` 8,265 detik. Sampel host pada 9,914 detik masih indigo. Handoff teramati dalam batas atas **11,196 detik** sejak perintah start dikirim. Ukuran ini mencakup overhead ADB dan pengambilan frame.
- Layar putih yang terlihat sesaat setelah update APK tidak terlihat pada sampel kedua cold start ini. Jeda startup terlihat pada keduanya dan timeout ADB berulang sekali. Kedua percobaan berakhir di handoff tanpa loading permanen atau layar bootstrap error. Pemeriksaan log terfilter pada proses cold start pertama menghasilkan nol marker crash atau error Keystore yang dicari. Latensi startup emulator dicatat untuk observasi performa.

### Pemeriksaan secure storage

Probe `run-as` read-only melaporkan marker tanpa mengekspor nilainya. Nilai pada tabel menunjukkan keberadaan marker.

| Waktu | Sesi | PKCE | Lifecycle | Termination barrier |
| --- | --- | --- | --- | --- |
| Sesudah update dan cold start online | Ada | Kosong | Ada | Kosong |
| Saat logout berlangsung | Ada | Kosong | Ada | Ada |
| Sesudah logout offline | Kosong | Kosong | Kosong | Kosong |
| Sesudah cold start offline | Kosong | Kosong | Kosong | Kosong |
| Setelah login ulang online | Ada | Kosong | Ada | Kosong |
| Setelah dua cold start online dengan sesi baru | Ada | Kosong | Ada | Kosong |

Pemeriksaan SharedPreferences biasa tidak menemukan marker JSON sesi plaintext atau verifier. Slot PKCE sudah kosong ketika uji dimulai. Akun staging berada di handoff pra-onboarding, jadi preservasi ledger dan outbox mengacu pada pengujian file-backed. Audit Android pada emulator ini berfokus pada kredensial dan routing. Status enkripsi database finansial berada di luar cakupan bukti ini.

## Batas verifikasi dan keputusan

- Refresh token hosted terkontrol dan revokasi eksplisit oleh server belum terverifikasi secara native. Jalur Android untuk returning owner dengan ledger yang sudah diinisialisasi menunggu M5C. Pengujian Antigravity mencakup stale refresh, klasifikasi kegagalan jaringan vs kegagalan storage, revocation barrier, dan preservasi ledger/outbox.
- Pengiriman OTP pendaftaran dan pemulihan ke Gmail tercatat pada [gate hosted sebelumnya](M5B_ANDROID_VERIFICATION.md#hosted-qa-dengan-akun-terverifikasi). Display name pengirim dan penolakan OTP signup yang salah masih pending. Notifikasi `password_changed` belum terlihat saat pemeriksaan Gmail sebelumnya dan sudah terverifikasi di Mailpit. Restart di sela verifikasi OTP pemulihan dan update password tetap deferred di Android karena keduanya berada dalam satu submit. Bukti fault injection tetap berlaku.
- TalkBack di perangkat fisik dan predictive Back pada Android lebih baru tetap bagian dari gate perangkat fisik.

## Development sign-off

| Gate | Status |
| --- | --- |
| M5B development gate | **PASSED** pada `673f176` |
| M5C readiness | **READY** |
| M5C implementation | **NOT STARTED** |
| Production release sign-off | **PENDING** |

Audit tidak menemukan blocker keamanan baru. Latensi startup emulator dan kenaikan ukuran APK debug tercatat sebagai observasi performa.

[Manifest tangkapan Android](../design/implementation/m5b-runtime/README.md#targeted-android-reverification) memuat sembilan potongan layar yang sudah ditinjau. Nilai kredensial dan identitas akun berada di luar area yang disimpan.
