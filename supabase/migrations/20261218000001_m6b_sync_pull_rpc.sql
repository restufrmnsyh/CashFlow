-- M6B read-only journal access. The reader role has no write privileges.
DO $$
BEGIN
  -- PostgreSQL roles are cluster-wide. A disposable scratch upgrade uses
  -- the same role name but has independent schema/table privileges.
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'cashflow_sync_reader') THEN
    CREATE ROLE cashflow_sync_reader
      NOLOGIN NOINHERIT NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'cashflow_sync_reader'
      AND (rolcanlogin OR rolinherit OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls OR rolsuper)
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members m
    JOIN pg_catalog.pg_roles r ON m.member = r.oid WHERE r.rolname = 'cashflow_sync_reader'
  ) THEN
    RAISE EXCEPTION 'Existing M6B reader role is not least-privilege.';
  END IF;
  EXECUTE pg_catalog.format('GRANT cashflow_sync_reader TO %I', current_user);
END
$$;

REVOKE ALL ON SCHEMA public, cashflow_sync FROM cashflow_sync_reader;
REVOKE ALL ON TABLE
  cashflow_sync.sync_authorized_owners,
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
  FROM cashflow_sync_reader;
REVOKE ALL ON FUNCTION
  cashflow_sync.current_auth_uid(),
  cashflow_sync.is_canonical_uuid(text),
  cashflow_sync.authorize_sync_owner(uuid, text),
  cashflow_sync.revoke_sync_owner(uuid, text)
  FROM cashflow_sync_reader;

GRANT USAGE ON SCHEMA public, cashflow_sync TO cashflow_sync_reader;
GRANT EXECUTE ON FUNCTION cashflow_sync.current_auth_uid(), cashflow_sync.is_canonical_uuid(text)
  TO cashflow_sync_reader;
GRANT SELECT (user_id, revoked_at) ON cashflow_sync.sync_authorized_owners TO cashflow_sync_reader;
GRANT SELECT (user_id, last_seq) ON public.sync_counters TO cashflow_sync_reader;
GRANT SELECT (user_id, seq, entity_type, entity_id, version, payload)
  ON public.sync_changes TO cashflow_sync_reader;

CREATE POLICY sync_authorized_owners_reader_select ON cashflow_sync.sync_authorized_owners
  FOR SELECT TO cashflow_sync_reader USING (
    (SELECT cashflow_sync.current_auth_uid()) IS NOT NULL
    AND user_id = (SELECT cashflow_sync.current_auth_uid())
  );
CREATE POLICY sync_counters_reader_select ON public.sync_counters
  FOR SELECT TO cashflow_sync_reader USING (
    (SELECT cashflow_sync.current_auth_uid()) IS NOT NULL
    AND user_id = (SELECT cashflow_sync.current_auth_uid())
  );
CREATE POLICY sync_changes_reader_select ON public.sync_changes
  FOR SELECT TO cashflow_sync_reader USING (
    (SELECT cashflow_sync.current_auth_uid()) IS NOT NULL
    AND user_id = (SELECT cashflow_sync.current_auth_uid())
  );

CREATE FUNCTION public.pull_sync_changes(p_request jsonb) RETURNS jsonb
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_uid uuid := cashflow_sync.current_auth_uid();
  v_current bigint;
  v_has_changes boolean;
  v_cursor bigint;
  v_high bigint;
  v_next bigint;
  v_limit integer;
  v_changes jsonb[] := ARRAY[]::jsonb[];
  v_entry jsonb;
  v_row record;
  -- Leave room for JSON envelope metadata within the 768 KiB wire budget.
  v_bytes integer := 1024;
  v_entry_bytes integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'sync_auth_required';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM cashflow_sync.sync_authorized_owners
    WHERE user_id = v_uid AND revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'sync_owner_not_authorized';
  END IF;

  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'sync_pull_invalid_request';
  END IF;
  IF octet_length(p_request::text) > 512
    OR NOT (p_request ?& ARRAY['protocol_version','owner_id','cursor','high_water','page_size'])
    OR p_request - ARRAY['protocol_version','owner_id','cursor','high_water','page_size'] <> '{}'::jsonb
    OR jsonb_typeof(p_request->'protocol_version') IS DISTINCT FROM 'number'
    OR p_request->>'protocol_version' IS DISTINCT FROM '1'
    OR jsonb_typeof(p_request->'owner_id') IS DISTINCT FROM 'string'
    OR jsonb_typeof(p_request->'cursor') IS DISTINCT FROM 'number'
    OR (p_request->>'cursor') !~ '^(0|[1-9][0-9]{0,15})$'
    OR jsonb_typeof(p_request->'page_size') IS DISTINCT FROM 'number'
    OR (p_request->>'page_size') !~ '^[1-9][0-9]{0,2}$'
    OR (p_request->'high_water' <> 'null'::jsonb AND (
      jsonb_typeof(p_request->'high_water') IS DISTINCT FROM 'number'
      OR (p_request->>'high_water') !~ '^(0|[1-9][0-9]{0,15})$'
    )) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'sync_pull_invalid_request';
  END IF;
  IF p_request->>'owner_id' IS DISTINCT FROM v_uid::text THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'sync_pull_owner_mismatch';
  END IF;

  v_cursor := (p_request->>'cursor')::bigint;
  v_limit := (p_request->>'page_size')::integer;
  -- Read committed counter and journal presence in one single statement so a
  -- concurrent first write can never cause a READ COMMITTED snapshot mismatch.
  SELECT
    COALESCE((SELECT c.last_seq FROM public.sync_counters c WHERE c.user_id = v_uid), 0),
    EXISTS (SELECT 1 FROM public.sync_changes ch WHERE ch.user_id = v_uid)
  INTO v_current, v_has_changes;
  IF v_current = 0 AND v_has_changes THEN
    RAISE EXCEPTION USING ERRCODE = '22000', MESSAGE = 'sync_pull_invalid_history';
  END IF;
  v_high := COALESCE((p_request->>'high_water')::bigint, v_current);
  IF v_limit > 200 OR v_cursor > v_high OR v_high > v_current OR v_high > 9007199254740991 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'sync_pull_invalid_window';
  END IF;

  v_next := v_cursor;
  FOR v_row IN
    SELECT seq, entity_type, entity_id, version, payload
    FROM public.sync_changes
    WHERE user_id = v_uid AND seq > v_cursor AND seq <= v_high
    ORDER BY seq LIMIT v_limit
  LOOP
    IF v_row.seq <> v_next + 1 THEN
      RAISE EXCEPTION USING ERRCODE = '22000', MESSAGE = 'sync_pull_invalid_history';
    END IF;
    v_entry := jsonb_build_object(
      'seq', v_row.seq, 'entity_type', v_row.entity_type, 'entity_id', v_row.entity_id,
      'version', v_row.version, 'snapshot', v_row.payload
    );
    v_entry_bytes := octet_length(convert_to(v_entry::text, 'UTF8')) + 2;
    IF v_bytes + v_entry_bytes > 786432 THEN
      IF v_next = v_cursor THEN
        RAISE EXCEPTION USING ERRCODE = '22000', MESSAGE = 'sync_pull_entry_too_large';
      END IF;
      EXIT;
    END IF;
    v_changes := array_append(v_changes, v_entry);
    v_bytes := v_bytes + v_entry_bytes;
    v_next := v_row.seq;
  END LOOP;
  IF v_next = v_cursor AND v_next <> v_high THEN
    RAISE EXCEPTION USING ERRCODE = '22000', MESSAGE = 'sync_pull_invalid_history';
  END IF;

  RETURN jsonb_build_object('protocol_version', 1, 'owner_id', v_uid, 'high_water', v_high,
    'next_cursor', v_next, 'complete', v_next = v_high, 'entries', to_jsonb(v_changes));
END
$$;

GRANT CREATE ON SCHEMA public TO cashflow_sync_reader;
ALTER FUNCTION public.pull_sync_changes(jsonb) OWNER TO cashflow_sync_reader;
REVOKE CREATE ON SCHEMA public FROM cashflow_sync_reader;
REVOKE ALL ON FUNCTION public.pull_sync_changes(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pull_sync_changes(jsonb) TO authenticated;

