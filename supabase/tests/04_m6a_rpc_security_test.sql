-- CashFlow M6A — Test 04: Push RPC Security, Canonical JSON/SHA-256 Parity &
-- Server-Side Financial / Versioning / Conflict / Idempotency Verification.
--
-- All RPC assertions execute strictly as `anon` or `authenticated` roles with
-- JWT sub claims (never superuser or service_role).

BEGIN;

SELECT plan(94);

-- ============================================================================
-- 1. Least-Privilege Definer Role, Private Schema & Function Grants Posture
-- ============================================================================
SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_roles
    WHERE rolname = 'cashflow_sync_writer'
      AND rolcanlogin = false
      AND rolsuper = false
      AND rolbypassrls = false
      AND rolcreatedb = false
      AND rolcreaterole = false
      AND rolreplication = false
  ),
  1,
  'cashflow_sync_writer is NOLOGIN, non-superuser, non-BYPASSRLS least-privilege role'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_auth_members m
    JOIN pg_roles r ON r.oid = m.roleid
    JOIN pg_roles member ON member.oid = m.member
    WHERE r.rolname = 'cashflow_sync_writer'
      AND member.rolname IN ('anon', 'authenticated', 'public')
  ),
  0,
  'anon, authenticated, and PUBLIC are NOT members of cashflow_sync_writer'
);

SELECT is(
  has_schema_privilege('anon', 'cashflow_sync', 'USAGE'),
  false,
  'anon has no USAGE privilege on private schema cashflow_sync'
);

SELECT is(
  has_schema_privilege('authenticated', 'cashflow_sync', 'USAGE'),
  false,
  'authenticated has no USAGE privilege on private schema cashflow_sync'
);

SELECT is(
  has_function_privilege('anon', 'public.push_sync_operation(jsonb)', 'EXECUTE'),
  false,
  'anon denied EXECUTE on public.push_sync_operation(jsonb)'
);

SELECT is(
  has_function_privilege('public', 'public.push_sync_operation(jsonb)', 'EXECUTE'),
  false,
  'PUBLIC denied EXECUTE on public.push_sync_operation(jsonb)'
);

SELECT is(
  has_function_privilege('authenticated', 'public.push_sync_operation(jsonb)', 'EXECUTE'),
  true,
  'authenticated granted EXECUTE on public.push_sync_operation(jsonb)'
);

SELECT is(
  (
    SELECT pg_get_userbyid(p.proowner)
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'push_sync_operation'
  ),
  'cashflow_sync_writer',
  'public.push_sync_operation is owned by cashflow_sync_writer'
);

SELECT is(
  (
    SELECT array_to_string(p.proconfig, ',')
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'push_sync_operation'
  ),
  'search_path=pg_catalog, public, cashflow_sync',
  'public.push_sync_operation has fixed safe search_path'
);

SELECT is(
  has_table_privilege('cashflow_sync_writer', 'public.sync_changes', 'UPDATE'),
  false,
  'cashflow_sync_writer has no UPDATE privilege on append-only sync_changes'
);

SELECT is(
  has_table_privilege('cashflow_sync_writer', 'public.sync_operation_receipts', 'DELETE'),
  false,
  'cashflow_sync_writer has no DELETE privilege on immutable sync_operation_receipts'
);

SELECT is(
  has_table_privilege('cashflow_sync_writer', 'public.transactions', 'DELETE'),
  false,
  'cashflow_sync_writer has no physical DELETE privilege on public.transactions'
);

-- Server-side rollout authorization allowlist posture (deny-by-default)
SELECT is(
  (SELECT count(*)::integer FROM cashflow_sync.sync_authorized_owners),
  0,
  'cashflow_sync.sync_authorized_owners is empty by default (no hardcoded UUIDs)'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'cashflow_sync'
      AND c.relname = 'sync_authorized_owners'
      AND c.relrowsecurity = true
      AND c.relforcerowsecurity = true
  ),
  1,
  'cashflow_sync.sync_authorized_owners has RLS enabled and forced'
);

SELECT is(
  (
    SELECT pg_get_userbyid(nspowner) <> 'cashflow_sync_writer'
    FROM pg_namespace
    WHERE nspname = 'cashflow_sync'
  ),
  true,
  'private schema cashflow_sync is owned by admin, never cashflow_sync_writer'
);

SELECT is(
  has_schema_privilege('cashflow_sync_writer', 'cashflow_sync', 'CREATE'),
  false,
  'cashflow_sync_writer has no CREATE privilege on private schema cashflow_sync'
);

SELECT is(
  has_table_privilege('anon', 'cashflow_sync.sync_authorized_owners', 'SELECT')
  OR has_table_privilege('anon', 'cashflow_sync.sync_authorized_owners', 'INSERT')
  OR has_table_privilege('anon', 'cashflow_sync.sync_authorized_owners', 'UPDATE')
  OR has_table_privilege('anon', 'cashflow_sync.sync_authorized_owners', 'DELETE'),
  false,
  'anon has zero privileges on cashflow_sync.sync_authorized_owners'
);

SELECT is(
  has_table_privilege('authenticated', 'cashflow_sync.sync_authorized_owners', 'SELECT')
  OR has_table_privilege('authenticated', 'cashflow_sync.sync_authorized_owners', 'INSERT')
  OR has_table_privilege('authenticated', 'cashflow_sync.sync_authorized_owners', 'UPDATE')
  OR has_table_privilege('authenticated', 'cashflow_sync.sync_authorized_owners', 'DELETE'),
  false,
  'authenticated has zero privileges on cashflow_sync.sync_authorized_owners'
);

SELECT is(
  has_table_privilege('cashflow_sync_writer', 'cashflow_sync.sync_authorized_owners', 'INSERT')
  OR has_table_privilege('cashflow_sync_writer', 'cashflow_sync.sync_authorized_owners', 'UPDATE')
  OR has_table_privilege('cashflow_sync_writer', 'cashflow_sync.sync_authorized_owners', 'DELETE'),
  false,
  'cashflow_sync_writer has zero write privileges on cashflow_sync.sync_authorized_owners'
);

SELECT is(
  has_column_privilege('cashflow_sync_writer', 'cashflow_sync.sync_authorized_owners', 'user_id', 'SELECT')
  AND has_column_privilege('cashflow_sync_writer', 'cashflow_sync.sync_authorized_owners', 'revoked_at', 'SELECT')
  AND NOT has_column_privilege('cashflow_sync_writer', 'cashflow_sync.sync_authorized_owners', 'note', 'SELECT'),
  true,
  'cashflow_sync_writer has column-scoped SELECT ONLY on (user_id, revoked_at)'
);

SELECT is(
  has_function_privilege('anon', 'cashflow_sync.authorize_sync_owner(uuid, text)', 'EXECUTE')
  OR has_function_privilege('authenticated', 'cashflow_sync.authorize_sync_owner(uuid, text)', 'EXECUTE')
  OR has_function_privilege('cashflow_sync_writer', 'cashflow_sync.authorize_sync_owner(uuid, text)', 'EXECUTE'),
  false,
  'anon, authenticated, and cashflow_sync_writer denied EXECUTE on authorize_sync_owner'
);

SELECT is(
  has_function_privilege('anon', 'cashflow_sync.revoke_sync_owner(uuid, text)', 'EXECUTE')
  OR has_function_privilege('authenticated', 'cashflow_sync.revoke_sync_owner(uuid, text)', 'EXECUTE')
  OR has_function_privilege('cashflow_sync_writer', 'cashflow_sync.revoke_sync_owner(uuid, text)', 'EXECUTE'),
  false,
  'anon, authenticated, and cashflow_sync_writer denied EXECUTE on revoke_sync_owner'
);

DO $$
BEGIN
  SET LOCAL ROLE cashflow_sync_writer;
  BEGIN
    INSERT INTO cashflow_sync.sync_authorized_owners (user_id, note)
    VALUES ('11111111-1111-4111-8111-111111111111', 'escalation');
    PERFORM set_config('m6a.writer_insert', 'allowed', true);
  EXCEPTION WHEN insufficient_privilege THEN
    PERFORM set_config('m6a.writer_insert', 'denied', true);
  END;
  RESET ROLE;
END $$;
SELECT is(
  current_setting('m6a.writer_insert'),
  'denied',
  'cashflow_sync_writer cannot self-authorize into sync_authorized_owners'
);

-- ============================================================================
-- 2. Cross-Runtime Canonical JSON & SHA-256 Golden Vectors (Dart <-> PG 17)
-- ============================================================================

-- Verify key ordering uses UTF-8 byte order (COLLATE "C"), NOT jsonb length-first.
SELECT is(
  cashflow_sync.canonical_json('{"z":1,"aa":2,"id":"u","accounting_timezone":"Asia/Jakarta"}'::jsonb),
  '{"aa":2,"accounting_timezone":"Asia/Jakarta","id":"u","z":1}',
  'canonical_json sorts object keys by UTF-8 byte order with zero spaces'
);

-- Verify Indonesian Unicode, quotes, backslashes, newlines, tabs, emoji, integer boundaries.
SELECT is(
  cashflow_sync.canonical_json(
    '{"note":"Makan siang \"Soto\" \\ Rp35.000\nBaris 2\tOK 💸","max":1000000000000,"zero":0,"empty":"","nil":null,"flag":false}'::jsonb
  ),
  '{"empty":"","flag":false,"max":1000000000000,"nil":null,"note":"Makan siang \"Soto\" \\ Rp35.000\nBaris 2\tOK 💸","zero":0}',
  'canonical_json matches Dart jsonEncode escaping and integer formatting'
);

-- Verify NIST / exact SHA-256 golden vector for canonical empty object `{}`
-- sha256("{}") = 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a
SELECT is(
  cashflow_sync.sha256_canonical('{}'::jsonb),
  '44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a',
  'sha256_canonical({}) matches FIPS 180-4 golden vector'
);

-- Verify floating-point rejection inside canonical_json
SELECT throws_ok(
  $$ SELECT cashflow_sync.canonical_json('{"amount":35000.5}'::jsonb) $$,
  '22P02',
  'cashflow_floating_point_not_allowed',
  'canonical_json rejects floating-point numbers'
);

SELECT throws_ok(
  $$ SELECT cashflow_sync.canonical_json('{"amount":1e-2}'::jsonb) $$,
  '22P02',
  'cashflow_floating_point_not_allowed',
  'canonical_json rejects fractional scientific-notation numbers'
);

-- ============================================================================
-- 3. Seed Isolated Test Users in auth.users (Administrative Setup)
-- ============================================================================
INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'm6a-owner-a@example.test', now(), now()),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'm6a-owner-b@example.test', now(), now());

-- Precompute helper hashes as postgres before switching to anon/authenticated
CREATE TEMP TABLE _m6a_hashes (
  k text PRIMARY KEY,
  envelope jsonb NOT NULL
);

-- Helper DO block to construct valid hashed envelopes using the exact protocol core
DO $$
DECLARE
  v_entries jsonb := '[
    {
      "k": "w1_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000001",
      "et": "wallets",
      "id": "a1000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"archived_at":null,"color_key":"indigo","deleted_at":null,"icon_key":"cash","id":"a1000001-0000-4000-8000-000000000001","initial_balance":500000,"name":"Tunai","opened_on":"2026-10-01","type":"cash"}
    },
    {
      "k": "w2_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000002",
      "et": "wallets",
      "id": "a1000001-0000-4000-8000-000000000002",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"archived_at":null,"color_key":"green","deleted_at":null,"icon_key":"bank","id":"a1000001-0000-4000-8000-000000000002","initial_balance":1000000,"name":"Bank","opened_on":"2026-10-01","type":"bank"}
    },
    {
      "k": "profile_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000003",
      "et": "profiles",
      "id": "a2000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"accounting_timezone":"Asia/Jakarta","appearance":"light","currency":"IDR","deleted_at":null,"display_name":"Nadira","id":"a2000001-0000-4000-8000-000000000001","onboarding_completed_at":1732426200000}
    },
    {
      "k": "profile_dup_id",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000004",
      "et": "profiles",
      "id": "a2000001-0000-4000-8000-000000000099",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"accounting_timezone":"Asia/Jakarta","appearance":"dark","currency":"IDR","deleted_at":null,"display_name":"Dup","id":"a2000001-0000-4000-8000-000000000099","onboarding_completed_at":1732426200000}
    },
    {
      "k": "cat_food_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000005",
      "et": "categories",
      "id": "a3000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"archived_at":null,"color_key":"amber","deleted_at":null,"icon_key":"food","id":"a3000001-0000-4000-8000-000000000001","kind":"expense","name":"Makan","system_key":null}
    },
    {
      "k": "cat_fee_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000006",
      "et": "categories",
      "id": "a3000001-0000-4000-8000-000000000002",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"archived_at":null,"color_key":"indigo","deleted_at":null,"icon_key":"transfer","id":"a3000001-0000-4000-8000-000000000002","kind":"expense","name":"Biaya transfer","system_key":"transfer_fee"}
    },
    {
      "k": "cat_fee_dup",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000007",
      "et": "categories",
      "id": "a3000001-0000-4000-8000-000000000099",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"archived_at":null,"color_key":"indigo","deleted_at":null,"icon_key":"transfer","id":"a3000001-0000-4000-8000-000000000099","kind":"expense","name":"Biaya transfer 2","system_key":"transfer_fee"}
    },
    {
      "k": "tx_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000008",
      "et": "transactions",
      "id": "a4000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"amount":35000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Makan siang","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "tx_update_v1",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000009",
      "et": "transactions",
      "id": "a4000001-0000-4000-8000-000000000001",
      "act": "update",
      "bv": 1,
      "lr": 2,
      "p": {"amount":40000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Makan siang edited","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "tx_update_stale",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000010",
      "et": "transactions",
      "id": "a4000001-0000-4000-8000-000000000001",
      "act": "update",
      "bv": 1,
      "lr": 2,
      "p": {"amount":50000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Stale edit","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "tx_delete_v2",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000011",
      "et": "transactions",
      "id": "a4000001-0000-4000-8000-000000000001",
      "act": "delete",
      "bv": 2,
      "lr": 3,
      "p": {"amount":40000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":1732426300000,"id":"a4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Makan siang edited","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "tx_update_after_delete",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000012",
      "et": "transactions",
      "id": "a4000001-0000-4000-8000-000000000001",
      "act": "update",
      "bv": 2,
      "lr": 4,
      "p": {"amount":45000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Resurrect attempt","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "transfer_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000013",
      "et": "transfers",
      "id": "a5000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"amount":200000,"deleted_at":null,"destination_wallet_id":"a1000001-0000-4000-8000-000000000001","fee_amount":2500,"fee_category_id":"a3000001-0000-4000-8000-000000000002","id":"a5000001-0000-4000-8000-000000000001","negative_balance_confirmed":false,"note":"Tarik tunai","occurred_at":1795498200000,"occurred_on":"2026-11-24","source_wallet_id":"a1000001-0000-4000-8000-000000000002"}
    },
    {
      "k": "budget_create",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000014",
      "et": "budgets",
      "id": "a6000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a6000001-0000-4000-8000-000000000001","limit_amount":300000,"period_start":"2026-11-01"}
    },
    {
      "k": "budget_dup_id",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000015",
      "et": "budgets",
      "id": "a6000001-0000-4000-8000-000000000099",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a6000001-0000-4000-8000-000000000099","limit_amount":500000,"period_start":"2026-11-01"}
    },
    {
      "k": "sts_create_selected",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000016",
      "et": "safe_to_spend_configs",
      "id": "a7000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"deleted_at":null,"emergency_reserve":47500,"id":"a7000001-0000-4000-8000-000000000001","next_income_on":"2026-12-25","planned_obligations":300000,"selection_mode":"selected","wallet_ids":["a1000001-0000-4000-8000-000000000001","a1000001-0000-4000-8000-000000000002"]}
    },
    {
      "k": "sts_update_all_active",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000017",
      "et": "safe_to_spend_configs",
      "id": "a7000001-0000-4000-8000-000000000001",
      "act": "update",
      "bv": 1,
      "lr": 2,
      "p": {"deleted_at":null,"emergency_reserve":50000,"id":"a7000001-0000-4000-8000-000000000001","next_income_on":"2026-12-25","planned_obligations":250000,"selection_mode":"all_active","wallet_ids":[]}
    },
    {
      "k": "sts_delete_v2",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000018",
      "et": "safe_to_spend_configs",
      "id": "a7000001-0000-4000-8000-000000000001",
      "act": "delete",
      "bv": 2,
      "lr": 3,
      "p": {"deleted_at":1732426400000,"emergency_reserve":50000,"id":"a7000001-0000-4000-8000-000000000001","next_income_on":"2026-12-25","planned_obligations":250000,"selection_mode":"all_active","wallet_ids":[]}
    },
    {
      "k": "sts_reactivate_v3",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000019",
      "et": "safe_to_spend_configs",
      "id": "a7000001-0000-4000-8000-000000000001",
      "act": "update",
      "bv": 3,
      "lr": 4,
      "p": {"deleted_at":null,"emergency_reserve":10000,"id":"a7000001-0000-4000-8000-000000000001","next_income_on":"2026-12-30","planned_obligations":100000,"selection_mode":"selected","wallet_ids":["a1000001-0000-4000-8000-000000000001"]}
    },
    {
      "k": "cat_food_change_kind_while_referenced",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000020",
      "et": "categories",
      "id": "a3000001-0000-4000-8000-000000000001",
      "act": "update",
      "bv": 1,
      "lr": 2,
      "p": {"archived_at":null,"color_key":"amber","deleted_at":null,"icon_key":"food","id":"a3000001-0000-4000-8000-000000000001","kind":"income","name":"Makan","system_key":null}
    },
    {
      "k": "cat_fee_archive_denied",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000021",
      "et": "categories",
      "id": "a3000001-0000-4000-8000-000000000002",
      "act": "update",
      "bv": 1,
      "lr": 2,
      "p": {"archived_at":1732426500000,"color_key":"indigo","deleted_at":null,"icon_key":"transfer","id":"a3000001-0000-4000-8000-000000000002","kind":"expense","name":"Biaya transfer","system_key":"transfer_fee"}
    },
    {
      "k": "wallet_delete_referenced",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000022",
      "et": "wallets",
      "id": "a1000001-0000-4000-8000-000000000001",
      "act": "delete",
      "bv": 1,
      "lr": 2,
      "p": {"archived_at":null,"color_key":"indigo","deleted_at":1732426600000,"icon_key":"cash","id":"a1000001-0000-4000-8000-000000000001","initial_balance":500000,"name":"Tunai","opened_on":"2026-10-01","type":"cash"}
    },
    {
      "k": "op_id_reused_diff_payload",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000001",
      "et": "wallets",
      "id": "a1000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"archived_at":null,"color_key":"indigo","deleted_at":null,"icon_key":"cash","id":"a1000001-0000-4000-8000-000000000001","initial_balance":999999,"name":"Tampered","opened_on":"2026-10-01","type":"cash"}
    },
    {
      "k": "tx_jakarta_mismatch",
      "owner": "11111111-1111-4111-8111-111111111111",
      "op": "a0000001-0000-4000-8000-000000000023",
      "et": "transactions",
      "id": "a4000001-0000-4000-8000-000000000099",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"amount":10000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"a4000001-0000-4000-8000-000000000099","kind":"expense","negative_balance_confirmed":false,"note":"Bad tz","occurred_at":1795498200000,"occurred_on":"2026-11-23","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "owner_b_cross_wallet_tx",
      "owner": "22222222-2222-4222-8222-222222222222",
      "op": "b0000001-0000-4000-8000-000000000001",
      "et": "transactions",
      "id": "b4000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"amount":10000,"category_id":"a3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"b4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Steal A","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"a1000001-0000-4000-8000-000000000001"}
    },
    {
      "k": "owner_b_profile_without_wallet",
      "owner": "22222222-2222-4222-8222-222222222222",
      "op": "b0000001-0000-4000-8000-000000000002",
      "et": "profiles",
      "id": "b2000001-0000-4000-8000-000000000001",
      "act": "create",
      "bv": 0,
      "lr": 1,
      "p": {"accounting_timezone":"Asia/Jakarta","appearance":"light","currency":"IDR","deleted_at":null,"display_name":"Owner B","id":"b2000001-0000-4000-8000-000000000001","onboarding_completed_at":1732426200000}
    }
  ]'::jsonb;
  v_item jsonb;
  v_core jsonb;
  v_hash text;
  v_env jsonb;
BEGIN
  FOR v_item IN SELECT * FROM jsonb_array_elements(v_entries) LOOP
    v_core := jsonb_build_object(
      'protocol_version', 1,
      'entity_type', v_item->>'et',
      'entity_id', v_item->>'id',
      'action', v_item->>'act',
      'base_version', (v_item->>'bv')::bigint,
      'local_revision', (v_item->>'lr')::bigint,
      'payload', v_item->'p'
    );
    v_hash := cashflow_sync.sha256_canonical(v_core);
    v_env := jsonb_build_object(
      'protocol_version', 1,
      'operation_id', v_item->>'op',
      'owner_id', v_item->>'owner',
      'entity_type', v_item->>'et',
      'entity_id', v_item->>'id',
      'action', v_item->>'act',
      'base_version', (v_item->>'bv')::bigint,
      'local_revision', (v_item->>'lr')::bigint,
      'payload', v_item->'p',
      'payload_hash', v_hash
    );
    INSERT INTO _m6a_hashes (k, envelope) VALUES (v_item->>'k', v_env);
  END LOOP;
END
$$;

GRANT SELECT ON TABLE _m6a_hashes TO authenticated;

-- ============================================================================
-- 4. Anonymous & Unauthenticated Caller Rejection
-- ============================================================================
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok(
  $$ SELECT public.push_sync_operation('{}'::jsonb) $$,
  '42501',
  NULL,
  'anon denied calling public.push_sync_operation'
);

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok(
  $$ SELECT public.push_sync_operation('{}'::jsonb) $$,
  '42501',
  'Authentication required.',
  'authenticated without JWT sub denied calling public.push_sync_operation'
);

-- ============================================================================
-- 5. Owner A Envelopes, Protocol Checks & All 7 Root Entities
-- ============================================================================
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
  true
);

-- Forged owner_id rejected with 42501 even while allowlist is empty
SELECT throws_ok(
  $$ SELECT public.push_sync_operation(
       (SELECT envelope FROM _m6a_hashes WHERE k = 'owner_b_cross_wallet_tx')
     ) $$,
  '42501',
  'Owner identity mismatch.',
  'Owner A cannot forge Owner B owner_id in envelope'
);

-- Empty allowlist denies authenticated Owner A with matching JWT & owner_id
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'w1_create')))->>'reason',
  'sync_owner_not_authorized',
  'empty allowlist rejects authenticated Owner A with sync_owner_not_authorized'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_counters WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  0,
  'unauthorized push creates zero sync_counters rows'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_operation_receipts WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  0,
  'unauthorized push creates zero sync_operation_receipts rows'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_changes WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  0,
  'unauthorized push creates zero sync_changes rows'
);

SELECT is(
  (SELECT count(*)::integer FROM public.wallets WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  0,
  'unauthorized push creates zero domain wallet rows'
);

-- Database administrator authorizes disposable local Owner A
RESET ROLE;
SELECT cashflow_sync.authorize_sync_owner(
  '11111111-1111-4111-8111-111111111111',
  'pgtap-disposable-owner-a'
);
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
  true
);

-- Unsupported protocol version rejected without mutating counters
SELECT is(
  (public.push_sync_operation(
    (SELECT envelope || '{"protocol_version":99}'::jsonb FROM _m6a_hashes WHERE k = 'w1_create')
  ))->>'reason',
  'unsupported_protocol_version',
  'unsupported protocol_version is rejected'
);

-- Tampered payload / hash mismatch rejected
SELECT is(
  (public.push_sync_operation(
    (SELECT jsonb_set(envelope, '{payload,name}', '"Tampered"'::jsonb) FROM _m6a_hashes WHERE k = 'w1_create')
  ))->>'reason',
  'payload_hash_mismatch',
  'tampered payload fails server-side SHA-256 recomputation'
);

-- Mutating action to accept_remote without matching canonical hash fails hash verification
SELECT is(
  (public.push_sync_operation(
    (SELECT envelope || '{"action":"accept_remote"}'::jsonb FROM _m6a_hashes WHERE k = 'w1_create')
  ))->>'reason',
  'payload_hash_mismatch',
  'mutating action to accept_remote without recomputing canonical hash fails verification'
);

-- Push Wallet 1 (create -> version 1, seq 1)
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'w1_create')))->>'outcome',
  'accepted',
  'Owner A wallet 1 create accepted'
);

SELECT is(
  (SELECT last_seq FROM public.sync_counters WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  1::bigint,
  'sync_counters.last_seq incremented to 1'
);

-- Idempotent replay of exact same operation_id + hash returns exact receipt without advancing seq
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'w1_create')))->>'seq',
  '1',
  'idempotent replay of wallet 1 create returns original seq 1'
);

SELECT is(
  (SELECT last_seq FROM public.sync_counters WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  1::bigint,
  'idempotent replay does not advance sync_counters.last_seq'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_changes WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  1,
  'idempotent replay does not duplicate sync_changes rows'
);

-- Reusing operation_id with different payload is rejected without mutating domain/receipt
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'op_id_reused_diff_payload')))->>'reason',
  'operation_id_reused',
  'reusing operation_id with different payload is rejected as operation_id_reused'
);

SELECT is(
  (SELECT name FROM public.wallets WHERE id = 'a1000001-0000-4000-8000-000000000001'),
  'Tunai',
  'operation_id reuse leaves original wallet intact'
);

-- Push Wallet 2 (seq 2) & Profile (seq 3)
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'w2_create')))->>'seq',
  '2',
  'Owner A wallet 2 create accepted at seq 2'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'profile_create')))->>'seq',
  '3',
  'Owner A profile create with active wallet accepted at seq 3'
);

-- Distinct-ID profile collision -> durable unique conflict with existing_entity_id
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'profile_dup_id')))->>'reason',
  'unique',
  'distinct-ID profile create returns unique conflict'
);

SELECT is(
  (SELECT (response->>'existing_entity_id') FROM public.sync_operation_receipts WHERE operation_id = 'a0000001-0000-4000-8000-000000000004'),
  'a2000001-0000-4000-8000-000000000001',
  'profile unique conflict receipt includes existing_entity_id'
);

-- Push Categories (Makan + system transfer_fee) & test duplicate transfer_fee conflict
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'cat_food_create')))->>'outcome',
  'accepted',
  'Makan expense category accepted'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'cat_fee_create')))->>'outcome',
  'accepted',
  'system transfer_fee category accepted'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'cat_fee_dup')))->>'reason',
  'unique',
  'distinct-ID transfer_fee category create returns unique conflict'
);

SELECT is(
  (SELECT (response->>'existing_entity_id') FROM public.sync_operation_receipts WHERE operation_id = 'a0000001-0000-4000-8000-000000000007'),
  'a3000001-0000-4000-8000-000000000002',
  'transfer_fee unique conflict receipt returns existing system category ID'
);

-- System transfer_fee category cannot be archived
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'cat_fee_archive_denied')))->>'reason',
  'system_category_protected',
  'system transfer_fee category cannot be archived via RPC'
);

-- Transactions: create -> update -> stale update conflict -> delete -> post-delete conflict
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'tx_create')))->>'server_version',
  '1',
  'transaction create accepted at version 1'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'tx_update_v1')))->>'server_version',
  '2',
  'transaction update accepted at version 2'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'tx_update_stale')))->>'reason',
  'version',
  'stale transaction update returns version conflict'
);

SELECT is(
  (SELECT amount FROM public.transactions WHERE id = 'a4000001-0000-4000-8000-000000000001'),
  40000::bigint,
  'stale transaction update did not overwrite current server amount'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'tx_delete_v2')))->>'server_version',
  '3',
  'transaction tombstone delete accepted at version 3'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'tx_update_after_delete')))->>'reason',
  'deleted',
  'update against tombstoned transaction returns deleted conflict (no silent resurrection)'
);

-- Jakarta timezone mismatch rejected
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'tx_jakarta_mismatch')))->>'reason',
  'occurred_on_timezone_mismatch',
  'transaction with occurred_on inconsistent with Asia/Jakarta is rejected'
);

-- Category kind immutable once referenced
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'cat_food_change_kind_while_referenced')))->>'reason',
  'category_kind_immutable_when_referenced',
  'referenced category kind change is rejected'
);

-- Referenced wallet delete rejected
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'wallet_delete_referenced')))->>'reason',
  'wallet_referenced',
  'deleting referenced wallet is rejected'
);

-- Canonical transfer with fee: single transfers row, zero extra transactions rows
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'transfer_create')))->>'outcome',
  'accepted',
  'canonical transfer with fee accepted'
);

SELECT is(
  (SELECT count(*)::integer FROM public.transactions WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  1,
  'transfer with fee did NOT insert any duplicate debit/credit/fee transaction rows'
);

-- Budgets: create + distinct-ID unique conflict with existing_entity_id
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'budget_create')))->>'outcome',
  'accepted',
  'budget create accepted'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'budget_dup_id')))->>'reason',
  'unique',
  'distinct-ID duplicate active budget returns unique conflict'
);

SELECT is(
  (SELECT (response->>'existing_entity_id') FROM public.sync_operation_receipts WHERE operation_id = 'a0000001-0000-4000-8000-000000000015'),
  'a6000001-0000-4000-8000-000000000001',
  'budget unique conflict includes existing budget ID'
);

-- Safe-to-Spend aggregate + atomic safe_to_spend_wallets child membership
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'sts_create_selected')))->>'outcome',
  'accepted',
  'safe_to_spend_configs create (selected) accepted'
);

SELECT is(
  (SELECT count(*)::integer FROM public.safe_to_spend_wallets WHERE config_id = 'a7000001-0000-4000-8000-000000000001'),
  2,
  'safe_to_spend_wallets atomically populated with 2 selected wallets'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'sts_update_all_active')))->>'server_version',
  '2',
  'safe_to_spend_configs update to all_active accepted at version 2'
);

SELECT is(
  (SELECT count(*)::integer FROM public.safe_to_spend_wallets WHERE config_id = 'a7000001-0000-4000-8000-000000000001'),
  0,
  'safe_to_spend_wallets atomically cleared on switch to all_active'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'sts_delete_v2')))->>'server_version',
  '3',
  'safe_to_spend_configs reset tombstone accepted at version 3'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'sts_reactivate_v3')))->>'server_version',
  '4',
  'safe_to_spend_configs exact-version update reactivates owner single root at version 4'
);

SELECT is(
  (SELECT count(*)::integer FROM public.safe_to_spend_wallets WHERE config_id = 'a7000001-0000-4000-8000-000000000001'),
  1,
  'safe_to_spend_wallets repopulated atomically on reactivation'
);

-- Verify journal count equals sync_counters.last_seq with zero gaps
SELECT is(
  (SELECT count(*)::bigint FROM public.sync_changes WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  (SELECT last_seq FROM public.sync_counters WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  'Owner A sync_changes count matches sync_counters.last_seq with zero gaps'
);

-- ============================================================================
-- 6. Owner B Isolation & Cross-Owner Reference Rejection
-- ============================================================================
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',
  true
);

-- Unauthorized Owner B (not in allowlist) denied even with matching own JWT & owner_id
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'owner_b_profile_without_wallet')))->>'reason',
  'sync_owner_not_authorized',
  'unauthorized Owner B is rejected with sync_owner_not_authorized'
);

SELECT is(
  (
    (SELECT count(*)::integer FROM public.sync_counters WHERE user_id = '22222222-2222-4222-8222-222222222222')
    + (SELECT count(*)::integer FROM public.sync_operation_receipts WHERE user_id = '22222222-2222-4222-8222-222222222222')
  ),
  0,
  'unauthorized Owner B creates zero counters and zero receipts'
);

-- Authorize disposable Owner B to verify cross-owner FK & validation isolation
RESET ROLE;
SELECT cashflow_sync.authorize_sync_owner(
  '22222222-2222-4222-8222-222222222222',
  'pgtap-disposable-owner-b'
);
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',
  true
);

-- Owner B cannot reference Owner A wallet/category via RPC
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'owner_b_cross_wallet_tx')))->>'reason',
  'wallet_not_found',
  'Owner B referencing Owner A wallet is rejected as wallet_not_found (no data leak)'
);

-- Owner B cannot complete onboarding profile without an active wallet
SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'owner_b_profile_without_wallet')))->>'reason',
  'onboarding_requires_active_wallet',
  'profile onboarding_completed_at without active wallet is rejected'
);

-- Owner B still sees zero rows of Owner A across domain, journal, and receipts
SELECT is(
  (SELECT count(*)::integer FROM public.wallets),
  0,
  'Owner B sees 0 of Owner A wallets'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_changes),
  0,
  'Owner B sees 0 of Owner A sync_changes'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_operation_receipts WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  0,
  'Owner B sees 0 of Owner A sync_operation_receipts'
);

-- Direct client DML remains denied even after M6A migration
SELECT throws_ok(
  $$ INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
     VALUES ('b1000001-0000-4000-8000-000000000099', '22222222-2222-4222-8222-222222222222', 'Direct', 'cash', 0, '2026-10-01', 'cash', 'indigo', now(), now(), 1) $$,
  '42501',
  NULL,
  'authenticated direct INSERT on wallets remains denied in M6A'
);

SELECT throws_ok(
  $$ UPDATE public.sync_counters SET last_seq = 999 WHERE user_id = '22222222-2222-4222-8222-222222222222' $$,
  '42501',
  NULL,
  'authenticated direct UPDATE on sync_counters remains denied in M6A'
);

-- Authenticated clients cannot read the allowlist
SELECT throws_ok(
  $$ SELECT count(*) FROM cashflow_sync.sync_authorized_owners $$,
  '42501',
  NULL,
  'authenticated cannot read cashflow_sync.sync_authorized_owners'
);

-- Revocation: admin revokes Owner A; replay and new pushes are denied
RESET ROLE;
SELECT set_config(
  'm6a.journal_before',
  (SELECT count(*)::text FROM public.sync_changes WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  true
);
SELECT cashflow_sync.revoke_sync_owner('11111111-1111-4111-8111-111111111111', 'pgtap-revoke');
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
  true
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'w1_create')))->>'reason',
  'sync_owner_not_authorized',
  'revoked Owner A idempotent replay is denied with sync_owner_not_authorized'
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'op_id_reused_diff_payload')))->>'reason',
  'sync_owner_not_authorized',
  'revoked Owner A new push is denied with sync_owner_not_authorized'
);

RESET ROLE;
SELECT is(
  (SELECT count(*)::text FROM public.sync_changes WHERE user_id = '11111111-1111-4111-8111-111111111111'),
  current_setting('m6a.journal_before'),
  'revoked pushes leave the sync journal unchanged'
);

-- Writer cannot revoke or authorize
DO $$
BEGIN
  SET LOCAL ROLE cashflow_sync_writer;
  BEGIN
    PERFORM cashflow_sync.revoke_sync_owner('22222222-2222-4222-8222-222222222222', 'escalation');
    PERFORM set_config('m6a.writer_revoke', 'allowed', true);
  EXCEPTION WHEN insufficient_privilege THEN
    PERFORM set_config('m6a.writer_revoke', 'denied', true);
  END;
  RESET ROLE;
END $$;
SELECT is(
  current_setting('m6a.writer_revoke'),
  'denied',
  'cashflow_sync_writer cannot revoke owners'
);

-- Reauthorization restores replay with the identical receipt and no new seq
SELECT cashflow_sync.authorize_sync_owner('11111111-1111-4111-8111-111111111111', 'pgtap-reauthorize');
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
  true
);

SELECT is(
  (public.push_sync_operation((SELECT envelope FROM _m6a_hashes WHERE k = 'w1_create')))->>'seq',
  '1',
  'reauthorized Owner A replay returns the original receipt seq 1'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',
  true
);

-- Envelope byte-size cap (> 64 KiB) rejected before recursive canonical hashing
SELECT is(
  (public.push_sync_operation(
    jsonb_build_object(
      'protocol_version', 1,
      'operation_id', '99999999-0000-4000-8000-000000000098',
      'entity_type', 'wallets',
      'entity_id', 'b1000001-0000-4000-8000-000000000098',
      'action', 'create',
      'base_version', 0,
      'local_revision', 1,
      'payload', jsonb_build_object('blob', repeat('x', 70000)),
      'payload_hash', repeat('0', 64)
    )
  ))->>'reason',
  'payload_too_large',
  'oversized envelope > 64 KiB rejected fail-closed with payload_too_large'
);

-- safe_to_spend_configs.wallet_ids exceeding 200 elements rejected cleanly
SELECT is(
  (
    WITH big_wallets AS (
      SELECT jsonb_agg(
        format('b1000001-0000-4000-8000-%012s', lpad(g::text, 12, '0'))
        ORDER BY g
      ) AS arr
      FROM generate_series(1, 201) AS g
    ),
    payload_obj AS (
      SELECT jsonb_build_object(
        'id', 'b6000001-0000-4000-8000-000000000099',
        'selection_mode', 'selected',
        'wallet_ids', arr,
        'planned_obligations', 0,
        'emergency_reserve', 0,
        'next_income_on', '2026-12-25',
        'deleted_at', NULL
      ) AS p
      FROM big_wallets
    ),
    core_obj AS (
      SELECT jsonb_build_object(
        'protocol_version', 1,
        'entity_type', 'safe_to_spend_configs',
        'entity_id', 'b6000001-0000-4000-8000-000000000099',
        'action', 'create',
        'base_version', 0,
        'local_revision', 1,
        'payload', p
      ) AS c,
      p
      FROM payload_obj
    )
    SELECT (public.push_sync_operation(
      jsonb_build_object(
        'protocol_version', 1,
        'operation_id', '99999999-0000-4000-8000-000000000099',
        'entity_type', 'safe_to_spend_configs',
        'entity_id', 'b6000001-0000-4000-8000-000000000099',
        'action', 'create',
        'base_version', 0,
        'local_revision', 1,
        'payload', p,
        'payload_hash', encode(sha256(convert_to(
          '{"action":"create","base_version":0,"entity_id":"b6000001-0000-4000-8000-000000000099","entity_type":"safe_to_spend_configs","local_revision":1,"payload":{"deleted_at":null,"emergency_reserve":0,"id":"b6000001-0000-4000-8000-000000000099","next_income_on":"2026-12-25","planned_obligations":0,"selection_mode":"selected","wallet_ids":['
          || (SELECT string_agg('"' || (elem #>> '{}') || '"', ',' ORDER BY ord) FROM jsonb_array_elements(p->'wallet_ids') WITH ORDINALITY AS t(elem, ord))
          || ']},"protocol_version":1}',
          'UTF8'
        )), 'hex')
      )
    ))->>'reason'
    FROM core_obj
  ),
  'wallet_ids_too_many',
  'safe_to_spend_configs wallet_ids > 200 elements rejected with wallet_ids_too_many'
);

SELECT * FROM finish();

ROLLBACK;
