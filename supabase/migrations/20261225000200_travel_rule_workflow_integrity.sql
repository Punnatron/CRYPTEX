-- ============================================================================
-- CRYPTEX 2.0: Travel Rule workflow integrity and automatic event capture
-- Migration: 20261225000200_travel_rule_workflow_integrity.sql
--
-- Adds database-enforced transition checks and server-generated history.
-- Apply only after 20261225000100_travel_rule_foundation.sql.
-- ============================================================================

DO $preflight$
BEGIN
  IF to_regclass('public.travel_rule_transfers') IS NULL
     OR to_regclass('public.travel_rule_events') IS NULL
     OR to_regclass('public.wallet_ownership_verifications') IS NULL
     OR to_regprocedure('public.cryptex_current_user_id()') IS NULL THEN
    RAISE EXCEPTION 'Travel Rule foundation migration and CRYPTEX identity helpers must be installed first.';
  END IF;
END
$preflight$;

-- Link optional wallet proof records to the Travel Rule case that requested them.
ALTER TABLE public.wallet_ownership_verifications
  ADD COLUMN IF NOT EXISTS travel_rule_transfer_id uuid
    REFERENCES public.travel_rule_transfers(travel_rule_transfer_id) ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS idx_wallet_ownership_verifications_transfer
  ON public.wallet_ownership_verifications (travel_rule_transfer_id, created_at DESC)
  WHERE travel_rule_transfer_id IS NOT NULL;

-- Keep case identity, originating transaction and applied policy snapshot immutable.
-- Workflow status changes are explicitly allow-listed. Decisions are derived from
-- the workflow state so a client cannot mark a DRAFT case READY by editing one field.
CREATE OR REPLACE FUNCTION public.cryptex_travel_rule_validate_case_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
SET row_security = off
AS $function$
DECLARE
  actor_id uuid;
  transition_allowed boolean := false;
BEGIN
  actor_id := public.cryptex_current_user_id();

  IF NEW.transaction_id IS DISTINCT FROM OLD.transaction_id
     OR NEW.created_by_user_id IS DISTINCT FROM OLD.created_by_user_id
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.policy_profile_code IS DISTINCT FROM OLD.policy_profile_code
     OR NEW.policy_profile_version IS DISTINCT FROM OLD.policy_profile_version
     OR NEW.amount_thb_snapshot IS DISTINCT FROM OLD.amount_thb_snapshot THEN
    RAISE EXCEPTION 'Travel Rule case identity, origin transaction, policy snapshot and THB value are immutable.';
  END IF;

  IF NEW.workflow_status IS DISTINCT FROM OLD.workflow_status THEN
    transition_allowed :=
      (OLD.workflow_status = 'DRAFT'
        AND NEW.workflow_status IN ('INFORMATION_REQUIRED', 'READY_FOR_REVIEW', 'ON_HOLD', 'CANCELLED'))
      OR (OLD.workflow_status = 'INFORMATION_REQUIRED'
        AND NEW.workflow_status IN ('DRAFT', 'READY_FOR_REVIEW', 'ON_HOLD', 'CANCELLED'))
      OR (OLD.workflow_status = 'READY_FOR_REVIEW'
        AND NEW.workflow_status IN ('APPROVED', 'REJECTED', 'ON_HOLD', 'INFORMATION_REQUIRED', 'CANCELLED'))
      OR (OLD.workflow_status = 'APPROVED'
        AND NEW.workflow_status IN ('SENT', 'FAILED', 'ON_HOLD'))
      OR (OLD.workflow_status = 'SENT'
        AND NEW.workflow_status IN ('ACKNOWLEDGED', 'FAILED', 'ON_HOLD'))
      OR (OLD.workflow_status = 'ON_HOLD'
        AND NEW.workflow_status IN ('DRAFT', 'INFORMATION_REQUIRED', 'READY_FOR_REVIEW', 'REJECTED', 'CANCELLED'))
      OR (OLD.workflow_status = 'FAILED'
        AND NEW.workflow_status IN ('DRAFT', 'CANCELLED'));

    IF NOT transition_allowed THEN
      RAISE EXCEPTION 'Invalid Travel Rule workflow transition: % -> %',
        OLD.workflow_status, NEW.workflow_status;
    END IF;

    IF NEW.workflow_status IN ('APPROVED', 'REJECTED') THEN
      IF actor_id IS NOT NULL THEN
        NEW.reviewed_by_user_id := actor_id;
      END IF;
      NEW.reviewed_at := COALESCE(NEW.reviewed_at, now());
    END IF;
  END IF;

  IF NEW.reviewed_by_user_id IS DISTINCT FROM OLD.reviewed_by_user_id
     AND NEW.reviewed_by_user_id IS NOT NULL
     AND actor_id IS NOT NULL
     AND NEW.reviewed_by_user_id <> actor_id THEN
    RAISE EXCEPTION 'reviewed_by_user_id must match the authenticated CRYPTEX user.';
  END IF;

  NEW.decision := CASE
    WHEN NEW.workflow_status IN ('APPROVED', 'SENT', 'ACKNOWLEDGED') THEN 'READY'
    WHEN NEW.workflow_status = 'REJECTED' THEN 'REJECTED'
    WHEN NEW.workflow_status IN ('ON_HOLD', 'FAILED') THEN 'HOLD'
    ELSE 'PENDING'
  END;

  NEW.updated_at := now();
  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION public.cryptex_travel_rule_validate_case_update() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_cryptex_travel_rule_validate_case_update
  ON public.travel_rule_transfers;
CREATE TRIGGER trg_cryptex_travel_rule_validate_case_update
  BEFORE UPDATE ON public.travel_rule_transfers
  FOR EACH ROW
  EXECUTE FUNCTION public.cryptex_travel_rule_validate_case_update();

-- Generate audit events in the database. Authenticated users may read the event
-- history but cannot insert arbitrary entries or rewrite/delete existing entries.
CREATE OR REPLACE FUNCTION public.cryptex_travel_rule_capture_case_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
SET row_security = off
AS $function$
DECLARE
  actor_id uuid;
  event_name varchar(40);
  old_status varchar(24);
  new_status varchar(24);
  changed_fields text[] := ARRAY[]::text[];
BEGIN
  IF TG_OP = 'INSERT' THEN
    actor_id := COALESCE(public.cryptex_current_user_id(), NEW.created_by_user_id);
    event_name := 'CASE_CREATED';
    new_status := NEW.workflow_status;
    INSERT INTO public.travel_rule_events (
      travel_rule_transfer_id, actor_user_id, event_type,
      previous_status, new_status, event_note, metadata
    ) VALUES (
      NEW.travel_rule_transfer_id, actor_id, event_name,
      NULL, new_status, 'Travel Rule review case created.',
      jsonb_build_object(
        'transaction_id', NEW.transaction_id,
        'direction', NEW.direction,
        'purpose', NEW.purpose,
        'policy_profile_code', NEW.policy_profile_code
      )
    );
    RETURN NEW;
  END IF;

  actor_id := COALESCE(
    public.cryptex_current_user_id(),
    NEW.reviewed_by_user_id,
    NEW.created_by_user_id
  );
  old_status := OLD.workflow_status;
  new_status := NEW.workflow_status;

  IF NEW.workflow_status IS DISTINCT FROM OLD.workflow_status THEN
    event_name := 'STATUS_CHANGED';
    changed_fields := array_append(changed_fields, 'workflow_status');
  ELSE
    event_name := 'CASE_UPDATED';
  END IF;

  IF NEW.blockchain_transfer_id IS DISTINCT FROM OLD.blockchain_transfer_id THEN
    changed_fields := array_append(changed_fields, 'blockchain_transfer_id');
  END IF;
  IF NEW.direction IS DISTINCT FROM OLD.direction THEN
    changed_fields := array_append(changed_fields, 'direction');
  END IF;
  IF NEW.purpose IS DISTINCT FROM OLD.purpose THEN
    changed_fields := array_append(changed_fields, 'purpose');
  END IF;
  IF NEW.originator_customer_id IS DISTINCT FROM OLD.originator_customer_id THEN
    changed_fields := array_append(changed_fields, 'originator_customer_reference');
  END IF;
  IF NEW.beneficiary_customer_id IS DISTINCT FROM OLD.beneficiary_customer_id THEN
    changed_fields := array_append(changed_fields, 'beneficiary_customer_reference');
  END IF;
  IF NEW.originator_wallet_type IS DISTINCT FROM OLD.originator_wallet_type THEN
    changed_fields := array_append(changed_fields, 'originator_wallet_type');
  END IF;
  IF NEW.beneficiary_wallet_type IS DISTINCT FROM OLD.beneficiary_wallet_type THEN
    changed_fields := array_append(changed_fields, 'beneficiary_wallet_type');
  END IF;
  IF NEW.originator_vasp_name IS DISTINCT FROM OLD.originator_vasp_name
     OR NEW.originator_vasp_country_code IS DISTINCT FROM OLD.originator_vasp_country_code THEN
    changed_fields := array_append(changed_fields, 'originator_vasp_reference');
  END IF;
  IF NEW.beneficiary_vasp_name IS DISTINCT FROM OLD.beneficiary_vasp_name
     OR NEW.beneficiary_vasp_country_code IS DISTINCT FROM OLD.beneficiary_vasp_country_code THEN
    changed_fields := array_append(changed_fields, 'beneficiary_vasp_reference');
  END IF;
  IF NEW.data_completeness_status IS DISTINCT FROM OLD.data_completeness_status THEN
    changed_fields := array_append(changed_fields, 'data_completeness_status');
  END IF;
  IF NEW.screening_status IS DISTINCT FROM OLD.screening_status THEN
    changed_fields := array_append(changed_fields, 'screening_status');
  END IF;
  IF NEW.ownership_verification_status IS DISTINCT FROM OLD.ownership_verification_status THEN
    changed_fields := array_append(changed_fields, 'ownership_verification_status');
  END IF;
  IF NEW.assigned_to_user_id IS DISTINCT FROM OLD.assigned_to_user_id THEN
    changed_fields := array_append(changed_fields, 'assigned_to_user_id');
  END IF;
  IF NEW.review_note IS DISTINCT FROM OLD.review_note THEN
    changed_fields := array_append(changed_fields, 'review_note');
  END IF;
  IF NEW.originator_address_id IS DISTINCT FROM OLD.originator_address_id
     OR NEW.beneficiary_address_id IS DISTINCT FROM OLD.beneficiary_address_id THEN
    changed_fields := array_append(changed_fields, 'wallet_address_references');
  END IF;

  IF cardinality(changed_fields) > 0 THEN
    INSERT INTO public.travel_rule_events (
      travel_rule_transfer_id, actor_user_id, event_type,
      previous_status, new_status, event_note, metadata
    ) VALUES (
      NEW.travel_rule_transfer_id, actor_id, event_name,
      old_status, new_status, 'Travel Rule case updated.',
      jsonb_build_object('changed_fields', changed_fields)
    );
  END IF;

  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION public.cryptex_travel_rule_capture_case_event() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_cryptex_travel_rule_capture_case_insert
  ON public.travel_rule_transfers;
CREATE TRIGGER trg_cryptex_travel_rule_capture_case_insert
  AFTER INSERT ON public.travel_rule_transfers
  FOR EACH ROW
  EXECUTE FUNCTION public.cryptex_travel_rule_capture_case_event();

DROP TRIGGER IF EXISTS trg_cryptex_travel_rule_capture_case_update
  ON public.travel_rule_transfers;
CREATE TRIGGER trg_cryptex_travel_rule_capture_case_update
  AFTER UPDATE ON public.travel_rule_transfers
  FOR EACH ROW
  EXECUTE FUNCTION public.cryptex_travel_rule_capture_case_event();

-- Wallet verification attempts are append-only in this milestone. A later
-- review result should be represented by a new verification record so evidence
-- cannot be silently replaced by a browser-side UPDATE.
CREATE OR REPLACE FUNCTION public.cryptex_travel_rule_capture_wallet_proof_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
SET row_security = off
AS $function$
DECLARE
  actor_id uuid;
BEGIN
  IF NEW.travel_rule_transfer_id IS NULL THEN
    RETURN NEW;
  END IF;

  actor_id := COALESCE(public.cryptex_current_user_id(), NEW.created_by_user_id);

  INSERT INTO public.travel_rule_events (
    travel_rule_transfer_id, actor_user_id, event_type,
    event_note, metadata
  ) VALUES (
    NEW.travel_rule_transfer_id,
    actor_id,
    'WALLET_PROOF_CREATED',
    'Wallet ownership verification attempt recorded.',
    jsonb_build_object(
      'verification_id', NEW.verification_id,
      'address_id', NEW.address_id,
      'customer_id', NEW.customer_id,
      'verification_method', NEW.verification_method,
      'verification_status', NEW.verification_status
    )
  );

  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION public.cryptex_travel_rule_capture_wallet_proof_event() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_cryptex_travel_rule_capture_wallet_proof_insert
  ON public.wallet_ownership_verifications;
CREATE TRIGGER trg_cryptex_travel_rule_capture_wallet_proof_insert
  AFTER INSERT ON public.wallet_ownership_verifications
  FOR EACH ROW
  EXECUTE FUNCTION public.cryptex_travel_rule_capture_wallet_proof_event();

DROP TRIGGER IF EXISTS trg_cryptex_travel_rule_capture_wallet_proof_update
  ON public.wallet_ownership_verifications;

-- Keep verification attempts append-only for authenticated clients.
DROP POLICY IF EXISTS cryptex_update_wallet_ownership_verifications
  ON public.wallet_ownership_verifications;
REVOKE UPDATE, DELETE ON TABLE public.wallet_ownership_verifications FROM authenticated;

-- Only the SECURITY DEFINER triggers may append event records.
DROP POLICY IF EXISTS cryptex_insert_travel_rule_events
  ON public.travel_rule_events;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.travel_rule_events FROM authenticated;
GRANT SELECT ON TABLE public.travel_rule_events TO authenticated;

-- Ensure clients cannot change the message envelope after it has been recorded.
REVOKE UPDATE, DELETE ON TABLE public.travel_rule_messages FROM authenticated;

COMMENT ON FUNCTION public.cryptex_travel_rule_validate_case_update() IS
  'Validates allowed Travel Rule case transitions, immutable snapshot fields and reviewer identity.';
COMMENT ON FUNCTION public.cryptex_travel_rule_capture_case_event() IS
  'Writes database-generated Travel Rule case history after inserts and meaningful updates.';
COMMENT ON FUNCTION public.cryptex_travel_rule_capture_wallet_proof_event() IS
  'Writes a minimal event when an append-only wallet ownership verification attempt is recorded.';

-- Verification: expected triggers should be present.
SELECT
  event_object_table AS table_name,
  trigger_name,
  action_timing,
  event_manipulation
FROM information_schema.triggers
WHERE trigger_schema = 'public'
  AND trigger_name LIKE 'trg_cryptex_travel_rule_%'
ORDER BY event_object_table, trigger_name, event_manipulation;
