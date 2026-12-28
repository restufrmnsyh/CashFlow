# CashFlow M8A — Handoff ke Antigravity (Arsip Historis — M8A COMPLETED)

> **SUPERSEDED (28 Desember 2026):** Seluruh blocker M8A.3b/M8A.3c/M8A.4 pada dokumen handoff historis ini telah diselesaikan dan **M8A resmi berstatus COMPLETED**. Untuk bukti deployment production Atomic All-5, rehearsal M8A.3a/b/c, verifikasi keamanan M8A.4 (`14/14` SQL, `13/13` anon HTTP `42501`, `22/22` unique Auth/SMTP smoke checks dari dua run terpisah, `auth_users = 0`, `allowlist = 0`), dan handoff M8B, lihat [M8A_PRODUCTION_DEPLOYMENT.md](M8A_PRODUCTION_DEPLOYMENT.md).

---

**Status historis saat handoff (M8A.3b awal): NO-GO untuk preflight production terpadu dan deployment.** Validasi PostgreSQL disposable selesai. Bukti hosted lengkap dan persetujuan koordinator masih diperlukan. Gunakan [M8A_PRODUCTION_DEPLOYMENT.md](M8A_PRODUCTION_DEPLOYMENT.md) untuk status terkini dan [audit M8A.1](M8A_PREFLIGHT_AUDIT.md) sebagai riwayat.

## Checkpoint dan bukti

- Baseline aplikasi dan lima migrasi yang diverifikasi tetap `5255fd1185f2a4feed43b3f7cee111804cf9da15`. Worktree deployment lokal `.tooling/m8a3b-production-preflight` tetap detached pada baseline itu. `main` sudah menerima merge workflow rehearsal lewat PR #1. Workflow memakai trigger khusus branch CI. [GitHub Actions M8A.3a](https://github.com/restufrmnsyh/CashFlow/actions/runs/51909295706)
- Rehearsal M8A.3a dilaporkan lulus dengan 481 tes unik. Validasi M8A.3b menjalankan lima migrasi utuh dengan fixture ACL pada PostgreSQL 17.6 dan client 17.12. Enam suite pgTAP lulus `82/82`, `47/47`, `88/88`, `94/94`, `33/33`, dan `51/51`, total **395/395**. Suite HTTP dan concurrency belum diulang pada fixture ACL ini karena stack Auth/PostgREST disposable tidak tersedia di workstation.
- Fixture ACL mencakup enam tuple, 96 grant, tujuh grant schema, dan nol baris default ACL global eksplisit. Hash dari rekonstruksi independen dan katalog PostgreSQL lokal identik. Nilai yang dilaporkan koordinator berbeda satu digit pada posisi ke-7. Metadata production yang terpotong, termasuk atribut role dan opsi membership, masih menunggu bukti lengkap. Kedua pin approval tetap kosong.
- Dump dan restore schema-only disposable mempertahankan owner, komentar, schema ACL, dan default ACL. TOC, SHA-256, decode offline, dan pemeriksaan drift lulus. Arsip schema `public` tidak mencakup role cluster atau konfigurasi managed.

## Blocker deployment

1. Cocokkan fingerprint ACL dari file bukti production yang lengkap dengan hasil lokal. Review ACL schema, role, membership, history, dan semantik arsip sebelum menyetujui pin. Mode `Preflight` berhenti sebelum prompt atau koneksi selama approval kosong.
2. Tutup atau mitigasi jendela paparan lintas migrasi. Setelah hanya migrasi M5A pertama di-commit pada fixture, kesebelas tabel sudah memberi delapan privilege kepada `anon` dan `authenticated`, sementara RLS masih nonaktif. Migrasi M5A kedua mencabut hak tersebut, memberi kembali `SELECT` terbatas owner kepada `authenticated`, dan mengaktifkan FORCE RLS. Rehearse atomicity dua migrasi beserta pencatatan history sebelum mengandalkan metode deployment. Jika jalur itu tidak tersedia, penutupan Data API sementara memerlukan persetujuan tersendiri.
3. Review `service_role` secara eksplisit. Di fixture, role ini mempertahankan hak pada 11 tabel, memiliki `EXECUTE` pada kedua RPC, dan dimodelkan dengan `BYPASSRLS`. `PUBLIC` dan `anon` kehilangan akses tabel dan RPC setelah lima migrasi. Role sync memakai fixed search path dan scoped grants. Konfirmasi atribut efektif production dan ulangi uji HTTP yang relevan pada fixture yang disetujui.

## Melanjutkan dari workstation yang sama

Buka root CashFlow yang sama di Antigravity agar worktree dan tooling lokal tetap tersedia. Setelah koordinator mereview prosedur, jalankan mode evidence baca saja dari PowerShell.

```powershell
& '.\.tooling\Invoke-M8A3bFinalAclPreflight.ps1' -Mode Evidence
```

Masukkan password hanya melalui secure prompt. Skrip menyimpan JSON lengkap dan SHA-256 pendamping pada direktori privat di luar Git. Kirim bukti melalui jalur review privat yang disetujui. GitHub hanya memuat dokumen handoff dan audit. Checkout baru dari GitHub membutuhkan salinan private tooling yang disetujui untuk menjalankan diagnostik.

Rujukan lokal berada di `.tooling/M8A3B_FINAL_ACL_SECURITY_VALIDATION.md` dan `.tooling/m8a3b-local-differential/final-acl-result.json`. Handoff ini tidak memberi otorisasi deployment, perubahan Supabase hosted, perubahan policy production, atau publikasi release.
