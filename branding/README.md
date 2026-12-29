# CashFlow Brand Assets — Flow Rupiah (02C)

Master identitas visual resmi **CashFlow** (*"Kendalikan arus, tentukan arah."*).

Direktori ini berada di luar `mobile/` agar aset master beresolusi tinggi tidak ikut dikemas ke dalam APK Android. Aset runtime aplikasi hanya menyimpan varian minimal yang diperlukan di `mobile/assets/branding/` dan `mobile/android/app/src/main/res/`.

## Filosofi Logo

- **Huruf F** melambangkan *Flow* atau arus keuangan.
- **Simbol Rp** mempertegas identitas keuangan Indonesia.
- **Dua aliran** merepresentasikan pemasukan dan pengeluaran.
- **Hijau mint (`#65D6AF`)** melambangkan pertumbuhan finansial.
- **Indigo (`#3734A8`)** melambangkan stabilitas dan kepercayaan.

## Palet Warna Resmi

| Role | Hex | Penggunaan |
|---|---|---|
| Brand Indigo | `#3734A8` | Background icon, splash screen, aksen utama light mode |
| Deep Indigo | `#25216F` | Hero balance card & aksen indigo mendalam |
| Mint Green | `#65D6AF` | Aliran bawah logo & indikator pertumbuhan |
| White | `#FFFFFF` | Aliran atas logo & teks di atas permukaan indigo |
| Light Canvas | `#F7F8FC` | Latar layar aplikasi light mode |
| Dark Canvas | `#121420` | Latar layar aplikasi dark mode |

Tipografi resmi: **Inter** (Regular 400, SemiBold 600).

## Inventaris Aset

- `master/flow-rupiah-full.svg` — Vector penuh `1024×1024` dengan latar Brand Indigo (`#3734A8`).
- `master/flow-rupiah-mark.svg` — Vector mark transparan (`#FFFFFF` + `#65D6AF`).
- `master/flow-rupiah-monochrome-white.svg` — Vector siluet monokrom putih (`#FFFFFF`).
- `master/flow-rupiah-monochrome-indigo.svg` — Vector siluet monokrom Brand Indigo (`#3734A8`).
- `exports/flow-rupiah-full-1024.png` — PNG master resolusi tinggi `1024×1024` (full-color).
- `exports/flow-rupiah-mark-1024.png` — PNG master foreground transparan `1024×1024`.
- `exports/flow-rupiah-monochrome-white-1024.png` — PNG monokrom putih `1024×1024`.
- `exports/flow-rupiah-monochrome-indigo-1024.png` — PNG monokrom indigo `1024×1024`.
- `readme/cashflow-logo-readme.png` — Badge rounded-square `512×512` untuk GitHub README (kompatibel light & dark mode).

## Safe Zone Android

- **Adaptive Icon (`108dp × 108dp`):** Seluruh elemen foreground berada di dalam lingkaran aman `66dp` (`maxRadius = 31.4dp <= 33.0dp`), aman terhadap mask Circle, Squircle, Rounded Square, Teardrop, dan OEM.
- **Android 12+ Splash Screen (`288dp × 288dp`):** Seluruh elemen berada di dalam lingkaran aman `160dp` (`maxRadius = 76.0dp <= 80.0dp`, jauh di dalam batas klip `192dp`).
