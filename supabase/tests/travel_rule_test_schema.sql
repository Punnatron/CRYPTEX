-- Minimal PostgreSQL fixture for validating additive CRYPTEX Travel Rule migrations.
-- This is an isolated CI database, not a production schema or customer dataset.

DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END
$roles$;

CREATE SCHEMA auth;
GRANT USAGE ON SCHEMA auth TO authenticated;

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $function$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid;
$function$;

GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;

CREATE TABLE public.users (
  user_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_user_id uuid,
  email varchar(255) NOT NULL,
  full_name varchar(150) NOT NULL,
  role varchar(30) NOT NULL DEFAULT 'CUSTOMER',
  account_status varchar(20) NOT NULL DEFAULT 'ACTIVE'
);

CREATE TABLE public.customer_profiles (
  customer_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.users(user_id)
);

CREATE TABLE public.transactions (
  transaction_id uuid PRIMARY KEY DEFAULT gen_random_uuid()
);

CREATE TABLE public.blockchain_addresses (
  address_id uuid PRIMARY KEY DEFAULT gen_random_uuid()
);

CREATE TABLE public.blockchain_transfers (
  transfer_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id uuid NOT NULL UNIQUE REFERENCES public.transactions(transaction_id)
);

CREATE OR REPLACE FUNCTION public.cryptex_has_role(p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
SET row_security = off
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.users u
    WHERE u.auth_user_id = auth.uid()
      AND upper(u.account_status) = 'ACTIVE'
      AND upper(u.role) = ANY (p_roles)
  );
$function$;

CREATE OR REPLACE FUNCTION public.cryptex_current_user_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
SET row_security = off
AS $function$
  SELECT u.user_id
  FROM public.users u
  WHERE u.auth_user_id = auth.uid()
    AND upper(u.account_status) = 'ACTIVE'
  LIMIT 1;
$function$;
