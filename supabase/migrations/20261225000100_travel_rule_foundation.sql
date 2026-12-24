-- ============================================================================
-- CRYPTEX 2.0: Travel Rule foundation
-- Migration: additive only; intended for an existing CRYPTEX database.
--
-- Safety principles:
--   * Never store seed phrases or private keys.
--   * Store Travel Rule message bodies only as application-encrypted ciphertext.
--   * Keep VASP and ICO Portal policy profiles separate.
--   * ICO Portal values from the Dec-2026 consultation are draft references only.
--   * Do not treat a successful technical check as a legal/compliance decision.
--
-- Run after the original CRYPTEX 26-table schema and KYC/RLS migrations.
-- ============================================================================

DO $preflight$
BEGIN
  IF to_regclass('public.users') IS NULL
     OR to_regclass('public.customer_profiles') IS NULL
     OR to_regclass('public.transactions') IS NULL
     OR to_regclass('public.blockchain_addresses') IS NULL
     OR to_regclass('public.blockchain_transfers') IS NULL THEN
    RAISE EXCEPTION
      'CRYPTEX Travel Rule migration requires users, customer_profiles, transactions, blockchain_addresses and blockchain_transfers.';
  END IF;

  IF to_regprocedure('public.cryptex_has_role(text[])') IS NULL
     OR to_regprocedure('public.cryptex_current_user_id()') IS NULL THEN
    RAISE EXCEPTION
      'Required CRYPTEX authorization helpers are missing. Apply the original CRYPTEX RLS setup first.';
  END IF;
END
$preflight$;

-- A wallet's custody model is different from the existing ownership_type
-- (EXCHANGE / CUSTOMER / THIRD_PARTY / UNKNOWN). Keep both concepts separate.
ALTER TABLE public.blockchain_addresses
  ADD COLUMN IF NOT EXISTS wallet_type varchar(20) NOT NULL DEFAULT 'UNKNOWN';

DO $wallet_type_constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.blockchain_addresses'::regclass
      AND conname = 'blockchain_addresses_wallet_type_check'
  ) THEN
    ALTER TABLE public.blockchain_addresses
      ADD CONSTRAINT blockchain_addresses_wallet_type_check
      CHECK (wallet_type IN ('HOSTED', 'SELF_HOSTED', 'UNKNOWN', 'NOT_APPLICABLE'));
  END IF;
END
$wallet_type_constraint$;

COMMENT ON COLUMN public.blockchain_addresses.wallet_type IS
  'Custody classification: HOSTED, SELF_HOSTED, UNKNOWN or NOT_APPLICABLE. Separate from ownership_type.';

-- Configurable policy profiles prevent draft ICO Portal thresholds from being
-- silently applied to CEX transfers. Profiles are references, not legal advice.
CREATE TABLE IF NOT EXISTS public.travel_rule_policy_profiles (
  policy_profile_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_code varchar(80) NOT NULL UNIQUE,
  jurisdiction_code char(2) NOT NULL DEFAULT 'TH',
  rule_scope varchar(20) NOT NULL,
  profile_status varchar(20) NOT NULL DEFAULT 'CONFIG_REQUIRED',
  threshold_thb numeric(30,2),
  effective_from date,
  effective_to date,
  is_enforced boolean NOT NULL DEFAULT false,
  source_title text,
  source_url text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT travel_rule_policy_profiles_scope_check
    CHECK (rule_scope IN ('CEX', 'ICO_PORTAL')),
  CONSTRAINT travel_rule_policy_profiles_status_check
    CHECK (profile_status IN ('CONFIG_REQUIRED', 'DRAFT', 'ACTIVE', 'RETIRED')),
  CONSTRAINT travel_rule_policy_profiles_threshold_check
    CHECK (threshold_thb IS NULL OR threshold_thb >= 0),
  CONSTRAINT travel_rule_policy_profiles_effective_dates_check
    CHECK (effective_to IS NULL OR effective_from IS NULL OR effective_to >= effective_from),
  CONSTRAINT travel_rule_policy_profiles_enforcement_check
    CHECK (NOT is_enforced OR profile_status = 'ACTIVE')
);

COMMENT ON TABLE public.travel_rule_policy_profiles IS
  'Versioned policy configuration. Scope separates CEX requirements from ICO Portal consultation references.';

INSERT INTO public.travel_rule_policy_profiles (
  profile_code, jurisdiction_code, rule_scope, profile_status,
  threshold_thb, effective_from, is_enforced, source_title, notes
)
VALUES
  (
    'TH_SEC_VASP_TRAVEL_RULE_2027',
    'TH',
    'CEX',
    'CONFIG_REQUIRED',
    NULL,
    DATE '2027-02-27',
    false,
    'Thailand SEC digital-asset business Travel Rule requirements',
    'Reference profile only. Confirm the final official notification, covered transaction types and field-level thresholds before enabling enforcement.'
  ),
  (
    'TH_SEC_ICO_PORTAL_DRAFT_2026_12',
    'TH',
    'ICO_PORTAL',
    'DRAFT',
    30000,
    NULL,
    false,
    'SEC consultation draft: ICO Portal Travel Rule (Dec 2026)',
    'Draft consultation reference only. The THB 30,000 threshold must not be applied to CEX transfers and must not be enforced unless a final applicable rule is confirmed.'
  )
ON CONFLICT (profile_code) DO NOTHING;

-- One compliance case per CRYPTEX transaction. Identity data for external
-- parties belongs in an encrypted message payload, not plaintext columns here.
CREATE TABLE IF NOT EXISTS public.travel_rule_transfers (
  travel_rule_transfer_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id uuid NOT NULL UNIQUE
    REFERENCES public.transactions(transaction_id) ON DELETE RESTRICT,
  blockchain_transfer_id uuid
    REFERENCES public.blockchain_transfers(transfer_id) ON DELETE RESTRICT,
  direction varchar(10) NOT NULL,
  purpose varchar(30) NOT NULL DEFAULT 'EXCHANGE_TRANSFER',
  originator_customer_id uuid
    REFERENCES public.customer_profiles(customer_id) ON DELETE RESTRICT,
  beneficiary_customer_id uuid
    REFERENCES public.customer_profiles(customer_id) ON DELETE RESTRICT,
  originator_address_id uuid
    REFERENCES public.blockchain_addresses(address_id) ON DELETE RESTRICT,
  beneficiary_address_id uuid
    REFERENCES public.blockchain_addresses(address_id) ON DELETE RESTRICT,
  originator_wallet_type varchar(20) NOT NULL DEFAULT 'UNKNOWN',
  beneficiary_wallet_type varchar(20) NOT NULL DEFAULT 'UNKNOWN',
  originator_vasp_name varchar(160),
  originator_vasp_country_code char(2),
  beneficiary_vasp_name varchar(160),
  beneficiary_vasp_country_code char(2),
  amount_thb_snapshot numeric(30,2) NOT NULL,
  policy_profile_code varchar(80) NOT NULL
    REFERENCES public.travel_rule_policy_profiles(profile_code) ON DELETE RESTRICT,
  policy_profile_version integer NOT NULL DEFAULT 1,
  data_completeness_status varchar(20) NOT NULL DEFAULT 'NOT_ASSESSED',
  screening_status varchar(20) NOT NULL DEFAULT 'NOT_RUN',
  ownership_verification_status varchar(20) NOT NULL DEFAULT 'NOT_REQUIRED',
  workflow_status varchar(24) NOT NULL DEFAULT 'DRAFT',
  decision varchar(16) NOT NULL DEFAULT 'PENDING',
  assigned_to_user_id uuid REFERENCES public.users(user_id) ON DELETE RESTRICT,
  created_by_user_id uuid NOT NULL REFERENCES public.users(user_id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  reviewed_by_user_id uuid REFERENCES public.users(user_id) ON DELETE RESTRICT,
  review_note text,
  CONSTRAINT travel_rule_transfers_direction_check
    CHECK (direction IN ('INBOUND', 'OUTBOUND')),
  CONSTRAINT travel_rule_transfers_purpose_check
    CHECK (purpose IN ('EXCHANGE_TRANSFER', 'ICO_SUBSCRIPTION', 'ICO_REFUND', 'ICO_REDEMPTION', 'OTHER')),
  CONSTRAINT travel_rule_transfers_originator_wallet_type_check
    CHECK (originator_wallet_type IN ('HOSTED', 'SELF_HOSTED', 'UNKNOWN', 'NOT_APPLICABLE')),
  CONSTRAINT travel_rule_transfers_beneficiary_wallet_type_check
    CHECK (beneficiary_wallet_type IN ('HOSTED', 'SELF_HOSTED', 'UNKNOWN', 'NOT_APPLICABLE')),
  CONSTRAINT travel_rule_transfers_country_code_check
    CHECK (
      (originator_vasp_country_code IS NULL OR originator_vasp_country_code ~ '^[A-Z]{2}$')
      AND (beneficiary_vasp_country_code IS NULL OR beneficiary_vasp_country_code ~ '^[A-Z]{2}$')
    ),
  CONSTRAINT travel_rule_transfers_amount_check CHECK (amount_thb_snapshot >= 0),
  CONSTRAINT travel_rule_transfers_policy_version_check CHECK (policy_profile_version > 0),
  CONSTRAINT travel_rule_transfers_data_status_check
    CHECK (data_completeness_status IN ('NOT_ASSESSED', 'INCOMPLETE', 'COMPLETE')),
  CONSTRAINT travel_rule_transfers_screening_status_check
    CHECK (screening_status IN ('NOT_RUN', 'CLEAR', 'POTENTIAL_MATCH', 'CONFIRMED_MATCH', 'ERROR')),
  CONSTRAINT travel_rule_transfers_ownership_status_check
    CHECK (ownership_verification_status IN ('NOT_REQUIRED', 'PENDING', 'VERIFIED', 'FAILED', 'MANUAL_REVIEW')),
  CONSTRAINT travel_rule_transfers_workflow_status_check
    CHECK (workflow_status IN ('DRAFT', 'INFORMATION_REQUIRED', 'READY_FOR_REVIEW', 'APPROVED', 'REJECTED', 'ON_HOLD', 'SENT', 'ACKNOWLEDGED', 'FAILED', 'CANCELLED')),
  CONSTRAINT travel_rule_transfers_decision_check
    CHECK (decision IN ('PENDING', 'READY', 'HOLD', 'REJECTED')),
  CONSTRAINT travel_rule_transfers_review_fields_check
    CHECK ((reviewed_at IS NULL AND reviewed_by_user_id IS NULL) OR (reviewed_at IS NOT NULL AND reviewed_by_user_id IS NOT NULL))
);

COMMENT ON TABLE public.travel_rule_transfers IS
  'Travel Rule workflow case linked to an existing CRYPTEX transaction. This prototype does not transmit real transfers.';
COMMENT ON COLUMN public.travel_rule_transfers.amount_thb_snapshot IS
  'THB value captured for policy assessment at case creation; not a live price quote.';
COMMENT ON COLUMN public.travel_rule_transfers.decision IS
  'Prototype workflow outcome only; not a legal determination or automatic authorization to transfer.';

CREATE INDEX IF NOT EXISTS idx_travel_rule_transfers_workflow_created
  ON public.travel_rule_transfers (workflow_status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_travel_rule_transfers_assigned
  ON public.travel_rule_transfers (assigned_to_user_id, workflow_status);
CREATE INDEX IF NOT EXISTS idx_travel_rule_transfers_originator_customer
  ON public.travel_rule_transfers (originator_customer_id)
  WHERE originator_customer_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_travel_rule_transfers_beneficiary_customer
  ON public.travel_rule_transfers (beneficiary_customer_id)
  WHERE beneficiary_customer_id IS NOT NULL;

-- Wallet proof records retain only a nonce hash and encrypted proof material.
-- A customer must never provide a seed phrase or private key to CRYPTEX.
CREATE TABLE IF NOT EXISTS public.wallet_ownership_verifications (
  verification_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  address_id uuid NOT NULL
    REFERENCES public.blockchain_addresses(address_id) ON DELETE RESTRICT,
  customer_id uuid NOT NULL
    REFERENCES public.customer_profiles(customer_id) ON DELETE RESTRICT,
  verification_method varchar(24) NOT NULL,
  verification_status varchar(20) NOT NULL DEFAULT 'PENDING',
  challenge_nonce_hash char(64),
  challenge_message text,
  proof_ciphertext text,
  proof_sha256 char(64),
  encryption_key_version varchar(80),
  created_by_user_id uuid NOT NULL REFERENCES public.users(user_id) ON DELETE RESTRICT,
  reviewed_by_user_id uuid REFERENCES public.users(user_id) ON DELETE RESTRICT,
  review_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz,
  verified_at timestamptz,
  CONSTRAINT wallet_ownership_verifications_method_check
    CHECK (verification_method IN ('SIGN_MESSAGE', 'ON_CHAIN_TEST', 'VASP_ATTESTATION', 'MANUAL_REVIEW')),
  CONSTRAINT wallet_ownership_verifications_status_check
    CHECK (verification_status IN ('PENDING', 'VERIFIED', 'FAILED', 'EXPIRED', 'MANUAL_REVIEW')),
  CONSTRAINT wallet_ownership_verifications_nonce_hash_check
    CHECK (challenge_nonce_hash IS NULL OR challenge_nonce_hash ~ '^[0-9a-f]{64}$'),
  CONSTRAINT wallet_ownership_verifications_proof_hash_check
    CHECK (proof_sha256 IS NULL OR proof_sha256 ~ '^[0-9a-f]{64}$'),
  CONSTRAINT wallet_ownership_verifications_expiry_check
    CHECK (expires_at IS NULL OR expires_at > created_at),
  CONSTRAINT wallet_ownership_verifications_verified_at_check
    CHECK (verification_status <> 'VERIFIED' OR verified_at IS NOT NULL)
);

COMMENT ON TABLE public.wallet_ownership_verifications IS
  'Wallet control-verification records. The database stores no seed phrase or private key; proof material must be encrypted before insert.';

CREATE INDEX IF NOT EXISTS idx_wallet_ownership_verifications_address_created
  ON public.wallet_ownership_verifications (address_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_wallet_ownership_verifications_customer_status
  ON public.wallet_ownership_verifications (customer_id, verification_status);
CREATE UNIQUE INDEX IF NOT EXISTS uq_wallet_ownership_verifications_nonce_hash
  ON public.wallet_ownership_verifications (challenge_nonce_hash)
  WHERE challenge_nonce_hash IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_wallet_ownership_verifications_pending_subject
  ON public.wallet_ownership_verifications (address_id, customer_id)
  WHERE verification_status = 'PENDING';

-- Travel Rule messages are protocol-neutral. Only application-encrypted
-- payloads are stored; encryption keys must remain outside PostgreSQL.
CREATE TABLE IF NOT EXISTS public.travel_rule_messages (
  travel_rule_message_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  travel_rule_transfer_id uuid NOT NULL
    REFERENCES public.travel_rule_transfers(travel_rule_transfer_id) ON DELETE RESTRICT,
  message_direction varchar(10) NOT NULL,
  protocol_name varchar(40) NOT NULL,
  protocol_version varchar(40),
  external_message_id varchar(160),
  message_status varchar(20) NOT NULL DEFAULT 'PREPARED',
  payload_ciphertext text NOT NULL,
  payload_sha256 char(64) NOT NULL,
  encryption_key_version varchar(80) NOT NULL,
  created_by_user_id uuid NOT NULL REFERENCES public.users(user_id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  acknowledged_at timestamptz,
  response_code varchar(60),
  response_note text,
  CONSTRAINT travel_rule_messages_direction_check
    CHECK (message_direction IN ('OUTBOUND', 'INBOUND')),
  CONSTRAINT travel_rule_messages_status_check
    CHECK (message_status IN ('PREPARED', 'SENT', 'ACKNOWLEDGED', 'REJECTED', 'FAILED')),
  CONSTRAINT travel_rule_messages_payload_hash_check
    CHECK (payload_sha256 ~ '^[0-9a-f]{64}$'),
  CONSTRAINT travel_rule_messages_ciphertext_check
    CHECK (length(payload_ciphertext) > 0),
  CONSTRAINT travel_rule_messages_sent_at_check
    CHECK (sent_at IS NULL OR sent_at >= created_at),
  CONSTRAINT travel_rule_messages_ack_at_check
    CHECK (acknowledged_at IS NULL OR (sent_at IS NOT NULL AND acknowledged_at >= sent_at))
);

COMMENT ON TABLE public.travel_rule_messages IS
  'Encrypted Travel Rule message envelope. Do not store plaintext identity payloads or encryption keys in this table.';

CREATE INDEX IF NOT EXISTS idx_travel_rule_messages_transfer_created
  ON public.travel_rule_messages (travel_rule_transfer_id, created_at DESC);

-- Append-only event history for the prototype workflow. The authenticated
-- database role receives INSERT/SELECT but not UPDATE/DELETE privileges.
CREATE TABLE IF NOT EXISTS public.travel_rule_events (
  travel_rule_event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  travel_rule_transfer_id uuid NOT NULL
    REFERENCES public.travel_rule_transfers(travel_rule_transfer_id) ON DELETE RESTRICT,
  actor_user_id uuid NOT NULL REFERENCES public.users(user_id) ON DELETE RESTRICT,
  event_type varchar(40) NOT NULL,
  previous_status varchar(24),
  new_status varchar(24),
  event_note text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT travel_rule_events_metadata_object_check
    CHECK (jsonb_typeof(metadata) = 'object')
);

COMMENT ON TABLE public.travel_rule_events IS
  'Append-only workflow event log. Metadata must not contain unencrypted personal or wallet-verification payloads.';

CREATE INDEX IF NOT EXISTS idx_travel_rule_events_transfer_created
  ON public.travel_rule_events (travel_rule_transfer_id, created_at DESC);

-- --------------------------------------------------------------------------
-- Row Level Security and least-privilege grants.
-- Only active ADMIN and AML_ANALYST users can read or operate these records.
-- Customers do not receive direct access to cross-party compliance data.
-- --------------------------------------------------------------------------

ALTER TABLE public.travel_rule_policy_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travel_rule_transfers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_ownership_verifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travel_rule_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travel_rule_events ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
  public.travel_rule_policy_profiles,
  public.travel_rule_transfers,
  public.wallet_ownership_verifications,
  public.travel_rule_messages,
  public.travel_rule_events
FROM anon, authenticated;

GRANT SELECT ON TABLE
  public.travel_rule_policy_profiles
TO authenticated;

GRANT SELECT, INSERT, UPDATE ON TABLE
  public.travel_rule_transfers,
  public.wallet_ownership_verifications
TO authenticated;

GRANT SELECT, INSERT ON TABLE
  public.travel_rule_messages,
  public.travel_rule_events
TO authenticated;

-- Policy profile catalogue: visible to compliance staff; configuration
-- changes are performed through reviewed migrations/admin operations.
DROP POLICY IF EXISTS cryptex_select_travel_rule_policy_profiles
  ON public.travel_rule_policy_profiles;
CREATE POLICY cryptex_select_travel_rule_policy_profiles
  ON public.travel_rule_policy_profiles
  FOR SELECT TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

-- Transfer cases: only compliance staff may access these records.
DROP POLICY IF EXISTS cryptex_select_travel_rule_transfers
  ON public.travel_rule_transfers;
CREATE POLICY cryptex_select_travel_rule_transfers
  ON public.travel_rule_transfers
  FOR SELECT TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

DROP POLICY IF EXISTS cryptex_insert_travel_rule_transfers
  ON public.travel_rule_transfers;
CREATE POLICY cryptex_insert_travel_rule_transfers
  ON public.travel_rule_transfers
  FOR INSERT TO authenticated
  WITH CHECK (
    public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[])
    AND created_by_user_id = public.cryptex_current_user_id()
  );

DROP POLICY IF EXISTS cryptex_update_travel_rule_transfers
  ON public.travel_rule_transfers;
CREATE POLICY cryptex_update_travel_rule_transfers
  ON public.travel_rule_transfers
  FOR UPDATE TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]))
  WITH CHECK (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

-- Wallet verification data: restricted to compliance staff in this milestone.
DROP POLICY IF EXISTS cryptex_select_wallet_ownership_verifications
  ON public.wallet_ownership_verifications;
CREATE POLICY cryptex_select_wallet_ownership_verifications
  ON public.wallet_ownership_verifications
  FOR SELECT TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

DROP POLICY IF EXISTS cryptex_insert_wallet_ownership_verifications
  ON public.wallet_ownership_verifications;
CREATE POLICY cryptex_insert_wallet_ownership_verifications
  ON public.wallet_ownership_verifications
  FOR INSERT TO authenticated
  WITH CHECK (
    public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[])
    AND created_by_user_id = public.cryptex_current_user_id()
  );

DROP POLICY IF EXISTS cryptex_update_wallet_ownership_verifications
  ON public.wallet_ownership_verifications;
CREATE POLICY cryptex_update_wallet_ownership_verifications
  ON public.wallet_ownership_verifications
  FOR UPDATE TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]))
  WITH CHECK (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

-- Messages and event history are immutable to authenticated clients after insert.
DROP POLICY IF EXISTS cryptex_select_travel_rule_messages
  ON public.travel_rule_messages;
CREATE POLICY cryptex_select_travel_rule_messages
  ON public.travel_rule_messages
  FOR SELECT TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

DROP POLICY IF EXISTS cryptex_insert_travel_rule_messages
  ON public.travel_rule_messages;
CREATE POLICY cryptex_insert_travel_rule_messages
  ON public.travel_rule_messages
  FOR INSERT TO authenticated
  WITH CHECK (
    public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[])
    AND created_by_user_id = public.cryptex_current_user_id()
  );

DROP POLICY IF EXISTS cryptex_select_travel_rule_events
  ON public.travel_rule_events;
CREATE POLICY cryptex_select_travel_rule_events
  ON public.travel_rule_events
  FOR SELECT TO authenticated
  USING (public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[]));

DROP POLICY IF EXISTS cryptex_insert_travel_rule_events
  ON public.travel_rule_events;
CREATE POLICY cryptex_insert_travel_rule_events
  ON public.travel_rule_events
  FOR INSERT TO authenticated
  WITH CHECK (
    public.cryptex_has_role(ARRAY['ADMIN', 'AML_ANALYST']::text[])
    AND actor_user_id = public.cryptex_current_user_id()
  );

-- Explicitly preserve SELECT-only access to policy profiles and prohibit
-- direct UPDATE/DELETE of messages or events for authenticated users.
REVOKE UPDATE, DELETE ON TABLE
  public.travel_rule_policy_profiles,
  public.travel_rule_messages,
  public.travel_rule_events
FROM authenticated;
REVOKE DELETE ON TABLE
  public.travel_rule_transfers,
  public.wallet_ownership_verifications
FROM authenticated;

-- Post-migration verification summary.
SELECT
  table_name,
  row_security
FROM information_schema.tables t
JOIN pg_class c ON c.relname = t.table_name
JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = t.table_schema
WHERE t.table_schema = 'public'
  AND t.table_name IN (
    'travel_rule_policy_profiles',
    'travel_rule_transfers',
    'wallet_ownership_verifications',
    'travel_rule_messages',
    'travel_rule_events'
  )
ORDER BY table_name;
