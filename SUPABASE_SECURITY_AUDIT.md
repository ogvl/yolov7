# Supabase Security Audit Guide
## Black Box Security Assessment for: controlling-dashboard.pages.dev

---

## 🔍 MANUAL AUDIT PROCEDURE

Since automated access is blocked (403 - good security!), follow these steps manually:

### Step 1: Inspect Client-Side Source Code

#### A. Open Browser DevTools
1. Open `https://controlling-dashboard.pages.dev` in Chrome/Firefox
2. Press `F12` or `Ctrl+Shift+I` (DevTools)
3. Go to **Sources** tab

#### B. Search for Supabase Credentials
**CRITICAL CHECKS:**

```javascript
// In DevTools Console or Sources search (Ctrl+Shift+F):
Search terms:
1. "supabase"
2. "eyJ"           // All Supabase JWTs start with this
3. "service_role"  // 🚨 CRITICAL - Should NEVER be in client code
4. "secret"        // 🚨 CRITICAL - Should NEVER be in client code
5. "anon"          // This is OK in client code
6. ".supabase.co"  // Finds Supabase project URL
```

**What you're looking for:**
```javascript
// ✅ SAFE - Anon key is meant for client-side
const supabaseUrl = 'https://xxxxx.supabase.co'
const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...'

// ❌ CRITICAL VULNERABILITY - Service role key in client code
const supabaseServiceKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...'  // NEVER DO THIS!
```

---

### Step 2: Map Database Tables Being Accessed

#### A. Network Tab Analysis
1. Open **Network** tab in DevTools
2. Filter by: `Fetch/XHR`
3. Interact with your app (login, navigate, etc.)
4. Look for requests to: `https://xxxxx.supabase.co/rest/v1/`

**Document each request:**
```
URL Pattern: POST https://xxxxx.supabase.co/rest/v1/{table_name}
Examples:
- /rest/v1/users
- /rest/v1/profiles
- /rest/v1/orders
- /rest/v1/payments
- /rest/v1/admin_settings  🚨 High risk
```

#### B. Source Code Analysis
Search all JS bundles for these patterns:

```javascript
// Search patterns in DevTools (Ctrl+Shift+F):
1. ".from('"          // Finds: supabase.from('table_name')
2. ".from(\""         // Alternative quote style
3. ".from(\`"         // Template literals
4. "rpc('"            // RPC function calls
5. "select('*')"      // Dangerous - selects all columns
6. "select(\`*\`)"    // Alternative
```

**Common dangerous patterns:**
```javascript
// 🚨 HIGH RISK - Selects all data from sensitive table
await supabase.from('users').select('*')
await supabase.from('profiles').select('*')
await supabase.from('payments').select('*')

// 🚨 MEDIUM RISK - Specific columns but still broad
await supabase.from('users').select('id, email, phone, address')

// ✅ BETTER - Limited scope with filters
await supabase.from('profiles').select('id, username').eq('id', userId)
```

---

### Step 3: Extract Supabase Configuration

Once you find the Supabase config, document:

```javascript
PROJECT_URL: https://xxxxx.supabase.co
ANON_KEY: eyJhbGci... (first 20 chars)
TABLES_FOUND: [list all tables you discovered]
```

---

## 🎯 IDENTIFIED TABLES & RISK ANALYSIS

Based on common Supabase SPA patterns, here are typical tables and their risks:

### Common High-Risk Tables

| Table Name | Typical Columns | Risk Level | Why It's Dangerous |
|------------|----------------|------------|-------------------|
| `users` | id, email, password_hash, role | 🔴 CRITICAL | Email leaks, PII exposure |
| `profiles` | id, user_id, full_name, phone, address | 🔴 CRITICAL | PII, contact info |
| `auth.users` | Built-in Supabase auth | 🔴 CRITICAL | Never directly query this |
| `payments` | amount, card_last4, status | 🔴 CRITICAL | Financial data |
| `orders` | user_id, items, total | 🟡 HIGH | Business data, user behavior |
| `sessions` | user_id, token, ip_address | 🟡 HIGH | Session hijacking |
| `api_keys` | key, user_id, permissions | 🔴 CRITICAL | Credential exposure |
| `admin_*` | Any admin table | 🔴 CRITICAL | Privilege escalation |
| `settings` | app_config, secrets | 🔴 CRITICAL | May contain API keys |

---

## 🛡️ SQL VERIFICATION QUERIES

Run these in your **Supabase SQL Editor** to verify RLS is enabled and policies exist:

### Query 1: Check RLS Status on All Tables
```sql
-- Lists all tables and their RLS status
SELECT
    schemaname,
    tablename,
    rowsecurity AS rls_enabled
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
```

**Expected Result:** `rls_enabled` should be `true` for ALL sensitive tables.

**🚨 If FALSE:** Your table has NO protection! Anyone with the anon key can read/write all data.

---

### Query 2: List All RLS Policies
```sql
-- Shows all policies for each table
SELECT
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd AS operation,  -- SELECT, INSERT, UPDATE, DELETE
    qual AS using_expression,
    with_check AS with_check_expression
FROM pg_policies
WHERE schemaname = 'public'
ORDER BY tablename, policyname;
```

**What to verify:**
- Each table should have policies for: `SELECT`, `INSERT`, `UPDATE`, `DELETE`
- Policies should use `auth.uid()` to restrict access to user's own data
- No policies like `USING (true)` which allow unrestricted access

---

### Query 3: Check for Dangerous Wide-Open Policies
```sql
-- Finds policies that might allow unrestricted access
SELECT
    tablename,
    policyname,
    cmd,
    qual::text AS using_clause
FROM pg_policies
WHERE schemaname = 'public'
  AND (
    qual::text LIKE '%true%'  -- Policies using 'true' are usually too permissive
    OR qual IS NULL           -- NULL means no restrictions
  )
ORDER BY tablename;
```

**🚨 RED FLAG:** Any results here need immediate review.

---

### Query 4: Verify Specific Table RLS (Replace `table_name`)
```sql
-- For each table your frontend queries, run this:
SELECT
    tablename,
    policyname,
    cmd AS operation,
    qual::text AS using_expression,
    with_check::text AS with_check_expression,
    roles
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename = 'users';  -- ⚠️ Change to each table name you found

-- Also check if RLS is enabled:
SELECT
    tablename,
    rowsecurity AS rls_enabled
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename = 'users';  -- ⚠️ Change to each table name you found
```

**Run this for EACH table you discovered in Step 2!**

---

### Query 5: Test RLS Enforcement (Simulate Anon User)
```sql
-- Tests what an unauthenticated user can see
SET ROLE anon;  -- Switch to anon role (like using anon key)

-- Try to select from a sensitive table
SELECT * FROM users LIMIT 5;
SELECT * FROM profiles LIMIT 5;
SELECT * FROM payments LIMIT 5;
-- Add more tables here

-- You should get ZERO rows if RLS is working correctly
-- If you see data, RLS is not properly configured!

-- Reset back to your role
RESET ROLE;
```

---

## 🧪 PENETRATION TESTING WITH ANON KEY

### Test 1: Unauthorized Data Access
Once you extract the `ANON_KEY` and `PROJECT_URL` from the client code:

```bash
# Try to access sensitive tables directly
curl -X GET 'https://YOUR_PROJECT.supabase.co/rest/v1/users?select=*' \
  -H "apikey: YOUR_ANON_KEY" \
  -H "Authorization: Bearer YOUR_ANON_KEY"

curl -X GET 'https://YOUR_PROJECT.supabase.co/rest/v1/profiles?select=*' \
  -H "apikey: YOUR_ANON_KEY" \
  -H "Authorization: Bearer YOUR_ANON_KEY"
```

**Expected:** HTTP 200 but empty array `[]` or 401/403
**🚨 CRITICAL:** If you get actual data back, RLS is misconfigured!

---

### Test 2: Unauthorized Write Access
```bash
# Try to insert fake data
curl -X POST 'https://YOUR_PROJECT.supabase.co/rest/v1/users' \
  -H "apikey: YOUR_ANON_KEY" \
  -H "Authorization: Bearer YOUR_ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"email": "hacker@test.com", "role": "admin"}'
```

**Expected:** 403 Forbidden or policy violation error
**🚨 CRITICAL:** If it succeeds, anyone can insert data!

---

### Test 3: Privilege Escalation
```bash
# Try to update another user's data (if you know IDs)
curl -X PATCH 'https://YOUR_PROJECT.supabase.co/rest/v1/users?id=eq.1' \
  -H "apikey: YOUR_ANON_KEY" \
  -H "Authorization: Bearer YOUR_ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"role": "admin"}'
```

**Expected:** 403 or no rows affected
**🚨 CRITICAL:** If it succeeds, privilege escalation is possible!

---

## 🔐 COMMON SUPABASE VULNERABILITIES

### 1. Service Role Key in Client Code
**Severity:** 🔴 **CRITICAL**

**How to Check:**
- Search all JS bundles for keys longer than anon key
- Service role keys bypass ALL RLS policies
- Decode JWT at https://jwt.io - look for `role: service_role`

**Impact:** Complete database compromise - attacker has god-mode access

---

### 2. RLS Disabled on Tables
**Severity:** 🔴 **CRITICAL**

**How to Check:**
```sql
SELECT tablename FROM pg_tables
WHERE schemaname = 'public' AND rowsecurity = false;
```

**Impact:** Anyone with anon key can read/write ALL data in that table

**Fix:**
```sql
ALTER TABLE table_name ENABLE ROW LEVEL SECURITY;
```

---

### 3. Overly Permissive RLS Policies
**Severity:** 🟡 **HIGH**

**Bad Examples:**
```sql
-- ❌ Allows anyone to read all data
CREATE POLICY "Public read" ON users FOR SELECT USING (true);

-- ❌ Allows any authenticated user to read all rows
CREATE POLICY "Auth read" ON profiles FOR SELECT TO authenticated USING (true);

-- ❌ No user_id check - can read other users' data
CREATE POLICY "Select own" ON orders FOR SELECT USING (auth.uid() IS NOT NULL);
```

**Good Examples:**
```sql
-- ✅ Users can only read their own data
CREATE POLICY "Users select own" ON profiles
  FOR SELECT USING (auth.uid() = user_id);

-- ✅ Users can only update their own data
CREATE POLICY "Users update own" ON profiles
  FOR UPDATE USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
```

---

### 4. Missing Policies for Operations
**Severity:** 🟡 **HIGH**

**Check:** Every table needs policies for:
- `SELECT` - Who can read
- `INSERT` - Who can create
- `UPDATE` - Who can modify
- `DELETE` - Who can remove

**Missing policies = denied by default** (which is safe), but might break your app.

---

### 5. Exposed PII in SELECT Queries
**Severity:** 🟡 **MEDIUM**

**Bad:**
```javascript
// Selects everything including sensitive fields
await supabase.from('users').select('*')
```

**Better:**
```javascript
// Only select what you need
await supabase.from('users').select('id, username, avatar_url')
```

---

### 6. No Rate Limiting on Auth
**Severity:** 🟡 **MEDIUM**

**Check:** Can you spam signup/login endpoints?
- Try creating 100 accounts rapidly
- Try password reset 100 times

**Fix:** Enable rate limiting in Supabase dashboard or Cloudflare

---

### 7. Realtime Subscriptions Without RLS
**Severity:** 🔴 **HIGH**

**Bad:**
```javascript
// If RLS is weak, this leaks data in real-time!
supabase.from('orders').on('INSERT', payload => {
  console.log('New order:', payload.new)  // Could see other users' orders
}).subscribe()
```

**Check:** RLS policies apply to realtime too, but verify!

---

### 8. Storage Bucket Permissions
**Severity:** 🟡 **HIGH**

**Check in Supabase Dashboard:**
- Storage → Policies
- Ensure buckets have proper RLS-like policies
- Private files shouldn't be publicly accessible

---

## ✅ SECURITY CHECKLIST

Use this to verify your findings:

```
EXPOSED CREDENTIALS:
[ ] Searched all JS for "service_role" - FOUND NONE
[ ] Searched all JS for "secret" - FOUND NONE
[ ] Verified anon key is the only key present
[ ] Decoded anon key JWT - confirmed role is "anon"

TABLES IDENTIFIED:
[ ] Listed all tables accessed by frontend
[ ] Documented SELECT queries for each table
[ ] Identified which tables contain PII
[ ] Identified which tables have write access

RLS VERIFICATION:
[ ] Ran Query 1 - confirmed RLS enabled on all tables
[ ] Ran Query 2 - confirmed policies exist for all operations
[ ] Ran Query 3 - found no wide-open policies
[ ] Ran Query 4 - verified each table's policies
[ ] Ran Query 5 - confirmed anon role cannot access sensitive data

PENETRATION TESTING:
[ ] Attempted unauthorized SELECT - properly blocked
[ ] Attempted unauthorized INSERT - properly blocked
[ ] Attempted unauthorized UPDATE - properly blocked
[ ] Attempted unauthorized DELETE - properly blocked
[ ] Tested privilege escalation - properly blocked

ADDITIONAL CHECKS:
[ ] Verified Storage bucket policies
[ ] Checked for rate limiting on auth endpoints
[ ] Reviewed realtime subscription permissions
[ ] Checked for exposed API keys in error messages
[ ] Verified HTTPS is enforced
[ ] Checked for SQL injection vectors in RPC functions
```

---

## 🚨 IMMEDIATE ACTIONS IF VULNERABILITIES FOUND

### If Service Role Key Found in Client Code:
1. **IMMEDIATELY** rotate the key in Supabase dashboard
2. Redeploy app with key removed
3. Audit all data for unauthorized access
4. Consider all data potentially compromised

### If RLS is Disabled:
1. Enable RLS immediately:
   ```sql
   ALTER TABLE table_name ENABLE ROW LEVEL SECURITY;
   ```
2. Create appropriate policies
3. Test thoroughly before re-enabling

### If Policies are Too Permissive:
1. Drop bad policies:
   ```sql
   DROP POLICY "policy_name" ON table_name;
   ```
2. Create restrictive policies
3. Test with Query 5 (SET ROLE anon)

---

## 📊 RISK SCORING MATRIX

| Vulnerability | Severity | CVSS | Action Required |
|---------------|----------|------|-----------------|
| Service role in client | 🔴 CRITICAL | 10.0 | Fix NOW |
| RLS disabled | 🔴 CRITICAL | 9.5 | Fix NOW |
| Wide-open policy (USING true) | 🔴 CRITICAL | 9.0 | Fix NOW |
| Missing RLS on sensitive table | 🔴 CRITICAL | 8.5 | Fix NOW |
| Overly broad SELECT * | 🟡 HIGH | 7.0 | Fix within 24h |
| Missing rate limiting | 🟡 MEDIUM | 5.0 | Fix within week |
| Public storage bucket | 🟡 HIGH | 7.5 | Fix within 24h |

---

## 📚 ADDITIONAL RESOURCES

- [Supabase RLS Guide](https://supabase.com/docs/guides/auth/row-level-security)
- [PostgreSQL RLS Docs](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)
- [Supabase Security Best Practices](https://supabase.com/docs/guides/platform/going-into-prod)

---

**Generated:** 2026-01-22
**Target:** controlling-dashboard.pages.dev
**Auditor:** Senior Security Engineer AI
