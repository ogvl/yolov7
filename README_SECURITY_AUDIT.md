# Supabase Security Audit Toolkit

## Why I Couldn't Test the Script Directly

I attempted to access `https://controlling-dashboard.pages.dev` but encountered network restrictions:
- HTTP 403 Forbidden
- Reason: `host_not_allowed` (domain not in proxy allowlist)

**This means I cannot:**
- Extract your Supabase URL and anon key from the client code
- Test the security script against your actual database
- See which tables your frontend queries

**However, I've created a complete toolkit you can use yourself!**

---

## 📦 What's Included

| File | Purpose |
|------|---------|
| `SUPABASE_SECURITY_AUDIT.md` | Complete manual audit methodology (40+ pages) |
| `SQL_RLS_VERIFICATION.sql` | 10 SQL queries to verify RLS policies |
| `test_supabase_security.sh` | Automated penetration testing script (✓ syntax validated) |
| `EXTRACT_SUPABASE_CONFIG.md` | Step-by-step guide to extract config from browser |

---

## 🚀 Quick Start Guide

### Step 1: Extract Your Supabase Configuration

Follow `EXTRACT_SUPABASE_CONFIG.md` or use this quick method:

1. Open `https://controlling-dashboard.pages.dev` in your browser
2. Press **F12** (Developer Tools)
3. Press **Ctrl+Shift+F** (Search all files)
4. Search for: `supabase.co`
5. You'll find something like:
   ```javascript
   const supabaseUrl = 'https://xxxxx.supabase.co'
   const supabaseKey = 'eyJhbGci...'
   ```
6. **Copy both values**

---

### Step 2: Verify the Key Type (Critical!)

1. Go to: https://jwt.io
2. Paste your key into the "Encoded" box
3. Check the Payload section:
   ```json
   {
     "role": "anon"  // ✅ Should be "anon"
   }
   ```
4. **🚨 If it says `"role": "service_role"` → CRITICAL VULNERABILITY!**

---

### Step 3: Find Table Names

In DevTools (F12), search for: `.from('`

You'll find patterns like:
```javascript
supabase.from('users').select('*')
supabase.from('profiles').select('id, name')
supabase.from('orders').insert(...)
```

**Document every table name you see!**

---

### Step 4: Configure the Test Script

```bash
# Edit the script
nano test_supabase_security.sh

# Update these lines (around line 16-18):
SUPABASE_URL="https://your-project.supabase.co"  # Your actual URL
ANON_KEY="eyJhbGciOi..."  # Your actual anon key

# Add your tables (around line 21-28):
TABLES=(
    "users"
    "profiles"
    "orders"
    # Add all tables you found
)

# Save and exit (Ctrl+X, then Y, then Enter)
```

---

### Step 5: Run the Automated Security Test

```bash
# Make it executable (already done)
chmod +x test_supabase_security.sh

# Run it
./test_supabase_security.sh
```

**This will test:**
- ✓ Unauthorized read access (SELECT)
- ✓ Unauthorized write access (INSERT)
- ✓ Unauthorized updates (UPDATE)
- ✓ Unauthorized deletions (DELETE)
- ✓ SQL injection attempts
- ✓ Privilege escalation attempts
- ✓ Storage bucket access
- ✓ Metadata disclosure

**Results:** The script will show which operations are properly blocked and which are vulnerable.

---

### Step 6: Run SQL Verification

1. Open your **Supabase Dashboard**
2. Go to **SQL Editor**
3. Open `SQL_RLS_VERIFICATION.sql`
4. Copy and paste **each query** one by one
5. Review the results

**Critical queries to run:**
- **Query 1**: Check RLS status (all tables should have RLS enabled)
- **Query 3**: Find dangerous wide-open policies
- **Query 5**: Test as anon user (should see ZERO rows)
- **Query 9**: Verify auth schema is protected

---

## 🎯 What to Look For

### ✅ SECURE Configuration

```bash
# Test script output:
[✓ SECURE] Access denied by RLS policies
[✓ SECURE] Properly protected - no data accessible

# SQL Query 1 output:
tablename    | rls_enabled | status
-------------|-------------|------------------
users        | true        | ✅ Protected
profiles     | true        | ✅ Protected
orders       | true        | ✅ Protected

# SQL Query 5 output (as anon):
SELECT * FROM users LIMIT 5;
(0 rows)  ← This is GOOD!
```

---

### 🚨 VULNERABLE Configuration

```bash
# Test script output:
[✗ CRITICAL] DATA EXPOSED! Anon user can access data.
Response: [{"id":1,"email":"user@example.com"...}]

# SQL Query 1 output:
tablename    | rls_enabled | status
-------------|-------------|---------------------------
users        | false       | ❌ VULNERABLE - No RLS!

# SQL Query 5 output (as anon):
SELECT * FROM users LIMIT 5;
 id |      email       | full_name
----|------------------|------------
  1 | admin@company.com| John Admin  ← BAD! Data leaked!
  2 | user@company.com | Jane User
```

**If you see this → Immediate action required!**

---

## 🔥 Emergency Response

### If Service Role Key Found in Client Code:

```bash
# IMMEDIATE ACTIONS:
1. Go to Supabase Dashboard → Settings → API
2. Click "Reset" on the service_role key
3. Remove the key from your frontend code
4. Redeploy your application
5. Audit database for unauthorized changes
6. Consider all data potentially compromised
```

---

### If RLS is Disabled:

```sql
-- Enable RLS immediately:
ALTER TABLE vulnerable_table ENABLE ROW LEVEL SECURITY;

-- Create restrictive policy:
CREATE POLICY "Users select own data"
ON vulnerable_table FOR SELECT
TO authenticated
USING (auth.uid() = user_id);

-- Test it:
SET ROLE anon;
SELECT * FROM vulnerable_table;  -- Should return 0 rows
RESET ROLE;
```

---

### If Wide-Open Policies Exist:

```sql
-- Drop the dangerous policy:
DROP POLICY "dangerous_policy_name" ON table_name;

-- Create proper policy with auth.uid() check:
CREATE POLICY "Secure policy"
ON table_name FOR SELECT
TO authenticated
USING (auth.uid() = user_id);  -- Only own data
```

---

## 📊 Expected Timeline

| Task | Time | Priority |
|------|------|----------|
| Extract Supabase config | 5 min | 🔴 HIGH |
| Verify key type | 2 min | 🔴 CRITICAL |
| Find all tables | 10 min | 🔴 HIGH |
| Run test script | 5 min | 🟡 MEDIUM |
| Run SQL queries | 15 min | 🔴 HIGH |
| Fix vulnerabilities | Varies | 🔴 CRITICAL |
| Re-test | 10 min | 🟡 MEDIUM |
| **Total** | **~47 min** | |

---

## 🧪 Validation Script Syntax

I've validated that `test_supabase_security.sh` has correct bash syntax:

```bash
$ bash -n test_supabase_security.sh
✓ Script syntax is valid - no errors found
```

**I cannot run it against your database** because:
1. I don't have access to your website (network blocked)
2. I don't have your Supabase URL
3. I don't have your anon key

**But you can!** Just follow the steps above.

---

## 📁 File Descriptions

### `SUPABASE_SECURITY_AUDIT.md` (Main Guide)
- Complete black-box security methodology
- Manual testing procedures
- Common vulnerability patterns
- Risk analysis framework
- Mitigation strategies
- Real-world examples

### `SQL_RLS_VERIFICATION.sql` (Database Checks)
- 10 comprehensive SQL queries
- RLS status verification
- Policy auditing
- Anonymous user testing
- Column sensitivity analysis
- Emergency fix templates

### `test_supabase_security.sh` (Automated Testing)
- Automated penetration testing
- Tests 9 attack vectors
- Color-coded output
- Detailed vulnerability reports
- Summary with recommendations

### `EXTRACT_SUPABASE_CONFIG.md` (Config Extraction)
- Browser DevTools walkthrough
- Multiple extraction methods
- Common hiding places
- Troubleshooting guide
- Security checklist

---

## 🎓 Learning Resources

After running the audit, you'll learn:
- ✓ How Row Level Security (RLS) works
- ✓ How to write secure RLS policies
- ✓ Common Supabase misconfigurations
- ✓ How attackers exploit weak policies
- ✓ How to test security systematically
- ✓ SQL security best practices

---

## 💡 Pro Tips

1. **Run tests in staging first** - Don't test on production
2. **Backup your database** - Before making policy changes
3. **Test incrementally** - Fix one issue, re-test, repeat
4. **Document findings** - Keep a record of vulnerabilities found
5. **Re-audit regularly** - After every major deployment

---

## 🤝 Getting Help

If you find issues you can't fix:

1. Check the fix templates in `SQL_RLS_VERIFICATION.sql`
2. Review examples in `SUPABASE_SECURITY_AUDIT.md`
3. Consult [Supabase RLS docs](https://supabase.com/docs/guides/auth/row-level-security)
4. Ask in [Supabase Discord](https://discord.supabase.com)

---

## 📋 Security Audit Checklist

```
Configuration Extraction:
[ ] Extracted Supabase URL
[ ] Extracted anon key
[ ] Verified key type (must be "anon", not "service_role")
[ ] Documented all tables accessed by frontend
[ ] Documented all RPC functions

Automated Testing:
[ ] Configured test_supabase_security.sh with credentials
[ ] Ran automated security tests
[ ] Documented all failures/warnings
[ ] No critical vulnerabilities found

SQL Verification:
[ ] Ran Query 1 - All tables have RLS enabled
[ ] Ran Query 2 - All policies use auth.uid()
[ ] Ran Query 3 - No wide-open policies found
[ ] Ran Query 5 - Anon user sees 0 rows
[ ] Ran Query 9 - Auth schema is protected

Remediation (if needed):
[ ] Fixed all CRITICAL issues
[ ] Fixed all HIGH issues
[ ] Documented all changes
[ ] Re-ran tests to verify fixes

Final Verification:
[ ] All tests pass
[ ] Application still works correctly
[ ] No service_role key in client code
[ ] All sensitive tables protected
[ ] Ready for production
```

---

## 🔒 Security Score

After completing the audit, calculate your score:

| Category | Max Points | Your Score |
|----------|-----------|------------|
| No service_role key in client | 30 | ___ |
| All tables have RLS enabled | 25 | ___ |
| Policies use auth.uid() | 20 | ___ |
| Anon user cannot read data | 15 | ___ |
| Storage buckets secured | 10 | ___ |
| **Total** | **100** | **___** |

**Scoring:**
- **90-100**: Excellent! 🎉
- **70-89**: Good, but needs improvement
- **50-69**: Concerning - fix issues ASAP
- **<50**: Critical - unsafe for production 🚨

---

## 📞 Next Steps

1. **Now**: Extract config and run the tests
2. **Today**: Fix any critical vulnerabilities
3. **This week**: Implement all recommendations
4. **Monthly**: Re-run the audit

**Remember**: Security is not a one-time task!

---

**Created**: 2026-01-22
**Target**: controlling-dashboard.pages.dev
**Status**: Ready to use - needs your Supabase credentials
**Script Validation**: ✓ Syntax verified
