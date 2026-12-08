-- CashFlow M5A — Row-Level Security & Least-Privilege Grants
-- Authoritative contracts:
--   docs/DATABASE_SCHEMA.md (RLS and authorization)
--   docs/SYNC_SPECIFICATION.md (No direct client DML)
--
-- Security posture (defense in depth):
--   1. RLS is enabled and forced on all 11 cloud tables.
--   2. ALL privileges are revoked from PUBLIC, anon, and authenticated on all
--      11 tables (overriding Supabase default schema-level grants).
--   3. Only SELECT is granted to authenticated, strictly gated by an owner-scoped
--      RLS policy checking `(SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid())`.
--   4. Zero privileges and zero policies are granted to anon.
--   5. Zero INSERT/UPDATE/DELETE privileges and zero DML policies are granted
--      to authenticated or anon; all cloud mutations must go through audited
--      transactional RPCs introduced in M6A.
--   6. No public financial views and no SECURITY DEFINER RPCs are created in M5A.

-- ============================================================================
-- 1. Enable & Force Row-Level Security on All 11 Cloud Tables
-- ============================================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles FORCE ROW LEVEL SECURITY;

ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallets FORCE ROW LEVEL SECURITY;

ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories FORCE ROW LEVEL SECURITY;

ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions FORCE ROW LEVEL SECURITY;

ALTER TABLE public.transfers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transfers FORCE ROW LEVEL SECURITY;

ALTER TABLE public.budgets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.budgets FORCE ROW LEVEL SECURITY;

ALTER TABLE public.safe_to_spend_configs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.safe_to_spend_configs FORCE ROW LEVEL SECURITY;

ALTER TABLE public.safe_to_spend_wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.safe_to_spend_wallets FORCE ROW LEVEL SECURITY;

ALTER TABLE public.sync_counters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_counters FORCE ROW LEVEL SECURITY;

ALTER TABLE public.sync_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_changes FORCE ROW LEVEL SECURITY;

ALTER TABLE public.sync_operation_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_operation_receipts FORCE ROW LEVEL SECURITY;

-- ============================================================================
-- 2. Statement-Level Least-Privilege Grants
--    Revoke all table privileges from PUBLIC, anon, and authenticated;
--    grant SELECT only to authenticated.
-- ============================================================================

REVOKE ALL PRIVILEGES ON TABLE
  public.profiles,
  public.wallets,
  public.categories,
  public.transactions,
  public.transfers,
  public.budgets,
  public.safe_to_spend_configs,
  public.safe_to_spend_wallets,
  public.sync_counters,
  public.sync_changes,
  public.sync_operation_receipts
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE
  public.profiles,
  public.wallets,
  public.categories,
  public.transactions,
  public.transfers,
  public.budgets,
  public.safe_to_spend_configs,
  public.safe_to_spend_wallets,
  public.sync_counters,
  public.sync_changes,
  public.sync_operation_receipts
TO authenticated;

-- ============================================================================
-- 3. Owner-Scoped SELECT Policies (authenticated only; zero anon/DML policies)
-- ============================================================================

CREATE POLICY profiles_select_own
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY wallets_select_own
  ON public.wallets
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY categories_select_own
  ON public.categories
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY transactions_select_own
  ON public.transactions
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY transfers_select_own
  ON public.transfers
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY budgets_select_own
  ON public.budgets
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY safe_to_spend_configs_select_own
  ON public.safe_to_spend_configs
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY safe_to_spend_wallets_select_own
  ON public.safe_to_spend_wallets
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY sync_counters_select_own
  ON public.sync_counters
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY sync_changes_select_own
  ON public.sync_changes
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));

CREATE POLICY sync_operation_receipts_select_own
  ON public.sync_operation_receipts
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) IS NOT NULL AND user_id = (SELECT auth.uid()));
