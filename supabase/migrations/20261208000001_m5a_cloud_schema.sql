-- CashFlow M5A — Cloud PostgreSQL Foundation Schema
-- Authoritative contracts:
--   docs/DATABASE_SCHEMA.md
--   docs/BUSINESS_RULES.md
--   docs/SYNC_SPECIFICATION.md
--   mobile/lib/core/database/schema/domain_tables.drift
--
-- Scope boundary:
--   Creates the 8 cloud domain tables and 3 cloud-only sync protocol metadata
--   tables. Device-only Drift/SQLite tables (entity_sync_state, sync_outbox,
--   outbox_dependencies, sync_checkpoints, sync_conflicts) are intentionally
--   excluded. Derived financial views are NOT exposed publicly in M5A.
--   Transactional cross-row validations and sync RPCs belong to M6A.

-- ============================================================================
-- 1. Domain Tables (8 tables)
-- ============================================================================

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  display_name text NOT NULL
    CONSTRAINT chk_profiles_display_name
      CHECK (btrim(display_name) = display_name AND char_length(display_name) BETWEEN 1 AND 80),
  currency text NOT NULL DEFAULT 'IDR'
    CONSTRAINT chk_profiles_currency
      CHECK (currency IN ('IDR')),
  accounting_timezone text NOT NULL DEFAULT 'Asia/Jakarta'
    CONSTRAINT chk_profiles_accounting_timezone
      CHECK (accounting_timezone IN ('Asia/Jakarta')),
  appearance text NOT NULL DEFAULT 'light'
    CONSTRAINT chk_profiles_appearance
      CHECK (appearance IN ('light', 'dark')),
  onboarding_completed_at timestamptz(3),
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_profiles_version
      CHECK (version >= 1),
  CONSTRAINT uq_profiles_user_id_id UNIQUE (user_id, id),
  CONSTRAINT uq_profiles_user_id UNIQUE (user_id)
);

CREATE INDEX idx_profiles_user_deleted
  ON public.profiles (user_id, deleted_at);

CREATE TABLE public.wallets (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  name text NOT NULL
    CONSTRAINT chk_wallets_name
      CHECK (btrim(name) = name AND char_length(name) BETWEEN 1 AND 80),
  type text NOT NULL
    CONSTRAINT chk_wallets_type
      CHECK (type IN ('cash', 'bank', 'ewallet')),
  initial_balance bigint NOT NULL DEFAULT 0
    CONSTRAINT chk_wallets_initial_balance
      CHECK (initial_balance >= 0 AND initial_balance <= 1000000000000),
  opened_on date NOT NULL,
  icon_key text NOT NULL
    CONSTRAINT chk_wallets_icon_key
      CHECK (icon_key IN ('wallet', 'bank', 'cash')),
  color_key text NOT NULL
    CONSTRAINT chk_wallets_color_key
      CHECK (color_key IN ('indigo', 'green', 'red', 'amber')),
  archived_at timestamptz(3),
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_wallets_version
      CHECK (version >= 1),
  CONSTRAINT uq_wallets_user_id_id UNIQUE (user_id, id)
);

CREATE INDEX idx_wallets_user_deleted
  ON public.wallets (user_id, deleted_at);

CREATE INDEX idx_wallets_user_archived_deleted
  ON public.wallets (user_id, archived_at, deleted_at);

CREATE TABLE public.categories (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  name text NOT NULL
    CONSTRAINT chk_categories_name
      CHECK (btrim(name) = name AND char_length(name) BETWEEN 1 AND 80),
  kind text NOT NULL
    CONSTRAINT chk_categories_kind
      CHECK (kind IN ('income', 'expense')),
  icon_key text NOT NULL
    CONSTRAINT chk_categories_icon_key
      CHECK (icon_key IN ('food', 'shopping', 'transport', 'briefcase', 'income', 'expense', 'transfer')),
  color_key text NOT NULL
    CONSTRAINT chk_categories_color_key
      CHECK (color_key IN ('indigo', 'green', 'red', 'amber')),
  system_key text
    CONSTRAINT chk_categories_system_key
      CHECK (system_key IS NULL OR system_key IN ('transfer_fee')),
  archived_at timestamptz(3),
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_categories_version
      CHECK (version >= 1),
  CONSTRAINT chk_categories_system_fee_protection
    CHECK (system_key IS NULL OR (kind = 'expense' AND archived_at IS NULL AND deleted_at IS NULL)),
  CONSTRAINT uq_categories_user_id_id UNIQUE (user_id, id)
);

CREATE INDEX idx_categories_user_deleted
  ON public.categories (user_id, deleted_at);

CREATE INDEX idx_categories_user_kind_archived_deleted
  ON public.categories (user_id, kind, archived_at, deleted_at);

CREATE UNIQUE INDEX uq_categories_user_system_key
  ON public.categories (user_id, system_key)
  WHERE system_key IS NOT NULL;

CREATE TABLE public.transactions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  wallet_id uuid NOT NULL,
  category_id uuid NOT NULL,
  kind text NOT NULL
    CONSTRAINT chk_transactions_kind
      CHECK (kind IN ('income', 'expense')),
  amount bigint NOT NULL
    CONSTRAINT chk_transactions_amount
      CHECK (amount >= 1 AND amount <= 1000000000000),
  occurred_at timestamptz(3) NOT NULL,
  occurred_on date NOT NULL,
  note text NOT NULL DEFAULT ''
    CONSTRAINT chk_transactions_note
      CHECK (char_length(note) <= 500),
  negative_balance_confirmed boolean NOT NULL DEFAULT false,
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_transactions_version
      CHECK (version >= 1),
  -- Asia/Jakarta (WIB) is fixed UTC+7 with no DST, matching Dart JakartaDate.
  CONSTRAINT chk_transactions_occurred_on_jakarta
    CHECK ((((occurred_at AT TIME ZONE 'UTC') + INTERVAL '7 hours')::date) = occurred_on),
  CONSTRAINT uq_transactions_user_id_id UNIQUE (user_id, id),
  CONSTRAINT fk_transactions_wallet_owner
    FOREIGN KEY (user_id, wallet_id)
    REFERENCES public.wallets (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_transactions_category_owner
    FOREIGN KEY (user_id, category_id)
    REFERENCES public.categories (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE INDEX idx_transactions_user_deleted
  ON public.transactions (user_id, deleted_at);

CREATE INDEX idx_transactions_user_occurred_id
  ON public.transactions (user_id, occurred_on, id)
  WHERE deleted_at IS NULL;

CREATE INDEX idx_transactions_user_wallet_occurred
  ON public.transactions (user_id, wallet_id, occurred_on)
  WHERE deleted_at IS NULL;

CREATE INDEX idx_transactions_user_category_occurred
  ON public.transactions (user_id, category_id, occurred_on)
  WHERE deleted_at IS NULL;

CREATE TABLE public.transfers (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  source_wallet_id uuid NOT NULL,
  destination_wallet_id uuid NOT NULL,
  amount bigint NOT NULL
    CONSTRAINT chk_transfers_amount
      CHECK (amount >= 1 AND amount <= 1000000000000),
  fee_amount bigint NOT NULL DEFAULT 0
    CONSTRAINT chk_transfers_fee_amount
      CHECK (fee_amount >= 0 AND fee_amount <= 1000000000000),
  fee_category_id uuid,
  occurred_at timestamptz(3) NOT NULL,
  occurred_on date NOT NULL,
  note text NOT NULL DEFAULT ''
    CONSTRAINT chk_transfers_note
      CHECK (char_length(note) <= 500),
  negative_balance_confirmed boolean NOT NULL DEFAULT false,
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_transfers_version
      CHECK (version >= 1),
  CONSTRAINT chk_transfers_distinct_wallets
    CHECK (source_wallet_id <> destination_wallet_id),
  CONSTRAINT chk_transfers_fee_category_consistency
    CHECK (
      (fee_amount = 0 AND fee_category_id IS NULL)
      OR (fee_amount > 0 AND fee_category_id IS NOT NULL)
    ),
  -- Asia/Jakarta (WIB) is fixed UTC+7 with no DST, matching Dart JakartaDate.
  CONSTRAINT chk_transfers_occurred_on_jakarta
    CHECK ((((occurred_at AT TIME ZONE 'UTC') + INTERVAL '7 hours')::date) = occurred_on),
  CONSTRAINT uq_transfers_user_id_id UNIQUE (user_id, id),
  CONSTRAINT fk_transfers_source_wallet_owner
    FOREIGN KEY (user_id, source_wallet_id)
    REFERENCES public.wallets (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_transfers_destination_wallet_owner
    FOREIGN KEY (user_id, destination_wallet_id)
    REFERENCES public.wallets (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_transfers_fee_category_owner
    FOREIGN KEY (user_id, fee_category_id)
    REFERENCES public.categories (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE INDEX idx_transfers_user_deleted
  ON public.transfers (user_id, deleted_at);

CREATE INDEX idx_transfers_user_source_occurred
  ON public.transfers (user_id, source_wallet_id, occurred_on)
  WHERE deleted_at IS NULL;

CREATE INDEX idx_transfers_user_destination_occurred
  ON public.transfers (user_id, destination_wallet_id, occurred_on)
  WHERE deleted_at IS NULL;

CREATE INDEX idx_transfers_user_occurred_id
  ON public.transfers (user_id, occurred_on, id)
  WHERE deleted_at IS NULL;

CREATE TABLE public.budgets (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  category_id uuid NOT NULL,
  period_start date NOT NULL
    CONSTRAINT chk_budgets_period_first_day
      CHECK (EXTRACT(DAY FROM period_start) = 1),
  limit_amount bigint NOT NULL
    CONSTRAINT chk_budgets_limit_amount
      CHECK (limit_amount >= 1 AND limit_amount <= 1000000000000),
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_budgets_version
      CHECK (version >= 1),
  CONSTRAINT uq_budgets_user_id_id UNIQUE (user_id, id),
  CONSTRAINT fk_budgets_category_owner
    FOREIGN KEY (user_id, category_id)
    REFERENCES public.categories (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE INDEX idx_budgets_user_deleted
  ON public.budgets (user_id, deleted_at);

CREATE INDEX idx_budgets_user_period_deleted
  ON public.budgets (user_id, period_start, deleted_at);

CREATE UNIQUE INDEX uq_budgets_user_category_period_active
  ON public.budgets (user_id, category_id, period_start)
  WHERE deleted_at IS NULL;

CREATE TABLE public.safe_to_spend_configs (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  selection_mode text NOT NULL
    CONSTRAINT chk_safe_to_spend_configs_selection_mode
      CHECK (selection_mode IN ('all_active', 'selected')),
  planned_obligations bigint NOT NULL DEFAULT 0
    CONSTRAINT chk_safe_to_spend_configs_planned_obligations
      CHECK (planned_obligations >= 0 AND planned_obligations <= 1000000000000),
  emergency_reserve bigint NOT NULL DEFAULT 0
    CONSTRAINT chk_safe_to_spend_configs_emergency_reserve
      CHECK (emergency_reserve >= 0 AND emergency_reserve <= 1000000000000),
  next_income_on date NOT NULL,
  created_at timestamptz(3) NOT NULL,
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  version bigint NOT NULL DEFAULT 1
    CONSTRAINT chk_safe_to_spend_configs_version
      CHECK (version >= 1),
  CONSTRAINT uq_safe_to_spend_configs_user_id_id UNIQUE (user_id, id),
  CONSTRAINT uq_safe_to_spend_configs_user_id UNIQUE (user_id)
);

CREATE INDEX idx_safe_to_spend_configs_user_deleted
  ON public.safe_to_spend_configs (user_id, deleted_at);

CREATE TABLE public.safe_to_spend_wallets (
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  config_id uuid NOT NULL,
  wallet_id uuid NOT NULL,
  PRIMARY KEY (user_id, config_id, wallet_id),
  CONSTRAINT fk_safe_to_spend_wallets_config_owner
    FOREIGN KEY (user_id, config_id)
    REFERENCES public.safe_to_spend_configs (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_safe_to_spend_wallets_wallet_owner
    FOREIGN KEY (user_id, wallet_id)
    REFERENCES public.wallets (user_id, id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE INDEX idx_safe_to_spend_wallets_user_wallet
  ON public.safe_to_spend_wallets (user_id, wallet_id);

-- ============================================================================
-- 2. Cloud-Only Sync Protocol Metadata Tables (3 tables)
--    Populated exclusively by audited transactional RPCs in M6A.
-- ============================================================================

CREATE TABLE public.sync_counters (
  user_id uuid PRIMARY KEY
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  last_seq bigint NOT NULL DEFAULT 0
    CONSTRAINT chk_sync_counters_last_seq
      CHECK (last_seq >= 0)
);

CREATE TABLE public.sync_changes (
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  seq bigint NOT NULL
    CONSTRAINT chk_sync_changes_seq
      CHECK (seq > 0),
  entity_type text NOT NULL
    CONSTRAINT chk_sync_changes_entity_type
      CHECK (entity_type IN (
        'profiles',
        'wallets',
        'categories',
        'transactions',
        'transfers',
        'budgets',
        'safe_to_spend_configs'
      )),
  entity_id uuid NOT NULL,
  version bigint NOT NULL
    CONSTRAINT chk_sync_changes_version
      CHECK (version > 0),
  payload jsonb NOT NULL
    CONSTRAINT chk_sync_changes_payload_object
      CHECK (jsonb_typeof(payload) = 'object'),
  deleted_at timestamptz(3),
  committed_at timestamptz(3) NOT NULL,
  PRIMARY KEY (user_id, seq)
);

CREATE TABLE public.sync_operation_receipts (
  user_id uuid NOT NULL
    REFERENCES auth.users (id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  operation_id uuid NOT NULL,
  payload_hash text NOT NULL
    CONSTRAINT chk_sync_operation_receipts_payload_hash
      CHECK (payload_hash ~ '^[0-9a-f]{64}$'),
  outcome text NOT NULL
    CONSTRAINT chk_sync_operation_receipts_outcome
      CHECK (outcome IN ('accepted', 'conflict', 'rejected')),
  entity_type text NOT NULL
    CONSTRAINT chk_sync_operation_receipts_entity_type
      CHECK (entity_type IN (
        'profiles',
        'wallets',
        'categories',
        'transactions',
        'transfers',
        'budgets',
        'safe_to_spend_configs'
      )),
  entity_id uuid NOT NULL,
  server_version bigint NOT NULL
    CONSTRAINT chk_sync_operation_receipts_server_version
      CHECK (server_version >= 0),
  response jsonb NOT NULL
    CONSTRAINT chk_sync_operation_receipts_response_object
      CHECK (jsonb_typeof(response) = 'object'),
  created_at timestamptz(3) NOT NULL,
  PRIMARY KEY (user_id, operation_id)
);
