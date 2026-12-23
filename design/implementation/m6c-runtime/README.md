# M6C native Android evidence

Android 11 (API 30, `CashFlow_M0_API_30`), staging debug build from `c353ce2` against live `cashflow-staging` (`ccbskebmstxblwzcgaua`). All 5 captures show QA fixture data, were visually reviewed, contain zero personal email/tokens/keys/UUIDs, and contain zero EXIF or text metadata chunks.

[M6C Android and hosted verification report](../../../docs/M6C_ANDROID_HOSTED_VERIFICATION.md) · [JSON manifest](manifest.json)

| Capture | Size | Bytes | Observation |
| --- | --- | ---: | --- |
| [Beranda (light)](01-beranda-light.png) | 960 × 1600 | 125,200 | Total saldo Rp3.322.500, Pemasukan Rp2.000.000, Pengeluaran Rp177.500 (Des 2026), Tunai QA Rp525.000, Bank QA Rp2.797.500. |
| [Sync Center — Tersinkron (light)](02-sync-center-tersinkron-light.png) | 960 × 1600 | 124,257 | Status utama Tersinkron, Kursor 13 • 23/12/2026 08:37 WIB, copy M6C tanpa placeholder M6B, 0 tertunda/konflik. |
| [Sync Center — Tersinkron (dark)](03-sync-center-tersinkron-dark.png) | 960 × 1600 | 125,708 | Mode gelap Tersinkron terbaca jelas dengan kontras tinggi dan tanpa overflow. |
| [Sync Center (offline)](04-sync-center-offline.png) | 960 × 1600 | 136,472 | Mode pesawat aktif; ketuk Perbarui data cloud gagal jujur (Sinkronisasi gagal sementara / Gagal mengambil perubahan cloud. Periksa koneksi dan coba lagi.), 0 tertunda. |
| [Sync Center (after refresh)](05-sync-center-after-refresh.png) | 960 × 1600 | 140,088 | Jaringan pulih dan refresh manual selesai idempoten (Perubahan cloud selesai diperiksa. Operasi diunggah: 0.) kembali ke Tersinkron 23/12/2026 08:39 WIB. |

## SHA-256

```text
dd61bfa46d3ffb7d765da8cd815993c131b1a2c22b18c5f75bb7597af2fb86d1  01-beranda-light.png
9a2b2907487257cb66da7471a2166c1a26bb31c1470783d88961a9fcc3f9ebf9  02-sync-center-tersinkron-light.png
9fa60cca868be6eca9f1728da9a736911192a996960945ae1c89fbc891d22d6f  03-sync-center-tersinkron-dark.png
4acf4f74e1dd74961f5d7cee3dd3d29e0368e3630a95b409134964c4fa05a7b1  04-sync-center-offline.png
677dce8e16427aefad7eb77d84353f0972d8b83350629390894d8b17b9bd30ff  05-sync-center-after-refresh.png
```
