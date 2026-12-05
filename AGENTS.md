# CashFlow agent rules

- Before architectural work, read `docs/PROJECT_CONTEXT.md`, `docs/ARCHITECTURE.md`, `docs/BUSINESS_RULES.md`, `docs/DATABASE_SCHEMA.md`, `docs/SYNC_SPECIFICATION.md` and the relevant milestone in `docs/TASKS.md`.
- Follow `design/CashFlow.figcraft`, `docs/DESIGN_TOKENS.md` and `docs/NAVIGATION.md`. Preserve Indonesian UI, integer IDR, semantic light/dark themes and the five visual nav items. Tambah is a modal action over four branches, not a FAB or fifth branch.
- Use feature-first Flutter structure. Separate presentation, application, domain and data where useful; avoid empty layers, unnecessary dependencies and premature abstraction.
- Never store or calculate money using floating point. Enforce documented integer limits, dates, rounding and archive behavior.
- Financial writes must be atomic. Commit the domain mutation and durable outbox together. Prevent duplicate commands with stable operation IDs.
- A transfer has one canonical record with optional fee. Its principal is neither income nor expense; count its fee once as expense. Do not add duplicate debit/credit/fee transaction rows.
- Archive wallets/categories without removing history. Do not reset a database or discard pending changes to fix an error.
- Scope every local/remote operation to the authenticated owner. Dispose old account providers/routes/DB handles on account switch; prevent stale-response and cached-data leakage.
- Apply RLS and explicit privileged-RPC owner checks to user-owned cloud data. Never hardcode credentials, tokens or private keys; never ship the Supabase service-role key.
- Sync must be idempotent, version checked and cursor safe. Never silently overwrite conflicting financial records. Local-save success is not cloud success.
- Reuse Flutter widgets and semantic tokens. Include loading, empty, validation, error, offline and accessibility states; preserve 48-pixel targets.
- Keep to approved MVP scope. Follow M0–M7; do not enable incomplete cloud synchronization to meet a deadline.
- After implementation, run formatting, analysis and relevant tests/build checks. Record actual results, failures and skipped conditions; do not fabricate verification.
- Keep documentation consistent with the final behavior. Do not execute production migrations, publish or perform destructive work unless the task authorizes it.
