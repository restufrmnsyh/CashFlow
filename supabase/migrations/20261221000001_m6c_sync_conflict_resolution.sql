-- CashFlow M6C — Server Conflict Resolution (`accept_remote`) & Explicit Tombstone Restoration
-- Authoritative contracts:
--   docs/SYNC_SPECIFICATION.md
--   docs/DATABASE_SCHEMA.md
--   docs/BUSINESS_RULES.md
--
-- Scope boundary (M6C additive migration only):
--   - Does NOT alter M5A/M6A/M6B tables, RLS policies, roles, or grants.
--   - Adds private helper `cashflow_sync.handle_accept_remote(...)` owned by
--     least-privilege `cashflow_sync_writer` (`REVOKE ALL` from PUBLIC/anon/
--     authenticated/cashflow_sync_reader).
--   - Replaces `public.push_sync_operation(jsonb)` in-place (preserving
--     `cashflow_sync_writer` ownership, `SECURITY DEFINER`, fixed `search_path`,
--     `FORCE RLS`, and deny-by-default `cashflow_sync.sync_authorized_owners`
--     allowlist) to:
--       1. Support idempotent `action = 'accept_remote'` across all 7 domain
--          roots under the per-owner `sync_counters FOR UPDATE` lock (zero
--          domain mutation, zero counter increment, zero journal entry; durable
--          `accepted` receipt with `seq = NULL` only when `row.version = base_version`,
--          or durable `conflict` with latest snapshot when server moved).
--       2. Support explicit version-matched tombstone restoration
--          (`action = 'update' AND deleted_at IS NULL AND row.version = base_version`)
--          for `transactions` and `budgets` (alongside existing `safe_to_spend_configs`),
--          revalidating live references, partial uniqueness, and balance bounds.
--          `wallets`, `categories`, `profiles`, and `transfers` remain non-restorable.

-- ============================================================================
-- 1. Private `accept_remote` Helper (owned by `cashflow_sync_writer`)
-- ============================================================================

CREATE OR REPLACE FUNCTION cashflow_sync.handle_accept_remote(
  p_uid uuid,
  p_operation_id uuid,
  p_computed_hash text,
  p_entity_type text,
  p_entity_id uuid,
  p_base_version bigint,
  p_now timestamptz(3)
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path = pg_catalog, public, cashflow_sync
AS $$
DECLARE
  v_profile public.profiles%ROWTYPE;
  v_wallet public.wallets%ROWTYPE;
  v_category public.categories%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_tr public.transfers%ROWTYPE;
  v_budget public.budgets%ROWTYPE;
  v_sts public.safe_to_spend_configs%ROWTYPE;
  v_current_version bigint;
  v_current_deleted_at timestamptz(3);
  v_snapshot jsonb;
BEGIN
  IF p_base_version < 1 THEN
    RETURN cashflow_sync.record_receipt(
      p_uid, p_operation_id, p_computed_hash, 'rejected', 'invalid_base_version',
      p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
    );
  END IF;

  IF p_entity_type = 'profiles' THEN
    SELECT * INTO v_profile
      FROM public.profiles
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_profile.version;
    v_current_deleted_at := v_profile.deleted_at;
    v_snapshot := cashflow_sync.snapshot_profile(v_profile);

  ELSIF p_entity_type = 'wallets' THEN
    SELECT * INTO v_wallet
      FROM public.wallets
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_wallet.version;
    v_current_deleted_at := v_wallet.deleted_at;
    v_snapshot := cashflow_sync.snapshot_wallet(v_wallet);

  ELSIF p_entity_type = 'categories' THEN
    SELECT * INTO v_category
      FROM public.categories
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_category.version;
    v_current_deleted_at := v_category.deleted_at;
    v_snapshot := cashflow_sync.snapshot_category(v_category);

  ELSIF p_entity_type = 'transactions' THEN
    SELECT * INTO v_tx
      FROM public.transactions
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_tx.version;
    v_current_deleted_at := v_tx.deleted_at;
    v_snapshot := cashflow_sync.snapshot_transaction(v_tx);

  ELSIF p_entity_type = 'transfers' THEN
    SELECT * INTO v_tr
      FROM public.transfers
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_tr.version;
    v_current_deleted_at := v_tr.deleted_at;
    v_snapshot := cashflow_sync.snapshot_transfer(v_tr);

  ELSIF p_entity_type = 'budgets' THEN
    SELECT * INTO v_budget
      FROM public.budgets
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_budget.version;
    v_current_deleted_at := v_budget.deleted_at;
    v_snapshot := cashflow_sync.snapshot_budget(v_budget);

  ELSIF p_entity_type = 'safe_to_spend_configs' THEN
    SELECT * INTO v_sts
      FROM public.safe_to_spend_configs
     WHERE user_id = p_uid AND id = p_entity_id;
    IF NOT FOUND THEN
      RETURN cashflow_sync.record_receipt(
        p_uid, p_operation_id, p_computed_hash, 'rejected', 'entity_not_found',
        p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
      );
    END IF;
    v_current_version := v_sts.version;
    v_current_deleted_at := v_sts.deleted_at;
    v_snapshot := cashflow_sync.snapshot_safe_to_spend(v_sts);

  ELSE
    RETURN cashflow_sync.record_receipt(
      p_uid, p_operation_id, p_computed_hash, 'rejected', 'invalid_entity_type',
      p_entity_type, p_entity_id, 0, NULL, NULL, NULL, p_now
    );
  END IF;

  IF v_current_version <> p_base_version THEN
    RETURN cashflow_sync.record_receipt(
      p_uid,
      p_operation_id,
      p_computed_hash,
      'conflict',
      CASE WHEN v_current_deleted_at IS NOT NULL THEN 'deleted' ELSE 'version' END,
      p_entity_type,
      p_entity_id,
      v_current_version,
      NULL,
      v_snapshot,
      NULL,
      p_now
    );
  END IF;

  -- Version still matches: record durable accepted receipt WITHOUT mutating
  -- any domain row, incrementing sync_counters, or appending to sync_changes.
  RETURN cashflow_sync.record_receipt(
    p_uid,
    p_operation_id,
    p_computed_hash,
    'accepted',
    NULL,
    p_entity_type,
    p_entity_id,
    v_current_version,
    NULL,
    v_snapshot,
    NULL,
    p_now
  );
END;
$$;

GRANT CREATE ON SCHEMA cashflow_sync TO cashflow_sync_writer;
ALTER FUNCTION cashflow_sync.handle_accept_remote(
  uuid, uuid, text, text, uuid, bigint, timestamptz
) OWNER TO cashflow_sync_writer;
REVOKE CREATE ON SCHEMA cashflow_sync FROM cashflow_sync_writer;
REVOKE ALL ON FUNCTION cashflow_sync.handle_accept_remote(
  uuid, uuid, text, text, uuid, bigint, timestamptz
) FROM PUBLIC, anon, authenticated, cashflow_sync_reader;

-- ============================================================================
-- 2. Updated Authenticated Push RPC: public.push_sync_operation(jsonb)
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
  IF v_action NOT IN ('create', 'update', 'delete', 'accept_remote') THEN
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
  IF v_action IN ('update', 'delete', 'accept_remote') AND v_base_version < 1 THEN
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

  -- M6C: idempotent version-checked accept_remote resolution (zero domain
  -- mutation, zero counter increment, zero journal entry — durable receipt only).
  IF v_action = 'accept_remote' THEN
    RETURN cashflow_sync.handle_accept_remote(
      v_uid, v_operation_id, v_computed_hash, v_entity_type, v_entity_id,
      v_base_version, v_now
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
      -- M6C: stale updates or duplicate deletes against a tombstoned
      -- transaction return conflict('deleted'); explicit version-matched
      -- restoration (action = 'update' AND deleted_at IS NULL AND
      -- version = base_version) revalidates all references & balance bounds.
      IF v_tx.deleted_at IS NOT NULL THEN
        IF NOT (v_action = 'update' AND v_deleted_at IS NULL AND v_tx.version = v_base_version) THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
            v_entity_type, v_entity_id, v_tx.version, NULL,
            cashflow_sync.snapshot_transaction(v_tx), NULL, v_now
          );
        END IF;
      ELSIF v_tx.version <> v_base_version THEN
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
               deleted_at = NULL,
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
      -- M6C: stale updates or duplicate deletes against a tombstoned budget
      -- return conflict('deleted'); explicit version-matched restoration
      -- (action = 'update' AND deleted_at IS NULL AND version = base_version)
      -- revalidates expense category reference and partial uniqueness.
      IF v_budget.deleted_at IS NOT NULL THEN
        IF NOT (v_action = 'update' AND v_deleted_at IS NULL AND v_budget.version = v_base_version) THEN
          RETURN cashflow_sync.record_receipt(
            v_uid, v_operation_id, v_computed_hash, 'conflict', 'deleted',
            v_entity_type, v_entity_id, v_budget.version, NULL,
            cashflow_sync.snapshot_budget(v_budget), NULL, v_now
          );
        END IF;
      ELSIF v_budget.version <> v_base_version THEN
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
             deleted_at = NULL,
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

-- Re-assert strict ownership and least-privilege grants.
GRANT CREATE ON SCHEMA public TO cashflow_sync_writer;
ALTER FUNCTION public.push_sync_operation(jsonb) OWNER TO cashflow_sync_writer;
REVOKE CREATE ON SCHEMA public FROM cashflow_sync_writer;
REVOKE ALL ON FUNCTION public.push_sync_operation(jsonb) FROM PUBLIC, anon, authenticated, cashflow_sync_reader;
GRANT EXECUTE ON FUNCTION public.push_sync_operation(jsonb) TO authenticated;
