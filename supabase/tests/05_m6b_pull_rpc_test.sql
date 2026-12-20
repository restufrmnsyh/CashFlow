-- M6B local PostgreSQL contract. All fixture data rolls back.
BEGIN;
SELECT plan(33);

SELECT ok(NOT has_function_privilege('anon','public.pull_sync_changes(jsonb)','EXECUTE'),
          'anonymous RPC denied');
SELECT ok(has_function_privilege('authenticated','public.pull_sync_changes(jsonb)','EXECUTE'),
          'authenticated RPC entrypoint granted');
SELECT ok(NOT has_schema_privilege('authenticated','cashflow_sync','USAGE'),
          'private helpers and authorization table stay private');
SELECT ok(NOT pg_has_role('authenticated','cashflow_sync_reader','MEMBER'),
          'authenticated cannot become the reader role');
SELECT is((SELECT rolcanlogin OR rolinherit OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls OR rolsuper
    FROM pg_roles WHERE rolname = 'cashflow_sync_reader'), false, 'reader is strictly least-privilege NOLOGIN NOBYPASSRLS');
SELECT ok(NOT has_schema_privilege('cashflow_sync_reader','public','CREATE')
          AND NOT has_schema_privilege('cashflow_sync_reader','cashflow_sync','CREATE'),
          'reader has zero CREATE privilege on public or cashflow_sync');
SELECT ok(NOT has_table_privilege('cashflow_sync_reader','public.sync_changes','INSERT')
          AND NOT has_table_privilege('cashflow_sync_reader','public.sync_counters','UPDATE')
          AND NOT has_table_privilege('cashflow_sync_reader','public.wallets','SELECT')
          AND NOT has_table_privilege('cashflow_sync_reader','public.wallets','UPDATE')
          AND NOT has_table_privilege('cashflow_sync_reader','public.transactions','SELECT')
          AND NOT has_table_privilege('cashflow_sync_reader','public.sync_operation_receipts','SELECT')
          AND NOT has_table_privilege('authenticated','public.wallets','UPDATE'),
          'reader has zero domain/receipt/write access and clients cannot mutate domain');
SELECT ok(has_column_privilege('cashflow_sync_reader','cashflow_sync.sync_authorized_owners','user_id','SELECT')
          AND has_column_privilege('cashflow_sync_reader','cashflow_sync.sync_authorized_owners','revoked_at','SELECT')
          AND NOT has_column_privilege('cashflow_sync_reader','cashflow_sync.sync_authorized_owners','note','SELECT')
          AND NOT has_function_privilege('cashflow_sync_reader','cashflow_sync.authorize_sync_owner(uuid,text)','EXECUTE')
          AND NOT has_function_privilege('cashflow_sync_reader','cashflow_sync.revoke_sync_owner(uuid,text)','EXECUTE'),
          'reader allowlist access is column-scoped read-only with zero admin helper execute');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.pull_sync_changes(jsonb)'::regprocedure),
          's', 'pull uses a single statement snapshot');
SELECT ok((SELECT proconfig @> ARRAY['search_path=pg_catalog, pg_temp']
    FROM pg_proc WHERE oid='public.pull_sync_changes(jsonb)'::regprocedure),
          'pull RPC enforces fixed safe search_path');

INSERT INTO auth.users (id, aud, role, email, created_at, updated_at) VALUES
 ('56100000-0000-4000-8000-000000000001','authenticated','authenticated','m6b-a@example.test',now(),now()),
 ('56100000-0000-4000-8000-000000000002','authenticated','authenticated','m6b-b@example.test',now(),now());
SELECT cashflow_sync.authorize_sync_owner('56100000-0000-4000-8000-000000000001', 'local pgTAP');

CREATE TEMP TABLE pull_test_requests (name text PRIMARY KEY, body jsonb);
INSERT INTO pull_test_requests VALUES
 ('owner-a','{"protocol_version":1,"owner_id":"56100000-0000-4000-8000-000000000001","cursor":0,"high_water":null,"page_size":1}'),
 ('owner-b','{"protocol_version":1,"owner_id":"56100000-0000-4000-8000-000000000002","cursor":0,"high_water":null,"page_size":1}');

CREATE TEMP TABLE pull_test_push (name text PRIMARY KEY, envelope jsonb);
WITH input(name, op, action, base, payload) AS (
  VALUES
   ('create', '56200000-0000-4000-8000-000000000001', 'create', 0,
    '{"id":"56300000-0000-4000-8000-000000000001","name":"Tunai","type":"cash","initial_balance":525000,"opened_on":"2026-12-01","icon_key":"cash","color_key":"indigo","archived_at":null,"deleted_at":null}'::jsonb),
   ('delete', '56200000-0000-4000-8000-000000000002', 'delete', 1,
    '{"id":"56300000-0000-4000-8000-000000000001","name":"Tunai","type":"cash","initial_balance":525000,"opened_on":"2026-12-01","icon_key":"cash","color_key":"indigo","archived_at":null,"deleted_at":1797552000000}'::jsonb)
), envelopes AS (
 SELECT name, op, jsonb_build_object(
  'protocol_version',1,'entity_type','wallets','entity_id','56300000-0000-4000-8000-000000000001',
  'action',action,'base_version',base,'local_revision',base+1,'payload',payload
 ) AS core
 FROM input
)
INSERT INTO pull_test_push SELECT name, core || jsonb_build_object(
  'operation_id', op, 'owner_id','56100000-0000-4000-8000-000000000001',
  'payload_hash',cashflow_sync.sha256_canonical(core)) FROM envelopes;
GRANT SELECT ON pull_test_requests, pull_test_push TO authenticated, anon;

SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.pull_sync_changes(body) FROM pull_test_requests WHERE name='owner-a'$$,
  '42501',NULL,'anon calling pull_sync_changes fails with 42501');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('request.jwt.claims','',true);
SELECT throws_ok($$SELECT public.pull_sync_changes(body) FROM pull_test_requests WHERE name='owner-a'$$,
  '42501','sync_auth_required','missing JWT subject rejected with sync_auth_required');

SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000002',true);
SELECT throws_ok($$SELECT public.pull_sync_changes(body) FROM pull_test_requests WHERE name='owner-b'$$,
  '42501','sync_owner_not_authorized','unapproved owner denied');
SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000001',true);
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-a'))->>'high_water')::bigint,
  0::bigint,'empty owner has no committed history');
SELECT is((SELECT count(*) FROM public.sync_counters),0::bigint,'empty pull never provisions a counter');
SELECT throws_ok($$SELECT public.pull_sync_changes(body) FROM pull_test_requests WHERE name='owner-b'$$,
  '42501','sync_pull_owner_mismatch','spoofed owner denied');
SELECT throws_ok($$SELECT public.pull_sync_changes(body||'{"page_size":201}') FROM pull_test_requests WHERE name='owner-a'$$,
  '22023','sync_pull_invalid_window','page size bounded');
SELECT throws_ok($$SELECT public.pull_sync_changes(body||'{"cursor":1}') FROM pull_test_requests WHERE name='owner-a'$$,
  '22023','sync_pull_invalid_window','cursor cannot exceed counter');
SELECT throws_ok($$SELECT public.pull_sync_changes(body||'{"high_water":1}') FROM pull_test_requests WHERE name='owner-a'$$,
  '22023','sync_pull_invalid_window','high-water cannot exceed committed counter');
SELECT throws_ok($$SELECT public.pull_sync_changes(body||'{"protocol_version":2}') FROM pull_test_requests WHERE name='owner-a'$$,
  '22023','sync_pull_invalid_request','unknown protocol is denied');

SELECT is((public.push_sync_operation((SELECT envelope FROM pull_test_push WHERE name='create'))->>'outcome'),
          'accepted','M6A create still writes');
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-a'))->>'high_water')::bigint,
          1::bigint,'high-water captures currently committed counter');
SELECT is((public.push_sync_operation((SELECT envelope FROM pull_test_push WHERE name='delete'))->>'outcome'),
          'accepted','M6A canonical tombstone writes');
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-a')||'{"high_water":1}')->>'high_water')::bigint,
          1::bigint,'a subsequent write does not change the requested window');
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-a')||'{"cursor":1}')->>'next_cursor')::bigint,
          2::bigint,'incremental sequence follows the original high-water');
SELECT ok(public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-a')||'{"cursor":1}')
          #>>'{entries,0,snapshot,deleted_at}' IS NOT NULL, 'journal includes full tombstone');
SELECT is((public.push_sync_operation((SELECT envelope FROM pull_test_push WHERE name='delete'))->>'seq')::bigint,
          2::bigint,'M6A exact replay does not advance sequence');

-- Revocation denies pull immediately; reauthorization restores pull cleanly.
RESET ROLE;
SELECT cashflow_sync.revoke_sync_owner('56100000-0000-4000-8000-000000000001', 'pgtap-revoke');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000001',true);
SELECT throws_ok($$SELECT public.pull_sync_changes(body) FROM pull_test_requests WHERE name='owner-a'$$,
  '42501','sync_owner_not_authorized','revoked owner is denied pull');
RESET ROLE;
SELECT cashflow_sync.authorize_sync_owner('56100000-0000-4000-8000-000000000001', 'pgtap-reauthorize');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000001',true);
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-a'))->>'high_water')::bigint,
  2::bigint,'reauthorized owner resumes pull with intact history');

RESET ROLE;
SELECT cashflow_sync.authorize_sync_owner('56100000-0000-4000-8000-000000000002', 'local pgTAP');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000002',true);
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-b'))->>'high_water')::bigint,
          0::bigint,'authorized owner sees only its own history');
SELECT throws_ok($$SELECT public.pull_sync_changes(body||'{"cursor":1,"high_water":2}') FROM pull_test_requests WHERE name='owner-b'$$,
  '22023','sync_pull_invalid_window','other owner cursor cannot access history');

-- Large snapshot byte-bound pagination (768 KiB wire cap) for Owner B.
RESET ROLE;
INSERT INTO public.sync_counters (user_id, last_seq)
VALUES ('56100000-0000-4000-8000-000000000002', 120);
INSERT INTO public.sync_changes (user_id, seq, entity_type, entity_id, version, payload, committed_at)
SELECT
  '56100000-0000-4000-8000-000000000002',
  n,
  'safe_to_spend_configs',
  '56400000-0000-4000-8000-000000000001',
  n,
  jsonb_build_object(
    'id', '56400000-0000-4000-8000-000000000001',
    'version', n,
    'selection_mode', 'selected',
    'wallet_ids', (
      SELECT jsonb_agg('56410000-0000-4000-8000-' || lpad(i::text, 12, '0') ORDER BY i)
      FROM generate_series(1, 200) i
    ),
    'created_at', 1797552000000,
    'updated_at', 1797552000000,
    'deleted_at', NULL,
    'planned_obligations', 300000,
    'emergency_reserve', 47500,
    'next_income_on', '2026-12-25'
  ),
  now()
FROM generate_series(1, 120) n;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000002',true);
SELECT ok(
  (
    SELECT (p->>'high_water')::bigint = 120
      AND (p->>'complete')::boolean = false
      AND jsonb_array_length(p->'entries') > 0
      AND jsonb_array_length(p->'entries') < 120
      AND octet_length(convert_to(p::text, 'UTF8')) <= 786432
    FROM (
      SELECT public.pull_sync_changes(
        '{"protocol_version":1,"owner_id":"56100000-0000-4000-8000-000000000002","cursor":0,"high_water":null,"page_size":200}'::jsonb
      ) AS p
    ) s
  ),
  'large 200-wallet snapshot stream splits cleanly within 768 KiB byte cap'
);
SELECT ok(
  (
    SELECT (p2->>'complete')::boolean = true
      AND (p2->>'next_cursor')::bigint = 120
      AND jsonb_array_length(p1->'entries') + jsonb_array_length(p2->'entries') = 120
    FROM (
      SELECT public.pull_sync_changes(
        '{"protocol_version":1,"owner_id":"56100000-0000-4000-8000-000000000002","cursor":0,"high_water":null,"page_size":200}'::jsonb
      ) AS p1
    ) first_page
    CROSS JOIN LATERAL (
      SELECT public.pull_sync_changes(
        jsonb_build_object(
          'protocol_version', 1,
          'owner_id', '56100000-0000-4000-8000-000000000002',
          'cursor', (p1->>'next_cursor')::bigint,
          'high_water', 120,
          'page_size', 200
        )
      ) AS p2
    ) second_page
  ),
  'follow-up page completes exact 120-entry large snapshot window without gaps'
);
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;

