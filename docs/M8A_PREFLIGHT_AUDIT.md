# CashFlow M8A.1 — Production preflight audit

**26 December 2026 · PASS · GO for M8A.2 provisioning review only.** The repository and protected files matched baseline. Provisioning requires a separate authorized M8A.2 execution. Production migration deployment, production sync enablement, and release publication remain pending their own gates.

## Repository baseline

| Check | Observed |
| --- | --- |
| Repository | `https://github.com/restufrmnsyh/CashFlow.git` |
| Initial branch | `main` |
| Initial `HEAD`, cached `origin/main`, and GitHub `refs/heads/main` | `5255fd1185f2a4feed43b3f7cee111804cf9da15` |
| Remote verification | `git ls-remote --exit-code origin refs/heads/main` succeeded |
| Ahead/behind | `0/0` on `main` against `origin/main` |
| Existing branch refs before the audit | Local `main` and remote-tracking `origin/main` |
| Working tree before changes | Clean, including untracked paths |
| Development branch | Created and checked out local `m8a/production-infrastructure` at the same SHA with no upstream |
| App version | `1.0.0+1` from `mobile/pubspec.yaml` |

Reviewed the project instructions, [project context](PROJECT_CONTEXT.md), [architecture](ARCHITECTURE.md), [financial rules](BUSINESS_RULES.md), [database schema](DATABASE_SCHEMA.md), [sync specification](SYNC_SPECIFICATION.md), [milestones](TASKS.md), [testing ledger](TESTING.md), [M7 release readiness](M7_RELEASE_READINESS.md), [README](../README.md), and [changelog](../CHANGELOG.md). The M8 brief adopts production Option C and a signed APK on GitHub Releases with a README download link. References to Google Play and an AAB in the prior release backlog are historical. The current brief reports a previous offline gate of 396 passed, 0 failed, and 15 skipped. The M7 report records 389 passed, 0 failed, and 15 skipped for its earlier `69a5a3f` checkpoint. This preflight did not rerun builds or tests.

## Protected-file checksum ledger

All **17/17** paths have a working-tree Git blob identity matching the baseline after Git clean filters. Baseline SHA-256 was computed over raw `git cat-file blob` bytes. Checkout SHA-256 was computed over the actual files. `git ls-files --eol` showed repository LF and checkout CRLF for the 16 text paths. The FigCraft file matched byte for byte.

| Path | Baseline and filtered checkout Git blob | Baseline SHA-256 | Windows checkout SHA-256 |
| --- | --- | --- | --- |
| `design/CashFlow.figcraft` | `459a7fcf719544e72b4c32fd87dcba6b4343786a` | `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` | `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6` |
| `mobile/pubspec.yaml` | `81af5c6ff6f4892b1b1e5c8ae60b13a77c00dee2` | `2cb024fee18734da82f6495ac3c817acf8b8487065dace300061a9791e85b6cf` | `dbb98cac012315c6d47e7fa5303a2087271b2799bac600466f6f16438e773804` |
| `mobile/pubspec.lock` | `7246b36a6770c07e6e5551b1fcb64d4e6bcc6abc` | `83187c6dd0bcfc7cf2cfbee69b4f1efc3c9f71601ce55ef268e951437a82e5ca` | `3235115a8126df735a9e58afefa16b8fe93b01208a6835075ad1604c16be3666` |
| `mobile/lib/core/database/app_database.dart` | `b5f430c87c57abfb3e914ea3fba8a623baa52cb0` | `e25e31f5a2f144d795e38ab021f403b1e7fa3edb1b56649e399c6f8b347626f1` | `1d3406d3a3138411129affeda244f53cc0eacba524d0a2e57683339fce7ccee1` |
| `mobile/lib/core/database/app_database.g.dart` | `601bafa7bad478669ce8c1c32307d63d93f5db38` | `8691bf8d06ac28ef330c0d6a6b629a3b8b3be3c9f615a9d8315ea5426c5d6b92` | `0dd85a22beacc7f161e2186bbf688913621c156f36f753969cd2e59d13924ea1` |
| `mobile/lib/core/database/schema_versions.dart` | `06fdb2f0ab5a7f849acdda2676f874f40982c2eb` | `f5d58740bf53de5f52c61a106736836ac2db8ebd926b3c9ef410c12b9195fa22` | `e749c4b52468b6218afcaa94be5562f2fca1bc8e4d94a7c6c972d42ccdfc7598` |
| `mobile/drift_schemas/drift_schema_v1.json` | `8fbacc65d00259d34ecc11b58ab93b169e3e247b` | `c190788be8b0204d23a862c7abe2863b459e0810664bc96ddcab6430e8858d97` | `86b93a2cd77964e65521a9c295202d49b8702a94b8f33d86c304b42890d5674b` |
| `mobile/lib/core/database/schema/domain_tables.drift` | `9923f20a114bb1b4c7b50e530ad8ff1269c3e21b` | `e216e6695dd28e7f2801d868021d6d3b49aa0e2e2daedc7577575df0239d7a99` | `87d96a2e2dd280a3a4c3f6f7395419e93cdff60f0fdfcb222488989a3e5206a4` |
| `mobile/lib/core/database/schema/financial_views.drift` | `7f51cb26d72844e24ededd30ca2493f14f588df3` | `bc2a1153b4579fe1f1d76e1a389f87d5a40a4fcdd8193f6cc95fec0e8e7ac1c1` | `5650f10b8cc2344f1e2f3ec4d6e6b028c59646816d71e8c619569f6d0cf49e95` |
| `mobile/lib/core/database/schema/sync_tables.drift` | `632572b28e6161eab9b037d2dfa8562d6d04b88c` | `4cb1c08281b6d4001cea667886a1a8b4351a0fb95e4aee63b169d211cdd85c85` | `b9a567322d92897b24d9a9579a455f4e9bbce5578a86d5d5513f26df316d8ac3` |
| `mobile/test/generated_migrations/schema.dart` | `f780cf8da46b183438e00fe3d97a036d9a49c881` | `a5ec1e0695d15892166bfebf6d4ba144581b9adf2da2d9a7772496bd941bc0dd` | `4dc2a60c362866e17d2c68f69dbbc24a358dbe7bfbf4184f678045b6380155c8` |
| `mobile/test/generated_migrations/schema_v1.dart` | `a221a433f105edba953d8b401f3009c16ddfa6ce` | `f5fee8dfb76d6fcdad8b312d92c6fa589bab90d5f45168820d2683ec8d683323` | `98a0b90decd0f4915bd1ee99c9ceeb383133ec546d431f28da627b6be8740eb2` |
| `supabase/migrations/20261208000001_m5a_cloud_schema.sql` | `2140e0172351433a82002de3e7c95d45cf75a417` | `fc44fcd9958d56bfb749c8cff7a743df71a1f4a5620b0a95e14c50dfb4e8d203` | `fd1f8b84aae0c7640509ecec923eb81271e156bf42be521f581df048522ad01c` |
| `supabase/migrations/20261208000002_m5a_rls_and_grants.sql` | `67a08328ef6144ca286a768aed65d689e2297465` | `7b063afc17b53420c59280ce78f04e98a953ea3fe7c010e634af0b9216d43b2f` | `d2e0edcd67206c9c76ca21a8c55df593cd2344c95ab2a7762cdf76bab06316ab` |
| `supabase/migrations/20261216000001_m6a_sync_push_rpc.sql` | `669a9eac543a10f5ac7188177a30e4f76c8efc1e` | `651e1d1156682fd9310c77fad12d533f4a594196b8f289db3e281327d847e9a5` | `1e7963c94301d9900c2ccb7686501c8e4bc6bf44ec22bcfb1fc8ee97b5fc62de` |
| `supabase/migrations/20261218000001_m6b_sync_pull_rpc.sql` | `d6ae462a1b266838dbf9469a0305c5cf147e67bc` | `43ef13fe2f76c541e215409a9f4ebcb46503a0c4dc75979ea4e4fd072398e858` | `0ec3f588da31f104594b61df276d1075142387eb49a974dc6c053b6fc6f433c2` |
| `supabase/migrations/20261221000001_m6c_sync_conflict_resolution.sql` | `78a8af3ef2c851d9c59d7595041724886264e988` | `62fa1454dfcbb8f20f000f0890a3ba349ca3594df1760fe8675c1d33d6a3f006` | `ce407ea3c1a2229db98ea0f827d9a39e6aeea26def2e994796896968bc4d400b` |

The FigCraft SHA-256 matches [DESIGN_FREEZE](DESIGN_FREEZE.md). Both M5A migrations match the canonical hashes in [M5B final verification](M5B_FINAL_VERIFICATION.md). The M6C migration matches its [implementation record](M6C_CONFLICT_RESOLUTION.md). The M5C onboarding document gives a different historical digest for the second M5A migration. Its current bytes match Git and the independently documented M5B digest, so this is a documentation discrepancy. The other entries use the verified baseline blobs as their checksum reference.

## Toolchain and linkage

| Tool | Observed on the Windows workstation |
| --- | --- |
| Flutter | Stable 3.50.1, revision `ae9b586f34`, under `.tooling/flutter` |
| Dart | Stable 3.14.0, Windows x64, bundled with Flutter |
| Git | 2.47.1.windows.1 |
| Java / JDK | Java and `javac` 22.0.2. The Android app explicitly targets Java/Kotlin 17 bytecode. |
| Android SDK | Project-local `.tooling/android-sdk`, platforms 35 and 36, build-tools 36.0.0, command-line tools 22.0 |
| ADB | 1.0.41, platform-tools build 37.0.3-16887417 |
| Docker | Executable not found on PATH or in the standard Docker Desktop installation path checked. Daemon status was not queried. |
| Supabase CLI | Executable not found on PATH, in inspected local tooling and shims, or in existing npm npx cache candidates. CLI version and `--help` could not be verified. |
| `psql` | Not found on PATH. |

`supabase/.temp/project-ref` and its parent directory were absent. This checkout has no verified CLI link to staging or production. The coordinator's separately reported hosted inventory shows staging `cashflow-staging` (`ccbskebmstxblwzcgaua`) as `ACTIVE_HEALTHY`, in `ap-southeast-1`, on PostgreSQL `17.12.0.002`, with migrations `20261208000001`, `20261208000002`, `20261216000001`, `20261218000001`, and `20261221000001` applied. The coordinator found no `cashflow-production` among the connected projects. These are supplied observations. This audit issued zero hosted database queries or mutations.

## Environment boundaries

| Target | Baseline behavior |
| --- | --- |
| Local | Debug defaults to `local` when `CASHFLOW_ENV` is unset. URLs must use localhost, `127.0.0.1`, or emulator host `10.0.2.2`. Release builds reject local. Local sync requires the matching opt-in. The local Supabase config exposes only `public`, targets PostgreSQL 17, uses local SMTP, and disables DB seed. |
| Staging | Explicit `CASHFLOW_ENV=staging` and HTTPS to the canonical staging host on port 443. Sync, including closed release candidates, requires the relevant M6A–M6D flag, exact Flutter owner authorization, and server allowlist approval. |
| Production | Non-debug defaults to `production` when the environment is omitted. The resolver requires a valid HTTPS URL and publishable-key input, rejects the known staging host, and has no staging fallback. Any other valid HTTPS host can pass URL syntax validation. For the future release, verify exact production ref and URL/key pairing at the build boundary. Push, pull, conflict resolution, and auto-sync are unconditionally denied by the baseline policy in production. Local-only onboarding bypass is denied in production and all release builds. Provisioning and credentials alone cannot enable the full production app flow. |

- `.env.example` is an M5A placeholder documenting `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Current builds also use `CASHFLOW_ENV`. Only the public project URL and publishable key are app inputs. Keep database, management, SMTP, service-role, and signing credentials in approved private storage.
- Verified Git ignore matches for `.env.local`, `*.local.json`, Supabase CLI link metadata, Android signing properties, build artifacts and `.tooling/`. A root file named `production.defines.json` has no matching ignore rule. Use an ignored path such as `.tooling/` or a filename ending in `.local.json` for private release inputs.
- The persisted session key includes the first hostname label, while the PKCE verifier key is shared by the app installation. The existing Android application ID and custom callback URI are shared between staging and future production builds. Include managed staging-to-production install and callback/session isolation checks before release. Keep the staging QA install and owner databases intact.
- Protect staging independently of the workstation. Record the new production project ref, reject the staging ref before any deployment, and verify the selected project in the deployment tool. Keep staging configuration, data, identities, credentials, and allowlist outside the production project.

## Static migration and security audit

| Migration | Findings |
| --- | --- |
| `20261208000001` | Creates eight owner-scoped domain tables and three public sync tables. Depends on Supabase `auth.users(id)` and FK creation permissions. Same-owner references, integer IDR bounds and restrictive deletion preserve ledger integrity. Plan account deletion and retention around the restrictive FKs. |
| `20261208000002` | Enables and forces RLS on all eleven tables. Explicitly revokes table access from `PUBLIC`, `anon`, and `authenticated`, then grants `SELECT` to `authenticated` with per-owner `auth.uid()` policies. No direct authenticated writes. Own-row reads have an RLS gate separate from the sync allowlist. |
| `20261216000001` | Adds private `cashflow_sync`, owner allowlist, admin-only invoker helpers, and push RPC. The writer role has scoped DML and forced owner RLS. The definer checks identity from PostgREST's JWT context and active owner authorization. It uses built-in `pg_catalog.sha256` and owner-serialized, version-checked mutations with durable receipts. |
| `20261218000001` | Adds pull RPC and a dedicated reader with column-level SELECT for allowlist, counter, and journal. Reader role attributes and existing memberships are checked. Owner authorization, a fixed high-water window, cursor and response bounds protect replay. No reader DML. |
| `20261221000001` | Replaces the existing push RPC with conflict handling, including `accept_remote`. Retains definer ownership, fixed search path, owner and allowlist checks, and explicit `authenticated` EXECUTE. The private conflict helper is not an app endpoint. |

**Data API compatibility.** The table grants and the two RPC EXECUTE grants explicitly opt in `authenticated`, so the app interfaces do not depend on legacy automatic table exposure. On the target project, verify Data API is enabled, expose `public` only for CashFlow, verify schema USAGE and the final table/RPC grants, and keep `cashflow_sync` out of the exposed schema list. RPC EXECUTE is callable by the authenticated role at the database boundary. The function body enforces the active-owner allowlist before sync operations. Test effective permissions at the endpoint after deployment. [Supabase exposure change](https://supabase.com/changelog/45329-breaking-change-tables-not-exposed-to-data-and-graphql-api-automatically) · [Securing the Data API](https://supabase.com/docs/guides/api/securing-your-api)

**Deployment checks.** The tested compatibility target is PostgreSQL 17 with Supabase Auth roles and PostgREST JWT context. Verify migration-runner authority for NOLOGIN role creation and membership, function ownership transfer, temporary CREATE grants, schema rights and Auth FK references. Confirm the private schema and role names are available on the target. M6A skips writer creation if the role already exists, so precheck the writer's attributes and memberships, including absence of SUPERUSER and BYPASSRLS. Check effective ACLs for inherited or direct grants, confirm anonymous/public clients cannot execute either RPC or reach private helpers, and keep client roles from having CREATE on schemas in privileged search paths. Verify these assumptions from catalog and API evidence in the authorized deployment phase. No app-specific extension install is required by the five migrations.

**Auth and operations.** Provision production-specific Auth URL and callback settings, SMTP with verified sender, Indonesian signup/recovery templates, six-digit OTP, confirmation, secure password change, current-password policy and password-changed notification. The checked-in CLI configuration is local and does not establish hosted settings. Confirm signup policy and rate limits before admitting users. Keep the sync allowlist empty at first. Define separately how production owners will become authorized and be revoked before enabling Option C. Select the production backup, restore, monitoring and rollback approach without copying staging data.

## Outstanding gates and M8A.2 handoff

1. Confirm production organization, region, plan/cost, project naming and backup/restore expectations with the coordinator. Provision only a separate empty production project when M8A.2 is authorized. Record its non-secret ref, region, database version and initial Data API/Auth settings.
2. Select an approved deployment workstation with a verified CLI, or another coordinator-approved deployment path targeting the exact production ref. In M8A.3, verify PostgreSQL 17 compatibility and pristine migration history, rehearse the five migrations in order, then audit grants and RLS, authorization and owner isolation, push/pull and Auth against authorized test accounts. Neither live compatibility nor production roles were verified here.
3. Leave production client changes and GitHub APK distribution to their scheduled phases. The existing staging RC is historical evidence. The public release needs a signed production APK, verified target, release checksum and README download link. Evaluate version/build number and staging upgrade behavior before publication.

**Final local scope:** one new report on the local development branch. No commit, push, remote branch, hosted project creation, hosted SQL, migration deployment, relink, or hosted mutation took place.
