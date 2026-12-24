-- ============================================================================
-- CRYPTEX 2.0 Travel Rule Foundation — read-only smoke test
-- Run after all three 20261225000100–00300 Travel Rule migrations.
-- This script does not insert, update or delete application data.
-- ============================================================================

DO $test$
DECLARE
  required_table text;
  required_tables text[] := ARRAY[
    'travel_rule_policy_profiles',
    'travel_rule_transfers',
    'wallet_ownership_verifications',
    'travel_rule_messages',
    'travel_rule_events'
  ];
BEGIN
  FOREACH required_table IN ARRAY required_tables LOOP
    IF to_regclass(format('public.%I', required_table)) IS NULL THEN
      RAISE EXCEPTION 'Missing required table: public.%', required_table;
    END IF;
  END LOOP;

  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'blockchain_addresses'
      AND column_name = 'wallet_type'
  ) THEN
    RAISE EXCEPTION 'Missing blockchain_addresses.wallet_type';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.travel_rule_policy_profiles
    WHERE profile_code = 'TH_SEC_VASP_TRAVEL_RULE_2027'
      AND rule_scope = 'CEX'
      AND profile_status = 'CONFIG_REQUIRED'
      AND threshold_thb IS NULL
      AND is_enforced = false
  ) THEN
    RAISE EXCEPTION 'CEX reference profile is missing or incorrectly configured';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.travel_rule_policy_profiles
    WHERE profile_code = 'TH_SEC_ICO_PORTAL_DRAFT_2026_12'
      AND rule_scope = 'ICO_PORTAL'
      AND profile_status = 'DRAFT'
      AND threshold_thb = 30000
      AND is_enforced = false
  ) THEN
    RAISE EXCEPTION 'ICO Portal draft profile is missing or incorrectly configured';
  END IF;

  FOREACH required_table IN ARRAY required_tables LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname = required_table
        AND c.relrowsecurity = true
    ) THEN
      RAISE EXCEPTION 'RLS is not enabled on public.%', required_table;
    END IF;
  END LOOP;

  IF has_table_privilege('authenticated', 'public.travel_rule_events', 'INSERT')
     OR has_table_privilege('authenticated', 'public.travel_rule_events', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.travel_rule_events', 'DELETE')
     OR has_table_privilege('authenticated', 'public.travel_rule_messages', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.travel_rule_messages', 'DELETE')
     OR has_table_privilege('authenticated', 'public.wallet_ownership_verifications', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.wallet_ownership_verifications', 'DELETE') THEN
    RAISE EXCEPTION 'Authenticated role must not insert/update/delete Travel Rule events or update/delete message and wallet-proof records';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.triggers
    WHERE trigger_schema = 'public'
      AND event_object_table = 'travel_rule_transfers'
      AND trigger_name = 'trg_cryptex_travel_rule_z_approval_gate'
  ) THEN
    RAISE EXCEPTION 'Travel Rule approval gate trigger is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.triggers
    WHERE trigger_schema = 'public'
      AND event_object_table = 'travel_rule_transfers'
      AND trigger_name = 'trg_cryptex_travel_rule_capture_case_insert'
  ) THEN
    RAISE EXCEPTION 'Automatic Travel Rule case event trigger is missing';
  END IF;

  RAISE NOTICE 'CRYPTEX Travel Rule foundation smoke test passed.';
END
$test$;

-- Show the installed tables and their RLS state for manual review.
SELECT
  c.relname AS table_name,
  c.relrowsecurity AS rls_enabled,
  c.relforcerowsecurity AS rls_forced
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN (
    'travel_rule_policy_profiles',
    'travel_rule_transfers',
    'wallet_ownership_verifications',
    'travel_rule_messages',
    'travel_rule_events'
  )
ORDER BY c.relname;
