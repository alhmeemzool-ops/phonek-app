-- Run against the complete staging schema after migrations.
-- This is intentionally not run against the partial OTP/scalability fixtures.

DO $$
DECLARE
  v_tables text;
BEGIN
  SELECT string_agg(format('%I.%I', n.nspname, c.relname), ', ' ORDER BY c.relname)
  INTO v_tables
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND NOT c.relrowsecurity;

  IF v_tables IS NOT NULL THEN
    RAISE EXCEPTION 'RLS is disabled on exposed public tables: %', v_tables;
  END IF;
END;
$$;

-- Diagnostic 1: SECURITY DEFINER functions in public callable by anon.
SELECT
  'PUBLIC_SECURITY_DEFINER_EXECUTABLE_BY_ANON' AS finding,
  p.oid::regprocedure::text AS object_name,
  pg_catalog.pg_get_userbyid(p.proowner) AS owner,
  p.proconfig AS function_settings
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND has_function_privilege('anon', p.oid, 'EXECUTE')
ORDER BY object_name;

-- Diagnostic 2: SECURITY DEFINER functions without an explicit safe search_path.
SELECT
  'SECURITY_DEFINER_WITHOUT_EXPLICIT_SEARCH_PATH' AS finding,
  p.oid::regprocedure::text AS object_name,
  p.proconfig AS function_settings
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND NOT EXISTS (
    SELECT 1
    FROM unnest(coalesce(p.proconfig, ARRAY[]::text[])) AS config(setting)
    WHERE config.setting LIKE 'search_path=%'
  )
ORDER BY object_name;

-- Diagnostic 3: exposed views without security_invoker.
SELECT
  'EXPOSED_VIEW_WITHOUT_SECURITY_INVOKER' AS finding,
  format('%I.%I', n.nspname, c.relname) AS object_name,
  c.reloptions AS view_options
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind = 'v'
  AND (has_table_privilege('anon', c.oid, 'SELECT')
       OR has_table_privilege('authenticated', c.oid, 'SELECT'))
  AND NOT EXISTS (
    SELECT 1
    FROM unnest(coalesce(c.reloptions, ARRAY[]::text[])) AS view_option(option)
    WHERE view_option.option = 'security_invoker=true'
  )
ORDER BY object_name;

-- Diagnostic 4: public tables with RLS enabled but no policies.
-- Empty policy sets deny access by default; review these as intentional service-only tables.
SELECT
  'RLS_ENABLED_WITHOUT_POLICIES' AS finding,
  format('%I.%I', n.nspname, c.relname) AS object_name
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p')
  AND c.relrowsecurity
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy pol
    WHERE pol.polrelid = c.oid
  )
ORDER BY object_name;
