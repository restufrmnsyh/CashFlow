# M6B native Android evidence

Android 11 (API 30, `CashFlow_M0_API_30`), staging debug build from `d8df2de` against live `cashflow-staging` (`ccbskebmstxblwzcgaua`). All 8 captures show QA fixture data, were visually reviewed, contain zero personal email/tokens/keys/UUIDs, and contain zero EXIF or text metadata chunks.

[M6B Android and hosted verification report](../../../docs/M6B_ANDROID_HOSTED_VERIFICATION.md) · [JSON manifest](manifest.json)

| Capture | Size | Bytes | Observation |
| --- | --- | ---: | --- |
| [Beranda (light)](01-beranda-light.png) | 960 × 1600 | 124,328 | Total saldo Rp3.322.500, Pemasukan Rp2.000.000, Pengeluaran Rp177.500 (Des 2026), Tunai QA Rp525.000, Bank QA Rp2.797.500. |
| [Anggaran (light)](02-anggaran-light.png) | 960 × 1600 | 143,950 | Budget Makan QA Rp175.000 / Rp300.000 (58,3%), sisa Rp125.000, pengeluaran belum dianggarkan Rp2.500. |
| [Aktivitas (light)](03-aktivitas-light.png) | 960 × 1600 | 126,373 | 3 transaksi dan 1 transfer kanonik Bank QA → Tunai QA Rp200.000 dengan biaya Rp2.500 (15 Des). |
| [Sync Center (light)](04-sync-center-light.png) | 960 × 1600 | 128,329 | Data cloud tersedia, Kursor 13 • 21/12/2026 09:19 WIB, catatan M6C jujur, 0 perubahan tertunda. |
| [Sync Center (dark)](05-sync-center-dark.png) | 960 × 1600 | 129,402 | Mode gelap terbaca jelas dengan kontras tinggi dan tanpa overflow. |
| [Sync Center (offline)](06-sync-center-offline.png) | 960 × 1600 | 137,226 | Mode pesawat aktif; ketuk Perbarui data cloud ditolak jujur (Gagal mengambil perubahan cloud. Periksa koneksi dan coba lagi.), 0 tertunda. |
| [Sync Center (after refresh)](07-sync-center-after-refresh.png) | 960 × 1600 | 130,433 | Jaringan pulih dan refresh manual selesai idempoten (Perubahan cloud selesai diperiksa. Operasi diunggah: 0.). |
| [Sync Center details (scrolled)](08-sync-center-details-light.png) | 960 × 1600 | 148,312 | Menampilkan Kursor perubahan cloud 13 dari 13 dan Pemeriksaan cloud terakhir 21/12/2026 09:43 WIB. |

## SHA-256

```text
7355fc4a6ed60dd177ffe27208b0ea5111702b603fb98f5e286d6d7726f475cf  01-beranda-light.png
b1b78145c1982bbb773a6bcfc194e23ca5924359338c2a863160034420fc5441  02-anggaran-light.png
01226a438c6648de17d533f49203e8aabc5870809dc492436ed289bccfb105aa  03-aktivitas-light.png
63b181be155468b6c0a3475f8623359577ac7710fb506650020df0c1010a4705  04-sync-center-light.png
fb394672b94dea035759fa63f5228d442ddb279e1625825418975d874af80462  05-sync-center-dark.png
980025530a9188d1fd6bbc3a69f9a0791558ff5de5799e69b23ebec84889540c  06-sync-center-offline.png
d7081d797c9afd66aa554f94b18a4acdabfd0bc60ebee130ad057b96d990977c  07-sync-center-after-refresh.png
c46e89eb2e151e71ced4c9d8076a6f67c2ac83664f4c32101e9e2322b94ef8ae  08-sync-center-details-light.png
```
