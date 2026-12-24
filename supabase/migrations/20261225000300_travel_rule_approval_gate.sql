-- ============================================================================
-- CRYPTEX 2.0: server-side approval gate
-- Migration: 20261225000300_travel_rule_approval_gate.sql
--
-- Mirrors the prototype's approval checks in PostgreSQL so the gate cannot
-- be bypassed by calling Supabase directly instead of using the React page.
-- ============================================================================

DO $preflight$
BEGIN
  IF to_regclass('public.travel_rule_transfers') IS NULL THEN
    RAISE EXCEPTION 'Travel Rule foundation table is missing.';
  END IF;
END
$preflight$;

CREATE OR REPLACE FUNCTION public.cryptex_travel_rule_require_assessment_before_approval()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
SET row_security = off
AS $function$
BEGIN
  IF NEW.workflow_status = 'APPROVED'
     AND OLD.workflow_status IS DISTINCT FROM 'APPROVED' THEN

    IF NEW.data_completeness_status <> 'COMPLETE' THEN
      RAISE EXCEPTION 'Approval blocked: transfer data must be marked COMPLETE.';
    END IF;

    IF NEW.screening_status <> 'CLEAR' THEN
      RAISE EXCEPTION 'Approval blocked: screening must be CLEAR. A not-run or potential-match result cannot be approved.';
    END IF;

    IF (NEW.originator_address_id IS NOT NULL AND NEW.originator_wallet_type = 'UNKNOWN')
       OR (NEW.beneficiary_address_id IS NOT NULL AND NEW.beneficiary_wallet_type = 'UNKNOWN') THEN
      RAISE EXCEPTION 'Approval blocked: classify every linked wallet as HOSTED, SELF_HOSTED or NOT_APPLICABLE.';
    END IF;

    IF (
      NEW.originator_wallet_type = 'SELF_HOSTED'
      OR NEW.beneficiary_wallet_type = 'SELF_HOSTED'
    ) AND NEW.ownership_verification_status <> 'VERIFIED' THEN
      RAISE EXCEPTION 'Approval blocked: a self-hosted wallet must have a VERIFIED ownership check in this prototype.';
    END IF;

    IF NEW.ownership_verification_status IN ('PENDING', 'FAILED', 'MANUAL_REVIEW') THEN
      RAISE EXCEPTION 'Approval blocked: wallet ownership verification is unresolved.';
    END IF;
  END IF;

  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION public.cryptex_travel_rule_require_assessment_before_approval() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_cryptex_travel_rule_z_approval_gate
  ON public.travel_rule_transfers;
CREATE TRIGGER trg_cryptex_travel_rule_z_approval_gate
  BEFORE UPDATE OF workflow_status ON public.travel_rule_transfers
  FOR EACH ROW
  EXECUTE FUNCTION public.cryptex_travel_rule_require_assessment_before_approval();

COMMENT ON FUNCTION public.cryptex_travel_rule_require_assessment_before_approval() IS
  'Server-side prototype approval gate: requires complete data, clear screening, classified linked wallets and verified self-hosted wallet control.';

-- Verify the new approval gate is installed.
SELECT
  trigger_name,
  event_manipulation,
  action_timing
FROM information_schema.triggers
WHERE trigger_schema = 'public'
  AND event_object_table = 'travel_rule_transfers'
  AND trigger_name = 'trg_cryptex_travel_rule_z_approval_gate';
