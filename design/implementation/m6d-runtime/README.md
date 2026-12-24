# M6D native Android smoke evidence

Android 11 (API 30, `CashFlow_M0_API_30`), staging debug build from `18540ad` against live `cashflow-staging` (`ccbskebmstxblwzcgaua`). Both captures show QA fixture data, were visually reviewed, contain zero personal email/tokens/keys/UUIDs, and contain zero EXIF or text metadata chunks.

[M6D foreground auto-sync report](../../../docs/M6D_AUTO_SYNC.md) · [JSON manifest](manifest.json)

| Capture | Size | Bytes | Observation |
| --- | --- | ---: | --- |
| [Sync Center — Auto-Sync (light)](01-sync-center-auto-light.png) | 960 × 1600 | 146,650 | Kursor perubahan cloud 13 dari 13, Pemeriksaan cloud terakhir 24/12/2026 09:01 WIB, Mode sinkronisasi: Otomatis di latar depan (mode terang, tanpa overflow). |
| [Sync Center — Auto-Sync (dark)](02-sync-center-auto-dark.png) | 960 × 1600 | 148,716 | Mode sinkronisasi: Otomatis di latar depan pada mode gelap dengan kontras tinggi dan tanpa overflow. |

## SHA-256

```text
efc72970db080ae53c34509e35a9d4c7c4704371ce1bd56fc1a1bd26bbe44867  01-sync-center-auto-light.png
9a818a4233fbba72412206384824f16ba885716bf1441361fd1637a8bfcc65d3  02-sync-center-auto-dark.png
```
