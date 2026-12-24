-- ============================================================================
-- CRYPTEX 2.0 Travel Rule workflow integration test
-- Runs only against the ephemeral PostgreSQL database created by GitHub CI.
-- All records are synthetic and rolled back at the end.
-- ============================================================================

BEGIN;

INSERT INTO public.users (
  user_id, auth_user_id, email, full_name, role, account_status
) VALUES
  (
    '10000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001',
    'admin@example.test', 'CI Admin', 'ADMIN', 'ACTIVE'
  ),
  (
    '10000000-0000-4000-8000-000000000002',
    '20000000-0000-4000-8000-000000000002',
    'customer@example.test', 'CI Customer', 'CUSTOMER', 'ACTIVE'
  );

INSERT INTO public.transactions (transaction_id)
VALUES ('30000000-0000-4000-8000-000000000001');

-- Act as an authenticated ADMIN using the same JWT claim pattern as Supabase.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000001', true);

INSERT INTO public.travel_rule_transfers (
  transaction_id,
  direction,
  amount_thb_snapshot,
  policy_profile_code,
  created_by_user_id
) VALUES (
  '30000000-0000-4000-8000-000000000001',
  'OUTBOUND',
  75000,
  'TH_SEC_VASP_TRAVEL_RULE_2027',
  '10000000-0000-4000-8000-000000000001'
);

DO $created_event$
DECLARE
  event_count integer;
BEGIN
  SELECT count(*) INTO event_count
  FROM public.travel_rule_events
  WHERE travel_rule_transfer_id = (
    SELECT travel_rule_transfer_id
    FROM public.travel_rule_transfers
    WHERE transaction_id = '30000000-0000-4000-8000-000000000001'
  )
  AND event_type = 'CASE_CREATED';

  IF event_count <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one automatic CASE_CREATED event, found %', event_count;
  END IF;
END
$created_event$;

-- DRAFT -> APPROVED is not an allowed transition.
DO $invalid_transition$
DECLARE
  rejected boolean := false;
BEGIN
  BEGIN
    UPDATE public.travel_rule_transfers
    SET workflow_status = 'APPROVED'
    WHERE transaction_id = '30000000-0000-4000-8000-000000000001';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'Invalid Travel Rule workflow transition:%' THEN
      rejected := true;
    ELSE
      RAISE;
    END IF;
  END;

  IF NOT rejected THEN
    RAISE EXCEPTION 'Expected the invalid DRAFT -> APPROVED transition to be rejected';
  END IF;
END
$invalid_transition$;

UPDATE public.travel_rule_transfers
SET workflow_status = 'READY_FOR_REVIEW'
WHERE transaction_id = '30000000-0000-4000-8000-000000000001';

-- A review-ready case cannot be approved before the required checks pass.
DO $approval_gate$
DECLARE
  blocked boolean := false;
BEGIN
  BEGIN
    UPDATE public.travel_rule_transfers
    SET workflow_status = 'APPROVED'
    WHERE transaction_id = '30000000-0000-4000-8000-000000000001';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'Approval blocked:%' THEN
      blocked := true;
    ELSE
      RAISE;
    END IF;
  END;

  IF NOT blocked THEN
    RAISE EXCEPTION 'Expected the incomplete case to be blocked from approval';
  END IF;
END
$approval_gate$;

-- Complete the controlled prototype assessment. No provider screening is
-- performed by this test; CLEAR is a test fixture value only.
UPDATE public.travel_rule_transfers
SET data_completeness_status = 'COMPLETE',
    screening_status = 'CLEAR',
    ownership_verification_status = 'NOT_REQUIRED',
    review_note = 'CI fixture: synthetic data only'
WHERE transaction_id = '30000000-0000-4000-8000-000000000001';

UPDATE public.travel_rule_transfers
SET workflow_status = 'APPROVED'
WHERE transaction_id = '30000000-0000-4000-8000-000000000001';

DO $approved_case$
DECLARE
  case_row public.travel_rule_transfers%ROWTYPE;
  status_events integer;
BEGIN
  SELECT * INTO case_row
  FROM public.travel_rule_transfers
  WHERE transaction_id = '30000000-0000-4000-8000-000000000001';

  IF case_row.workflow_status <> 'APPROVED'
     OR case_row.decision <> 'READY'
     OR case_row.reviewed_by_user_id <> '10000000-0000-4000-8000-000000000001'
     OR case_row.reviewed_at IS NULL THEN
    RAISE EXCEPTION 'Approved case fields were not recorded as expected';
  END IF;

  SELECT count(*) INTO status_events
  FROM public.travel_rule_events
  WHERE travel_rule_transfer_id = case_row.travel_rule_transfer_id
    AND event_type = 'STATUS_CHANGED';

  IF status_events <> 2 THEN
    RAISE EXCEPTION 'Expected two status events (ready and approved), found %', status_events;
  END IF;
END
$approved_case$;

-- Switch identity to an ordinary CUSTOMER and verify RLS hides compliance data.
RESET ROLE;
SELECT set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);
SET LOCAL ROLE authenticated;

DO $customer_isolation$
DECLARE
  visible_cases integer;
BEGIN
  SELECT count(*) INTO visible_cases
  FROM public.travel_rule_transfers;

  IF visible_cases <> 0 THEN
    RAISE EXCEPTION 'Customer role unexpectedly read % Travel Rule cases', visible_cases;
  END IF;
END
$customer_isolation$;

ROLLBACK;
