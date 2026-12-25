# M7 physical Android release-candidate evidence

Physical device acceptance on **iQOO Z10R 5G (`I2505`)**, Android 16 (API 36, `1080 × 2392`), running signed R8 release APKs (`v1.0.0+1`, `com.restufrmnsyh.cashflow`) against live `cashflow-staging` (`ccbskebmstxblwzcgaua`).

- **Initial RC APK (`dd078ce`):** `69,064,061` bytes (`65.9 MB`), SHA-256 `c2031dae255cd3439a75a535257f272b47d5fb8e6f5156e58387ccae9ab4847f` (`m7-01` through `m7-10`).
- **Final post-polish RC APK (`69a5a3f`):** `69,096,829` bytes (`65.9 MB`), SHA-256 `ee972ede9e98e8a34563b7650b07b4da1df248220f263a98a169236a224e923e` (`m7-11` through `m7-13`, installed via `adb install -r` preserving Keystore session & ledger).

All 13 PNG captures were visually reviewed, contain zero personal email/tokens/keys/UUIDs (`m7-11` and `m7-13` cropped cleanly away from profile email fields), and contain zero EXIF or text metadata chunks (`tEXt`/`zTXt`/`iTXt`/`eXIf`/`tIME`).

[M7 release readiness report](../../../docs/M7_RELEASE_READINESS.md) · [JSON manifest](manifest.json)

| Capture | Size | Bytes | Observation |
| --- | --- | ---: | --- |
| [Beranda (dark)](m7-01-beranda-dark.png) | 1080 × 2392 | 228,546 | Replayed QA ledger: Total saldo Rp3.322.500, Tunai QA Rp525.000, Bank QA Rp2.797.500, Pemasukan Rp2.000.000, Pengeluaran Rp177.500. |
| [Anggaran (dark)](m7-02-anggaran-dark.png) | 1080 × 2392 | 182,735 | Budget Makan QA Rp175.000 / Rp300.000 (58,3%) and Safe-to-Spend card on dark theme. |
| [Aktivitas (dark)](m7-03-aktivitas-dark.png) | 1080 × 2392 | 176,416 | Canonical transaction & transfer history including Transfer Rp200.000 (Biaya Rp2.500) with zero duplicates. |
| [Sync Center — top (dark)](m7-04-sync-center-dark.png) | 1080 × 2392 | 205,940 | Tersinkron card with WIB timestamp, 0 pending outbox, and 0 open conflicts. |
| [Sync Center — details (dark)](m7-05-sync-center-details-dark.png) | 1080 × 2392 | 226,910 | Mode sinkronisasi: Otomatis di latar depan and updated auto-sync footnote with zero milestone jargon. |
| [Cold-start splash (dark)](m7-06-dark-splash.png) | 1080 × 2392 | 93,981 | Native dark launch background (`#121420`) with zero bright white flash. |
| [Sync Center — 200% font (dark)](m7-07-sync-center-font200.png) | 1080 × 2392 | 214,402 | Clean reflow at 200% system font scale with zero overflow or clipping. |
| [Sync Center — top (light)](m7-08-sync-center-light.png) | 1080 × 2392 | 204,568 | Tersinkron card rendered cleanly in light theme. |
| [Sync Center — details (light)](m7-09-sync-center-details-light.png) | 1080 × 2392 | 224,560 | Queue details and foreground auto-sync copy in light theme. |
| [Beranda (light)](m7-10-beranda-light.png) | 1080 × 2392 | 224,117 | Home dashboard after live Dark-to-Light theme switching. |
| [Akun — Sinkronisasi pill (dark)](m7-11-akun-sync-subtitle-dark.png) | 1080 × 1792 | 81,598 | Post-polish (`69a5a3f`): Sinkronisasi menu row shows green `• Tersinkron` pill (cropped below profile header). |
| [Floating SnackBar (dark)](m7-12-floating-snackbar-dark.png) | 1080 × 2392 | 223,228 | Post-polish (`69a5a3f`): elevated dark floating SnackBar (`#252A3F`) after read-only manual refresh (`Operasi diunggah: 0.`), zero AppBar shift. |
| [Dialog Buang perubahan? (dark)](m7-13-dialog-buang-perubahan-dark.png) | 1080 × 775 | 44,545 | Post-polish (`69a5a3f`): destructive FilledButton `Buang perubahan` + TextButton `Lanjut mengisi` with 10dp spacing and zero overlap. |

## SHA-256

```text
685f5eab212bd24f75f376a176c910696190cd565c244b2042884278879d470d  m7-01-beranda-dark.png
dd4e44f4f111a64514af1231e768453546a421203b503da5c0797526ef1e42f4  m7-02-anggaran-dark.png
240ffdde6dd52c279dd0def91d53fd7befd7d4a4e033298e6b3de03eea2f33e5  m7-03-aktivitas-dark.png
9c63fd2d062c87733a9d7ab405808754ce0a6f22cc13edd7686dda74d63dd082  m7-04-sync-center-dark.png
23d6327aa6e68a18ecfdd224bb6c35b0a7296c76624346acc0da9194124b44bf  m7-05-sync-center-details-dark.png
30f297120ed9715f99ee09db39a0d31912f0ff0e2e87e9f3f6984ce6bac5cc13  m7-06-dark-splash.png
7ceceb45552440b5416bcb298d689b7c8ce348f590238f3b49df6f3ce7abb193  m7-07-sync-center-font200.png
a41a0af6b53dce43dc3c5daf7be669afb16e0142998ed0e18551a64a2d6ecaf7  m7-08-sync-center-light.png
5a0f6558ec9e6af60ee8532a4781ebd0608198b515e03f9bb028bd6fb4a21261  m7-09-sync-center-details-light.png
b669474a9b671d6fbe2b15841a0030c296a8f7295f183cfe66d9aee2163c6279  m7-10-beranda-light.png
6c3a11014f40a8a4e8952eed60bbc6b0ae33f18ba79a7f30ed29905cf66fdceb  m7-11-akun-sync-subtitle-dark.png
f96f5404fb5725ced0dd30d7c3e5c8713e60fee3b809b45a1f26e7550b003b56  m7-12-floating-snackbar-dark.png
5c5f197a391257ae814154e4329db14bb3ae36235642a647fc564cf19d118008  m7-13-dialog-buang-perubahan-dark.png
```
