<div align="center">

<img src="branding/readme/cashflow-logo-readme.png" alt="Logo Resmi CashFlow — Flow Rupiah" width="136" height="136" />

# CashFlow

### *Kendalikan arus, tentukan arah.*

Aplikasi pencatatan keuangan pribadi Android yang *offline-first* untuk pengguna Indonesia — cepat, ringan, dan berbasis Rupiah bulat (tanpa pecahan desimal).

[![Platform Android 7.0+](https://img.shields.io/badge/Platform-Android%207.0%2B-168566?style=flat-square&logo=android&logoColor=white)](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.4)
[![Flutter 3.50](https://img.shields.io/badge/Flutter-3.50-02569B?style=flat-square&logo=flutter&logoColor=white)](mobile/pubspec.yaml)
[![Release v1.0.4](https://img.shields.io/badge/Release-v1.0.4-3734A8?style=flat-square&logo=github&logoColor=white)](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.4)

[**Unduh CashFlow v1.0.4 (Android APK)**](https://github.com/restufrmnsyh/CashFlow/releases/download/v1.0.4/CashFlow-v1.0.4-android-release.apk) &nbsp;·&nbsp; [Semua Rilis](https://github.com/restufrmnsyh/CashFlow/releases/latest) &nbsp;·&nbsp; [Changelog](CHANGELOG.md)

</div>

---

## Fitur Utama

- **Multi-Dompet & Arsip Aman:** Kelola saldo tunai, rekening bank, maupun e-wallet; arsipkan dompet atau kategori lama tanpa menghapus riwayat.
- **Pencatatan Cepat & Transfer Kanonik:** Catat pemasukan, pengeluaran, serta transfer antar-dompet dengan biaya admin terpisah agar total pengeluaran tetap akurat.
- **Pindai Bukti Bayar (Kamera Live & OCR Offline):** Langsung buka kamera pemindai ala e-wallet lengkap dengan senter (*flashlight*), *tap-to-focus*, dan tombol galeri, atau *Bagikan ke CashFlow* dari tangkapan layar QRIS/m-banking untuk membaca nominal, tanggal, dan kategori otomatis di perangkat tanpa unggah gambar ke cloud.
- **Ekspor Rekap Excel (`.xlsx`) Offline:** Simpan atau bagikan laporan keuangan dalam 2 lembar kerja (`Ringkasan` & `Riwayat Transaksi`) dengan format angka Rupiah asli yang siap dihitung di Excel maupun Google Sheets.
- **Anggaran Bulanan & *Safe-to-Spend*:** Pantau batas pengeluaran per kategori serta batas belanja harian berdasarkan sisa anggaran dan saldo dompet aktif.
- **Offline-First & Tema Adaptif:** Data tersimpan lokal di perangkat (SQLite), mendukung tema Terang, Gelap, dan Ikuti Sistem, serta siap sinkronisasi cloud aman dengan isolasi akun.

---

## Unduh (Android APK)

- **Unduh langsung (`v1.0.4` / `1.0.4+6`):** [CashFlow-v1.0.4-android-release.apk](https://github.com/restufrmnsyh/CashFlow/releases/download/v1.0.4/CashFlow-v1.0.4-android-release.apk) (`96.79 MB`)
- **Checksum SHA-256:** [CashFlow-v1.0.4-android-release.apk.sha256](https://github.com/restufrmnsyh/CashFlow/releases/download/v1.0.4/CashFlow-v1.0.4-android-release.apk.sha256)
- **Halaman Rilis:** [GitHub Releases — Latest](https://github.com/restufrmnsyh/CashFlow/releases/latest) ([`v1.0.4`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.4), [`v1.0.3`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.3), [`v1.0.2`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.2), [`v1.0.1`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.1), [`v1.0.0`](https://github.com/restufrmnsyh/CashFlow/releases/tag/v1.0.0))

| Detail | Nilai |
|---|---|
| Versi | `v1.0.4` (`1.0.4+6`) · Application ID `com.restufrmnsyh.cashflow` |
| Minimum Android | Android 7.0 (API 24)+ (teruji di Android 16 / API 36) |
| Ukuran & Keamanan | `96.79 MB` (`101,494,623` bytes), signed R8 APK, hanya izin `CAMERA` opsional (`0` izin galeri/storage) |
| Upgrade | *In-place* langsung di atas `v1.0.0`–`v1.0.3` tanpa uninstall & tanpa hapus data |
| SHA-256 | `546800cc080c29bdae52611a2e309255046454cc1477bd6dc24c67ba270ee602` |

### Cara Instalasi

1. Unduh file `CashFlow-v1.0.4-android-release.apk` di atas.
2. Buka file APK di HP Android, aktifkan izin *Install unknown apps* bila diminta, lalu pasang (atau timpa versi lama tanpa uninstall).

<details>
<summary>Verifikasi checksum SHA-256 (opsional)</summary>

Pastikan hasil hash cocok 100% dengan `546800cc080c29bdae52611a2e309255046454cc1477bd6dc24c67ba270ee602`:

- **Windows (PowerShell):**
  ```powershell
  (Get-FileHash .\CashFlow-v1.0.4-android-release.apk -Algorithm SHA256).Hash.ToLower()
  ```
- **Linux:**
  ```bash
  sha256sum -c CashFlow-v1.0.4-android-release.apk.sha256
  ```
- **macOS:**
  ```bash
  shasum -a 256 CashFlow-v1.0.4-android-release.apk
  ```

</details>

> **Catatan rilis:** Sinkronisasi cloud menggunakan kebijakan *Option C (Controlled Rollout)* dengan allowlist server default kosong (*deny-by-default*). Email OTP sementara menggunakan Gmail SMTP. Pengujian audio TalkBack dilewati atas ruang lingkup rilis (label semantik & target sentuh `>= 48dp` terverifikasi).

---

## Filosofi Logo

Logo **Flow Rupiah** memadukan huruf **F** (*Flow* / arus keuangan) dan simbol **Rp** dengan dua aliran pemasukan & pengeluaran — **Indigo (`#3734A8`)** untuk stabilitas & kepercayaan, serta **Hijau Mint (`#65D6AF`)** untuk pertumbuhan finansial. Master aset vector & panduan tersedia di [branding/README.md](branding/README.md).

---

<details>
<summary><strong>Untuk Developer & Dokumentasi Teknis</strong></summary>

### Teknologi
Flutter `3.50` / Dart `3.14`, Riverpod, GoRouter, Drift (SQLite), Android Keystore (`flutter_secure_storage`), Google ML Kit Text Recognition (offline), OOXML `.xlsx` native Dart, dan Supabase (PostgreSQL 17, Auth OTP, Forced RLS).

### Struktur Repositori
```text
branding/     Master aset logo Flow Rupiah (SVG, PNG resolusi tinggi, monokrom)
design/       Sumber FigCraft v1.0-design.5, ekspor aset, & tangkapan layar verifikasi
docs/         Spesifikasi arsitektur, database, bisnis, sync, keamanan, & catatan rilis
mobile/       Aplikasi Android Flutter (feature-first) & test suite
supabase/     Migrasi PostgreSQL 17, RLS, sync RPCs, pgTAP, & uji HTTP/konkurensi
```

### Dokumen Utama
- [Konteks Proyek](docs/PROJECT_CONTEXT.md) · [Arsitektur](docs/ARCHITECTURE.md) · [Aturan Bisnis](docs/BUSINESS_RULES.md) · [Skema Database](docs/DATABASE_SCHEMA.md)
- [Spesifikasi Sinkronisasi](docs/SYNC_SPECIFICATION.md) · [Navigasi](docs/NAVIGATION.md) · [Design Tokens](docs/DESIGN_TOKENS.md) · [Pengujian](docs/TESTING.md)
- [Riwayat Milestone (M0–M9D)](docs/TASKS.md) · [Production Deployment (M8A)](docs/M8A_PRODUCTION_DEPLOYMENT.md) · [Production Release (M8B)](docs/M8B_PRODUCTION_RELEASE.md) · [Changelog](CHANGELOG.md) · [Agent Rules](AGENTS.md)

### Menjalankan Secara Lokal
```bash
cd mobile
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
flutter run --dart-define=CASHFLOW_ENV=local --dart-define=CASHFLOW_DEBUG_PREVIEW=true
```
*(Jangan pernah menaruh kredensial, keystore, atau `service_role` key ke dalam repositori; gunakan `.env.example` sebagai templat referensi).*

</details>
