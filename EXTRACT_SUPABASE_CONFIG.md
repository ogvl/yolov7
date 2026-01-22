# How to Extract Supabase Configuration from Your Frontend

Since I cannot directly access your site due to network restrictions, follow this guide to extract the Supabase configuration and perform the security audit yourself.

---

## Method 1: Browser DevTools (Easiest)

### Step 1: Open Your Site
1. Navigate to: `https://controlling-dashboard.pages.dev`
2. Press `F12` or `Ctrl+Shift+I` (Windows/Linux) or `Cmd+Option+I` (Mac)
3. DevTools panel will open

### Step 2: Search Source Code

#### Option A: Use the Search Feature
1. In DevTools, press `Ctrl+Shift+F` (or `Cmd+Shift+F` on Mac)
2. This opens the "Search all files" feature
3. Search for: `supabase.co`
4. You'll see results like:
   ```javascript
   const supabaseUrl = 'https://xxxxx.supabase.co'
   const supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...'
   ```
5. **Copy both values**

#### Option B: Look in Console
1. Go to the **Console** tab
2. Type: `Object.keys(window)`
3. Look for variables containing "supabase"
4. Try accessing them:
   ```javascript
   window.supabase
   window.supabaseClient
   // Or whatever variable name appears
   ```

#### Option C: Check Network Requests
1. Go to the **Network** tab
2. Interact with your site (login, navigate, etc.)
3. Filter by: `supabase.co`
4. Click on any request
5. Look at **Headers** section:
   - Request URL shows your project: `https://xxxxx.supabase.co`
   - Headers show the `apikey`: That's your anon key

### Step 3: Decode the Anon Key (Verify It's Not Service Role)

1. Go to: https://jwt.io
2. Paste your anon key into the "Encoded" box
3. Look at the **Payload** section:
   ```json
   {
     "role": "anon",  // ✅ This should say "anon"
     "iss": "supabase",
     ...
   }
   ```
4. **🚨 CRITICAL CHECK:**
   - If it says `"role": "service_role"` → **CRITICAL VULNERABILITY!**
   - If it says `"role": "anon"` → ✅ Correct

---

## Method 2: View Page Source

### Quick Method:
1. Right-click on the page → "View Page Source" (or press `Ctrl+U`)
2. Press `Ctrl+F` to search
3. Search for: `supabase`
4. Look for `<script>` tags or inline JavaScript
5. Find lines containing:
   ```javascript
   supabaseUrl
   supabaseKey
   createClient
   ```

---

## Method 3: Check JavaScript Bundles

### For Sites Using Bundlers (Webpack, Vite, etc.):

1. Open DevTools → **Sources** tab
2. Expand the file tree
3. Look for files like:
   - `main.js`
   - `bundle.js`
   - `app.js`
   - `index.js`
   - Files in `assets/` or `static/js/`
4. Open each file and search (`Ctrl+F`) for:
   - `supabase.co`
   - `createClient`
   - `eyJ` (all JWT tokens start with this)

5. The code might look like this (minified):
   ```javascript
   const r="https://abcd.supabase.co",n="eyJhbGci..."
   ```

### Pretty Print Minified Code:
1. In the Sources tab, click the `{}` button at the bottom
2. This formats the code for easier reading
3. Now search again for `supabase`

---

## Method 4: Intercept with Proxy Tools

### Using Browser Extensions:

**EditThisCookie Extension:**
1. Install "EditThisCookie" or similar
2. Intercept and view all requests
3. Look for Authorization headers

**Requestly or ModHeader:**
1. Shows all outgoing requests
2. Look for requests to `*.supabase.co`
3. View the `apikey` header

---

## What You're Looking For

### Critical Configuration:
```javascript
// Example of what you should find:
const supabaseUrl = 'https://abcdefgh.supabase.co'  // Your project URL
const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFiY2RlZmdoIiwicm9sZSI6ImFub24iLCJpYXQiOjE2...'
```

### 🚨 Red Flags (CRITICAL VULNERABILITIES):
```javascript
// ❌ NEVER EVER have these in client code:
const supabaseServiceKey = 'eyJ...service_role...'
const serviceRoleKey = '...'
const secret = '...'
const JWT_SECRET = '...'
```

---

## Finding Table Names

### Method A: Search Code
1. In DevTools, press `Ctrl+Shift+F`
2. Search for: `.from('`
3. Look for patterns like:
   ```javascript
   supabase.from('users').select('*')
   supabase.from('profiles').select('id, name')
   supabase.from('orders').insert(...)
   ```
4. **Document every table name you find**

### Method B: Network Tab
1. Open DevTools → **Network** tab
2. Click "XHR" or "Fetch" filter
3. Interact with your site (click buttons, navigate, etc.)
4. Look for requests to: `https://xxxxx.supabase.co/rest/v1/TABLE_NAME`
5. Each URL reveals a table:
   - `/rest/v1/users` → "users" table
   - `/rest/v1/profiles` → "profiles" table
   - `/rest/v1/orders` → "orders" table

### Method C: Check Request Headers
1. Click on any Supabase request in Network tab
2. Look at the **Payload** tab (for POST/PATCH requests)
3. You'll see the exact query being sent
4. Example:
   ```json
   {
     "email": "user@example.com",
     "full_name": "John Doe"
   }
   ```
   This tells you which columns exist in that table

---

## Finding RPC Function Calls

### Search for:
```javascript
supabase.rpc('function_name', { params })
```

Example:
```javascript
const { data } = await supabase.rpc('get_user_stats', { user_id: 123 })
```

**Document all RPC function names** - you'll need to audit these separately.

---

## Example Real-World Extraction

Let's say you find this in the code:

```javascript
// In main.js or app.js
import { createClient } from '@supabase/supabase-js'

const supabaseUrl = 'https://example123.supabase.co'
const supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImV4YW1wbGUxMjMiLCJyb2xlIjoiYW5vbiIsImlhdCI6MTYxMjM0NTY3OH0.xxx'

const supabase = createClient(supabaseUrl, supabaseKey)

// Later in the code:
const { data: users } = await supabase.from('users').select('*')
const { data: orders } = await supabase.from('orders').select('*').eq('user_id', userId)
```

### What you've learned:
- ✅ Project URL: `https://example123.supabase.co`
- ✅ Anon Key: `eyJhbGci...`
- ✅ Tables accessed: `users`, `orders`
- ✅ Query patterns: `SELECT *` from users (dangerous!), filtered query on orders

### Now you can:
1. Update `test_supabase_security.sh` with these values
2. Run the script to test what an attacker can access
3. Run `SQL_RLS_VERIFICATION.sql` to check your RLS policies
4. Verify no `service_role` key exists in the code

---

## Next Steps After Extraction

1. **Verify Key Type:**
   - Paste key into https://jwt.io
   - Confirm `"role": "anon"` (not `service_role`)

2. **Run Security Tests:**
   ```bash
   # Edit the script first with your values
   nano test_supabase_security.sh
   # Then run it
   bash test_supabase_security.sh
   ```

3. **Run SQL Verification:**
   - Open Supabase Dashboard → SQL Editor
   - Copy/paste queries from `SQL_RLS_VERIFICATION.sql`
   - Run each query and review results

4. **Manual Testing:**
   - Use `curl` or Postman with the anon key
   - Try to access each table you discovered
   - See `SUPABASE_SECURITY_AUDIT.md` for detailed procedures

---

## Common Hiding Places for Supabase Config

Check these locations if you can't find it:

1. **Environment Variables in Build:**
   - `.env` files might be bundled (bad practice!)
   - Search for: `VITE_`, `NEXT_PUBLIC_`, `REACT_APP_`
   - Example: `VITE_SUPABASE_URL`

2. **Config Files:**
   - `config.js`
   - `constants.js`
   - `supabase.js` or `supabaseClient.js`
   - `api/client.js`

3. **Inline in HTML:**
   - Check `<script>` tags in the main HTML
   - Sometimes config is embedded directly

4. **Service Worker:**
   - Check if there's a `service-worker.js`
   - May contain API configuration

---

## Troubleshooting

### "I can't find any Supabase references"
- Try searching for: `createClient`, `auth.signIn`, `auth.signUp`
- Search for: `.select(`, `.insert(`, `.update(`, `.delete(`
- The code might use a wrapper - look for any database queries

### "The code is too minified to read"
- Use the Pretty Print button `{}` in DevTools Sources tab
- Or use online tools: https://beautifier.io

### "I found multiple keys"
- Decode each one at jwt.io
- Keep only the one with `"role": "anon"`
- **Report any with `"role": "service_role"`** immediately!

---

## Once You Have the Config...

Update the test script:

```bash
# Edit the script
nano test_supabase_security.sh

# Change these lines:
SUPABASE_URL="https://your-actual-project.supabase.co"  # Your URL
ANON_KEY="eyJ..."  # Your anon key

# Add your tables to the array:
TABLES=(
    "users"           # Tables you found
    "profiles"
    "orders"
    # ... add all tables you discovered
)

# Save and run:
bash test_supabase_security.sh
```

---

## Security Checklist

After extracting the config, verify:

- [ ] Only `anon` key is present (not `service_role` or `secret`)
- [ ] Project URL is correct
- [ ] All tables accessed by frontend are documented
- [ ] All RPC functions are documented
- [ ] Ready to run `test_supabase_security.sh`
- [ ] Ready to run SQL queries from `SQL_RLS_VERIFICATION.sql`

---

## Need Help?

If you're stuck, share:
1. Screenshot of DevTools (with sensitive keys redacted)
2. The framework your frontend uses (React, Vue, Svelte, etc.)
3. Any error messages you encounter

**Remember:** Redact the actual key values when sharing screenshots!

---

**Security Note:** Everything on the client-side is visible to attackers. That's why proper RLS configuration is CRITICAL - even with the anon key exposed (which is normal), attackers should not be able to access sensitive data.
