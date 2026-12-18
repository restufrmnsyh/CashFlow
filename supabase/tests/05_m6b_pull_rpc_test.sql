-- M6B local PostgreSQL contract. All fixture data rolls back.
BEGIN;
SELECT no_plan();

SELECT ok(NOT has_function_privilege('anon','public.pull_sync_changes(jsonb)','EXECUTE'),
          'anonymous RPC denied');
SELECT ok(has_function_privilege('authenticated','public.pull_sync_changes(jsonb)','EXECUTE'),
          'authenticated RPC entrypoint granted');
SELECT ok(NOT has_schema_privilege('authenticated','cashflow_sync','USAGE'),
          'private helpers and authorization table stay private');
SELECT ok(NOT pg_has_role('authenticated','cashflow_sync_reader','MEMBER'),
          'authenticated cannot become the reader role');
SELECT is((SELECT rolcanlogin OR rolbypassrls OR rolsuper
    FROM pg_roles WHERE rolname = 'cashflow_sync_reader'), false, 'reader cannot log in or bypass RLS');
SELECT ok(NOT has_table_privilege('cashflow_sync_reader','public.sync_changes','INSERT')
          AND NOT has_table_privilege('cashflow_sync_reader','public.sync_counters','UPDATE')
          AND NOT has_table_privilege('cashflow_sync_reader','public.wallets','UPDATE')
          AND NOT has_table_privilege('authenticated','public.wallets','UPDATE'),
          'reader and clients cannot mutate domain or journal');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.pull_sync_changes(jsonb)'::regprocedure),
          's', 'pull uses a single statement snapshot');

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
GRANT SELECT ON pull_test_requests, pull_test_push TO authenticated;

SET LOCAL ROLE authenticated;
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

RESET ROLE;
SELECT cashflow_sync.authorize_sync_owner('56100000-0000-4000-8000-000000000002', 'local pgTAP');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','56100000-0000-4000-8000-000000000002',true);
SELECT is((public.pull_sync_changes((SELECT body FROM pull_test_requests WHERE name='owner-b'))->>'high_water')::bigint,
          0::bigint,'authorized owner sees only its own history');
SELECT throws_ok($$SELECT public.pull_sync_changes(body||'{"cursor":1,"high_water":2}') FROM pull_test_requests WHERE name='owner-b'$$,
  '22023','sync_pull_invalid_window','other owner cursor cannot access history');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;

