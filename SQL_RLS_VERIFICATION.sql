-- ============================================================================
-- SUPABASE RLS VERIFICATION SQL SCRIPT
-- Run these queries in your Supabase SQL Editor to verify Row Level Security
-- ============================================================================

-- ============================================================================
-- QUERY 1: Check RLS Status on All Tables
-- ============================================================================
-- This shows which tables have RLS enabled (rls_enabled = true is good)
-- 🚨 Any table with rls_enabled = false is CRITICALLY VULNERABLE

SELECT
    schemaname,
    tablename,
    rowsecurity AS rls_enabled,
    CASE
        WHEN rowsecurity = true THEN '✅ Protected'
        WHEN rowsecurity = false THEN '❌ VULNERABLE - No RLS!'
    END AS status
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY rowsecurity ASC, tablename;

-- Expected: ALL tables should show rls_enabled = true


-- ============================================================================
-- QUERY 2: List All RLS Policies with Details
-- ============================================================================
-- Shows every policy configured on your tables

SELECT
    schemaname,
    tablename,
    policyname,
    permissive,  -- Should be 'PERMISSIVE' for most cases
    roles,       -- Which roles this policy applies to
    cmd AS operation,  -- SELECT, INSERT, UPDATE, DELETE, ALL
    qual::text AS using_expression,  -- The USING clause (who can access)
    with_check::text AS with_check_expression  -- The WITH CHECK clause (what can be modified)
FROM pg_policies
WHERE schemaname = 'public'
ORDER BY tablename, cmd, policyname;

-- Review each policy to ensure it uses auth.uid() or similar restrictions


-- ============================================================================
-- QUERY 3: Find Dangerous Wide-Open Policies
-- ============================================================================
-- Identifies policies that might allow unrestricted access
-- 🚨 Any results here need immediate review!

SELECT
    tablename,
    policyname,
    cmd AS operation,
    qual::text AS using_clause,
    '🚨 POTENTIAL ISSUE: This policy might be too permissive' AS warning
FROM pg_policies
WHERE schemaname = 'public'
  AND (
    qual::text ILIKE '%true%'  -- Policies using literal 'true'
    OR qual::text = ''          -- Empty USING clause
    OR qual IS NULL             -- NULL USING clause
  )
ORDER BY tablename;

-- Expected: Zero results (or only for truly public tables like 'posts')


-- ============================================================================
-- QUERY 4: Tables Missing Required Policies
-- ============================================================================
-- Finds tables that might be missing INSERT, UPDATE, or DELETE policies

WITH table_policies AS (
    SELECT
        tablename,
        bool_or(cmd = 'SELECT') AS has_select,
        bool_or(cmd = 'INSERT') AS has_insert,
        bool_or(cmd = 'UPDATE') AS has_update,
        bool_or(cmd = 'DELETE') AS has_delete,
        bool_or(cmd = 'ALL') AS has_all
    FROM pg_policies
    WHERE schemaname = 'public'
    GROUP BY tablename
)
SELECT
    t.tablename,
    t.rowsecurity AS rls_enabled,
    COALESCE(tp.has_select, false) OR COALESCE(tp.has_all, false) AS has_select_policy,
    COALESCE(tp.has_insert, false) OR COALESCE(tp.has_all, false) AS has_insert_policy,
    COALESCE(tp.has_update, false) OR COALESCE(tp.has_all, false) AS has_update_policy,
    COALESCE(tp.has_delete, false) OR COALESCE(tp.has_all, false) AS has_delete_policy,
    CASE
        WHEN t.rowsecurity = false THEN '❌ RLS DISABLED'
        WHEN NOT (COALESCE(tp.has_select, false) OR COALESCE(tp.has_all, false)) THEN '⚠️ Missing SELECT policy'
        ELSE '✅ Has policies'
    END AS status
FROM pg_tables t
LEFT JOIN table_policies tp ON t.tablename = tp.tablename
WHERE t.schemaname = 'public'
ORDER BY t.rowsecurity ASC, t.tablename;

-- Note: Missing policies deny access by default (safe), but might break your app


-- ============================================================================
-- QUERY 5: Test RLS as Anonymous User
-- ============================================================================
-- Simulates what an attacker with only the anon key can access
-- 🚨 If you see ANY rows from sensitive tables, RLS is broken!

-- Switch to anon role (simulates using the anon key)
SET ROLE anon;

-- Test SELECT on your tables (replace these with your actual table names)
-- Add/modify these queries based on tables you discovered in the frontend

SELECT 'Testing users table...' AS test;
SELECT COUNT(*) AS rows_accessible FROM users;
SELECT * FROM users LIMIT 5;

SELECT 'Testing profiles table...' AS test;
SELECT COUNT(*) AS rows_accessible FROM profiles;
SELECT * FROM profiles LIMIT 5;

SELECT 'Testing payments table...' AS test;
SELECT COUNT(*) AS rows_accessible FROM payments;
SELECT * FROM payments LIMIT 5;

SELECT 'Testing orders table...' AS test;
SELECT COUNT(*) AS rows_accessible FROM orders;
SELECT * FROM orders LIMIT 5;

-- Add more tables here based on your frontend queries:
-- SELECT COUNT(*) AS rows_accessible FROM your_table_name;
-- SELECT * FROM your_table_name LIMIT 5;

-- Switch back to your admin role
RESET ROLE;

-- EXPECTED RESULTS:
-- - COUNT should return 0 for all sensitive tables
-- - SELECT should return empty results []
-- - If you see data, your RLS policies are not restrictive enough!


-- ============================================================================
-- QUERY 6: Test Write Operations as Anonymous User
-- ============================================================================
-- Tests if anon user can insert/update/delete data
-- Run this carefully in a dev/staging environment first!

SET ROLE anon;

-- Try to insert (should fail)
BEGIN;
INSERT INTO users (email, full_name) VALUES ('hacker@test.com', 'Hacker');
-- If this succeeds, your INSERT policy is broken!
ROLLBACK;  -- Always rollback test data

-- Try to update (should fail)
BEGIN;
UPDATE users SET email = 'hacked@test.com' WHERE id = 1;
-- If this affects rows, your UPDATE policy is broken!
ROLLBACK;

-- Try to delete (should fail)
BEGIN;
DELETE FROM users WHERE id = 1;
-- If this affects rows, your DELETE policy is broken!
ROLLBACK;

RESET ROLE;


-- ============================================================================
-- QUERY 7: Check for Sensitive Columns Without Protection
-- ============================================================================
-- Lists all columns in your public schema tables
-- Review for sensitive data (emails, passwords, tokens, etc.)

SELECT
    table_name,
    column_name,
    data_type,
    CASE
        WHEN column_name ILIKE '%password%' THEN '🚨 SENSITIVE'
        WHEN column_name ILIKE '%secret%' THEN '🚨 SENSITIVE'
        WHEN column_name ILIKE '%token%' THEN '🚨 SENSITIVE'
        WHEN column_name ILIKE '%key%' THEN '🚨 SENSITIVE'
        WHEN column_name ILIKE '%email%' THEN '⚠️ PII'
        WHEN column_name ILIKE '%phone%' THEN '⚠️ PII'
        WHEN column_name ILIKE '%address%' THEN '⚠️ PII'
        WHEN column_name ILIKE '%ssn%' THEN '🚨 SENSITIVE PII'
        WHEN column_name ILIKE '%credit%' THEN '🚨 SENSITIVE'
        WHEN column_name ILIKE '%card%' THEN '🚨 SENSITIVE'
        ELSE ''
    END AS sensitivity
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY
    CASE
        WHEN column_name ILIKE '%password%' THEN 1
        WHEN column_name ILIKE '%secret%' THEN 1
        WHEN column_name ILIKE '%token%' THEN 1
        WHEN column_name ILIKE '%email%' THEN 2
        ELSE 3
    END,
    table_name,
    column_name;

-- Review tables with sensitive columns to ensure RLS is enabled


-- ============================================================================
-- QUERY 8: Storage Buckets Security Check
-- ============================================================================
-- Checks your storage bucket configurations

SELECT
    id,
    name,
    public AS is_public,
    CASE
        WHEN public = true THEN '⚠️ PUBLIC - Anyone can access files'
        WHEN public = false THEN '✅ PRIVATE - Requires authentication'
    END AS status
FROM storage.buckets
ORDER BY public DESC, name;

-- Review: Should private files (user uploads, documents) be in public buckets?


-- ============================================================================
-- QUERY 9: Check for Exposed Auth Schema Access
-- ============================================================================
-- Verifies that the auth schema is not accessible to anon users

SET ROLE anon;

BEGIN;
-- This should FAIL - anon users should never access auth.users
SELECT COUNT(*) FROM auth.users;
ROLLBACK;

RESET ROLE;

-- Expected: ERROR: permission denied for table users
-- If you can SELECT from auth.users as anon, you have a CRITICAL vulnerability!


-- ============================================================================
-- QUERY 10: List All Database Functions (RPC Endpoints)
-- ============================================================================
-- Shows all custom functions that might be called via supabase.rpc()

SELECT
    n.nspname AS schema,
    p.proname AS function_name,
    pg_get_function_arguments(p.oid) AS arguments,
    pg_get_function_result(p.oid) AS return_type,
    CASE
        WHEN p.prosecdef THEN 'SECURITY DEFINER (runs as owner) 🚨'
        ELSE 'SECURITY INVOKER (runs as caller) ✅'
    END AS security_type
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND p.prokind = 'f'  -- Functions only, not procedures
ORDER BY n.nspname, p.proname;

-- Review:
-- - SECURITY DEFINER functions bypass RLS - ensure they have proper checks
-- - Functions should validate auth.uid() if they modify data


-- ============================================================================
-- TEMPLATE: Create Secure RLS Policies
-- ============================================================================
-- Use these templates to create secure policies for your tables

/*
-- Example: Users can only read their own profile
CREATE POLICY "Users select own profile"
ON profiles FOR SELECT
TO authenticated
USING (auth.uid() = user_id);

-- Example: Users can only update their own profile
CREATE POLICY "Users update own profile"
ON profiles FOR UPDATE
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

-- Example: Users can only insert their own data
CREATE POLICY "Users insert own data"
ON profiles FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = user_id);

-- Example: Users can delete their own data
CREATE POLICY "Users delete own data"
ON profiles FOR DELETE
TO authenticated
USING (auth.uid() = user_id);

-- Example: Public read-only access to a specific table
CREATE POLICY "Public read posts"
ON posts FOR SELECT
TO anon, authenticated
USING (published = true);  -- Only published posts are visible

-- Example: Admins have full access
CREATE POLICY "Admins full access"
ON sensitive_table FOR ALL
TO authenticated
USING (
    auth.jwt() ->> 'role' = 'admin'
);
*/


-- ============================================================================
-- TEMPLATE: Enable RLS on a Table
-- ============================================================================

/*
-- Enable RLS on a table that currently has it disabled
ALTER TABLE table_name ENABLE ROW LEVEL SECURITY;

-- Then create policies (see templates above)
*/


-- ============================================================================
-- EMERGENCY: Disable Public Access Immediately
-- ============================================================================
-- If you discover a vulnerability, run this to immediately restrict access
-- WARNING: This will break your app until you create proper policies!

/*
-- Step 1: Enable RLS on vulnerable table
ALTER TABLE vulnerable_table ENABLE ROW LEVEL SECURITY;

-- Step 2: Drop dangerous policy (if exists)
DROP POLICY IF EXISTS "dangerous_policy_name" ON vulnerable_table;

-- Step 3: Create restrictive policy
CREATE POLICY "Emergency: Deny all access"
ON vulnerable_table
FOR ALL
TO anon, authenticated
USING (false);  -- Denies all access temporarily

-- Step 4: Create proper policies (see templates above)
-- Step 5: Drop the emergency policy once proper policies are in place
*/


-- ============================================================================
-- END OF VERIFICATION SCRIPT
-- ============================================================================

-- NEXT STEPS:
-- 1. Run each query in order
-- 2. Document any issues found
-- 3. Fix vulnerabilities using the templates provided
-- 4. Re-run the tests to verify fixes
-- 5. Test your application to ensure it still works
