-- CashFlow M5A — Test 03: Row-Level Security, Owner Isolation & Unauthorized DML Denial
-- Administrative setup seeds two completely isolated owners (Owner A & Owner B)
-- across all 11 cloud tables. All security assertions run strictly as `anon` and
-- `authenticated` roles (NEVER service_role or superuser).

BEGIN;

SELECT plan(88);

-- ============================================================================
-- Administrative fixture setup (two isolated owners across all 11 cloud tables)
-- ============================================================================
INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'owner-a@example.test', now(), now()),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'owner-b@example.test', now(), now());

INSERT INTO public.profiles (id, user_id, display_name, created_at, updated_at, version)
VALUES
  ('aaaa0001-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Owner A', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0001-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Owner B', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
VALUES
  ('aaaa0002-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'BCA A',  'bank',    2450000, '2026-10-01', 'bank',   'indigo', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('aaaa0002-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'DANA A', 'ewallet', 1295000, '2026-10-01', 'wallet', 'green',  '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0002-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'BCA B',  'bank',    3000000, '2026-10-01', 'bank',   'amber',  '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0002-0000-4000-8000-000000000002', '22222222-2222-4222-8222-222222222222', 'Tunai B','cash',    500000,  '2026-10-01', 'cash',   'red',    '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, system_key, created_at, updated_at, version)
VALUES
  ('aaaa0003-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Makanan A',      'expense', 'food',     'amber',  NULL,           '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('aaaa0003-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'Biaya transfer', 'expense', 'transfer', 'indigo', 'transfer_fee', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0003-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Belanja B',      'expense', 'shopping', 'red',    NULL,           '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0003-0000-4000-8000-000000000002', '22222222-2222-4222-8222-222222222222', 'Biaya transfer', 'expense', 'transfer', 'indigo', 'transfer_fee', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, note, created_at, updated_at, version)
VALUES
  ('aaaa0004-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 35000, '2026-11-24T05:30:00.000Z', '2026-11-24', 'A secret', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0004-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'bbbb0002-0000-4000-8000-000000000001', 'bbbb0003-0000-4000-8000-000000000001', 'expense', 99000, '2026-11-24T05:30:00.000Z', '2026-11-24', 'B secret', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, note, created_at, updated_at, version)
VALUES
  ('aaaa0005-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 200000, 2500, 'aaaa0003-0000-4000-8000-000000000002', '2026-11-24T05:30:00.000Z', '2026-11-24', 'A tf', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0005-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'bbbb0002-0000-4000-8000-000000000001', 'bbbb0002-0000-4000-8000-000000000002', 150000, 2500, 'bbbb0003-0000-4000-8000-000000000002', '2026-11-24T05:30:00.000Z', '2026-11-24', 'B tf', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
VALUES
  ('aaaa0006-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-11-01', 600000, '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0006-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'bbbb0003-0000-4000-8000-000000000001', '2026-11-01', 900000, '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.safe_to_spend_configs (id, user_id, selection_mode, planned_obligations, emergency_reserve, next_income_on, created_at, updated_at, version)
VALUES
  ('aaaa0007-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'selected', 500000, 200000, '2026-12-04', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
  ('bbbb0007-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'selected', 800000, 300000, '2026-12-04', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);

INSERT INTO public.safe_to_spend_wallets (user_id, config_id, wallet_id)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'aaaa0007-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000001'),
  ('22222222-2222-4222-8222-222222222222', 'bbbb0007-0000-4000-8000-000000000001', 'bbbb0002-0000-4000-8000-000000000001');

INSERT INTO public.sync_counters (user_id, last_seq)
VALUES
  ('11111111-1111-4111-8111-111111111111', 1),
  ('22222222-2222-4222-8222-222222222222', 1);

INSERT INTO public.sync_changes (user_id, seq, entity_type, entity_id, version, payload, committed_at)
VALUES
  ('11111111-1111-4111-8111-111111111111', 1, 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{"owner":"A"}'::jsonb, '2026-11-24T05:30:00.000Z'),
  ('22222222-2222-4222-8222-222222222222', 1, 'wallets', 'bbbb0002-0000-4000-8000-000000000001', 1, '{"owner":"B"}'::jsonb, '2026-11-24T05:30:00.000Z');

INSERT INTO public.sync_operation_receipts (user_id, operation_id, payload_hash, outcome, entity_type, entity_id, server_version, response, created_at)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'aaaa0009-0000-4000-8000-000000000001', 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'accepted', 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{"ok":true}'::jsonb, '2026-11-24T05:30:00.000Z'),
  ('22222222-2222-4222-8222-222222222222', 'bbbb0009-0000-4000-8000-000000000001', 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', 'accepted', 'wallets', 'bbbb0002-0000-4000-8000-000000000001', 1, '{"ok":true}'::jsonb, '2026-11-24T05:30:00.000Z');

-- ============================================================================
-- 1. ANONYMOUS ROLE: ZERO READS AND ZERO WRITES ON ALL 11 TABLES
-- ============================================================================
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok('SELECT count(*) FROM public.profiles', '42501', NULL, 'anon denied SELECT on profiles');
SELECT throws_ok('SELECT count(*) FROM public.wallets', '42501', NULL, 'anon denied SELECT on wallets');
SELECT throws_ok('SELECT count(*) FROM public.categories', '42501', NULL, 'anon denied SELECT on categories');
SELECT throws_ok('SELECT count(*) FROM public.transactions', '42501', NULL, 'anon denied SELECT on transactions');
SELECT throws_ok('SELECT count(*) FROM public.transfers', '42501', NULL, 'anon denied SELECT on transfers');
SELECT throws_ok('SELECT count(*) FROM public.budgets', '42501', NULL, 'anon denied SELECT on budgets');
SELECT throws_ok('SELECT count(*) FROM public.safe_to_spend_configs', '42501', NULL, 'anon denied SELECT on safe_to_spend_configs');
SELECT throws_ok('SELECT count(*) FROM public.safe_to_spend_wallets', '42501', NULL, 'anon denied SELECT on safe_to_spend_wallets');
SELECT throws_ok('SELECT count(*) FROM public.sync_counters', '42501', NULL, 'anon denied SELECT on sync_counters');
SELECT throws_ok('SELECT count(*) FROM public.sync_changes', '42501', NULL, 'anon denied SELECT on sync_changes');
SELECT throws_ok('SELECT count(*) FROM public.sync_operation_receipts', '42501', NULL, 'anon denied SELECT on sync_operation_receipts');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('99990001-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Anon', 'cash', 0, '2026-11-01', 'cash', 'indigo', now(), now(), 1)
$$, '42501', NULL, 'anon denied INSERT on wallets');

SELECT throws_ok($$
  UPDATE public.wallets SET name = 'Hacked' WHERE id = 'aaaa0002-0000-4000-8000-000000000001'
$$, '42501', NULL, 'anon denied UPDATE on wallets');

SELECT throws_ok($$
  DELETE FROM public.wallets WHERE id = 'aaaa0002-0000-4000-8000-000000000001'
$$, '42501', NULL, 'anon denied DELETE on wallets');

SELECT throws_ok($$
  INSERT INTO public.sync_counters (user_id, last_seq) VALUES ('11111111-1111-4111-8111-111111111111', 99)
  ON CONFLICT (user_id) DO UPDATE SET last_seq = EXCLUDED.last_seq
$$, '42501', NULL, 'anon denied UPSERT on sync_counters');

-- ============================================================================
-- 2. AUTHENTICATED ROLE WITH MISSING/NULL auth.uid(): ZERO ROWS VISIBLE
-- ============================================================================
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is((SELECT count(*)::integer FROM public.profiles), 0, 'authenticated with NULL auth.uid() sees 0 profiles');
SELECT is((SELECT count(*)::integer FROM public.wallets), 0, 'authenticated with NULL auth.uid() sees 0 wallets');
SELECT is((SELECT count(*)::integer FROM public.transactions), 0, 'authenticated with NULL auth.uid() sees 0 transactions');
SELECT is((SELECT count(*)::integer FROM public.sync_changes), 0, 'authenticated with NULL auth.uid() sees 0 sync_changes');

-- ============================================================================
-- 3. AUTHENTICATED AS OWNER A: SEES ONLY OWNER A ACROSS ALL 11 TABLES
-- ============================================================================
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);

SELECT is((SELECT count(*)::integer FROM public.profiles), 1, 'Owner A sees exactly 1 profile');
SELECT is((SELECT count(*)::integer FROM public.profiles WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign profiles');
SELECT is((SELECT count(*)::integer FROM public.wallets), 2, 'Owner A sees exactly 2 own wallets');
SELECT is((SELECT count(*)::integer FROM public.wallets WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign wallets');
SELECT is((SELECT count(*)::integer FROM public.categories), 2, 'Owner A sees exactly 2 own categories');
SELECT is((SELECT count(*)::integer FROM public.categories WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign categories');
SELECT is((SELECT count(*)::integer FROM public.transactions), 1, 'Owner A sees exactly 1 own transaction');
SELECT is((SELECT count(*)::integer FROM public.transactions WHERE id = 'bbbb0004-0000-4000-8000-000000000001'), 0, 'Owner A cannot fetch Owner B transaction by UUID');
SELECT is((SELECT count(*)::integer FROM public.transfers), 1, 'Owner A sees exactly 1 own transfer');
SELECT is((SELECT count(*)::integer FROM public.transfers WHERE id = 'bbbb0005-0000-4000-8000-000000000001'), 0, 'Owner A cannot fetch Owner B transfer by UUID');
SELECT is((SELECT count(*)::integer FROM public.budgets), 1, 'Owner A sees exactly 1 own budget');
SELECT is((SELECT count(*)::integer FROM public.budgets WHERE id = 'bbbb0006-0000-4000-8000-000000000001'), 0, 'Owner A cannot fetch Owner B budget by UUID');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_configs), 1, 'Owner A sees exactly 1 own Safe-to-Spend config');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_configs WHERE id = 'bbbb0007-0000-4000-8000-000000000001'), 0, 'Owner A cannot fetch Owner B Safe-to-Spend config by UUID');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_wallets), 1, 'Owner A sees exactly 1 own Safe-to-Spend wallet membership');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_wallets WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign Safe-to-Spend wallet memberships');
SELECT is((SELECT count(*)::integer FROM public.sync_counters), 1, 'Owner A sees exactly 1 own sync_counter');
SELECT is((SELECT count(*)::integer FROM public.sync_counters WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign sync_counters');
SELECT is((SELECT count(*)::integer FROM public.sync_changes), 1, 'Owner A sees exactly 1 own sync_change');
SELECT is((SELECT count(*)::integer FROM public.sync_changes WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign sync_changes');
SELECT is((SELECT count(*)::integer FROM public.sync_operation_receipts), 1, 'Owner A sees exactly 1 own sync_operation_receipt');
SELECT is((SELECT count(*)::integer FROM public.sync_operation_receipts WHERE user_id <> '11111111-1111-4111-8111-111111111111'), 0, 'Owner A sees 0 foreign sync_operation_receipts');

-- ============================================================================
-- 4. AUTHENTICATED AS OWNER A: ALL DIRECT DML DENIED (OWN, SPOOFED & SYNC META)
-- ============================================================================
SELECT throws_ok($$
  INSERT INTO public.profiles (id, user_id, display_name, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Spoof', now(), now(), 1)
$$, '42501', NULL, 'Owner A denied direct INSERT on profiles');

SELECT throws_ok($$
  UPDATE public.profiles SET display_name = 'DirectEdit' WHERE id = 'aaaa0001-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct UPDATE on own profile');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'Direct', 'cash', 1000, '2026-11-01', 'cash', 'indigo', now(), now(), 1)
$$, '42501', NULL, 'Owner A denied direct INSERT on own wallets');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000003', '22222222-2222-4222-8222-222222222222', 'Spoof B', 'cash', 1000, '2026-11-01', 'cash', 'indigo', now(), now(), 1)
$$, '42501', NULL, 'Owner A denied owner-spoofed INSERT on wallets for Owner B');

SELECT throws_ok($$
  UPDATE public.wallets SET initial_balance = 99999999 WHERE id = 'aaaa0002-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct UPDATE on own wallet');

SELECT throws_ok($$
  UPDATE public.wallets SET initial_balance = 0 WHERE id = 'bbbb0002-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct UPDATE on Owner B wallet');

SELECT throws_ok($$
  DELETE FROM public.wallets WHERE id = 'aaaa0002-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct DELETE on own wallet');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0002-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Upsert', 'bank', 9999, '2026-10-01', 'bank', 'indigo', now(), now(), 2)
  ON CONFLICT (id) DO UPDATE SET initial_balance = EXCLUDED.initial_balance
$$, '42501', NULL, 'Owner A denied direct UPSERT on wallets');

SELECT throws_ok($$
  INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000004', '11111111-1111-4111-8111-111111111111', 'Direct', 'expense', 'food', 'amber', now(), now(), 1)
$$, '42501', NULL, 'Owner A denied direct INSERT on categories');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000005', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 5000, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1)
$$, '42501', NULL, 'Owner A denied direct INSERT on transactions');

SELECT throws_ok($$
  UPDATE public.transactions SET amount = 1 WHERE id = 'aaaa0004-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct UPDATE on transactions');

SELECT throws_ok($$
  DELETE FROM public.transactions WHERE id = 'aaaa0004-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct DELETE on transactions');

SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000006', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 5000, 0, NULL, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1)
$$, '42501', NULL, 'Owner A denied direct INSERT on transfers');

SELECT throws_ok($$
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0098-0000-4000-8000-000000000007', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-12-01', 500000, now(), now(), 1)
$$, '42501', NULL, 'Owner A denied direct INSERT on budgets');

SELECT throws_ok($$
  UPDATE public.safe_to_spend_configs SET planned_obligations = 0 WHERE id = 'aaaa0007-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct UPDATE on safe_to_spend_configs');

SELECT throws_ok($$
  DELETE FROM public.safe_to_spend_wallets WHERE config_id = 'aaaa0007-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner A denied direct DELETE on safe_to_spend_wallets');

SELECT throws_ok($$
  UPDATE public.sync_counters SET last_seq = 999 WHERE user_id = '11111111-1111-4111-8111-111111111111'
$$, '42501', NULL, 'Owner A denied direct UPDATE on sync_counters');

SELECT throws_ok($$
  INSERT INTO public.sync_changes (user_id, seq, entity_type, entity_id, version, payload, committed_at)
  VALUES ('11111111-1111-4111-8111-111111111111', 2, 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 2, '{}'::jsonb, now())
$$, '42501', NULL, 'Owner A denied direct INSERT on sync_changes');

SELECT throws_ok($$
  DELETE FROM public.sync_changes WHERE user_id = '11111111-1111-4111-8111-111111111111'
$$, '42501', NULL, 'Owner A denied direct DELETE on sync_changes');

SELECT throws_ok($$
  INSERT INTO public.sync_operation_receipts (user_id, operation_id, payload_hash, outcome, entity_type, entity_id, server_version, response, created_at)
  VALUES ('11111111-1111-4111-8111-111111111111', 'aaaa0009-0000-4000-8000-000000000099', 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc', 'accepted', 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{}'::jsonb, now())
$$, '42501', NULL, 'Owner A denied direct INSERT on sync_operation_receipts');

-- ============================================================================
-- 5. AUTHENTICATED AS OWNER B: SEES ONLY OWNER B & DENIED DIRECT DML
-- ============================================================================
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '22222222-2222-4222-8222-222222222222', true);

SELECT is((SELECT count(*)::integer FROM public.profiles), 1, 'Owner B sees exactly 1 own profile');
SELECT is((SELECT display_name FROM public.profiles), 'Owner B', 'Owner B profile matches Owner B only');
SELECT is((SELECT count(*)::integer FROM public.wallets), 2, 'Owner B sees exactly 2 own wallets');
SELECT is((SELECT count(*)::integer FROM public.wallets WHERE user_id = '11111111-1111-4111-8111-111111111111'), 0, 'Owner B sees 0 Owner A wallets');
SELECT is((SELECT count(*)::integer FROM public.categories), 2, 'Owner B sees exactly 2 own categories');
SELECT is((SELECT count(*)::integer FROM public.categories WHERE user_id = '11111111-1111-4111-8111-111111111111'), 0, 'Owner B sees 0 Owner A categories');
SELECT is((SELECT count(*)::integer FROM public.transactions), 1, 'Owner B sees exactly 1 own transaction');
SELECT is((SELECT note FROM public.transactions), 'B secret', 'Owner B sees only Owner B transaction payload');
SELECT is((SELECT count(*)::integer FROM public.transfers), 1, 'Owner B sees exactly 1 own transfer');
SELECT is((SELECT note FROM public.transfers), 'B tf', 'Owner B sees only Owner B transfer payload');
SELECT is((SELECT count(*)::integer FROM public.budgets), 1, 'Owner B sees exactly 1 own budget');
SELECT is((SELECT limit_amount FROM public.budgets), 900000::bigint, 'Owner B sees only Owner B budget limit');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_configs), 1, 'Owner B sees exactly 1 own Safe-to-Spend config');
SELECT is((SELECT planned_obligations FROM public.safe_to_spend_configs), 800000::bigint, 'Owner B sees only Owner B Safe-to-Spend config');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_wallets), 1, 'Owner B sees exactly 1 own Safe-to-Spend wallet');
SELECT is((SELECT count(*)::integer FROM public.safe_to_spend_wallets WHERE user_id = '11111111-1111-4111-8111-111111111111'), 0, 'Owner B sees 0 Owner A Safe-to-Spend wallets');
SELECT is((SELECT count(*)::integer FROM public.sync_counters), 1, 'Owner B sees exactly 1 own sync_counter');
SELECT is((SELECT count(*)::integer FROM public.sync_counters WHERE user_id = '11111111-1111-4111-8111-111111111111'), 0, 'Owner B sees 0 Owner A sync_counters');
SELECT is((SELECT count(*)::integer FROM public.sync_changes), 1, 'Owner B sees exactly 1 own sync_change');
SELECT is((SELECT payload->>'owner' FROM public.sync_changes), 'B', 'Owner B sees only Owner B sync_change payload');
SELECT is((SELECT count(*)::integer FROM public.sync_operation_receipts), 1, 'Owner B sees exactly 1 own sync_operation_receipt');
SELECT is((SELECT payload_hash FROM public.sync_operation_receipts), 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', 'Owner B sees only Owner B receipt');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('bbbb0098-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'bbbb0002-0000-4000-8000-000000000001', 'bbbb0003-0000-4000-8000-000000000001', 'expense', 1000, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1)
$$, '42501', NULL, 'Owner B denied direct INSERT on transactions');

SELECT throws_ok($$
  UPDATE public.transactions SET amount = 1 WHERE id = 'aaaa0004-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner B denied direct UPDATE on Owner A transaction');

SELECT throws_ok($$
  DELETE FROM public.budgets WHERE id = 'bbbb0006-0000-4000-8000-000000000001'
$$, '42501', NULL, 'Owner B denied direct DELETE on own budget');

SELECT throws_ok($$
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('bbbb0006-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'bbbb0003-0000-4000-8000-000000000001', '2026-11-01', 1, now(), now(), 2)
  ON CONFLICT (id) DO UPDATE SET limit_amount = EXCLUDED.limit_amount
$$, '42501', NULL, 'Owner B denied direct UPSERT on budgets');

SELECT throws_ok($$
  UPDATE public.sync_operation_receipts SET outcome = 'rejected' WHERE user_id = '22222222-2222-4222-8222-222222222222'
$$, '42501', NULL, 'Owner B denied direct UPDATE on sync_operation_receipts');

RESET ROLE;

SELECT * FROM finish();

ROLLBACK;
