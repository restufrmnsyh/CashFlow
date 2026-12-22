-- CashFlow M6C — Test 06: Server Conflict Resolution (`accept_remote`) & Tombstone Restoration
-- Verifies additive M6C migration on PostgreSQL 17. All fixture data rolls back.

BEGIN;

SELECT plan(51);

-- ============================================================================
-- 1. Security & Privilege Posture of M6C Helper and Updated Push RPC
-- ============================================================================
SELECT is(
  (
    SELECT pg_catalog.pg_get_userbyid(p.proowner)::text
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'cashflow_sync' AND p.proname = 'handle_accept_remote'
  ),
  'cashflow_sync_writer',
  'cashflow_sync.handle_accept_remote is owned by cashflow_sync_writer'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'cashflow_sync.handle_accept_remote(uuid,uuid,text,text,uuid,bigint,timestamptz)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'cashflow_sync.handle_accept_remote(uuid,uuid,text,text,uuid,bigint,timestamptz)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'cashflow_sync_reader',
    'cashflow_sync.handle_accept_remote(uuid,uuid,text,text,uuid,bigint,timestamptz)',
    'EXECUTE'
  ),
  'cashflow_sync.handle_accept_remote is not executable by anon, authenticated, or reader'
);

SELECT ok(
  NOT has_schema_privilege('cashflow_sync_writer', 'public', 'CREATE')
  AND NOT has_schema_privilege('cashflow_sync_writer', 'cashflow_sync', 'CREATE'),
  'cashflow_sync_writer has zero CREATE privilege on public or cashflow_sync after M6C'
);

SELECT is(
  (
    SELECT pg_catalog.pg_get_userbyid(p.proowner)::text
    FROM pg_catalog.pg_proc p
    WHERE p.oid = 'public.push_sync_operation(jsonb)'::regprocedure
  ),
  'cashflow_sync_writer',
  'public.push_sync_operation remains owned by cashflow_sync_writer'
);

SELECT ok(
  NOT has_function_privilege('anon', 'public.push_sync_operation(jsonb)', 'EXECUTE')
  AND NOT has_function_privilege('cashflow_sync_reader', 'public.push_sync_operation(jsonb)', 'EXECUTE')
  AND has_function_privilege('authenticated', 'public.push_sync_operation(jsonb)', 'EXECUTE'),
  'public.push_sync_operation grants EXECUTE solely to authenticated'
);

-- ============================================================================
-- 2. Fixtures: Owner A (authorized) & Owner B (initially unauthorized)
-- ============================================================================
INSERT INTO auth.users (id, email)
VALUES
  ('c1111111-1111-4111-8111-111111111111', 'm6c-owner-a@example.test'),
  ('c2222222-2222-4222-8222-222222222222', 'm6c-owner-b@example.test')
ON CONFLICT (id) DO NOTHING;

SELECT cashflow_sync.authorize_sync_owner(
  'c1111111-1111-4111-8111-111111111111'::uuid,
  'm6c-pgtap-owner-a'
);

CREATE TEMP TABLE _m6c_env (
  k text PRIMARY KEY,
  envelope jsonb NOT NULL
);

CREATE OR REPLACE FUNCTION pg_temp.make_env(
  p_owner uuid,
  p_op uuid,
  p_entity_type text,
  p_entity_id uuid,
  p_action text,
  p_base_version bigint,
  p_local_revision bigint,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_core jsonb;
  v_hash text;
BEGIN
  v_core := jsonb_build_object(
    'protocol_version', 1,
    'entity_type', p_entity_type,
    'entity_id', p_entity_id::text,
    'action', p_action,
    'base_version', p_base_version,
    'local_revision', p_local_revision,
    'payload', p_payload
  );
  v_hash := cashflow_sync.sha256_canonical(v_core);
  RETURN jsonb_build_object(
    'protocol_version', 1,
    'operation_id', p_op::text,
    'owner_id', p_owner::text,
    'entity_type', p_entity_type,
    'entity_id', p_entity_id::text,
    'action', p_action,
    'base_version', p_base_version,
    'local_revision', p_local_revision,
    'payload', p_payload,
    'payload_hash', v_hash
  );
END;
$$;

GRANT SELECT ON _m6c_env TO authenticated;
GRANT EXECUTE ON FUNCTION pg_temp.make_env(uuid, uuid, text, uuid, text, bigint, bigint, jsonb) TO authenticated;

-- Seed all 7 domain roots for Owner A via official push RPC
INSERT INTO _m6c_env (k, envelope) VALUES
  ('w1_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000001',
    'wallets', 'd1000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"archived_at":null,"color_key":"indigo","deleted_at":null,"icon_key":"cash","id":"d1000001-0000-4000-8000-000000000001","initial_balance":500000,"name":"Tunai","opened_on":"2026-10-01","type":"cash"}'::jsonb
  )),
  ('w2_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000002',
    'wallets', 'd1000001-0000-4000-8000-000000000002', 'create', 0, 1,
    '{"archived_at":null,"color_key":"green","deleted_at":null,"icon_key":"bank","id":"d1000001-0000-4000-8000-000000000002","initial_balance":1000000,"name":"Bank","opened_on":"2026-10-01","type":"bank"}'::jsonb
  )),
  ('w3_unreferenced_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000003',
    'wallets', 'd1000001-0000-4000-8000-000000000003', 'create', 0, 1,
    '{"archived_at":null,"color_key":"amber","deleted_at":null,"icon_key":"wallet","id":"d1000001-0000-4000-8000-000000000003","initial_balance":0,"name":"Sementara","opened_on":"2026-10-01","type":"ewallet"}'::jsonb
  )),
  ('profile_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000004',
    'profiles', 'd2000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"accounting_timezone":"Asia/Jakarta","appearance":"light","currency":"IDR","deleted_at":null,"display_name":"Restu","id":"d2000001-0000-4000-8000-000000000001","onboarding_completed_at":1732426200000}'::jsonb
  )),
  ('cat_food_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000005',
    'categories', 'd3000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"archived_at":null,"color_key":"amber","deleted_at":null,"icon_key":"food","id":"d3000001-0000-4000-8000-000000000001","kind":"expense","name":"Makan","system_key":null}'::jsonb
  )),
  ('cat_fee_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000006',
    'categories', 'd3000001-0000-4000-8000-000000000002', 'create', 0, 1,
    '{"archived_at":null,"color_key":"indigo","deleted_at":null,"icon_key":"transfer","id":"d3000001-0000-4000-8000-000000000002","kind":"expense","name":"Biaya transfer","system_key":"transfer_fee"}'::jsonb
  )),
  ('cat_temp_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000007',
    'categories', 'd3000001-0000-4000-8000-000000000003', 'create', 0, 1,
    '{"archived_at":null,"color_key":"red","deleted_at":null,"icon_key":"shopping","id":"d3000001-0000-4000-8000-000000000003","kind":"expense","name":"Sementara","system_key":null}'::jsonb
  )),
  ('tx_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000008',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"amount":35000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Makan siang","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )),
  ('tr_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000009',
    'transfers', 'd5000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"amount":100000,"deleted_at":null,"destination_wallet_id":"d1000001-0000-4000-8000-000000000001","fee_amount":2500,"fee_category_id":"d3000001-0000-4000-8000-000000000002","id":"d5000001-0000-4000-8000-000000000001","negative_balance_confirmed":false,"note":"Tarik tunai","occurred_at":1795498200000,"occurred_on":"2026-11-24","source_wallet_id":"d1000001-0000-4000-8000-000000000002"}'::jsonb
  )),
  ('budget_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000010',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d6000001-0000-4000-8000-000000000001","limit_amount":300000,"period_start":"2026-11-01"}'::jsonb
  )),
  ('sts_create', pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'd0000001-0000-4000-8000-000000000011',
    'safe_to_spend_configs', 'd7000001-0000-4000-8000-000000000001', 'create', 0, 1,
    '{"deleted_at":null,"emergency_reserve":50000,"id":"d7000001-0000-4000-8000-000000000001","next_income_on":"2026-12-25","planned_obligations":100000,"selection_mode":"selected","wallet_ids":["d1000001-0000-4000-8000-000000000001"]}'::jsonb
  ));

-- Switch to authenticated Owner A and seed all 11 baseline operations
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"c1111111-1111-4111-8111-111111111111","role":"authenticated"}', true);

SELECT is(
  (
    SELECT count(*)::integer
    FROM _m6c_env e
    WHERE (public.push_sync_operation(e.envelope))->>'outcome' = 'accepted'
  ),
  11,
  'all 11 baseline seed operations accepted across all 7 domain roots'
);

SELECT is(
  (SELECT last_seq FROM public.sync_counters WHERE user_id = 'c1111111-1111-4111-8111-111111111111'),
  11::bigint,
  'baseline sync_counters.last_seq is 11 before accept_remote tests'
);

-- ============================================================================
-- 3. `accept_remote` across ALL 7 Domain Roots (zero domain/counter/journal change)
-- ============================================================================
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000001',
    'profiles', 'd2000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d2000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'outcome',
  'accepted',
  'accept_remote accepted for profiles at v1'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000002',
    'wallets', 'd1000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'outcome',
  'accepted',
  'accept_remote accepted for wallets at v1'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000003',
    'categories', 'd3000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d3000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'outcome',
  'accepted',
  'accept_remote accepted for categories at v1'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000004',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'outcome',
  'accepted',
  'accept_remote accepted for transactions at v1'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000005',
    'transfers', 'd5000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d5000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'outcome',
  'accepted',
  'accept_remote accepted for transfers at v1'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000006',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d6000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'outcome',
  'accepted',
  'accept_remote accepted for budgets at v1'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000007',
    'safe_to_spend_configs', 'd7000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d7000001-0000-4000-8000-000000000001"}'::jsonb
  )))->'server_snapshot'->'wallet_ids',
  '["d1000001-0000-4000-8000-000000000001"]'::jsonb,
  'accept_remote accepted for safe_to_spend_configs with full wallet_ids snapshot'
);

SELECT is(
  (SELECT (response->'seq') FROM public.sync_operation_receipts WHERE operation_id = 'e0000001-0000-4000-8000-000000000004'),
  'null'::jsonb,
  'accept_remote receipt has seq = null'
);

SELECT is(
  (SELECT last_seq FROM public.sync_counters WHERE user_id = 'c1111111-1111-4111-8111-111111111111'),
  11::bigint,
  'accept_remote across all 7 roots did NOT increment sync_counters.last_seq'
);

SELECT is(
  (SELECT count(*)::integer FROM public.sync_changes WHERE user_id = 'c1111111-1111-4111-8111-111111111111'),
  11,
  'accept_remote across all 7 roots created ZERO sync_changes journal entries'
);

SELECT is(
  (SELECT version FROM public.transactions WHERE id = 'd4000001-0000-4000-8000-000000000001'),
  1::bigint,
  'accept_remote did NOT mutate domain entity version'
);

-- ============================================================================
-- 4. `accept_remote` Validation, Conflict on Server Advance & Idempotent Replay
-- ============================================================================
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000008',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 0, 2,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'invalid_base_version',
  'accept_remote rejects base_version = 0'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000009',
    'transactions', 'd4000001-0000-4000-8000-000000000099', 'accept_remote', 1, 2,
    '{"id":"d4000001-0000-4000-8000-000000000099"}'::jsonb
  )))->>'reason',
  'entity_not_found',
  'accept_remote rejects nonexistent entity_id'
);

-- Advance transaction from v1 -> v2
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000010',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'update', 1, 2,
    '{"amount":42000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Makan v2","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'server_version',
  '2',
  'transaction updated to v2 (seq 12)'
);

-- Replaying the earlier accepted accept_remote op returns exact cached v1 receipt (idempotency!)
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000004',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'server_version',
  '1',
  'replaying prior accept_remote operation_id returns exact cached accepted v1 receipt'
);

-- Reusing same accept_remote operation_id with different base_version is rejected
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000004',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 2, 3,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'operation_id_reused',
  'reusing accept_remote operation_id with altered payload/version is rejected'
);

-- New accept_remote at stale v1 returns durable conflict with current v2 snapshot
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000011',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 1, 3,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'version',
  'new accept_remote at stale v1 returns durable version conflict'
);

SELECT is(
  (SELECT (response->'server_snapshot'->>'amount')::bigint FROM public.sync_operation_receipts WHERE operation_id = 'e0000001-0000-4000-8000-000000000011'),
  42000::bigint,
  'stale accept_remote conflict includes latest v2 server_snapshot'
);

-- ============================================================================
-- 5. Transaction Tombstone: `accept_remote`, Stale Denial & Explicit Restoration
-- ============================================================================
-- Delete transaction v2 -> v3
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000012',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'delete', 2, 3,
    '{"amount":42000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":1732426400000,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Makan v2","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'server_version',
  '3',
  'transaction tombstoned at v3'
);

-- Stale accept_remote (v2) against tombstoned v3 returns deleted conflict
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000013',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 2, 4,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'deleted',
  'accept_remote at stale v2 against tombstoned v3 returns deleted conflict'
);

-- Matching accept_remote (v3) against tombstoned v3 returns accepted with tombstone snapshot
SELECT ok(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000014',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'accept_remote', 3, 4,
    '{"id":"d4000001-0000-4000-8000-000000000001"}'::jsonb
  )))#>>'{server_snapshot,deleted_at}' IS NOT NULL,
  'accept_remote at exact tombstone v3 succeeds with tombstone snapshot'
);

-- Stale update (base_version = 2) against tombstoned v3 transaction returns deleted conflict
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000015',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'update', 2, 4,
    '{"amount":45000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Stale edit","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'deleted',
  'stale update against tombstoned transaction still returns deleted conflict'
);

-- Explicit version-matched restoration (base_version = 3, deleted_at = null) succeeds -> v4
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000016',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'update', 3, 5,
    '{"amount":47000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Dipulihkan","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'server_version',
  '4',
  'explicit version-matched transaction tombstone restoration accepted at v4'
);

SELECT ok(
  (SELECT deleted_at IS NULL AND amount = 47000 AND version = 4 FROM public.transactions WHERE id = 'd4000001-0000-4000-8000-000000000001'),
  'restored transaction has deleted_at IS NULL, amount 47000, version 4'
);

SELECT ok(
  (SELECT deleted_at IS NULL AND (payload->>'amount')::bigint = 47000 FROM public.sync_changes WHERE user_id = 'c1111111-1111-4111-8111-111111111111' AND entity_id = 'd4000001-0000-4000-8000-000000000001' AND version = 4),
  'restored transaction journaled into sync_changes at v4'
);

-- Delete transaction v4 -> v5, then delete unreferenced wallet w3 and verify restore referencing deleted wallet fails with conflict('reference')
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000017',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'delete', 4, 6,
    '{"amount":47000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":1732426500000,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Dipulihkan","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'server_version',
  '5',
  'transaction deleted again at v5'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000018',
    'wallets', 'd1000001-0000-4000-8000-000000000003', 'delete', 1, 2,
    '{"archived_at":null,"color_key":"amber","deleted_at":1732426500000,"icon_key":"wallet","id":"d1000001-0000-4000-8000-000000000003","initial_balance":0,"name":"Sementara","opened_on":"2026-10-01","type":"ewallet"}'::jsonb
  )))->>'server_version',
  '2',
  'unreferenced wallet w3 tombstoned at v2'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000019',
    'transactions', 'd4000001-0000-4000-8000-000000000001', 'update', 5, 7,
    '{"amount":47000,"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d4000001-0000-4000-8000-000000000001","kind":"expense","negative_balance_confirmed":false,"note":"Bad wallet restore","occurred_at":1795498200000,"occurred_on":"2026-11-24","wallet_id":"d1000001-0000-4000-8000-000000000003"}'::jsonb
  )))->>'reason',
  'reference',
  'transaction restoration revalidates live wallet reference and rejects deleted wallet with reference conflict'
);

-- ============================================================================
-- 6. Budget Tombstone Restoration & Partial Uniqueness Revalidation
-- ============================================================================
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000020',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'delete', 1, 2,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":1732426500000,"id":"d6000001-0000-4000-8000-000000000001","limit_amount":300000,"period_start":"2026-11-01"}'::jsonb
  )))->>'server_version',
  '2',
  'budget tombstoned at v2'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000021',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'update', 1, 3,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d6000001-0000-4000-8000-000000000001","limit_amount":350000,"period_start":"2026-11-01"}'::jsonb
  )))->>'reason',
  'deleted',
  'stale update against tombstoned budget returns deleted conflict'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000022',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'update', 2, 4,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d6000001-0000-4000-8000-000000000001","limit_amount":350000,"period_start":"2026-11-01"}'::jsonb
  )))->>'server_version',
  '3',
  'explicit version-matched budget tombstone restoration accepted at v3'
);

SELECT ok(
  (SELECT deleted_at IS NULL AND limit_amount = 350000 AND version = 3 FROM public.budgets WHERE id = 'd6000001-0000-4000-8000-000000000001'),
  'restored budget is active with limit 350000 and version 3'
);

-- Delete budget v3 -> v4, create competing active budget for same category/month, then attempt restore of v4 -> unique conflict!
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000023',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'delete', 3, 5,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":1732426600000,"id":"d6000001-0000-4000-8000-000000000001","limit_amount":350000,"period_start":"2026-11-01"}'::jsonb
  )))->>'server_version',
  '4',
  'budget deleted again at v4'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000024',
    'budgets', 'd6000001-0000-4000-8000-000000000002', 'create', 0, 1,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d6000001-0000-4000-8000-000000000002","limit_amount":400000,"period_start":"2026-11-01"}'::jsonb
  )))->>'outcome',
  'accepted',
  'competing active budget created with distinct UUID'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000025',
    'budgets', 'd6000001-0000-4000-8000-000000000001', 'update', 4, 6,
    '{"category_id":"d3000001-0000-4000-8000-000000000001","deleted_at":null,"id":"d6000001-0000-4000-8000-000000000001","limit_amount":360000,"period_start":"2026-11-01"}'::jsonb
  )))->>'reason',
  'unique',
  'restoring tombstoned budget when another active budget exists returns unique conflict'
);

SELECT is(
  (SELECT (response->>'existing_entity_id') FROM public.sync_operation_receipts WHERE operation_id = 'e0000001-0000-4000-8000-000000000025'),
  'd6000001-0000-4000-8000-000000000002',
  'budget restore unique conflict returns existing_entity_id of active budget'
);

-- ============================================================================
-- 7. Non-Restorable Roots (`wallets`, `categories`, `transfers`) Remain Denied
-- ============================================================================
SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000026',
    'wallets', 'd1000001-0000-4000-8000-000000000003', 'update', 2, 3,
    '{"archived_at":null,"color_key":"amber","deleted_at":null,"icon_key":"wallet","id":"d1000001-0000-4000-8000-000000000003","initial_balance":0,"name":"Revive wallet","opened_on":"2026-10-01","type":"ewallet"}'::jsonb
  )))->>'reason',
  'deleted',
  'tombstoned wallet remains non-restorable even at matching version'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000027',
    'categories', 'd3000001-0000-4000-8000-000000000003', 'delete', 1, 2,
    '{"archived_at":null,"color_key":"red","deleted_at":1732426700000,"icon_key":"shopping","id":"d3000001-0000-4000-8000-000000000003","kind":"expense","name":"Sementara","system_key":null}'::jsonb
  )))->>'server_version',
  '2',
  'unreferenced category tombstoned at v2'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000028',
    'categories', 'd3000001-0000-4000-8000-000000000003', 'update', 2, 3,
    '{"archived_at":null,"color_key":"red","deleted_at":null,"icon_key":"shopping","id":"d3000001-0000-4000-8000-000000000003","kind":"expense","name":"Revive cat","system_key":null}'::jsonb
  )))->>'reason',
  'deleted',
  'tombstoned category remains non-restorable even at matching version'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000029',
    'transfers', 'd5000001-0000-4000-8000-000000000001', 'delete', 1, 2,
    '{"amount":100000,"deleted_at":1732426700000,"destination_wallet_id":"d1000001-0000-4000-8000-000000000001","fee_amount":2500,"fee_category_id":"d3000001-0000-4000-8000-000000000002","id":"d5000001-0000-4000-8000-000000000001","negative_balance_confirmed":false,"note":"Tarik tunai","occurred_at":1795498200000,"occurred_on":"2026-11-24","source_wallet_id":"d1000001-0000-4000-8000-000000000002"}'::jsonb
  )))->>'server_version',
  '2',
  'transfer tombstoned at v2'
);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c1111111-1111-4111-8111-111111111111', 'e0000001-0000-4000-8000-000000000030',
    'transfers', 'd5000001-0000-4000-8000-000000000001', 'update', 2, 3,
    '{"amount":100000,"deleted_at":null,"destination_wallet_id":"d1000001-0000-4000-8000-000000000001","fee_amount":2500,"fee_category_id":"d3000001-0000-4000-8000-000000000002","id":"d5000001-0000-4000-8000-000000000001","negative_balance_confirmed":false,"note":"Revive tr","occurred_at":1795498200000,"occurred_on":"2026-11-24","source_wallet_id":"d1000001-0000-4000-8000-000000000002"}'::jsonb
  )))->>'reason',
  'deleted',
  'tombstoned transfer remains non-restorable even at matching version'
);

-- ============================================================================
-- 8. Allowlist Enforcement & Cross-Owner Isolation on `accept_remote`
-- ============================================================================
SELECT set_config('request.jwt.claims', '{"sub":"c2222222-2222-4222-8222-222222222222","role":"authenticated"}', true);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c2222222-2222-4222-8222-222222222222', 'f0000001-0000-4000-8000-000000000001',
    'wallets', 'd1000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'sync_owner_not_authorized',
  'unallowlisted Owner B is denied accept_remote before lock/counter/receipt'
);

RESET ROLE;
SELECT cashflow_sync.authorize_sync_owner(
  'c2222222-2222-4222-8222-222222222222'::uuid,
  'm6c-pgtap-owner-b'
);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"c2222222-2222-4222-8222-222222222222","role":"authenticated"}', true);

SELECT is(
  (public.push_sync_operation(pg_temp.make_env(
    'c2222222-2222-4222-8222-222222222222', 'f0000001-0000-4000-8000-000000000002',
    'wallets', 'd1000001-0000-4000-8000-000000000001', 'accept_remote', 1, 2,
    '{"id":"d1000001-0000-4000-8000-000000000001"}'::jsonb
  )))->>'reason',
  'entity_not_found',
  'authorized Owner B cannot read Owner A wallet via accept_remote (zero cross-owner leak)'
);

SELECT is(
  (SELECT (response->'server_snapshot') FROM public.sync_operation_receipts WHERE operation_id = 'f0000001-0000-4000-8000-000000000002'),
  'null'::jsonb,
  'cross-owner accept_remote rejection returns null server_snapshot'
);

SELECT * FROM finish();
ROLLBACK;
