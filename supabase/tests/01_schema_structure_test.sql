-- CashFlow M5A — Test 01: Cloud Schema Structure, Boundaries, Indexes, RLS & Grants
-- Verifies exact table/column/index/RLS/grant posture against docs/DATABASE_SCHEMA.md.

BEGIN;

SELECT plan(82);

-- ============================================================================
-- 1. Exact 11 cloud tables exist in public
-- ============================================================================
SELECT has_table('public', 'profiles', 'public.profiles exists');
SELECT has_table('public', 'wallets', 'public.wallets exists');
SELECT has_table('public', 'categories', 'public.categories exists');
SELECT has_table('public', 'transactions', 'public.transactions exists');
SELECT has_table('public', 'transfers', 'public.transfers exists');
SELECT has_table('public', 'budgets', 'public.budgets exists');
SELECT has_table('public', 'safe_to_spend_configs', 'public.safe_to_spend_configs exists');
SELECT has_table('public', 'safe_to_spend_wallets', 'public.safe_to_spend_wallets exists');
SELECT has_table('public', 'sync_counters', 'public.sync_counters exists');
SELECT has_table('public', 'sync_changes', 'public.sync_changes exists');
SELECT has_table('public', 'sync_operation_receipts', 'public.sync_operation_receipts exists');

-- ============================================================================
-- 2. Device-only Drift tables MUST NOT exist in cloud public schema
-- ============================================================================
SELECT hasnt_table('public', 'entity_sync_state', 'device-only entity_sync_state absent from cloud');
SELECT hasnt_table('public', 'sync_outbox', 'device-only sync_outbox absent from cloud');
SELECT hasnt_table('public', 'outbox_dependencies', 'device-only outbox_dependencies absent from cloud');
SELECT hasnt_table('public', 'sync_checkpoints', 'device-only sync_checkpoints absent from cloud');
SELECT hasnt_table('public', 'sync_conflicts', 'device-only sync_conflicts absent from cloud');

-- ============================================================================
-- 3. No public financial views, no password column, no balance cache, no RPCs
-- ============================================================================
SELECT hasnt_view('public', 'wallet_movements', 'wallet_movements view not exposed publicly in M5A');
SELECT hasnt_view('public', 'expense_events', 'expense_events view not exposed publicly in M5A');
SELECT hasnt_view('public', 'activity_events', 'activity_events view not exposed publicly in M5A');

SELECT hasnt_column('public', 'profiles', 'password', 'profiles has no password column');
SELECT hasnt_column('public', 'profiles', 'password_hash', 'profiles has no password_hash column');
SELECT hasnt_column('public', 'wallets', 'balance', 'wallets has no cached balance column');

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef = true
      AND p.proname NOT IN ('push_sync_operation', 'pull_sync_changes')
  ),
  0,
  'only allowlisted SECURITY DEFINER RPCs (push_sync_operation, pull_sync_changes) exist in public schema'
);

-- ============================================================================
-- 4. Key column types (bigint money/versions, timestamptz(3), date, uuid, jsonb)
-- ============================================================================
SELECT col_type_is('public', 'wallets', 'initial_balance', 'bigint', 'wallets.initial_balance is bigint');
SELECT col_type_is('public', 'transactions', 'amount', 'bigint', 'transactions.amount is bigint');
SELECT col_type_is('public', 'transfers', 'amount', 'bigint', 'transfers.amount is bigint');
SELECT col_type_is('public', 'transfers', 'fee_amount', 'bigint', 'transfers.fee_amount is bigint');
SELECT col_type_is('public', 'budgets', 'limit_amount', 'bigint', 'budgets.limit_amount is bigint');
SELECT col_type_is('public', 'safe_to_spend_configs', 'planned_obligations', 'bigint', 'safe_to_spend_configs.planned_obligations is bigint');
SELECT col_type_is('public', 'safe_to_spend_configs', 'emergency_reserve', 'bigint', 'safe_to_spend_configs.emergency_reserve is bigint');
SELECT col_type_is('public', 'transactions', 'occurred_at', 'timestamp(3) with time zone', 'transactions.occurred_at is timestamptz(3)');
SELECT col_type_is('public', 'transactions', 'occurred_on', 'date', 'transactions.occurred_on is date');
SELECT col_type_is('public', 'sync_changes', 'payload', 'jsonb', 'sync_changes.payload is jsonb');
SELECT col_type_is('public', 'sync_operation_receipts', 'response', 'jsonb', 'sync_operation_receipts.response is jsonb');

-- ============================================================================
-- 5. Expected indexes exist (including partial unique & active-row filtered)
-- ============================================================================
SELECT has_index('public', 'profiles', 'idx_profiles_user_deleted', 'idx_profiles_user_deleted exists');
SELECT has_index('public', 'wallets', 'idx_wallets_user_deleted', 'idx_wallets_user_deleted exists');
SELECT has_index('public', 'wallets', 'idx_wallets_user_archived_deleted', 'idx_wallets_user_archived_deleted exists');
SELECT has_index('public', 'categories', 'idx_categories_user_deleted', 'idx_categories_user_deleted exists');
SELECT has_index('public', 'categories', 'idx_categories_user_kind_archived_deleted', 'idx_categories_user_kind_archived_deleted exists');
SELECT has_index('public', 'categories', 'uq_categories_user_system_key', 'uq_categories_user_system_key partial unique index exists');
SELECT has_index('public', 'transactions', 'idx_transactions_user_deleted', 'idx_transactions_user_deleted exists');
SELECT has_index('public', 'transactions', 'idx_transactions_user_occurred_id', 'idx_transactions_user_occurred_id exists');
SELECT has_index('public', 'transactions', 'idx_transactions_user_wallet_occurred', 'idx_transactions_user_wallet_occurred exists');
SELECT has_index('public', 'transactions', 'idx_transactions_user_category_occurred', 'idx_transactions_user_category_occurred exists');
SELECT has_index('public', 'transfers', 'idx_transfers_user_deleted', 'idx_transfers_user_deleted exists');
SELECT has_index('public', 'transfers', 'idx_transfers_user_source_occurred', 'idx_transfers_user_source_occurred exists');
SELECT has_index('public', 'transfers', 'idx_transfers_user_destination_occurred', 'idx_transfers_user_destination_occurred exists');
SELECT has_index('public', 'transfers', 'idx_transfers_user_occurred_id', 'idx_transfers_user_occurred_id exists');
SELECT has_index('public', 'budgets', 'idx_budgets_user_deleted', 'idx_budgets_user_deleted exists');
SELECT has_index('public', 'budgets', 'idx_budgets_user_period_deleted', 'idx_budgets_user_period_deleted exists');
SELECT has_index('public', 'budgets', 'uq_budgets_user_category_period_active', 'uq_budgets_user_category_period_active partial unique index exists');
SELECT has_index('public', 'safe_to_spend_configs', 'idx_safe_to_spend_configs_user_deleted', 'idx_safe_to_spend_configs_user_deleted exists');
SELECT has_index('public', 'safe_to_spend_wallets', 'idx_safe_to_spend_wallets_user_wallet', 'idx_safe_to_spend_wallets_user_wallet exists');

-- ============================================================================
-- 6. RLS enabled AND forced on all 11 tables
-- ============================================================================
SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname IN (
        'profiles', 'wallets', 'categories', 'transactions', 'transfers',
        'budgets', 'safe_to_spend_configs', 'safe_to_spend_wallets',
        'sync_counters', 'sync_changes', 'sync_operation_receipts'
      )
      AND c.relrowsecurity = true
      AND c.relforcerowsecurity = true
  ),
  11,
  'all 11 cloud tables have RLS enabled and forced'
);

-- ============================================================================
-- 7. Policy posture: exactly 11 SELECT policies for authenticated; 0 anon/public
--    or direct client DML policies (only internal NOLOGIN cashflow_sync_writer)
-- ============================================================================
SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_policies
    WHERE schemaname = 'public'
      AND cmd = 'SELECT'
      AND roles = ARRAY['authenticated']::name[]
  ),
  11,
  'exactly 11 authenticated SELECT RLS policies exist'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        'anon' = ANY(roles)
        OR 'public' = ANY(roles)
        OR ('authenticated' = ANY(roles) AND cmd <> 'SELECT')
      )
  ),
  0,
  'zero anon, public, or authenticated-DML RLS policies exist on public tables'
);

-- ============================================================================
-- 8. Privilege posture on all 11 tables:
--    anon has zero privileges; authenticated has SELECT only (no DML).
-- ============================================================================
SELECT table_privs_are('public', 'profiles', 'anon', ARRAY[]::text[], 'anon has no privileges on profiles');
SELECT table_privs_are('public', 'wallets', 'anon', ARRAY[]::text[], 'anon has no privileges on wallets');
SELECT table_privs_are('public', 'categories', 'anon', ARRAY[]::text[], 'anon has no privileges on categories');
SELECT table_privs_are('public', 'transactions', 'anon', ARRAY[]::text[], 'anon has no privileges on transactions');
SELECT table_privs_are('public', 'transfers', 'anon', ARRAY[]::text[], 'anon has no privileges on transfers');
SELECT table_privs_are('public', 'budgets', 'anon', ARRAY[]::text[], 'anon has no privileges on budgets');
SELECT table_privs_are('public', 'safe_to_spend_configs', 'anon', ARRAY[]::text[], 'anon has no privileges on safe_to_spend_configs');
SELECT table_privs_are('public', 'safe_to_spend_wallets', 'anon', ARRAY[]::text[], 'anon has no privileges on safe_to_spend_wallets');
SELECT table_privs_are('public', 'sync_counters', 'anon', ARRAY[]::text[], 'anon has no privileges on sync_counters');
SELECT table_privs_are('public', 'sync_changes', 'anon', ARRAY[]::text[], 'anon has no privileges on sync_changes');
SELECT table_privs_are('public', 'sync_operation_receipts', 'anon', ARRAY[]::text[], 'anon has no privileges on sync_operation_receipts');

SELECT table_privs_are('public', 'profiles', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on profiles');
SELECT table_privs_are('public', 'wallets', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on wallets');
SELECT table_privs_are('public', 'categories', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on categories');
SELECT table_privs_are('public', 'transactions', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on transactions');
SELECT table_privs_are('public', 'transfers', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on transfers');
SELECT table_privs_are('public', 'budgets', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on budgets');
SELECT table_privs_are('public', 'safe_to_spend_configs', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on safe_to_spend_configs');
SELECT table_privs_are('public', 'safe_to_spend_wallets', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on safe_to_spend_wallets');
SELECT table_privs_are('public', 'sync_counters', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on sync_counters');
SELECT table_privs_are('public', 'sync_changes', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on sync_changes');
SELECT table_privs_are('public', 'sync_operation_receipts', 'authenticated', ARRAY['SELECT'], 'authenticated has SELECT-only on sync_operation_receipts');

SELECT is(
  (
    SELECT count(*)::integer
    FROM unnest(ARRAY[
      'public.profiles',
      'public.wallets',
      'public.categories',
      'public.transactions',
      'public.transfers',
      'public.budgets',
      'public.safe_to_spend_configs',
      'public.safe_to_spend_wallets',
      'public.sync_counters',
      'public.sync_changes',
      'public.sync_operation_receipts'
    ]) AS t(tbl)
    WHERE has_table_privilege('public', tbl, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
  ),
  0,
  'PUBLIC pseudo-role has zero privileges on all 11 cloud tables'
);

-- Verify exact 11 tables exist in public (no unexpected extra tables)
SELECT is(
  (
    SELECT count(*)::integer
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),
  11,
  'exactly 11 base tables exist in public schema'
);

-- Verify zero views exist in public schema
SELECT is(
  (
    SELECT count(*)::integer
    FROM information_schema.views
    WHERE table_schema = 'public'
  ),
  0,
  'zero views exist in public schema'
);

-- Verify auth.users FK on profiles uses ON DELETE RESTRICT (confdeltype = 'r')
SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND c.contype = 'f'
      AND (c.confdeltype <> 'r' OR c.confupdtype <> 'r')
  ),
  0,
  'all foreign keys on public tables enforce ON UPDATE RESTRICT ON DELETE RESTRICT (no cascade)'
);

SELECT * FROM finish();

ROLLBACK;
