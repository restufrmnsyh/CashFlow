-- CashFlow M5A — Hosted Financial Schema Integrity Verification (Rolled-Back Transaction)
--
-- Runs entirely inside a single `BEGIN; ... ROLLBACK;` transaction using PL/pgSQL
-- subtransaction exception blocks (`BEGIN ... EXCEPTION WHEN ... END;`), requires
-- zero extra PostgreSQL extensions, and leaves ZERO persistent rows or auth users.
--
-- Scope note:
--   Verifies M5A SQL CHECK, UNIQUE, partial UNIQUE, and same-owner RESTRICT FK
--   constraints directly on hosted PostgreSQL 17. Cross-row transactional rules
--   (e.g., category kind matching, future-date server clock checks, opened_on
--   lower bounds, archived-entity new-selection blocks, aggregate cap, version
--   locking) remain M6A RPC scope.

DO $m5a$
DECLARE
  v_owner_a CONSTANT uuid := '11111111-1111-4111-8111-111111111111';
  v_owner_b CONSTANT uuid := '22222222-2222-4222-8222-222222222222';
  v_ts CONSTANT timestamptz(3) := '2026-11-24T05:30:00.000Z';
  v_existing_users bigint := 0;
  v_existing_financial_rows bigint := 0;
  v_passed integer := 0;
BEGIN
  -- Production-safety guard: refuse to execute against any database containing
  -- real users or existing financial records (prevents accidental prod runs).
  SELECT count(*) INTO v_existing_users
  FROM auth.users
  WHERE coalesce(email, '') NOT LIKE '%@cashflow-staging.test';

  SELECT
    (SELECT count(*) FROM public.profiles) +
    (SELECT count(*) FROM public.wallets) +
    (SELECT count(*) FROM public.transactions) +
    (SELECT count(*) FROM public.transfers)
  INTO v_existing_financial_rows;

  IF v_existing_users > 0 OR v_existing_financial_rows > 0 THEN
    RAISE EXCEPTION
      'Refusing to run hosted_constraints_check.sql on non-empty/non-staging database (non_staging_users=%, financial_rows=%).',
      v_existing_users,
      v_existing_financial_rows;
  END IF;

  BEGIN
  -- Temporary transaction-local auth users (rolled back at end of script)
  INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
  VALUES
    (v_owner_a, 'authenticated', 'authenticated', 'rollback-a@cashflow-staging.test', now(), now()),
    (v_owner_b, 'authenticated', 'authenticated', 'rollback-b@cashflow-staging.test', now(), now());

  -- Seed valid baseline rows for Owner A & Owner B
  INSERT INTO public.profiles (id, user_id, display_name, created_at, updated_at, version)
  VALUES
    ('aaaa0001-0000-4000-8000-000000000001', v_owner_a, 'Rollback A', v_ts, v_ts, 1),
    ('bbbb0001-0000-4000-8000-000000000001', v_owner_b, 'Rollback B', v_ts, v_ts, 1);

  INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
  VALUES
    ('aaaa0002-0000-4000-8000-000000000001', v_owner_a, 'BCA A',   'bank',    2450000, '2026-10-01', 'bank',   'indigo', v_ts, v_ts, 1),
    ('aaaa0002-0000-4000-8000-000000000002', v_owner_a, 'DANA A',  'ewallet', 1295000, '2026-10-01', 'wallet', 'green',  v_ts, v_ts, 1),
    ('bbbb0002-0000-4000-8000-000000000001', v_owner_b, 'Tunai B', 'cash',    1000000, '2026-10-01', 'cash',   'amber',  v_ts, v_ts, 1);

  INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, system_key, created_at, updated_at, version)
  VALUES
    ('aaaa0003-0000-4000-8000-000000000001', v_owner_a, 'Makanan',        'expense', 'food',     'amber',  NULL,           v_ts, v_ts, 1),
    ('aaaa0003-0000-4000-8000-000000000002', v_owner_a, 'Biaya transfer', 'expense', 'transfer', 'indigo', 'transfer_fee', v_ts, v_ts, 1),
    ('bbbb0003-0000-4000-8000-000000000001', v_owner_b, 'Belanja B',      'expense', 'shopping', 'red',    NULL,           v_ts, v_ts, 1);

  INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
  VALUES
    ('aaaa0004-0000-4000-8000-000000000001', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 35000, '2026-11-24T16:59:59.999Z', '2026-11-24', v_ts, v_ts, 1),
    ('aaaa0004-0000-4000-8000-000000000002', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000000000000, '2026-11-24T17:00:00.000Z', '2026-11-25', v_ts, v_ts, 1);

  INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
  VALUES ('aaaa0006-0000-4000-8000-000000000001', v_owner_a, 'aaaa0003-0000-4000-8000-000000000001', '2026-11-01', 600000, v_ts, v_ts, 1);

  INSERT INTO public.safe_to_spend_configs (id, user_id, selection_mode, planned_obligations, emergency_reserve, next_income_on, created_at, updated_at, version)
  VALUES ('aaaa0007-0000-4000-8000-000000000001', v_owner_a, 'selected', 500000, 200000, '2026-12-04', v_ts, v_ts, 1);

  v_passed := v_passed + 1;

  -- 1. Cross-owner composite FK rejection: transactions -> Owner B wallet
  BEGIN
    INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000001', v_owner_a, 'bbbb0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: cross-owner transaction wallet FK was not rejected';
  EXCEPTION WHEN foreign_key_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 2. Cross-owner composite FK rejection: transactions -> Owner B category
  BEGIN
    INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000002', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'bbbb0003-0000-4000-8000-000000000001', 'expense', 1000, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: cross-owner transaction category FK was not rejected';
  EXCEPTION WHEN foreign_key_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 3. Cross-owner composite FK rejection: transfers -> Owner B destination wallet
  BEGIN
    INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000003', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'bbbb0002-0000-4000-8000-000000000001', 1000, 0, NULL, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: cross-owner transfer wallet FK was not rejected';
  EXCEPTION WHEN foreign_key_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 4. Cross-owner composite FK rejection: safe_to_spend_wallets -> Owner B wallet
  BEGIN
    INSERT INTO public.safe_to_spend_wallets (user_id, config_id, wallet_id)
    VALUES (v_owner_a, 'aaaa0007-0000-4000-8000-000000000001', 'bbbb0002-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'FAIL: cross-owner safe_to_spend_wallets FK was not rejected';
  EXCEPTION WHEN foreign_key_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 5. Invalid money amounts: negative wallet balance
  BEGIN
    INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000004', v_owner_a, 'Neg', 'cash', -1, '2026-11-01', 'cash', 'indigo', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: negative initial_balance was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 6. Invalid money amounts: zero transaction amount
  BEGIN
    INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000005', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 0, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: zero transaction amount was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 7. Invalid money amounts: > Rp1T boundary
  BEGIN
    INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000006', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000000000001, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: > Rp1T transaction amount was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 8. Invalid enum values: wallet type, icon_key, transaction kind='transfer'
  BEGIN
    INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000007', v_owner_a, 'BadEnum', 'crypto', 0, '2026-11-01', 'cash', 'indigo', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: invalid wallet type enum was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000008', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'transfer', 1000, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: invalid transaction kind=transfer was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 9. Transfer source = destination rejection
  BEGIN
    INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000009', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000001', 1000, 0, NULL, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: transfer with identical source and destination wallet was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 10. Transfer fee consistency (fee > 0 without category AND fee = 0 with category)
  BEGIN
    INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000010', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 1000, 2500, NULL, v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: positive transfer fee with NULL fee_category_id was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000011', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 1000, 0, 'aaaa0003-0000-4000-8000-000000000002', v_ts, '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: zero transfer fee with non-NULL fee_category_id was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 11. Duplicate active budget & non-first-of-month period_start
  BEGIN
    INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000012', v_owner_a, 'aaaa0003-0000-4000-8000-000000000001', '2026-11-01', 700000, v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: duplicate active budget was not rejected';
  EXCEPTION WHEN unique_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    INSERT INTO public.budgets (id, user_id, category_id, period_start, limit_amount, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000013', v_owner_a, 'aaaa0003-0000-4000-8000-000000000001', '2026-12-15', 700000, v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: non-first-of-month budget period_start was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 12. Duplicate transfer_fee system category & archive protection
  BEGIN
    INSERT INTO public.categories (id, user_id, name, kind, icon_key, color_key, system_key, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000014', v_owner_a, 'Dup Fee', 'expense', 'transfer', 'indigo', 'transfer_fee', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: duplicate transfer_fee system category was not rejected';
  EXCEPTION WHEN unique_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    UPDATE public.categories SET archived_at = v_ts WHERE id = 'aaaa0003-0000-4000-8000-000000000002';
    RAISE EXCEPTION 'FAIL: archiving system transfer_fee category was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 13. Duplicate Safe-to-Spend root & duplicate profile per owner
  BEGIN
    INSERT INTO public.safe_to_spend_configs (id, user_id, selection_mode, planned_obligations, emergency_reserve, next_income_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000015', v_owner_a, 'all_active', 0, 0, '2026-12-04', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: duplicate Safe-to-Spend root was not rejected';
  EXCEPTION WHEN unique_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    INSERT INTO public.profiles (id, user_id, display_name, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000016', v_owner_a, 'Dup Profile', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: duplicate profile per user_id was not rejected';
  EXCEPTION WHEN unique_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 14. Asia/Jakarta occurred_on consistency across midnight (UTC+7)
  BEGIN
    INSERT INTO public.transactions (id, user_id, wallet_id, category_id, kind, amount, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000017', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0003-0000-4000-8000-000000000001', 'expense', 1000, '2026-11-24T17:00:00.000Z', '2026-11-24', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: transaction Jakarta midnight mismatch (17:00Z vs 24 Nov) was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    INSERT INTO public.transfers (id, user_id, source_wallet_id, destination_wallet_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000018', v_owner_a, 'aaaa0002-0000-4000-8000-000000000001', 'aaaa0002-0000-4000-8000-000000000002', 1000, 0, NULL, '2026-11-24T16:59:59.999Z', '2026-11-25', v_ts, v_ts, 1);
    RAISE EXCEPTION 'FAIL: transfer Jakarta midnight mismatch (16:59:59.999Z vs 25 Nov) was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 15. RESTRICT FK behavior: hard-deleting referenced wallet & category blocked
  BEGIN
    DELETE FROM public.wallets WHERE id = 'aaaa0002-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'FAIL: hard-deleting referenced wallet was not blocked by RESTRICT';
  EXCEPTION WHEN foreign_key_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    DELETE FROM public.categories WHERE id = 'aaaa0003-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'FAIL: hard-deleting referenced category was not blocked by RESTRICT';
  EXCEPTION WHEN foreign_key_violation THEN
    v_passed := v_passed + 1;
  END;

  -- 16. Cloud version >= 1 & sync_operation_receipts SHA-256 format check
  BEGIN
    INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
    VALUES ('aaaa0099-0000-4000-8000-000000000019', v_owner_a, 'VerZero', 'cash', 0, '2026-11-01', 'cash', 'indigo', v_ts, v_ts, 0);
    RAISE EXCEPTION 'FAIL: cloud version=0 was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  BEGIN
    INSERT INTO public.sync_operation_receipts (user_id, operation_id, payload_hash, outcome, entity_type, entity_id, server_version, response, created_at)
    VALUES (v_owner_a, 'aaaa0099-0000-4000-8000-000000000020', 'BAD_HASH', 'accepted', 'wallets', 'aaaa0002-0000-4000-8000-000000000001', 1, '{}'::jsonb, v_ts);
    RAISE EXCEPTION 'FAIL: malformed payload_hash was not rejected';
  EXCEPTION WHEN check_violation THEN
    v_passed := v_passed + 1;
  END;

  IF v_passed <> 25 THEN
    RAISE EXCEPTION 'Expected 25 constraint assertions to pass, got %', v_passed;
  END IF;

  -- Force automatic PostgreSQL subtransaction rollback so zero rows or auth users persist.
  RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'HOSTED_CONSTRAINTS_OK_25_OF_25';
  EXCEPTION
    WHEN SQLSTATE 'P0001' THEN
      IF SQLERRM <> 'HOSTED_CONSTRAINTS_OK_25_OF_25' THEN
        RAISE;
      END IF;
      RAISE NOTICE 'HOSTED_CONSTRAINTS_OK: 25/25 constraint assertions passed and subtransaction rolled back cleanly.';
  END;
END $m5a$;
