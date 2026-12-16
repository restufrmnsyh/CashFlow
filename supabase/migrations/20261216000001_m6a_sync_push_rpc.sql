-- CashFlow M6A — Server Sync Protocol, Canonical Hashing & Authenticated Push RPC
-- Authoritative contracts:
--   docs/SYNC_SPECIFICATION.md
--   docs/DATABASE_SCHEMA.md
--   docs/BUSINESS_RULES.md
--   supabase/migrations/20261208000001_m5a_cloud_schema.sql
--   supabase/migrations/20261208000002_m5a_rls_and_grants.sql
--
-- Scope boundary (M6A only):
--   - Additive migration; never alters or weakens M5A schema, forced RLS, or
--     direct-DML denial for anon/authenticated.
--   - Introduces dedicated least-privilege NOLOGIN definer role
--     `cashflow_sync_writer` (no BYPASSRLS, no SUPERUSER, no LOGIN) so forced
--     RLS remains active as defense-in-depth inside the SECURITY DEFINER RPC.
--   - Introduces private schema `cashflow_sync` (not exposed via PostgREST)
--     holding canonical JSON serialization, SHA-256 hashing, and validation
--     helpers.
--   - Exposes exactly one narrow authenticated RPC:
--     `public.push_sync_operation(p_envelope jsonb) RETURNS jsonb`.
--   - Does NOT implement pull RPCs (M6B), conflict resolution UI/accept_remote
--     writes (M6C), or receipt/journal pruning.

-- ============================================================================
-- 1. Dedicated Least-Privilege NOLOGIN Role & Private Helper Schema
-- ============================================================================

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'cashflow_sync_writer'
  ) THEN
    CREATE ROLE cashflow_sync_writer
      NOLOGIN
      NOINHERIT
      NOCREATEDB
      NOCREATEROLE
      NOREPLICATION;
  END IF;
END
$$;

-- Allow the migration runner to transfer ownership of sync functions to
-- `cashflow_sync_writer` cleanly on PostgreSQL 17 (including non-superuser
-- Supabase environments). `anon`, `authenticated`, and `PUBLIC` are NEVER
-- granted membership in `cashflow_sync_writer`.
DO $$
BEGIN
  EXECUTE pg_catalog.format(
    'GRANT cashflow_sync_writer TO %I',
    current_user
  );
END
$$;

-- Keep private schema `cashflow_sync` owned by the database administrator
-- (never owned by `cashflow_sync_writer`) so `cashflow_sync_writer` cannot
-- create, drop, or alter private rollout-authorization objects.
CREATE SCHEMA IF NOT EXISTS cashflow_sync;
REVOKE ALL ON SCHEMA cashflow_sync FROM PUBLIC, anon, authenticated, cashflow_sync_writer;
GRANT USAGE, CREATE ON SCHEMA cashflow_sync TO cashflow_sync_writer;

GRANT USAGE ON SCHEMA public TO cashflow_sync_writer;

-- Canonical UUID helper (used by current_auth_uid and envelope validation).
CREATE OR REPLACE FUNCTION cashflow_sync.is_canonical_uuid(p_text text)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog
AS $$
  SELECT p_text IS NOT NULL
    AND pg_catalog.length(p_text) = 36
    AND p_text ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
$$;

ALTER FUNCTION cashflow_sync.is_canonical_uuid(text) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.is_canonical_uuid(text) FROM PUBLIC, anon, authenticated;

-- Reads verified JWT `sub` claim from PostgREST GUC settings identically to
-- Supabase `auth.uid()`, without requiring USAGE on the `supabase_admin`-owned
-- `auth` schema for the least-privilege `cashflow_sync_writer` NOLOGIN role.
CREATE OR REPLACE FUNCTION cashflow_sync.current_auth_uid()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
DECLARE
  v_sub text;
  v_claims text;
BEGIN
  v_sub := NULLIF(pg_catalog.current_setting('request.jwt.claim.sub', true), '');
  IF v_sub IS NULL THEN
    v_claims := NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '');
    IF v_claims IS NOT NULL THEN
      v_sub := (v_claims::jsonb ->> 'sub');
    END IF;
  END IF;
  IF v_sub IS NULL OR NOT cashflow_sync.is_canonical_uuid(pg_catalog.lower(v_sub)) THEN
    RETURN NULL;
  END IF;
  RETURN v_sub::uuid;
EXCEPTION WHEN OTHERS THEN
  RETURN NULL;
END;
$$;

ALTER FUNCTION cashflow_sync.current_auth_uid() OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.current_auth_uid() FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 1b. Server-Side Rollout Authorization Allowlist (Deny-by-Default)
-- ============================================================================
-- Owned by the database administrator (never `cashflow_sync_writer`, `anon`,
-- or `authenticated`). Default state is EMPTY with ZERO hardcoded owner UUIDs.
-- `cashflow_sync_writer` receives ONLY column-scoped SELECT (user_id, revoked_at)
-- under FORCE ROW LEVEL SECURITY so it can verify the caller's own row and can
-- NEVER insert, update, delete, or read other owners' authorization records.
CREATE TABLE IF NOT EXISTS cashflow_sync.sync_authorized_owners (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  authorized_at timestamptz(3) NOT NULL DEFAULT pg_catalog.date_trunc('milliseconds', pg_catalog.clock_timestamp()),
  revoked_at timestamptz(3) NULL,
  note text NOT NULL DEFAULT '',
  CONSTRAINT chk_sync_authorized_owners_note_len
    CHECK (pg_catalog.char_length(note) <= 200),
  CONSTRAINT chk_sync_authorized_owners_revoked_order
    CHECK (revoked_at IS NULL OR revoked_at >= authorized_at)
);

ALTER TABLE cashflow_sync.sync_authorized_owners ENABLE ROW LEVEL SECURITY;
ALTER TABLE cashflow_sync.sync_authorized_owners FORCE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE cashflow_sync.sync_authorized_owners
  FROM PUBLIC, anon, authenticated, cashflow_sync_writer;
GRANT SELECT (user_id, revoked_at) ON TABLE cashflow_sync.sync_authorized_owners
  TO cashflow_sync_writer;

CREATE POLICY sync_authorized_owners_writer_select
  ON cashflow_sync.sync_authorized_owners
  FOR SELECT TO cashflow_sync_writer
  USING (
    (SELECT cashflow_sync.current_auth_uid()) IS NOT NULL
    AND user_id = (SELECT cashflow_sync.current_auth_uid())
  );

-- Admin-only (SECURITY INVOKER) helpers to grant/re-grant and revoke owner
-- authorization cleanly without exposing any modification path to anon,
-- authenticated, or cashflow_sync_writer.
CREATE OR REPLACE FUNCTION cashflow_sync.authorize_sync_owner(
  p_user_id uuid,
  p_note text DEFAULT ''
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, cashflow_sync
AS $$
DECLARE
  v_now timestamptz(3) := pg_catalog.date_trunc('milliseconds', pg_catalog.clock_timestamp())::timestamptz(3);
  v_note text := COALESCE(p_note, '');
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'p_user_id is required.' USING ERRCODE = '22004';
  END IF;
  IF pg_catalog.char_length(v_note) > 200 THEN
    RAISE EXCEPTION 'p_note exceeds 200 characters.' USING ERRCODE = '22001';
  END IF;
  INSERT INTO cashflow_sync.sync_authorized_owners (
    user_id,
    authorized_at,
    revoked_at,
    note
  )
  VALUES (
    p_user_id,
    v_now,
    NULL,
    v_note
  )
  ON CONFLICT (user_id) DO UPDATE
    SET authorized_at = v_now,
        revoked_at = NULL,
        note = EXCLUDED.note;
END;
$$;

REVOKE ALL ON FUNCTION cashflow_sync.authorize_sync_owner(uuid, text)
  FROM PUBLIC, anon, authenticated, cashflow_sync_writer;

CREATE OR REPLACE FUNCTION cashflow_sync.revoke_sync_owner(
  p_user_id uuid,
  p_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, cashflow_sync
AS $$
DECLARE
  v_now timestamptz(3) := pg_catalog.date_trunc('milliseconds', pg_catalog.clock_timestamp())::timestamptz(3);
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'p_user_id is required.' USING ERRCODE = '22004';
  END IF;
  IF p_note IS NOT NULL AND pg_catalog.char_length(p_note) > 200 THEN
    RAISE EXCEPTION 'p_note exceeds 200 characters.' USING ERRCODE = '22001';
  END IF;
  UPDATE cashflow_sync.sync_authorized_owners
     SET revoked_at = GREATEST(v_now, authorized_at),
         note = COALESCE(p_note, note)
   WHERE user_id = p_user_id;
END;
$$;

REVOKE ALL ON FUNCTION cashflow_sync.revoke_sync_owner(uuid, text)
  FROM PUBLIC, anon, authenticated, cashflow_sync_writer;

-- Minimal per-table privileges for the internal sync writer role:
-- - Domain root tables & sync_counters: SELECT, INSERT, UPDATE (never DELETE;
--   domain records are soft-tombstoned, never physically deleted).
-- - safe_to_spend_wallets: SELECT, INSERT, DELETE (aggregate child replacement).
-- - sync_changes & sync_operation_receipts: SELECT, INSERT (append-only / immutable).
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
FROM cashflow_sync_writer;

GRANT SELECT, INSERT, UPDATE ON TABLE
  public.profiles,
  public.wallets,
  public.categories,
  public.transactions,
  public.transfers,
  public.budgets,
  public.safe_to_spend_configs,
  public.sync_counters
TO cashflow_sync_writer;

GRANT SELECT, INSERT, DELETE ON TABLE
  public.safe_to_spend_wallets
TO cashflow_sync_writer;

GRANT SELECT, INSERT ON TABLE
  public.sync_changes,
  public.sync_operation_receipts
TO cashflow_sync_writer;

-- Defense-in-depth owner-scoped RLS policies for `cashflow_sync_writer`.
-- Because all 11 tables enforce FORCE ROW LEVEL SECURITY and
-- `cashflow_sync_writer` has NO BYPASSRLS, PostgreSQL enforces owner isolation
-- even inside the SECURITY DEFINER RPC.

CREATE POLICY profiles_sync_writer_select ON public.profiles
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY profiles_sync_writer_insert ON public.profiles
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY profiles_sync_writer_update ON public.profiles
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY wallets_sync_writer_select ON public.wallets
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY wallets_sync_writer_insert ON public.wallets
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY wallets_sync_writer_update ON public.wallets
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY categories_sync_writer_select ON public.categories
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY categories_sync_writer_insert ON public.categories
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY categories_sync_writer_update ON public.categories
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY transactions_sync_writer_select ON public.transactions
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY transactions_sync_writer_insert ON public.transactions
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY transactions_sync_writer_update ON public.transactions
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY transfers_sync_writer_select ON public.transfers
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY transfers_sync_writer_insert ON public.transfers
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY transfers_sync_writer_update ON public.transfers
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY budgets_sync_writer_select ON public.budgets
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY budgets_sync_writer_insert ON public.budgets
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY budgets_sync_writer_update ON public.budgets
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY safe_to_spend_configs_sync_writer_select ON public.safe_to_spend_configs
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY safe_to_spend_configs_sync_writer_insert ON public.safe_to_spend_configs
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY safe_to_spend_configs_sync_writer_update ON public.safe_to_spend_configs
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY safe_to_spend_wallets_sync_writer_select ON public.safe_to_spend_wallets
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY safe_to_spend_wallets_sync_writer_insert ON public.safe_to_spend_wallets
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY safe_to_spend_wallets_sync_writer_delete ON public.safe_to_spend_wallets
  FOR DELETE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY sync_counters_sync_writer_select ON public.sync_counters
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY sync_counters_sync_writer_insert ON public.sync_counters
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY sync_counters_sync_writer_update ON public.sync_counters
  FOR UPDATE TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()))
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY sync_changes_sync_writer_select ON public.sync_changes
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY sync_changes_sync_writer_insert ON public.sync_changes
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

CREATE POLICY sync_operation_receipts_sync_writer_select ON public.sync_operation_receipts
  FOR SELECT TO cashflow_sync_writer
  USING ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));
CREATE POLICY sync_operation_receipts_sync_writer_insert ON public.sync_operation_receipts
  FOR INSERT TO cashflow_sync_writer
  WITH CHECK ((SELECT cashflow_sync.current_auth_uid()) IS NOT NULL AND user_id = (SELECT cashflow_sync.current_auth_uid()));

-- ============================================================================
-- 2. Private Canonical JSON Serialization & Cross-Runtime SHA-256 Helpers
-- ============================================================================

-- Produces compact canonical JSON identical byte-for-byte to Dart's
-- `encodeSyncCanonicalJson`:
--   - Object keys sorted strictly by UTF-8 byte order (COLLATE "C"), NOT
--     PostgreSQL jsonb length-first order.
--   - Zero whitespace after `:` or `,`.
--   - Exact base-10 integer numbers only; rejects any decimal/exponent float.
--   - String escaping matches Dart jsonEncode (`\"`, `\\`, `\b`, `\f`, `\n`,
--     `\r`, `\t`, `\u00xx` for other 0x00..0x1f, literal UTF-8 for >= 0x20).
CREATE OR REPLACE FUNCTION cashflow_sync.canonical_json(p_value jsonb)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
STRICT
SET search_path = pg_catalog, cashflow_sync
AS $$
DECLARE
  v_type text;
  v_num_text text;
  v_int bigint;
  v_out text;
BEGIN
  v_type := pg_catalog.jsonb_typeof(p_value);

  IF v_type = 'null' THEN
    RETURN 'null';
  ELSIF v_type = 'boolean' THEN
    IF p_value::boolean THEN
      RETURN 'true';
    END IF;
    RETURN 'false';
  ELSIF v_type = 'string' THEN
    RETURN pg_catalog.to_json(p_value #>> '{}')::text;
  ELSIF v_type = 'number' THEN
    v_num_text := p_value #>> '{}';
    IF v_num_text ~ '[.eE]' THEN
      RAISE EXCEPTION 'cashflow_floating_point_not_allowed'
        USING ERRCODE = '22P02';
    END IF;
    BEGIN
      v_int := v_num_text::bigint;
    EXCEPTION WHEN numeric_value_out_of_range OR invalid_text_representation THEN
      RAISE EXCEPTION 'cashflow_integer_out_of_range'
        USING ERRCODE = '22003';
    END;
    RETURN v_int::text;
  ELSIF v_type = 'array' THEN
    SELECT '[' || COALESCE(
      pg_catalog.string_agg(
        cashflow_sync.canonical_json(elem),
        ',' ORDER BY ord
      ),
      ''
    ) || ']'
      INTO v_out
      FROM pg_catalog.jsonb_array_elements(p_value) WITH ORDINALITY AS t(elem, ord);
    RETURN v_out;
  ELSIF v_type = 'object' THEN
    SELECT '{' || COALESCE(
      pg_catalog.string_agg(
        pg_catalog.to_json(k)::text || ':' || cashflow_sync.canonical_json(v),
        ',' ORDER BY k COLLATE "C"
      ),
      ''
    ) || '}'
      INTO v_out
      FROM pg_catalog.jsonb_each(p_value) AS t(k, v);
    RETURN v_out;
  END IF;

  RAISE EXCEPTION 'cashflow_unsupported_json_type'
    USING ERRCODE = '22023';
END;
$$;

ALTER FUNCTION cashflow_sync.canonical_json(jsonb) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.canonical_json(jsonb) FROM PUBLIC, anon, authenticated;

-- Computes lowercase 64-hex SHA-256 over UTF-8 canonical JSON using built-in
-- PostgreSQL 17 `pg_catalog.sha256` (zero external extensions required).
CREATE OR REPLACE FUNCTION cashflow_sync.sha256_canonical(p_value jsonb)
RETURNS text
LANGUAGE sql
IMMUTABLE
STRICT
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.encode(
    pg_catalog.sha256(
      pg_catalog.convert_to(cashflow_sync.canonical_json(p_value), 'UTF8')
    ),
    'hex'
  );
$$;

ALTER FUNCTION cashflow_sync.sha256_canonical(jsonb) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.sha256_canonical(jsonb) FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 3. Private Parsing, Timestamp & Financial Validation Helpers
-- ============================================================================

CREATE OR REPLACE FUNCTION cashflow_sync.has_only_keys(p_obj jsonb, p_allowed text[])
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog
AS $$
  SELECT p_obj IS NOT NULL
    AND pg_catalog.jsonb_typeof(p_obj) = 'object'
    AND NOT EXISTS (
      SELECT 1
        FROM pg_catalog.jsonb_object_keys(p_obj) AS k(key_name)
       WHERE NOT (k.key_name = ANY(p_allowed))
    )
    AND NOT EXISTS (
      SELECT 1
        FROM pg_catalog.unnest(p_allowed) AS req(key_name)
       WHERE NOT (p_obj ? req.key_name)
    );
$$;

ALTER FUNCTION cashflow_sync.has_only_keys(jsonb, text[]) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.has_only_keys(jsonb, text[]) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.parse_exact_bigint(p_val jsonb)
RETURNS bigint
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog
AS $$
DECLARE
  v_raw text;
BEGIN
  IF p_val IS NULL OR pg_catalog.jsonb_typeof(p_val) <> 'number' THEN
    RAISE EXCEPTION 'cashflow_invalid_integer' USING ERRCODE = '22023';
  END IF;
  v_raw := p_val #>> '{}';
  IF v_raw ~ '[.eE]' THEN
    RAISE EXCEPTION 'cashflow_floating_point_not_allowed' USING ERRCODE = '22P02';
  END IF;
  RETURN v_raw::bigint;
EXCEPTION
  WHEN numeric_value_out_of_range OR invalid_text_representation THEN
    RAISE EXCEPTION 'cashflow_invalid_integer' USING ERRCODE = '22023';
END;
$$;

ALTER FUNCTION cashflow_sync.parse_exact_bigint(jsonb) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.parse_exact_bigint(jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.parse_nullable_bigint(p_val jsonb)
RETURNS bigint
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
BEGIN
  IF p_val IS NULL OR pg_catalog.jsonb_typeof(p_val) = 'null' THEN
    RETURN NULL;
  END IF;
  RETURN cashflow_sync.parse_exact_bigint(p_val);
END;
$$;

ALTER FUNCTION cashflow_sync.parse_nullable_bigint(jsonb) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.parse_nullable_bigint(jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.parse_iso_date(p_val jsonb)
RETURNS date
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog
AS $$
DECLARE
  v_raw text;
  v_date date;
BEGIN
  IF p_val IS NULL OR pg_catalog.jsonb_typeof(p_val) <> 'string' THEN
    RAISE EXCEPTION 'cashflow_invalid_date' USING ERRCODE = '22023';
  END IF;
  v_raw := p_val #>> '{}';
  IF v_raw !~ '^\d{4}-\d{2}-\d{2}$' THEN
    RAISE EXCEPTION 'cashflow_invalid_date' USING ERRCODE = '22023';
  END IF;
  v_date := v_raw::date;
  IF pg_catalog.to_char(v_date, 'YYYY-MM-DD') <> v_raw THEN
    RAISE EXCEPTION 'cashflow_invalid_date' USING ERRCODE = '22023';
  END IF;
  RETURN v_date;
EXCEPTION
  WHEN datetime_field_overflow OR invalid_datetime_format THEN
    RAISE EXCEPTION 'cashflow_invalid_date' USING ERRCODE = '22023';
END;
$$;

ALTER FUNCTION cashflow_sync.parse_iso_date(jsonb) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.parse_iso_date(jsonb) FROM PUBLIC, anon, authenticated;

-- Exact integer epoch-ms -> timestamptz(3) conversion (zero floating point).
CREATE OR REPLACE FUNCTION cashflow_sync.epoch_ms_to_timestamptz(p_ms bigint)
RETURNS timestamptz(3)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog
AS $$
BEGIN
  IF p_ms IS NULL THEN
    RETURN NULL;
  END IF;
  -- Enforce Gregorian years 1970..9999 (non-negative epoch ms) or valid range
  -- down to year 1900; reject nonsensical extremes.
  IF p_ms < -2208988800000 OR p_ms > 253402300799999 THEN
    RAISE EXCEPTION 'cashflow_timestamp_out_of_range' USING ERRCODE = '22003';
  END IF;
  RETURN (
    TIMESTAMPTZ '1970-01-01 00:00:00+00'
    + ((p_ms / 1000) * INTERVAL '1 second')
    + ((p_ms % 1000) * INTERVAL '1 millisecond')
  )::timestamptz(3);
END;
$$;

ALTER FUNCTION cashflow_sync.epoch_ms_to_timestamptz(bigint) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.epoch_ms_to_timestamptz(bigint) FROM PUBLIC, anon, authenticated;

-- Exact timestamptz(3) -> integer UTC epoch-ms conversion using PostgreSQL
-- exact numeric extract(epoch).
CREATE OR REPLACE FUNCTION cashflow_sync.timestamptz_to_epoch_ms(p_ts timestamptz(3))
RETURNS bigint
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog
AS $$
  SELECT CASE
    WHEN p_ts IS NULL THEN NULL
    ELSE pg_catalog.trunc(EXTRACT(epoch FROM p_ts) * 1000)::bigint
  END;
$$;

ALTER FUNCTION cashflow_sync.timestamptz_to_epoch_ms(timestamptz) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.timestamptz_to_epoch_ms(timestamptz) FROM PUBLIC, anon, authenticated;

-- Verifies that affected wallet balances and the owner's total balance remain
-- strictly within ±1,000,000,000,000,000 rupiah using exact PostgreSQL numeric
-- arithmetic (never wraps signed int64).
CREATE OR REPLACE FUNCTION cashflow_sync.check_owner_balance_bounds(
  p_uid uuid,
  p_wallet_ids uuid[]
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_max CONSTANT numeric := 1000000000000000::numeric;
  v_wallet_id uuid;
  v_wallet_bal numeric;
  v_total_bal numeric;
BEGIN
  IF p_wallet_ids IS NOT NULL THEN
    FOREACH v_wallet_id IN ARRAY p_wallet_ids LOOP
      SELECT
        COALESCE(w.initial_balance::numeric, 0)
        + COALESCE((
            SELECT pg_catalog.sum(
              CASE WHEN t.kind = 'income' THEN t.amount::numeric ELSE -(t.amount::numeric) END
            )
            FROM public.transactions t
            WHERE t.user_id = p_uid
              AND t.wallet_id = w.id
              AND t.deleted_at IS NULL
          ), 0)
        + COALESCE((
            SELECT pg_catalog.sum(tr.amount::numeric)
            FROM public.transfers tr
            WHERE tr.user_id = p_uid
              AND tr.destination_wallet_id = w.id
              AND tr.deleted_at IS NULL
          ), 0)
        - COALESCE((
            SELECT pg_catalog.sum(tr.amount::numeric + tr.fee_amount::numeric)
            FROM public.transfers tr
            WHERE tr.user_id = p_uid
              AND tr.source_wallet_id = w.id
              AND tr.deleted_at IS NULL
          ), 0)
      INTO v_wallet_bal
      FROM public.wallets w
      WHERE w.user_id = p_uid
        AND w.id = v_wallet_id
        AND w.deleted_at IS NULL;

      IF v_wallet_bal IS NOT NULL AND pg_catalog.abs(v_wallet_bal) > v_max THEN
        RETURN false;
      END IF;
    END LOOP;
  END IF;

  SELECT
    COALESCE((
      SELECT pg_catalog.sum(w.initial_balance::numeric)
      FROM public.wallets w
      WHERE w.user_id = p_uid
        AND w.deleted_at IS NULL
    ), 0)
    + COALESCE((
      SELECT pg_catalog.sum(
        CASE WHEN t.kind = 'income' THEN t.amount::numeric ELSE -(t.amount::numeric) END
      )
      FROM public.transactions t
      JOIN public.wallets w ON w.user_id = t.user_id AND w.id = t.wallet_id
      WHERE t.user_id = p_uid
        AND t.deleted_at IS NULL
        AND w.deleted_at IS NULL
    ), 0)
    - COALESCE((
      SELECT pg_catalog.sum(tr.fee_amount::numeric)
      FROM public.transfers tr
      JOIN public.wallets ws ON ws.user_id = tr.user_id AND ws.id = tr.source_wallet_id
      JOIN public.wallets wd ON wd.user_id = tr.user_id AND wd.id = tr.destination_wallet_id
      WHERE tr.user_id = p_uid
        AND tr.deleted_at IS NULL
        AND ws.deleted_at IS NULL
        AND wd.deleted_at IS NULL
    ), 0)
  INTO v_total_bal;

  IF pg_catalog.abs(COALESCE(v_total_bal, 0)) > v_max THEN
    RETURN false;
  END IF;

  RETURN true;
END;
$$;

ALTER FUNCTION cashflow_sync.check_owner_balance_bounds(uuid, uuid[]) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.check_owner_balance_bounds(uuid, uuid[]) FROM PUBLIC, anon, authenticated;

-- ============================================================================
-- 4. Private Canonical Server Snapshot Builders (for sync_changes & receipts)
-- ============================================================================

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_profile(p_row public.profiles)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'display_name', p_row.display_name,
    'currency', p_row.currency,
    'accounting_timezone', p_row.accounting_timezone,
    'appearance', p_row.appearance,
    'onboarding_completed_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.onboarding_completed_at),
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_profile(public.profiles) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_profile(public.profiles) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_wallet(p_row public.wallets)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'name', p_row.name,
    'type', p_row.type,
    'initial_balance', p_row.initial_balance,
    'opened_on', pg_catalog.to_char(p_row.opened_on, 'YYYY-MM-DD'),
    'icon_key', p_row.icon_key,
    'color_key', p_row.color_key,
    'archived_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.archived_at),
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_wallet(public.wallets) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_wallet(public.wallets) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_category(p_row public.categories)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'name', p_row.name,
    'kind', p_row.kind,
    'icon_key', p_row.icon_key,
    'color_key', p_row.color_key,
    'system_key', p_row.system_key,
    'archived_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.archived_at),
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_category(public.categories) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_category(public.categories) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_transaction(p_row public.transactions)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'wallet_id', p_row.wallet_id::text,
    'category_id', p_row.category_id::text,
    'kind', p_row.kind,
    'amount', p_row.amount,
    'occurred_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.occurred_at),
    'occurred_on', pg_catalog.to_char(p_row.occurred_on, 'YYYY-MM-DD'),
    'note', p_row.note,
    'negative_balance_confirmed', p_row.negative_balance_confirmed,
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_transaction(public.transactions) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_transaction(public.transactions) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_transfer(p_row public.transfers)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'source_wallet_id', p_row.source_wallet_id::text,
    'destination_wallet_id', p_row.destination_wallet_id::text,
    'amount', p_row.amount,
    'fee_amount', p_row.fee_amount,
    'fee_category_id', p_row.fee_category_id::text,
    'occurred_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.occurred_at),
    'occurred_on', pg_catalog.to_char(p_row.occurred_on, 'YYYY-MM-DD'),
    'note', p_row.note,
    'negative_balance_confirmed', p_row.negative_balance_confirmed,
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_transfer(public.transfers) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_transfer(public.transfers) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_budget(p_row public.budgets)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'category_id', p_row.category_id::text,
    'period_start', pg_catalog.to_char(p_row.period_start, 'YYYY-MM-DD'),
    'limit_amount', p_row.limit_amount,
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_budget(public.budgets) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_budget(public.budgets) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION cashflow_sync.snapshot_safe_to_spend(
  p_row public.safe_to_spend_configs
)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = pg_catalog, public, cashflow_sync
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'id', p_row.id::text,
    'selection_mode', p_row.selection_mode,
    'wallet_ids', COALESCE((
      SELECT pg_catalog.jsonb_agg(w.wallet_id::text ORDER BY w.wallet_id::text COLLATE "C")
      FROM public.safe_to_spend_wallets w
      WHERE w.user_id = p_row.user_id
        AND w.config_id = p_row.id
    ), '[]'::jsonb),
    'planned_obligations', p_row.planned_obligations,
    'emergency_reserve', p_row.emergency_reserve,
    'next_income_on', pg_catalog.to_char(p_row.next_income_on, 'YYYY-MM-DD'),
    'created_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.created_at),
    'updated_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.updated_at),
    'deleted_at', cashflow_sync.timestamptz_to_epoch_ms(p_row.deleted_at),
    'version', p_row.version
  );
$$;

ALTER FUNCTION cashflow_sync.snapshot_safe_to_spend(public.safe_to_spend_configs) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.snapshot_safe_to_spend(public.safe_to_spend_configs) FROM PUBLIC, anon, authenticated;

-- Helper that records an immutable durable receipt and returns the canonical
-- response JSONB.
CREATE OR REPLACE FUNCTION cashflow_sync.record_receipt(
  p_uid uuid,
  p_operation_id uuid,
  p_payload_hash text,
  p_outcome text,
  p_reason text,
  p_entity_type text,
  p_entity_id uuid,
  p_server_version bigint,
  p_seq bigint,
  p_server_snapshot jsonb,
  p_existing_entity_id uuid,
  p_committed_at timestamptz(3)
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path = pg_catalog, public, cashflow_sync
AS $$
DECLARE
  v_response jsonb;
BEGIN
  v_response := pg_catalog.jsonb_build_object(
    'protocol_version', 1,
    'outcome', p_outcome,
    'reason', p_reason,
    'operation_id', p_operation_id::text,
    'entity_type', p_entity_type,
    'entity_id', p_entity_id::text,
    'payload_hash', p_payload_hash,
    'server_version', p_server_version,
    'seq', p_seq,
    'server_snapshot', p_server_snapshot,
    'existing_entity_id', CASE WHEN p_existing_entity_id IS NULL THEN NULL ELSE p_existing_entity_id::text END,
    'committed_at', cashflow_sync.timestamptz_to_epoch_ms(p_committed_at)
  );

  INSERT INTO public.sync_operation_receipts (
    user_id,
    operation_id,
    payload_hash,
    outcome,
    entity_type,
    entity_id,
    server_version,
    response,
    created_at
  )
  VALUES (
    p_uid,
    p_operation_id,
    p_payload_hash,
    p_outcome,
    p_entity_type,
    p_entity_id,
    p_server_version,
    v_response,
    p_committed_at
  );

  RETURN v_response;
END;
$$;

ALTER FUNCTION cashflow_sync.record_receipt(
  uuid, uuid, text, text, text, text, uuid, bigint, bigint, jsonb, uuid, timestamptz
) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.record_receipt(
  uuid, uuid, text, text, text, text, uuid, bigint, bigint, jsonb, uuid, timestamptz
) FROM PUBLIC, anon, authenticated;

-- Helper that commits an accepted domain mutation into sync_counters,
-- sync_changes, and sync_operation_receipts atomically.
CREATE OR REPLACE FUNCTION cashflow_sync.finalize_accepted(
  p_uid uuid,
  p_operation_id uuid,
  p_payload_hash text,
  p_entity_type text,
  p_entity_id uuid,
  p_server_version bigint,
  p_server_snapshot jsonb,
  p_deleted_at timestamptz(3),
  p_committed_at timestamptz(3)
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path = pg_catalog, public, cashflow_sync
AS $$
DECLARE
  v_new_seq bigint;
BEGIN
  UPDATE public.sync_counters
     SET last_seq = last_seq + 1
   WHERE user_id = p_uid
   RETURNING last_seq INTO STRICT v_new_seq;

  INSERT INTO public.sync_changes (
    user_id,
    seq,
    entity_type,
    entity_id,
    version,
    payload,
    deleted_at,
    committed_at
  )
  VALUES (
    p_uid,
    v_new_seq,
    p_entity_type,
    p_entity_id,
    p_server_version,
    p_server_snapshot,
    p_deleted_at,
    p_committed_at
  );

  RETURN cashflow_sync.record_receipt(
    p_uid,
    p_operation_id,
    p_payload_hash,
    'accepted',
    NULL,
    p_entity_type,
    p_entity_id,
    p_server_version,
    v_new_seq,
    p_server_snapshot,
    NULL,
    p_committed_at
  );
END;
$$;

ALTER FUNCTION cashflow_sync.finalize_accepted(
  uuid, uuid, text, text, uuid, bigint, jsonb, timestamptz, timestamptz
) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.finalize_accepted(
  uuid, uuid, text, text, uuid, bigint, jsonb, timestamptz, timestamptz
) FROM PUBLIC, anon, authenticated;

-- Helper for unreceipted pre-lock envelope rejections (invalid protocol,
-- malformed UUID, hash mismatch, unsupported M6A action, operation_id reuse).
CREATE OR REPLACE FUNCTION cashflow_sync.ephemeral_rejection(
  p_reason text,
  p_operation_id text,
  p_entity_type text,
  p_entity_id text,
  p_payload_hash text
)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'protocol_version', 1,
    'outcome', 'rejected',
    'reason', p_reason,
    'operation_id', p_operation_id,
    'entity_type', p_entity_type,
    'entity_id', p_entity_id,
    'payload_hash', p_payload_hash,
    'server_version', 0,
    'seq', NULL,
    'server_snapshot', NULL,
    'existing_entity_id', NULL,
    'committed_at', NULL
  );
$$;

ALTER FUNCTION cashflow_sync.ephemeral_rejection(text, text, text, text, text) OWNER TO cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.ephemeral_rejection(text, text, text, text, text) FROM PUBLIC, anon, authenticated;

-- Remove temporary CREATE privilege on private schema `cashflow_sync` now that
-- helper function ownership transfer is complete.
REVOKE CREATE ON SCHEMA cashflow_sync FROM cashflow_sync_writer;

-- ============================================================================
-- 5. Narrow Authenticated Push RPC: public.push_sync_operation(jsonb)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.push_sync_operation(p_envelope jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, cashflow_sync
AS $$
DECLARE
  v_uid uuid;
  v_now timestamptz(3);
  v_today_jakarta date;
  v_protocol_version bigint;
  v_owner_text text;
  v_operation_id_text text;
  v_operation_id uuid;
  v_entity_type text;
  v_entity_id_text text;
  v_entity_id uuid;
  v_action text;
  v_base_version bigint;
  v_local_revision bigint;
  v_payload jsonb;
  v_payload_hash text;
  v_core jsonb;
  v_computed_hash text;
  v_last_seq bigint;
  v_receipt record;

  -- Domain rows & validated fields
  v_profile public.profiles%ROWTYPE;
  v_other_profile public.profiles%ROWTYPE;
  v_wallet public.wallets%ROWTYPE;
  v_wallet_src public.wallets%ROWTYPE;
  v_wallet_dst public.wallets%ROWTYPE;
  v_category public.categories%ROWTYPE;
  v_other_category public.categories%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_tr public.transfers%ROWTYPE;
  v_budget public.budgets%ROWTYPE;
  v_other_budget public.budgets%ROWTYPE;
  v_sts public.safe_to_spend_configs%ROWTYPE;
  v_other_sts public.safe_to_spend_configs%ROWTYPE;

  v_name text;
  v_kind text;
  v_type text;
  v_icon_key text;
  v_color_key text;
  v_system_key text;
  v_currency text;
  v_timezone text;
  v_appearance text;
  v_note text;
  v_selection_mode text;
  v_amount bigint;
  v_fee_amount bigint;
  v_initial_balance bigint;
  v_limit_amount bigint;
  v_obligations bigint;
  v_reserve bigint;
  v_neg_confirmed boolean;
  v_opened_on date;
  v_occurred_on date;
  v_period_start date;
  v_next_income_on date;
  v_earliest_move date;
  v_ts_ms bigint;
  v_occurred_at timestamptz(3);
  v_archived_at timestamptz(3);
  v_deleted_at timestamptz(3);
  v_onboarding_at timestamptz(3);
  v_ref_wallet_id uuid;
  v_ref_wallet_id_2 uuid;
  v_old_src_wallet_id uuid;
  v_old_dst_wallet_id uuid;
  v_ref_category_id uuid;
  v_wallet_ids uuid[];
  v_wallet_id_elem text;
  v_prev_wallet_id_elem text;
  v_snapshot jsonb;
  v_new_version bigint;
  v_has_active_wallet boolean;
  v_is_referenced boolean;
  v_owner_authorized boolean;
BEGIN
  -- --------------------------------------------------------------------------
  -- Step 1: Strict Caller Authentication (verified JWT sub; never client input)
  -- --------------------------------------------------------------------------
  v_uid := cashflow_sync.current_auth_uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required.'
      USING ERRCODE = '42501';
  END IF;

  IF p_envelope IS NULL OR pg_catalog.jsonb_typeof(p_envelope) <> 'object' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_envelope', NULL, NULL, NULL, NULL
    );
  END IF;

  -- Reject oversized envelopes before recursive canonical JSON hashing or lock
  -- acquisition (legitimate CashFlow root envelopes are well under 4 KiB).
  IF pg_catalog.octet_length(p_envelope::text) > 65536 THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'payload_too_large', NULL, NULL, NULL, NULL
    );
  END IF;

  -- Reject any forged owner_id / user_id in envelope or payload immediately.
  IF p_envelope ? 'owner_id' AND pg_catalog.jsonb_typeof(p_envelope->'owner_id') <> 'null' THEN
    IF pg_catalog.jsonb_typeof(p_envelope->'owner_id') <> 'string'
       OR (p_envelope->>'owner_id') <> v_uid::text THEN
      RAISE EXCEPTION 'Owner identity mismatch.'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  IF p_envelope ? 'user_id' AND pg_catalog.jsonb_typeof(p_envelope->'user_id') <> 'null' THEN
    IF pg_catalog.jsonb_typeof(p_envelope->'user_id') <> 'string'
       OR (p_envelope->>'user_id') <> v_uid::text THEN
      RAISE EXCEPTION 'Owner identity mismatch.'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  IF p_envelope ? 'payload'
     AND pg_catalog.jsonb_typeof(p_envelope->'payload') = 'object'
     AND (p_envelope->'payload') ? 'user_id' THEN
    RAISE EXCEPTION 'Owner field must not be supplied in payload.'
      USING ERRCODE = '42501';
  END IF;

  -- --------------------------------------------------------------------------
  -- Step 1b: Server-Side Rollout Authorization (Deny-by-Default)
  -- --------------------------------------------------------------------------
  -- Runs BEFORE counter provisioning, owner locking, receipt lookup/creation,
  -- domain mutations, or journal writes. Revocation immediately blocks both
  -- new pushes and retries / idempotent replays.
  SELECT EXISTS (
    SELECT 1
      FROM cashflow_sync.sync_authorized_owners a
     WHERE a.user_id = v_uid
       AND a.revoked_at IS NULL
  ) INTO v_owner_authorized;

  IF NOT v_owner_authorized THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'sync_owner_not_authorized',
      CASE
        WHEN pg_catalog.jsonb_typeof(p_envelope->'operation_id') = 'string'
             AND cashflow_sync.is_canonical_uuid(p_envelope->>'operation_id')
        THEN p_envelope->>'operation_id'
        ELSE NULL
      END,
      CASE
        WHEN pg_catalog.jsonb_typeof(p_envelope->'entity_type') = 'string'
             AND (p_envelope->>'entity_type') IN (
               'profiles', 'wallets', 'categories', 'transactions',
               'transfers', 'budgets', 'safe_to_spend_configs'
             )
        THEN p_envelope->>'entity_type'
        ELSE NULL
      END,
      CASE
        WHEN pg_catalog.jsonb_typeof(p_envelope->'entity_id') = 'string'
             AND cashflow_sync.is_canonical_uuid(p_envelope->>'entity_id')
        THEN p_envelope->>'entity_id'
        ELSE NULL
      END,
      CASE
        WHEN pg_catalog.jsonb_typeof(p_envelope->'payload_hash') = 'string'
             AND (p_envelope->>'payload_hash') ~ '^[0-9a-f]{64}$'
        THEN p_envelope->>'payload_hash'
        ELSE NULL
      END
    );
  END IF;

  -- Envelope allowlist check (reject unexpected top-level fields).
  IF EXISTS (
    SELECT 1
      FROM pg_catalog.jsonb_object_keys(p_envelope) AS k(key_name)
     WHERE k.key_name NOT IN (
       'protocol_version',
       'operation_id',
       'owner_id',
       'entity_type',
       'entity_id',
       'action',
       'base_version',
       'local_revision',
       'payload',
       'payload_hash'
     )
  ) THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_envelope', NULL, NULL, NULL, NULL
    );
  END IF;

  -- --------------------------------------------------------------------------
  -- Step 2: Envelope Field & Protocol Version Validation
  -- --------------------------------------------------------------------------
  BEGIN
    v_protocol_version := cashflow_sync.parse_exact_bigint(p_envelope->'protocol_version');
  EXCEPTION WHEN OTHERS THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'unsupported_protocol_version', NULL, NULL, NULL, NULL
    );
  END;

  IF v_protocol_version <> 1 THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'unsupported_protocol_version', NULL, NULL, NULL, NULL
    );
  END IF;

  IF pg_catalog.jsonb_typeof(p_envelope->'operation_id') <> 'string'
     OR NOT cashflow_sync.is_canonical_uuid(p_envelope->>'operation_id') THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_operation_id', NULL, NULL, NULL, NULL
    );
  END IF;
  v_operation_id_text := p_envelope->>'operation_id';
  v_operation_id := v_operation_id_text::uuid;

  IF pg_catalog.jsonb_typeof(p_envelope->'entity_type') <> 'string' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_entity_type', v_operation_id_text, NULL, NULL, NULL
    );
  END IF;
  v_entity_type := p_envelope->>'entity_type';
  IF v_entity_type NOT IN (
    'profiles',
    'wallets',
    'categories',
    'transactions',
    'transfers',
    'budgets',
    'safe_to_spend_configs'
  ) THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_entity_type', v_operation_id_text, v_entity_type, NULL, NULL
    );
  END IF;

  IF pg_catalog.jsonb_typeof(p_envelope->'entity_id') <> 'string'
     OR NOT cashflow_sync.is_canonical_uuid(p_envelope->>'entity_id') THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_entity_id', v_operation_id_text, v_entity_type, NULL, NULL
    );
  END IF;
  v_entity_id_text := p_envelope->>'entity_id';
  v_entity_id := v_entity_id_text::uuid;

  IF pg_catalog.jsonb_typeof(p_envelope->'action') <> 'string' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_action', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END IF;
  v_action := p_envelope->>'action';
  IF v_action = 'accept_remote' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'action_not_supported_in_m6a', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END IF;
  IF v_action NOT IN ('create', 'update', 'delete') THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_action', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END IF;

  BEGIN
    v_base_version := cashflow_sync.parse_exact_bigint(p_envelope->'base_version');
    v_local_revision := cashflow_sync.parse_exact_bigint(p_envelope->'local_revision');
  EXCEPTION WHEN OTHERS THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_version_fields', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END;
  IF v_base_version < 0 OR v_local_revision < 1 THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_version_fields', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END IF;

  IF pg_catalog.jsonb_typeof(p_envelope->'payload') <> 'object' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_payload', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END IF;
  v_payload := p_envelope->'payload';

  -- Reject any forged user_id embedded inside payload.
  IF v_payload ? 'user_id' THEN
    RAISE EXCEPTION 'Owner field must not be supplied in payload.'
      USING ERRCODE = '42501';
  END IF;

  IF pg_catalog.jsonb_typeof(p_envelope->'payload_hash') <> 'string' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_payload_hash', v_operation_id_text, v_entity_type, v_entity_id_text, NULL
    );
  END IF;
  v_payload_hash := p_envelope->>'payload_hash';
  IF v_payload_hash !~ '^[0-9a-f]{64}$' THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'invalid_payload_hash', v_operation_id_text, v_entity_type, v_entity_id_text, v_payload_hash
    );
  END IF;

  -- Server-side canonical SHA-256 verification (never trust client hash blindly).
  v_core := pg_catalog.jsonb_build_object(
    'protocol_version', 1,
    'entity_type', v_entity_type,
    'entity_id', v_entity_id_text,
    'action', v_action,
    'base_version', v_base_version,
    'local_revision', v_local_revision,
    'payload', v_payload
  );

  BEGIN
    v_computed_hash := cashflow_sync.sha256_canonical(v_core);
  EXCEPTION
    WHEN invalid_text_representation THEN
      RETURN cashflow_sync.ephemeral_rejection(
        'floating_point_not_allowed', v_operation_id_text, v_entity_type, v_entity_id_text, v_payload_hash
      );
    WHEN OTHERS THEN
      RETURN cashflow_sync.ephemeral_rejection(
        'invalid_payload_encoding', v_operation_id_text, v_entity_type, v_entity_id_text, v_payload_hash
      );
  END;

  IF v_computed_hash <> v_payload_hash THEN
    RETURN cashflow_sync.ephemeral_rejection(
      'payload_hash_mismatch', v_operation_id_text, v_entity_type, v_entity_id_text, v_payload_hash
    );
  END IF;

  -- --------------------------------------------------------------------------
  -- Step 3: Concurrency-Safe Per-Owner Transaction Lock (sync_counters)
  -- --------------------------------------------------------------------------
  INSERT INTO public.sync_counters (user_id, last_seq)
  VALUES (v_uid, 0)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT last_seq
    INTO STRICT v_last_seq
    FROM public.sync_counters
   WHERE user_id = v_uid
     FOR UPDATE;

  -- Capture canonical server commit timestamp after acquiring the owner lock.
  v_now := pg_catalog.date_trunc('milliseconds', pg_catalog.clock_timestamp())::timestamptz(3);
  v_today_jakarta := (((v_now AT TIME ZONE 'UTC') + INTERVAL '7 hours')::date);

  -- --------------------------------------------------------------------------
  -- Step 4: Durable Idempotency Receipt Lookup
  -- --------------------------------------------------------------------------
  SELECT payload_hash, outcome, entity_type, entity_id, server_version, response
    INTO v_receipt
    FROM public.sync_operation_receipts
   WHERE user_id = v_uid
     AND operation_id = v_operation_id;

  IF FOUND THEN
    IF v_receipt.payload_hash = v_computed_hash
       AND v_receipt.entity_type = v_entity_type
       AND v_receipt.entity_id = v_entity_id THEN
      RETURN v_receipt.response;
    END IF;
    -- Same operation_id reused with different payload/envelope: reject without
    -- overwriting the original receipt or mutating domain/counter/journal.
    RETURN cashflow_sync.ephemeral_rejection(
      'operation_id_reused',
      v_operation_id_text,
      v_entity_type,
      v_entity_id_text,
      v_computed_hash
    );
  END IF;

  -- --------------------------------------------------------------------------
  -- Step 5: Entity-Specific Version, Uniqueness & Financial Validation
  -- --------------------------------------------------------------------------
  IF v_action = 'create' AND v_base_version <> 0 THEN
    RETURN cashflow_sync.record_receipt(
      v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_base_version_for_create',
      v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
    );
  END IF;
  IF v_action IN ('update', 'delete') AND v_base_version < 1 THEN
    RETURN cashflow_sync.record_receipt(
      v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_base_version',
      v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
    );
  END IF;

  -- Payload must carry matching canonical `id`.
  IF pg_catalog.jsonb_typeof(v_payload->'id') <> 'string'
     OR (v_payload->>'id') <> v_entity_id_text THEN
    RETURN cashflow_sync.record_receipt(
      v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_id_mismatch',
      v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
    );
  END IF;

  -- ==========================================================================
  -- ENTITY 1: profiles
  -- ==========================================================================
  IF v_entity_type = 'profiles' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY[
        'id', 'display_name', 'currency', 'accounting_timezone',
        'appearance', 'onboarding_completed_at', 'deleted_at'
      ]
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF v_action = 'delete' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'profile_delete_not_allowed',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Parse & validate fields
    IF pg_catalog.jsonb_typeof(v_payload->'display_name') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'currency') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'accounting_timezone') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'appearance') <> 'string' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    v_name := v_payload->>'display_name';
    v_currency := v_payload->>'currency';
    v_timezone := v_payload->>'accounting_timezone';
    v_appearance := v_payload->>'appearance';

    IF pg_catalog.btrim(v_name) <> v_name
       OR pg_catalog.char_length(v_name) < 1
       OR pg_catalog.char_length(v_name) > 80 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_display_name',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_currency <> 'IDR' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_currency',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_timezone <> 'Asia/Jakarta' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_timezone',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_appearance NOT IN ('light', 'dark') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_appearance',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      v_onboarding_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'onboarding_completed_at')
      );
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_timestamp',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF v_deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'profile_delete_not_allowed',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Version & uniqueness check
    SELECT * INTO v_profile
      FROM public.profiles
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_profile.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_profile.version, NULL,
          cashflow_sync.snapshot_profile(v_profile), NULL, v_now
        );
      END IF;
      -- Distinct-ID uniqueness collision on UNIQUE(user_id)
      SELECT * INTO v_other_profile
        FROM public.profiles
       WHERE user_id = v_uid AND id <> v_entity_id;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'unique',
          v_entity_type, v_entity_id, v_other_profile.version, NULL,
          cashflow_sync.snapshot_profile(v_other_profile), v_other_profile.id, v_now
        );
      END IF;

      -- Onboarding completion requires at least one active wallet on server.
      IF v_onboarding_at IS NOT NULL THEN
        SELECT EXISTS (
          SELECT 1 FROM public.wallets w
           WHERE w.user_id = v_uid AND w.deleted_at IS NULL AND w.archived_at IS NULL
        ) INTO v_has_active_wallet;
        IF NOT v_has_active_wallet THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'onboarding_requires_active_wallet',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
      END IF;

      INSERT INTO public.profiles (
        id, user_id, display_name, currency, accounting_timezone, appearance,
        onboarding_completed_at, created_at, updated_at, deleted_at, version
      )
      VALUES (
        v_entity_id, v_uid, v_name, v_currency, v_timezone, v_appearance,
        v_onboarding_at, v_now, v_now, NULL, 1
      )
      RETURNING * INTO STRICT v_profile;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_profile.version, cashflow_sync.snapshot_profile(v_profile), NULL, v_now
      );
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_profile.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
          v_entity_type, v_entity_id, v_profile.version, NULL,
          cashflow_sync.snapshot_profile(v_profile), NULL, v_now
        );
      END IF;
      IF v_profile.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_profile.version, NULL,
          cashflow_sync.snapshot_profile(v_profile), NULL, v_now
        );
      END IF;
      IF v_profile.onboarding_completed_at IS NOT NULL AND v_onboarding_at IS NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'onboarding_cannot_be_reverted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_profile.onboarding_completed_at IS NULL AND v_onboarding_at IS NOT NULL THEN
        SELECT EXISTS (
          SELECT 1 FROM public.wallets w
           WHERE w.user_id = v_uid AND w.deleted_at IS NULL AND w.archived_at IS NULL
        ) INTO v_has_active_wallet;
        IF NOT v_has_active_wallet THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'onboarding_requires_active_wallet',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
      END IF;

      UPDATE public.profiles
         SET display_name = v_name,
             currency = v_currency,
             accounting_timezone = v_timezone,
             appearance = v_appearance,
             onboarding_completed_at = v_onboarding_at,
             updated_at = v_now,
             version = version + 1
       WHERE user_id = v_uid AND id = v_entity_id
       RETURNING * INTO STRICT v_profile;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_profile.version, cashflow_sync.snapshot_profile(v_profile), NULL, v_now
      );
    END IF;

  -- ==========================================================================
  -- ENTITY 2: wallets
  -- ==========================================================================
  ELSIF v_entity_type = 'wallets' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY[
        'id', 'name', 'type', 'initial_balance', 'opened_on',
        'icon_key', 'color_key', 'archived_at', 'deleted_at'
      ]
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF pg_catalog.jsonb_typeof(v_payload->'name') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'type') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'icon_key') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'color_key') <> 'string' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    v_name := v_payload->>'name';
    v_type := v_payload->>'type';
    v_icon_key := v_payload->>'icon_key';
    v_color_key := v_payload->>'color_key';

    IF pg_catalog.btrim(v_name) <> v_name
       OR pg_catalog.char_length(v_name) < 1
       OR pg_catalog.char_length(v_name) > 80 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_wallet_name',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_type NOT IN ('cash', 'bank', 'ewallet') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_wallet_type',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_icon_key NOT IN ('wallet', 'bank', 'cash') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_icon_key',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_color_key NOT IN ('indigo', 'green', 'red', 'amber') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_color_key',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      v_initial_balance := cashflow_sync.parse_exact_bigint(v_payload->'initial_balance');
      v_opened_on := cashflow_sync.parse_iso_date(v_payload->'opened_on');
      v_archived_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'archived_at')
      );
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_wallet_fields',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF v_initial_balance < 0 OR v_initial_balance > 1000000000000 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'amount_out_of_range',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_opened_on > v_today_jakarta THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'future_date_not_allowed',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_wallet
      FROM public.wallets
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF v_deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'create_cannot_be_deleted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_wallet.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_wallet.version, NULL,
          cashflow_sync.snapshot_wallet(v_wallet), NULL, v_now
        );
      END IF;

      BEGIN
        INSERT INTO public.wallets (
          id, user_id, name, type, initial_balance, opened_on, icon_key, color_key,
          archived_at, created_at, updated_at, deleted_at, version
        )
        VALUES (
          v_entity_id, v_uid, v_name, v_type, v_initial_balance, v_opened_on,
          v_icon_key, v_color_key, v_archived_at, v_now, v_now, NULL, 1
        )
        RETURNING * INTO STRICT v_wallet;

        IF NOT cashflow_sync.check_owner_balance_bounds(v_uid, ARRAY[v_entity_id]) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      EXCEPTION WHEN numeric_value_out_of_range THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_wallet.version, cashflow_sync.snapshot_wallet(v_wallet), NULL, v_now
      );
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_wallet.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
          v_entity_type, v_entity_id, v_wallet.version, NULL,
          cashflow_sync.snapshot_wallet(v_wallet), NULL, v_now
        );
      END IF;
      IF v_wallet.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_wallet.version, NULL,
          cashflow_sync.snapshot_wallet(v_wallet), NULL, v_now
        );
      END IF;

      IF v_action = 'delete' THEN
        IF v_deleted_at IS NULL THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'delete_requires_deleted_at',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
        SELECT (
          EXISTS (SELECT 1 FROM public.transactions t WHERE t.user_id = v_uid AND t.wallet_id = v_entity_id)
          OR EXISTS (
            SELECT 1 FROM public.transfers tr
             WHERE tr.user_id = v_uid
               AND (tr.source_wallet_id = v_entity_id OR tr.destination_wallet_id = v_entity_id)
          )
          OR EXISTS (
            SELECT 1 FROM public.safe_to_spend_wallets sw
             WHERE sw.user_id = v_uid AND sw.wallet_id = v_entity_id
          )
        ) INTO v_is_referenced;
        IF v_is_referenced THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_referenced',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;

        BEGIN
          UPDATE public.wallets
             SET deleted_at = v_deleted_at,
                 updated_at = v_now,
                 version = version + 1
           WHERE user_id = v_uid AND id = v_entity_id
           RETURNING * INTO STRICT v_wallet;

          IF NOT cashflow_sync.check_owner_balance_bounds(v_uid, NULL) THEN
            RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
          END IF;
        EXCEPTION WHEN numeric_value_out_of_range THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END;

        RETURN cashflow_sync.finalize_accepted(
          v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
          v_wallet.version, cashflow_sync.snapshot_wallet(v_wallet), v_wallet.deleted_at, v_now
        );
      ELSE
        IF v_deleted_at IS NOT NULL THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'update_cannot_set_deleted_at',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;

        -- opened_on cannot be moved after any existing active movement on this wallet.
        SELECT pg_catalog.min(m.occurred_on)
          INTO v_earliest_move
          FROM (
            SELECT t.occurred_on
              FROM public.transactions t
             WHERE t.user_id = v_uid AND t.wallet_id = v_entity_id AND t.deleted_at IS NULL
            UNION ALL
            SELECT tr.occurred_on
              FROM public.transfers tr
             WHERE tr.user_id = v_uid
               AND (tr.source_wallet_id = v_entity_id OR tr.destination_wallet_id = v_entity_id)
               AND tr.deleted_at IS NULL
          ) AS m;

        IF v_earliest_move IS NOT NULL AND v_opened_on > v_earliest_move THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'opened_on_after_existing_movement',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;

        BEGIN
          UPDATE public.wallets
             SET name = v_name,
                 type = v_type,
                 initial_balance = v_initial_balance,
                 opened_on = v_opened_on,
                 icon_key = v_icon_key,
                 color_key = v_color_key,
                 archived_at = v_archived_at,
                 updated_at = v_now,
                 version = version + 1
           WHERE user_id = v_uid AND id = v_entity_id
           RETURNING * INTO STRICT v_wallet;

          IF NOT cashflow_sync.check_owner_balance_bounds(v_uid, ARRAY[v_entity_id]) THEN
            RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
          END IF;
        EXCEPTION WHEN numeric_value_out_of_range THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END;

        RETURN cashflow_sync.finalize_accepted(
          v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
          v_wallet.version, cashflow_sync.snapshot_wallet(v_wallet), NULL, v_now
        );
      END IF;
    END IF;

  -- ==========================================================================
  -- ENTITY 3: categories
  -- ==========================================================================
  ELSIF v_entity_type = 'categories' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY[
        'id', 'name', 'kind', 'icon_key', 'color_key',
        'system_key', 'archived_at', 'deleted_at'
      ]
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF pg_catalog.jsonb_typeof(v_payload->'name') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'kind') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'icon_key') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'color_key') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'system_key') NOT IN ('null', 'string') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    v_name := v_payload->>'name';
    v_kind := v_payload->>'kind';
    v_icon_key := v_payload->>'icon_key';
    v_color_key := v_payload->>'color_key';
    v_system_key := CASE
      WHEN pg_catalog.jsonb_typeof(v_payload->'system_key') = 'null' THEN NULL
      ELSE v_payload->>'system_key'
    END;

    IF pg_catalog.btrim(v_name) <> v_name
       OR pg_catalog.char_length(v_name) < 1
       OR pg_catalog.char_length(v_name) > 80 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_category_name',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_kind NOT IN ('income', 'expense') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_category_kind',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_icon_key NOT IN ('food', 'shopping', 'transport', 'briefcase', 'income', 'expense', 'transfer') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_icon_key',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_color_key NOT IN ('indigo', 'green', 'red', 'amber') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_color_key',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_system_key IS NOT NULL AND v_system_key <> 'transfer_fee' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_system_key',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      v_archived_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'archived_at')
      );
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_timestamp',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF v_system_key IS NOT NULL
       AND (v_kind <> 'expense' OR v_archived_at IS NOT NULL OR v_deleted_at IS NOT NULL OR v_action = 'delete') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'system_category_protected',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_category
      FROM public.categories
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF v_deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'create_cannot_be_deleted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_category.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_category.version, NULL,
          cashflow_sync.snapshot_category(v_category), NULL, v_now
        );
      END IF;

      -- Distinct-ID uniqueness collision on partial unique index uq_categories_user_system_key
      IF v_system_key IS NOT NULL THEN
        SELECT * INTO v_other_category
          FROM public.categories
         WHERE user_id = v_uid
           AND system_key = v_system_key
           AND id <> v_entity_id;
        IF FOUND THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'conflict', 'unique',
            v_entity_type, v_entity_id, v_other_category.version, NULL,
            cashflow_sync.snapshot_category(v_other_category), v_other_category.id, v_now
          );
        END IF;
      END IF;

      INSERT INTO public.categories (
        id, user_id, name, kind, icon_key, color_key, system_key,
        archived_at, created_at, updated_at, deleted_at, version
      )
      VALUES (
        v_entity_id, v_uid, v_name, v_kind, v_icon_key, v_color_key, v_system_key,
        v_archived_at, v_now, v_now, NULL, 1
      )
      RETURNING * INTO STRICT v_category;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_category.version, cashflow_sync.snapshot_category(v_category), NULL, v_now
      );
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_category.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
          v_entity_type, v_entity_id, v_category.version, NULL,
          cashflow_sync.snapshot_category(v_category), NULL, v_now
        );
      END IF;
      IF v_category.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_category.version, NULL,
          cashflow_sync.snapshot_category(v_category), NULL, v_now
        );
      END IF;
      IF v_category.system_key IS DISTINCT FROM v_system_key THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'system_key_immutable',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_category.system_key IS NOT NULL
         AND (v_action = 'delete' OR v_archived_at IS NOT NULL OR v_kind <> 'expense') THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'system_category_protected',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;

      SELECT (
        EXISTS (SELECT 1 FROM public.transactions t WHERE t.user_id = v_uid AND t.category_id = v_entity_id)
        OR EXISTS (SELECT 1 FROM public.transfers tr WHERE tr.user_id = v_uid AND tr.fee_category_id = v_entity_id)
        OR EXISTS (SELECT 1 FROM public.budgets b WHERE b.user_id = v_uid AND b.category_id = v_entity_id)
      ) INTO v_is_referenced;

      IF v_action = 'delete' THEN
        IF v_deleted_at IS NULL THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'delete_requires_deleted_at',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
        IF v_is_referenced THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_referenced',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;

        UPDATE public.categories
           SET deleted_at = v_deleted_at,
               updated_at = v_now,
               version = version + 1
         WHERE user_id = v_uid AND id = v_entity_id
         RETURNING * INTO STRICT v_category;

        RETURN cashflow_sync.finalize_accepted(
          v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
          v_category.version, cashflow_sync.snapshot_category(v_category), v_category.deleted_at, v_now
        );
      ELSE
        IF v_deleted_at IS NOT NULL THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'update_cannot_set_deleted_at',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
        IF v_kind <> v_category.kind AND v_is_referenced THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_kind_immutable_when_referenced',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;

        UPDATE public.categories
           SET name = v_name,
               kind = v_kind,
               icon_key = v_icon_key,
               color_key = v_color_key,
               archived_at = v_archived_at,
               updated_at = v_now,
               version = version + 1
         WHERE user_id = v_uid AND id = v_entity_id
         RETURNING * INTO STRICT v_category;

        RETURN cashflow_sync.finalize_accepted(
          v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
          v_category.version, cashflow_sync.snapshot_category(v_category), NULL, v_now
        );
      END IF;
    END IF;

  -- ==========================================================================
  -- ENTITY 4: transactions
  -- ==========================================================================
  ELSIF v_entity_type = 'transactions' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY[
        'id', 'wallet_id', 'category_id', 'kind', 'amount',
        'occurred_at', 'occurred_on', 'note',
        'negative_balance_confirmed', 'deleted_at'
      ]
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF pg_catalog.jsonb_typeof(v_payload->'wallet_id') <> 'string'
       OR NOT cashflow_sync.is_canonical_uuid(v_payload->>'wallet_id')
       OR pg_catalog.jsonb_typeof(v_payload->'category_id') <> 'string'
       OR NOT cashflow_sync.is_canonical_uuid(v_payload->>'category_id')
       OR pg_catalog.jsonb_typeof(v_payload->'kind') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'note') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'negative_balance_confirmed') <> 'boolean' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    v_ref_wallet_id := (v_payload->>'wallet_id')::uuid;
    v_ref_category_id := (v_payload->>'category_id')::uuid;
    v_kind := v_payload->>'kind';
    v_note := v_payload->>'note';
    v_neg_confirmed := (v_payload->'negative_balance_confirmed')::boolean;

    IF v_kind NOT IN ('income', 'expense') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_transaction_kind',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF pg_catalog.char_length(v_note) > 500 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'note_too_long',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      v_amount := cashflow_sync.parse_exact_bigint(v_payload->'amount');
      v_occurred_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_exact_bigint(v_payload->'occurred_at')
      );
      v_occurred_on := cashflow_sync.parse_iso_date(v_payload->'occurred_on');
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_transaction_fields',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF v_amount < 1 OR v_amount > 1000000000000 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'amount_out_of_range',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF (((v_occurred_at AT TIME ZONE 'UTC') + INTERVAL '7 hours')::date) <> v_occurred_on THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'occurred_on_timezone_mismatch',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_occurred_on > v_today_jakarta OR v_occurred_at > (v_now + INTERVAL '5 minutes') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'future_date_not_allowed',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_tx
      FROM public.transactions
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF v_deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'create_cannot_be_deleted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_tx.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_tx.version, NULL,
          cashflow_sync.snapshot_transaction(v_tx), NULL, v_now
        );
      END IF;
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_tx.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
          v_entity_type, v_entity_id, v_tx.version, NULL,
          cashflow_sync.snapshot_transaction(v_tx), NULL, v_now
        );
      END IF;
      IF v_tx.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_tx.version, NULL,
          cashflow_sync.snapshot_transaction(v_tx), NULL, v_now
        );
      END IF;
    END IF;

    IF v_action = 'delete' THEN
      IF v_deleted_at IS NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'delete_requires_deleted_at',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      BEGIN
        UPDATE public.transactions
           SET deleted_at = v_deleted_at,
               updated_at = v_now,
               version = version + 1
         WHERE user_id = v_uid AND id = v_entity_id
         RETURNING * INTO STRICT v_tx;

        IF NOT cashflow_sync.check_owner_balance_bounds(v_uid, ARRAY[v_tx.wallet_id]) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      EXCEPTION WHEN numeric_value_out_of_range THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_tx.version, cashflow_sync.snapshot_transaction(v_tx), v_tx.deleted_at, v_now
      );
    END IF;

    IF v_action = 'update' AND v_deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'update_cannot_set_deleted_at',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Validate same-owner wallet & category references.
    SELECT * INTO v_wallet
      FROM public.wallets
     WHERE user_id = v_uid AND id = v_ref_wallet_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_not_found',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_wallet.deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
        v_entity_type, v_entity_id, v_wallet.version, NULL,
        cashflow_sync.snapshot_wallet(v_wallet), v_wallet.id, v_now
      );
    END IF;
    IF v_wallet.archived_at IS NOT NULL
       AND (v_action = 'create' OR v_ref_wallet_id <> v_tx.wallet_id) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_archived',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_occurred_on < v_wallet.opened_on THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'predates_wallet_opened_on',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_category
      FROM public.categories
     WHERE user_id = v_uid AND id = v_ref_category_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_not_found',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_category.deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
        v_entity_type, v_entity_id, v_category.version, NULL,
        cashflow_sync.snapshot_category(v_category), v_category.id, v_now
      );
    END IF;
    IF v_category.archived_at IS NOT NULL
       AND (v_action = 'create' OR v_ref_category_id <> v_tx.category_id) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_archived',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_category.kind <> v_kind THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_kind_mismatch',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      IF v_action = 'create' THEN
        INSERT INTO public.transactions (
          id, user_id, wallet_id, category_id, kind, amount,
          occurred_at, occurred_on, note, negative_balance_confirmed,
          created_at, updated_at, deleted_at, version
        )
        VALUES (
          v_entity_id, v_uid, v_ref_wallet_id, v_ref_category_id, v_kind, v_amount,
          v_occurred_at, v_occurred_on, v_note, v_neg_confirmed,
          v_now, v_now, NULL, 1
        )
        RETURNING * INTO STRICT v_tx;

        IF NOT cashflow_sync.check_owner_balance_bounds(v_uid, ARRAY[v_ref_wallet_id]) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      ELSE
        v_ref_wallet_id_2 := v_tx.wallet_id;
        UPDATE public.transactions
           SET wallet_id = v_ref_wallet_id,
               category_id = v_ref_category_id,
               kind = v_kind,
               amount = v_amount,
               occurred_at = v_occurred_at,
               occurred_on = v_occurred_on,
               note = v_note,
               negative_balance_confirmed = v_neg_confirmed,
               updated_at = v_now,
               version = version + 1
         WHERE user_id = v_uid AND id = v_entity_id
         RETURNING * INTO STRICT v_tx;

        IF NOT cashflow_sync.check_owner_balance_bounds(
          v_uid,
          ARRAY[v_ref_wallet_id, v_ref_wallet_id_2]
        ) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      END IF;
    EXCEPTION WHEN numeric_value_out_of_range THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    RETURN cashflow_sync.finalize_accepted(
      v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
      v_tx.version, cashflow_sync.snapshot_transaction(v_tx), NULL, v_now
    );

  -- ==========================================================================
  -- ENTITY 5: transfers (single canonical record with optional fee; never
  -- creates redundant transaction rows)
  -- ==========================================================================
  ELSIF v_entity_type = 'transfers' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY[
        'id', 'source_wallet_id', 'destination_wallet_id', 'amount',
        'fee_amount', 'fee_category_id', 'occurred_at', 'occurred_on',
        'note', 'negative_balance_confirmed', 'deleted_at'
      ]
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF pg_catalog.jsonb_typeof(v_payload->'source_wallet_id') <> 'string'
       OR NOT cashflow_sync.is_canonical_uuid(v_payload->>'source_wallet_id')
       OR pg_catalog.jsonb_typeof(v_payload->'destination_wallet_id') <> 'string'
       OR NOT cashflow_sync.is_canonical_uuid(v_payload->>'destination_wallet_id')
       OR pg_catalog.jsonb_typeof(v_payload->'fee_category_id') NOT IN ('null', 'string')
       OR pg_catalog.jsonb_typeof(v_payload->'note') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'negative_balance_confirmed') <> 'boolean' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    v_ref_wallet_id := (v_payload->>'source_wallet_id')::uuid;
    v_ref_wallet_id_2 := (v_payload->>'destination_wallet_id')::uuid;
    IF pg_catalog.jsonb_typeof(v_payload->'fee_category_id') = 'null' THEN
      v_ref_category_id := NULL;
    ELSE
      IF NOT cashflow_sync.is_canonical_uuid(v_payload->>'fee_category_id') THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_fee_category',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      v_ref_category_id := (v_payload->>'fee_category_id')::uuid;
    END IF;
    v_note := v_payload->>'note';
    v_neg_confirmed := (v_payload->'negative_balance_confirmed')::boolean;

    IF v_ref_wallet_id = v_ref_wallet_id_2 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'same_wallet_transfer',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF pg_catalog.char_length(v_note) > 500 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'note_too_long',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      v_amount := cashflow_sync.parse_exact_bigint(v_payload->'amount');
      v_fee_amount := cashflow_sync.parse_exact_bigint(v_payload->'fee_amount');
      v_occurred_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_exact_bigint(v_payload->'occurred_at')
      );
      v_occurred_on := cashflow_sync.parse_iso_date(v_payload->'occurred_on');
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_transfer_fields',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF v_amount < 1 OR v_amount > 1000000000000
       OR v_fee_amount < 0 OR v_fee_amount > 1000000000000 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'amount_out_of_range',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF (v_fee_amount = 0 AND v_ref_category_id IS NOT NULL)
       OR (v_fee_amount > 0 AND v_ref_category_id IS NULL) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'fee_category_consistency_violation',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF (((v_occurred_at AT TIME ZONE 'UTC') + INTERVAL '7 hours')::date) <> v_occurred_on THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'occurred_on_timezone_mismatch',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_occurred_on > v_today_jakarta OR v_occurred_at > (v_now + INTERVAL '5 minutes') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'future_date_not_allowed',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_tr
      FROM public.transfers
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF v_deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'create_cannot_be_deleted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_tr.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_tr.version, NULL,
          cashflow_sync.snapshot_transfer(v_tr), NULL, v_now
        );
      END IF;
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_tr.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
          v_entity_type, v_entity_id, v_tr.version, NULL,
          cashflow_sync.snapshot_transfer(v_tr), NULL, v_now
        );
      END IF;
      IF v_tr.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_tr.version, NULL,
          cashflow_sync.snapshot_transfer(v_tr), NULL, v_now
        );
      END IF;
    END IF;

    IF v_action = 'delete' THEN
      IF v_deleted_at IS NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'delete_requires_deleted_at',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      BEGIN
        UPDATE public.transfers
           SET deleted_at = v_deleted_at,
               updated_at = v_now,
               version = version + 1
         WHERE user_id = v_uid AND id = v_entity_id
         RETURNING * INTO STRICT v_tr;

        IF NOT cashflow_sync.check_owner_balance_bounds(
          v_uid,
          ARRAY[v_tr.source_wallet_id, v_tr.destination_wallet_id]
        ) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      EXCEPTION WHEN numeric_value_out_of_range THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_tr.version, cashflow_sync.snapshot_transfer(v_tr), v_tr.deleted_at, v_now
      );
    END IF;

    IF v_action = 'update' AND v_deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'update_cannot_set_deleted_at',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Validate source & destination wallets
    SELECT * INTO v_wallet_src
      FROM public.wallets
     WHERE user_id = v_uid AND id = v_ref_wallet_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_not_found',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_wallet_src.deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
        v_entity_type, v_entity_id, v_wallet_src.version, NULL,
        cashflow_sync.snapshot_wallet(v_wallet_src), v_wallet_src.id, v_now
      );
    END IF;
    IF v_wallet_src.archived_at IS NOT NULL
       AND (v_action = 'create' OR v_ref_wallet_id <> v_tr.source_wallet_id) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_archived',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_wallet_dst
      FROM public.wallets
     WHERE user_id = v_uid AND id = v_ref_wallet_id_2;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_not_found',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_wallet_dst.deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
        v_entity_type, v_entity_id, v_wallet_dst.version, NULL,
        cashflow_sync.snapshot_wallet(v_wallet_dst), v_wallet_dst.id, v_now
      );
    END IF;
    IF v_wallet_dst.archived_at IS NOT NULL
       AND (v_action = 'create' OR v_ref_wallet_id_2 <> v_tr.destination_wallet_id) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_archived',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF v_occurred_on < v_wallet_src.opened_on OR v_occurred_on < v_wallet_dst.opened_on THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'predates_wallet_opened_on',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Validate system transfer_fee category when fee_amount > 0
    IF v_ref_category_id IS NOT NULL THEN
      SELECT * INTO v_category
        FROM public.categories
       WHERE user_id = v_uid AND id = v_ref_category_id;
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_category.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
          v_entity_type, v_entity_id, v_category.version, NULL,
          cashflow_sync.snapshot_category(v_category), v_category.id, v_now
        );
      END IF;
      IF v_category.system_key IS DISTINCT FROM 'transfer_fee'
         OR v_category.kind <> 'expense'
         OR v_category.archived_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_fee_category',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
    END IF;

    BEGIN
      IF v_action = 'create' THEN
        INSERT INTO public.transfers (
          id, user_id, source_wallet_id, destination_wallet_id,
          amount, fee_amount, fee_category_id, occurred_at, occurred_on,
          note, negative_balance_confirmed, created_at, updated_at, deleted_at, version
        )
        VALUES (
          v_entity_id, v_uid, v_ref_wallet_id, v_ref_wallet_id_2,
          v_amount, v_fee_amount, v_ref_category_id, v_occurred_at, v_occurred_on,
          v_note, v_neg_confirmed, v_now, v_now, NULL, 1
        )
        RETURNING * INTO STRICT v_tr;

        IF NOT cashflow_sync.check_owner_balance_bounds(
          v_uid,
          ARRAY[v_ref_wallet_id, v_ref_wallet_id_2]
        ) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      ELSE
        v_old_src_wallet_id := v_tr.source_wallet_id;
        v_old_dst_wallet_id := v_tr.destination_wallet_id;
        UPDATE public.transfers
           SET source_wallet_id = v_ref_wallet_id,
               destination_wallet_id = v_ref_wallet_id_2,
               amount = v_amount,
               fee_amount = v_fee_amount,
               fee_category_id = v_ref_category_id,
               occurred_at = v_occurred_at,
               occurred_on = v_occurred_on,
               note = v_note,
               negative_balance_confirmed = v_neg_confirmed,
               updated_at = v_now,
               version = version + 1
         WHERE user_id = v_uid AND id = v_entity_id
         RETURNING * INTO STRICT v_tr;

        IF NOT cashflow_sync.check_owner_balance_bounds(
          v_uid,
          ARRAY[v_ref_wallet_id, v_ref_wallet_id_2, v_old_src_wallet_id, v_old_dst_wallet_id]
        ) THEN
          RAISE EXCEPTION 'cashflow_balance_overflow' USING ERRCODE = '22003';
        END IF;
      END IF;
    EXCEPTION WHEN numeric_value_out_of_range THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'balance_overflow',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    RETURN cashflow_sync.finalize_accepted(
      v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
      v_tr.version, cashflow_sync.snapshot_transfer(v_tr), NULL, v_now
    );

  -- ==========================================================================
  -- ENTITY 6: budgets
  -- ==========================================================================
  ELSIF v_entity_type = 'budgets' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY['id', 'category_id', 'period_start', 'limit_amount', 'deleted_at']
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF pg_catalog.jsonb_typeof(v_payload->'category_id') <> 'string'
       OR NOT cashflow_sync.is_canonical_uuid(v_payload->>'category_id') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    v_ref_category_id := (v_payload->>'category_id')::uuid;

    BEGIN
      v_period_start := cashflow_sync.parse_iso_date(v_payload->'period_start');
      v_limit_amount := cashflow_sync.parse_exact_bigint(v_payload->'limit_amount');
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_budget_fields',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF EXTRACT(day FROM v_period_start) <> 1 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'budget_period_not_first_of_month',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_limit_amount < 1 OR v_limit_amount > 1000000000000 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'amount_out_of_range',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    SELECT * INTO v_budget
      FROM public.budgets
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF v_deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'create_cannot_be_deleted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_budget.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_budget.version, NULL,
          cashflow_sync.snapshot_budget(v_budget), NULL, v_now
        );
      END IF;
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_budget.deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
          v_entity_type, v_entity_id, v_budget.version, NULL,
          cashflow_sync.snapshot_budget(v_budget), NULL, v_now
        );
      END IF;
      IF v_budget.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_budget.version, NULL,
          cashflow_sync.snapshot_budget(v_budget), NULL, v_now
        );
      END IF;
    END IF;

    IF v_action = 'delete' THEN
      IF v_deleted_at IS NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'delete_requires_deleted_at',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      UPDATE public.budgets
         SET deleted_at = v_deleted_at,
             updated_at = v_now,
             version = version + 1
       WHERE user_id = v_uid AND id = v_entity_id
       RETURNING * INTO STRICT v_budget;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_budget.version, cashflow_sync.snapshot_budget(v_budget), v_budget.deleted_at, v_now
      );
    END IF;

    IF v_action = 'update' AND v_deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'update_cannot_set_deleted_at',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_action = 'update'
       AND (v_ref_category_id <> v_budget.category_id OR v_period_start <> v_budget.period_start) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'budget_identity_immutable',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Validate expense category
    SELECT * INTO v_category
      FROM public.categories
     WHERE user_id = v_uid AND id = v_ref_category_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_not_found',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_category.deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
        v_entity_type, v_entity_id, v_category.version, NULL,
        cashflow_sync.snapshot_category(v_category), v_category.id, v_now
      );
    END IF;
    IF v_category.kind <> 'expense' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'budget_requires_expense_category',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_action = 'create' AND v_category.archived_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'category_archived',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Distinct-ID uniqueness collision on active (user_id, category_id, period_start)
    SELECT * INTO v_other_budget
      FROM public.budgets
     WHERE user_id = v_uid
       AND category_id = v_ref_category_id
       AND period_start = v_period_start
       AND deleted_at IS NULL
       AND id <> v_entity_id;
    IF FOUND THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'conflict', 'unique',
        v_entity_type, v_entity_id, v_other_budget.version, NULL,
        cashflow_sync.snapshot_budget(v_other_budget), v_other_budget.id, v_now
      );
    END IF;

    IF v_action = 'create' THEN
      INSERT INTO public.budgets (
        id, user_id, category_id, period_start, limit_amount,
        created_at, updated_at, deleted_at, version
      )
      VALUES (
        v_entity_id, v_uid, v_ref_category_id, v_period_start, v_limit_amount,
        v_now, v_now, NULL, 1
      )
      RETURNING * INTO STRICT v_budget;
    ELSE
      UPDATE public.budgets
         SET limit_amount = v_limit_amount,
             updated_at = v_now,
             version = version + 1
       WHERE user_id = v_uid AND id = v_entity_id
       RETURNING * INTO STRICT v_budget;
    END IF;

    RETURN cashflow_sync.finalize_accepted(
      v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
      v_budget.version, cashflow_sync.snapshot_budget(v_budget), NULL, v_now
    );

  -- ==========================================================================
  -- ENTITY 7: safe_to_spend_configs (+ atomic child safe_to_spend_wallets)
  -- ==========================================================================
  ELSIF v_entity_type = 'safe_to_spend_configs' THEN
    IF NOT cashflow_sync.has_only_keys(
      v_payload,
      ARRAY[
        'id', 'selection_mode', 'wallet_ids', 'planned_obligations',
        'emergency_reserve', 'next_income_on', 'deleted_at'
      ]
    ) THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_schema',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF pg_catalog.jsonb_typeof(v_payload->'selection_mode') <> 'string'
       OR pg_catalog.jsonb_typeof(v_payload->'wallet_ids') <> 'array' THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_payload_types',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    v_selection_mode := v_payload->>'selection_mode';
    IF v_selection_mode NOT IN ('all_active', 'selected') THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_selection_mode',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    BEGIN
      v_obligations := cashflow_sync.parse_exact_bigint(v_payload->'planned_obligations');
      v_reserve := cashflow_sync.parse_exact_bigint(v_payload->'emergency_reserve');
      v_next_income_on := cashflow_sync.parse_iso_date(v_payload->'next_income_on');
      v_deleted_at := cashflow_sync.epoch_ms_to_timestamptz(
        cashflow_sync.parse_nullable_bigint(v_payload->'deleted_at')
      );
    EXCEPTION WHEN OTHERS THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_safe_to_spend_fields',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END;

    IF v_obligations < 0 OR v_obligations > 1000000000000
       OR v_reserve < 0 OR v_reserve > 1000000000000 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'amount_out_of_range',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    -- Parse and verify wallet_ids are canonical, strictly ascending, unique UUIDs.
    IF pg_catalog.jsonb_array_length(v_payload->'wallet_ids') > 200 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_ids_too_many',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    v_wallet_ids := ARRAY[]::uuid[];
    v_prev_wallet_id_elem := NULL;
    FOR v_wallet_id_elem IN
      SELECT CASE
               WHEN pg_catalog.jsonb_typeof(elem) = 'string' THEN elem #>> '{}'
               ELSE NULL
             END
        FROM pg_catalog.jsonb_array_elements(v_payload->'wallet_ids') AS elem
    LOOP
      IF v_wallet_id_elem IS NULL OR NOT cashflow_sync.is_canonical_uuid(v_wallet_id_elem) THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'invalid_wallet_ids',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF v_prev_wallet_id_elem IS NOT NULL
         AND (v_wallet_id_elem COLLATE "C") <= (v_prev_wallet_id_elem COLLATE "C") THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_ids_must_be_sorted_unique',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      v_prev_wallet_id_elem := v_wallet_id_elem;
      v_wallet_ids := pg_catalog.array_append(v_wallet_ids, v_wallet_id_elem::uuid);
    END LOOP;

    SELECT * INTO v_sts
      FROM public.safe_to_spend_configs
     WHERE user_id = v_uid AND id = v_entity_id;

    IF v_action = 'create' THEN
      IF v_deleted_at IS NOT NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'create_cannot_be_deleted',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict',
          CASE WHEN v_sts.deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
          v_entity_type, v_entity_id, v_sts.version, NULL,
          cashflow_sync.snapshot_safe_to_spend(v_sts), NULL, v_now
        );
      END IF;
      -- Distinct-ID uniqueness collision on UNIQUE(user_id)
      SELECT * INTO v_other_sts
        FROM public.safe_to_spend_configs
       WHERE user_id = v_uid AND id <> v_entity_id;
      IF FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'unique',
          v_entity_type, v_entity_id, v_other_sts.version, NULL,
          cashflow_sync.snapshot_safe_to_spend(v_other_sts), v_other_sts.id, v_now
        );
      END IF;
    ELSE
      IF NOT FOUND THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'entity_not_found',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      -- For safe_to_spend_configs (single stable root per owner), stale writes
      -- or duplicate deletes against a reset/tombstoned config return a
      -- `deleted` conflict. Only an exact-version `update` with `deleted_at = null`
      -- re-activates the owner's single root after resetConfiguration().
      IF v_sts.deleted_at IS NOT NULL THEN
        IF NOT (v_action = 'update' AND v_deleted_at IS NULL AND v_sts.version = v_base_version) THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
            v_entity_type, v_entity_id, v_sts.version, NULL,
            cashflow_sync.snapshot_safe_to_spend(v_sts), NULL, v_now
          );
        END IF;
      ELSIF v_sts.version <> v_base_version THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'conflict', 'version',
          v_entity_type, v_entity_id, v_sts.version, NULL,
          cashflow_sync.snapshot_safe_to_spend(v_sts), NULL, v_now
        );
      END IF;
    END IF;

    IF v_action = 'delete' THEN
      IF v_deleted_at IS NULL THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'delete_requires_deleted_at',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      UPDATE public.safe_to_spend_configs
         SET deleted_at = v_deleted_at,
             updated_at = v_now,
             version = version + 1
       WHERE user_id = v_uid AND id = v_entity_id
       RETURNING * INTO STRICT v_sts;

      RETURN cashflow_sync.finalize_accepted(
        v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
        v_sts.version, cashflow_sync.snapshot_safe_to_spend(v_sts), v_sts.deleted_at, v_now
      );
    END IF;

    IF v_action = 'update' AND v_deleted_at IS NOT NULL THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'update_cannot_set_deleted_at',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;

    IF v_selection_mode = 'all_active' AND pg_catalog.cardinality(v_wallet_ids) > 0 THEN
      RETURN cashflow_sync.record_receipt(
        v_uid, v_operation_id, v_computed_hash, 'rejected', 'all_active_must_not_list_wallets',
        v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
      );
    END IF;
    IF v_selection_mode = 'selected' THEN
      IF pg_catalog.cardinality(v_wallet_ids) = 0 THEN
        RETURN cashflow_sync.record_receipt(
          v_uid, v_operation_id, v_computed_hash, 'rejected', 'selected_wallets_required',
          v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
        );
      END IF;
      FOREACH v_ref_wallet_id IN ARRAY v_wallet_ids LOOP
        SELECT * INTO v_wallet
          FROM public.wallets
         WHERE user_id = v_uid AND id = v_ref_wallet_id;
        IF NOT FOUND THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_not_found',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
        IF v_wallet.deleted_at IS NOT NULL THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'conflict', 'reference',
            v_entity_type, v_entity_id, v_wallet.version, NULL,
            cashflow_sync.snapshot_wallet(v_wallet), v_wallet.id, v_now
          );
        END IF;
        IF v_wallet.archived_at IS NOT NULL THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'rejected', 'wallet_archived',
            v_entity_type, v_entity_id, 0, NULL, NULL, NULL, v_now
          );
        END IF;
      END LOOP;
    END IF;

    IF v_action = 'create' THEN
      INSERT INTO public.safe_to_spend_configs (
        id, user_id, selection_mode, planned_obligations, emergency_reserve,
        next_income_on, created_at, updated_at, deleted_at, version
      )
      VALUES (
        v_entity_id, v_uid, v_selection_mode, v_obligations, v_reserve,
        v_next_income_on, v_now, v_now, NULL, 1
      )
      RETURNING * INTO STRICT v_sts;
    ELSE
      UPDATE public.safe_to_spend_configs
         SET selection_mode = v_selection_mode,
             planned_obligations = v_obligations,
             emergency_reserve = v_reserve,
             next_income_on = v_next_income_on,
             deleted_at = NULL,
             updated_at = v_now,
             version = version + 1
       WHERE user_id = v_uid AND id = v_entity_id
       RETURNING * INTO STRICT v_sts;
    END IF;

    -- Atomically replace child wallet membership inside the same transaction.
    DELETE FROM public.safe_to_spend_wallets
     WHERE user_id = v_uid AND config_id = v_entity_id;

    FOREACH v_ref_wallet_id IN ARRAY v_wallet_ids LOOP
      INSERT INTO public.safe_to_spend_wallets (user_id, config_id, wallet_id)
      VALUES (v_uid, v_entity_id, v_ref_wallet_id);
    END LOOP;

    RETURN cashflow_sync.finalize_accepted(
      v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
      v_sts.version, cashflow_sync.snapshot_safe_to_spend(v_sts), NULL, v_now
    );
  END IF;

  RETURN cashflow_sync.ephemeral_rejection(
    'invalid_entity_type', v_operation_id_text, v_entity_type, v_entity_id_text, v_computed_hash
  );
END;
$$;

GRANT CREATE ON SCHEMA public TO cashflow_sync_writer;
ALTER FUNCTION public.push_sync_operation(jsonb) OWNER TO cashflow_sync_writer;
REVOKE CREATE ON SCHEMA public FROM cashflow_sync_writer;
REVOKE ALL ON FUNCTION public.push_sync_operation(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.push_sync_operation(jsonb) TO authenticated;
