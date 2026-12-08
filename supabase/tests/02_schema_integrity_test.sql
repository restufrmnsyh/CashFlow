-- CashFlow M5A — Test 02: Financial Constraints, Composite FKs, Archive/Tombstone & Jakarta Dates
-- Administrative test transaction (rolled back cleanly) verifying every SQL CHECK,
-- UNIQUE, partial UNIQUE, and same-owner RESTRICT FOREIGN KEY constraint.

BEGIN;

SELECT plan(47);

-- Seed two isolated auth.users identities for testing
INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'owner-a@example.test', now(), now()),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'owner-b@example.test', now(), now());

-- ============================================================================
-- 1. Valid baseline rows across all 11 cloud tables
-- ============================================================================
SELECT lives_ok($$
  INSERT INTO public.profiles (id, user_id, display_name, currency, accounting_timezone, appearance, created_at, updated_at, version)
  VALUES
    ('aaaa0001-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Restu A', 'IDR', 'Asia/Jakarta', 'light', '2026-11-24T05:30:00.123Z', '2026-11-24T05:30:00.123Z', 1),
    ('bbbb0001-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'User B',  'IDR', 'Asia/Jakarta', 'dark',  '2026-11-24T05:30:00.123Z', '2026-11-24T05:30:00.123Z', 1);
$$, 'valid profiles insert for both owners');

SELECT lives_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES
    ('aaaa0002-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'BCA',  'bank',    2450000, '2026-10-01', 'bank',   'indigo', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
    ('aaaa0002-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'DANA', 'ewallet', 1295000, '2026-10-01', 'wallet', 'green',  '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
    ('bbbb0002-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Tunai B', 'cash', 1000000, '2026-10-01', 'cash',   'amber',  '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);
$$, 'valid wallets insert for both owners');

SELECT lives_ok($$
  INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, system_key, created_at, updated_at, version)
  VALUES
    ('aaaa0003-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Makanan',        'expense', 'food',     'amber',  NULL,           '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
    ('aaaa0003-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'Biaya transfer', 'expense', 'transfer', 'indigo', 'transfer_fee', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
    ('bbbb0003-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Belanja B',      'expense', 'shopping', 'red',    NULL,           '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
    ('bbbb0003-0000-4000-8000-000000000002', '22222222-2222-4222-8222-222222222222', 'Biaya transfer', 'expense', 'transfer', 'indigo', 'transfer_fee', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);
$$, 'valid categories including separate per-owner transfer_fee system categories');

SELECT lives_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, note, negative_balance_confirmed, created_at, updated_at, version)
  VALUES
    ('aaaa0004-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 35000, '2026-11-24T16:59:59.999Z', '2026-11-24', 'Makan malam WIB', false, '2026-11-24T16:59:59.999Z', '2026-11-24T16:59:59.999Z', 1),
    ('aaaa0004-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000000000000, '2026-11-24T17:00:00.000Z', '2026-11-25', 'Max boundary WIB midnight', true, '2026-11-24T17:00:00.000Z', '2026-11-24T17:00:00.000Z', 1);
$$, 'valid transactions including WIB 23:59:59.999, WIB 00:00:00.000, and max Rp1T boundary');

SELECT lives_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, note, negative_balance_confirmed, created_at, updated_at, version)
  VALUES
    ('aaaa0005-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 200000, 2500, 'aaaa0003-0000-4000-8000-000000000002', '2026-11-24T05:30:00.000Z', '2026-11-24', 'Top up DANA', false, '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1),
    ('aaaa0005-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000002', 'aaaa0002-0000-4000-8000-000000000001', 100000, 0,    NULL,                                    '2026-11-24T17:00:00.000Z', '2026-11-25', 'Zero-fee transfer', false, '2026-11-24T17:00:00.000Z', '2026-11-24T17:00:00.000Z', 1);
$$, 'valid transfers (fee-bearing and zero-fee)');

SELECT lives_ok($$
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0006-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-11-01', 600000, '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);
$$, 'valid monthly budget');

SELECT lives_ok($$
  INSERT INTO public.safe_to_spend_configs (id, user_id, selection_mode, planned_obligations, emergency_reserve, next_income_on, created_at, updated_at, version)
  VALUES ('aaaa0007-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'selected', 3405000, 1000000, '2026-12-04', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);
  INSERT INTO public.safe_to_spend_wallets (user_id, config_id, wallet_id)
  VALUES ('11111111-1111-4111-8111-111111111111', 'aaaa0007-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000001');
$$, 'valid safe_to_spend_configs and safe_to_spend_wallets');

SELECT lives_ok($$
  INSERT INTO public.sync_counters (user_id, last_seq) VALUES ('11111111-1111-4111-8111-111111111111', 1);
  INSERT INTO public.sync_changes (user_id, seq, entity_type, entity_id, version, payload, committed_at)
  VALUES ('11111111-1111-4111-8111-111111111111', 1, 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{"id":"aaaa0002-0000-4000-8000-000000000001","initial_balance":2450000}'::jsonb, '2026-11-24T05:30:00.000Z');
  INSERT INTO public.sync_operation_receipts (user_id, operation_id, payload_hash, outcome, entity_type, entity_id, server_version, response, created_at)
  VALUES ('11111111-1111-4111-8111-111111111111', 'aaaa0009-0000-4000-8000-000000000001', '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef', 'accepted', 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{"status":"accepted"}'::jsonb, '2026-11-24T05:30:00.000Z');
$$, 'valid cloud sync metadata rows insert cleanly');

-- ============================================================================
-- 2. Monetary bounds & negative / zero rejections
-- ============================================================================
SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'Neg', 'cash', -1, '2026-11-01', 'cash', 'indigo', now(), now(), 1);
$$, '23514', NULL, 'rejects negative wallet initial_balance');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'MaxPlus1', 'cash', 1000000000001, '2026-11-01', 'cash', 'indigo', now(), now(), 1);
$$, '23514', NULL, 'rejects wallet initial_balance above Rp1T limit');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000003', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 0, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects zero transaction amount');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000004', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000000000001, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects transaction amount above Rp1T limit');

SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000005', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 50000, -100, NULL, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects negative transfer fee_amount');

SELECT throws_ok($$
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000006', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-12-01', 0, now(), now(), 1);
$$, '23514', NULL, 'rejects zero budget limit_amount');

SELECT throws_ok($$
  UPDATE public.safe_to_spend_configs
  SET planned_obligations = -500
  WHERE id = 'aaaa0007-0000-4000-8000-000000000001';
$$, '23514', NULL, 'rejects negative safe_to_spend planned_obligations');

SELECT throws_ok($$
  UPDATE public.safe_to_spend_configs
  SET emergency_reserve = 1000000000001
  WHERE id = 'aaaa0007-0000-4000-8000-000000000001';
$$, '23514', NULL, 'rejects safe_to_spend emergency_reserve above Rp1T');

-- ============================================================================
-- 3. Invalid enums, version < 1, name/note lengths
-- ============================================================================
SELECT throws_ok($$
  UPDATE public.profiles SET currency = 'USD' WHERE id = 'aaaa0001-0000-4000-8000-000000000001';
$$, '23514', NULL, 'rejects non-IDR currency');

SELECT throws_ok($$
  UPDATE public.profiles SET accounting_timezone = 'UTC' WHERE id = 'aaaa0001-0000-4000-8000-000000000001';
$$, '23514', NULL, 'rejects non-Asia/Jakarta timezone');

SELECT throws_ok($$
  UPDATE public.profiles SET appearance = 'system' WHERE id = 'aaaa0001-0000-4000-8000-000000000001';
$$, '23514', NULL, 'rejects unsupported cloud profile appearance enum');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000007', '11111111-1111-4111-8111-111111111111', 'Crypto', 'crypto', 0, '2026-11-01', 'wallet', 'indigo', now(), now(), 1);
$$, '23514', NULL, 'rejects invalid wallet type enum');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000008', '11111111-1111-4111-8111-111111111111', 'WrongIcon', 'cash', 0, '2026-11-01', 'food', 'indigo', now(), now(), 1);
$$, '23514', NULL, 'rejects category icon_key on wallet');

SELECT throws_ok($$
  INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000009', '11111111-1111-4111-8111-111111111111', 'WrongIcon', 'expense', 'bank', 'indigo', now(), now(), 1);
$$, '23514', NULL, 'rejects wallet icon_key on category');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000010', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'transfer', 10000, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects transfer kind in transactions table');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000011', '11111111-1111-4111-8111-111111111111', 'ZeroVer', 'cash', 0, '2026-11-01', 'cash', 'indigo', now(), now(), 0);
$$, '23514', NULL, 'rejects cloud version = 0 (cloud rows require version >= 1)');

SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000012', '11111111-1111-4111-8111-111111111111', ' Untrimmed ', 'cash', 0, '2026-11-01', 'cash', 'indigo', now(), now(), 1);
$$, '23514', NULL, 'rejects untrimmed wallet name');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, note, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000013', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000, '2026-11-24T05:30:00.000Z', '2026-11-24', repeat('a', 501), now(), now(), 1);
$$, '23514', NULL, 'rejects note exceeding 500 characters');

-- ============================================================================
-- 4. Transfer rules, unique constraints & system category protection
-- ============================================================================
SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000014', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000001', 50000, 0, NULL, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects transfer with identical source and destination wallet');

SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000015', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 50000, 2500, NULL, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects positive transfer fee without fee_category_id');

SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000016', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 50000, 0, 'aaaa0003-0000-4000-8000-000000000002', '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects zero transfer fee with non-null fee_category_id');

SELECT throws_ok($$
  INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, system_key, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000017', '11111111-1111-4111-8111-111111111111', 'Dup Fee', 'expense', 'transfer', 'indigo', 'transfer_fee', now(), now(), 1);
$$, '23505', NULL, 'rejects duplicate transfer_fee system category for same owner');

SELECT throws_ok($$
  UPDATE public.categories
  SET archived_at = now()
  WHERE id = 'aaaa0003-0000-4000-8000-000000000002';
$$, '23514', NULL, 'rejects archiving system transfer_fee category');

SELECT throws_ok($$
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000018', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-11-01', 700000, now(), now(), 1);
$$, '23505', NULL, 'rejects duplicate active budget for same owner/category/month');

SELECT throws_ok($$
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000019', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-12-15', 700000, now(), now(), 1);
$$, '23514', NULL, 'rejects budget period_start not on first day of month');

SELECT lives_ok($$
  UPDATE public.budgets
  SET deleted_at = '2026-11-25T05:30:00.000Z', updated_at = '2026-11-25T05:30:00.000Z', version = 2
  WHERE id = 'aaaa0006-0000-4000-8000-000000000001';
  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0006-0000-4000-8000-000000000002', '11111111-1111-4111-8111-111111111111', 'aaaa0003-0000-4000-8000-000000000001', '2026-11-01', 650000, '2026-11-25T06:00:00.000Z', '2026-11-25T06:00:00.000Z', 1);
$$, 'tombstoning a budget allows recreating a new active budget UUID for same category/month');

SELECT throws_ok($$
  INSERT INTO public.safe_to_spend_configs (id, user_id, selection_mode, planned_obligations, emergency_reserve, next_income_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000020', '11111111-1111-4111-8111-111111111111', 'all_active', 0, 0, '2026-12-04', now(), now(), 1);
$$, '23505', NULL, 'rejects second Safe-to-Spend root for same owner');

-- ============================================================================
-- 5. Cross-owner composite FK rejection & invalid auth.users reference
-- ============================================================================
SELECT throws_ok($$
  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES ('99990001-0000-4000-8000-000000000001', '99999999-9999-4999-8999-999999999999', 'Ghost', 'cash', 0, '2026-11-01', 'cash', 'indigo', now(), now(), 1);
$$, '23503', NULL, 'rejects wallet referencing non-existent auth.users id');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000021', '11111111-1111-4111-8111-111111111111', 'bbbb0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 10000, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23503', NULL, 'rejects cross-owner wallet reference in transactions');

SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000022', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'bbbb0003-0000-4000-8000-000000000001', 'expense', 10000, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23503', NULL, 'rejects cross-owner category reference in transactions');

SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000023', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'bbbb0002-0000-4000-8000-000000000001', 10000, 0, NULL, '2026-11-24T05:30:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23503', NULL, 'rejects cross-owner destination wallet in transfers');

SELECT throws_ok($$
  INSERT INTO public.safe_to_spend_wallets (user_id, config_id, wallet_id)
  VALUES ('11111111-1111-4111-8111-111111111111', 'aaaa0007-0000-4000-8000-000000000001', 'bbbb0002-0000-4000-8000-000000000001');
$$, '23503', NULL, 'rejects cross-owner wallet in safe_to_spend_wallets');

-- ============================================================================
-- 6. Asia/Jakarta occurred_on consistency
-- ============================================================================
SELECT throws_ok($$
  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000024', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 10000, '2026-11-24T17:00:00.000Z', '2026-11-24', now(), now(), 1);
$$, '23514', NULL, 'rejects transaction occurred_on mismatch across Asia/Jakarta midnight (17:00Z is next day WIB)');

SELECT throws_ok($$
  INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES ('aaaa0099-0000-4000-8000-000000000025', '11111111-1111-4111-8111-111111111111', 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 10000, 0, NULL, '2026-11-24T16:59:59.999Z', '2026-11-25', now(), now(), 1);
$$, '23514', NULL, 'rejects transfer occurred_on mismatch before Asia/Jakarta midnight (16:59:59.999Z is still 24 Nov WIB)');

-- ============================================================================
-- 7. Archive, tombstone preservation & NO hard-delete cascade
-- ============================================================================
SELECT lives_ok($$
  UPDATE public.wallets SET archived_at = '2026-11-25T05:30:00.000Z', updated_at = '2026-11-25T05:30:00.000Z', version = 2
  WHERE id = 'aaaa0002-0000-4000-8000-000000000001';
  UPDATE public.transactions SET deleted_at = '2026-11-25T05:31:00.000Z', updated_at = '2026-11-25T05:31:00.000Z', version = 2
  WHERE id = 'aaaa0004-0000-4000-8000-000000000001';
$$, 'archiving referenced wallet and tombstoning transaction preserve full references');

SELECT throws_ok($$
  DELETE FROM public.wallets WHERE id = 'aaaa0002-0000-4000-8000-000000000001';
$$, '23503', NULL, 'hard-deleting referenced wallet is blocked by ON DELETE RESTRICT');

SELECT throws_ok($$
  DELETE FROM public.categories WHERE id = 'aaaa0003-0000-4000-8000-000000000001';
$$, '23503', NULL, 'hard-deleting referenced category is blocked by ON DELETE RESTRICT');

-- ============================================================================
-- 8. Cloud sync metadata constraints
-- ============================================================================
SELECT throws_ok($$
  INSERT INTO public.sync_changes (user_id, seq, entity_type, entity_id, version, payload, committed_at)
  VALUES ('11111111-1111-4111-8111-111111111111', 2, 'sync_outbox', 'aaaa0002-0000-4000-8000-000000000001', 1, '{}'::jsonb, now());
$$, '23514', NULL, 'rejects non-allowlisted entity_type in sync_changes');

SELECT throws_ok($$
  INSERT INTO public.sync_operation_receipts (user_id, operation_id, payload_hash, outcome, entity_type, entity_id, server_version, response, created_at)
  VALUES ('11111111-1111-4111-8111-111111111111', 'aaaa0009-0000-4000-8000-000000000002', 'NOT-A-VALID-SHA256', 'accepted', 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{}'::jsonb, now());
$$, '23514', NULL, 'rejects malformed payload_hash in sync_operation_receipts');

SELECT * FROM finish();

ROLLBACK;
