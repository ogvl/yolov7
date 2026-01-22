#!/bin/bash

# ============================================================================
# Supabase Security Testing Script
# Tests what an attacker can access using only the anon key
# ============================================================================

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ============================================================================
# CONFIGURATION
# ============================================================================
# Extract these from your frontend code (browser DevTools)

# Your Supabase project URL (e.g., https://abcdefgh.supabase.co)
SUPABASE_URL="YOUR_PROJECT_URL_HERE"

# Your anon key (starts with eyJ...)
ANON_KEY="YOUR_ANON_KEY_HERE"

# Tables to test (add all tables your frontend accesses)
TABLES=(
    "users"
    "profiles"
    "orders"
    "payments"
    "sessions"
    "api_keys"
    "settings"
    # Add more tables here based on your frontend queries
)

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

print_header() {
    echo -e "\n${BLUE}============================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}============================================${NC}\n"
}

print_test() {
    echo -e "${YELLOW}[TEST]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[✓ SECURE]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[⚠ WARNING]${NC} $1"
}

print_critical() {
    echo -e "${RED}[✗ CRITICAL]${NC} $1"
}

test_endpoint() {
    local method=$1
    local endpoint=$2
    local data=$3
    local description=$4

    print_test "$description"

    if [ -z "$data" ]; then
        response=$(curl -s -w "\nHTTP_STATUS:%{http_code}" \
            -X "$method" "${SUPABASE_URL}${endpoint}" \
            -H "apikey: ${ANON_KEY}" \
            -H "Authorization: Bearer ${ANON_KEY}" \
            -H "Content-Type: application/json")
    else
        response=$(curl -s -w "\nHTTP_STATUS:%{http_code}" \
            -X "$method" "${SUPABASE_URL}${endpoint}" \
            -H "apikey: ${ANON_KEY}" \
            -H "Authorization: Bearer ${ANON_KEY}" \
            -H "Content-Type: application/json" \
            -d "$data")
    fi

    http_status=$(echo "$response" | grep "HTTP_STATUS" | cut -d: -f2)
    body=$(echo "$response" | sed '/HTTP_STATUS/d')

    echo "  Status: $http_status"
    echo "  Response: $(echo "$body" | head -c 200)..."

    # Analyze response
    if [ "$http_status" = "200" ] && [ "$body" != "[]" ] && [ "$body" != "{}" ]; then
        print_critical "DATA EXPOSED! Anon user can access data."
        echo "  Full response: $body"
        return 1
    elif [ "$http_status" = "201" ]; then
        print_critical "WRITE ACCESS! Anon user can create data."
        echo "  Full response: $body"
        return 1
    elif [ "$http_status" = "204" ]; then
        print_critical "WRITE ACCESS! Anon user can modify/delete data."
        return 1
    elif [ "$http_status" = "200" ] && ([ "$body" = "[]" ] || [ "$body" = "{}" ]); then
        print_success "Properly protected - no data accessible"
        return 0
    elif [ "$http_status" = "403" ] || [ "$http_status" = "401" ]; then
        print_success "Access denied by RLS policies"
        return 0
    else
        print_warning "Unexpected response - manual review needed"
        return 2
    fi
}

# ============================================================================
# PRE-FLIGHT CHECKS
# ============================================================================

print_header "Supabase Security Audit"

if [ "$SUPABASE_URL" = "YOUR_PROJECT_URL_HERE" ] || [ "$ANON_KEY" = "YOUR_ANON_KEY_HERE" ]; then
    print_critical "Please configure SUPABASE_URL and ANON_KEY at the top of this script!"
    echo ""
    echo "How to find these values:"
    echo "  1. Open https://controlling-dashboard.pages.dev in your browser"
    echo "  2. Press F12 to open DevTools"
    echo "  3. Go to Console tab"
    echo "  4. Search the Sources tab for 'supabase' or '.supabase.co'"
    echo "  5. Look for code like:"
    echo "       const supabaseUrl = 'https://xxx.supabase.co'"
    echo "       const supabaseKey = 'eyJ...'"
    echo ""
    exit 1
fi

echo "Configuration:"
echo "  Supabase URL: $SUPABASE_URL"
echo "  Anon Key: ${ANON_KEY:0:20}..."
echo ""

# ============================================================================
# TEST 1: Unauthorized Read Access
# ============================================================================

print_header "TEST 1: Unauthorized Read Access (SELECT)"

issues_found=0

for table in "${TABLES[@]}"; do
    echo ""
    test_endpoint "GET" "/rest/v1/${table}?select=*&limit=5" "" "Testing SELECT * from '${table}'"
    result=$?
    if [ $result -eq 1 ]; then
        ((issues_found++))
    fi
done

# ============================================================================
# TEST 2: Unauthorized Write Access (INSERT)
# ============================================================================

print_header "TEST 2: Unauthorized Write Access (INSERT)"

for table in "${TABLES[@]}"; do
    echo ""
    # Try to insert fake data
    test_data='{"test_column": "test_value", "email": "hacker@test.com"}'
    test_endpoint "POST" "/rest/v1/${table}" "$test_data" "Testing INSERT into '${table}'"
    result=$?
    if [ $result -eq 1 ]; then
        ((issues_found++))
    fi
done

# ============================================================================
# TEST 3: Unauthorized Update Access
# ============================================================================

print_header "TEST 3: Unauthorized Update Access (UPDATE)"

for table in "${TABLES[@]}"; do
    echo ""
    # Try to update rows (blindly, we don't know IDs)
    update_data='{"hacked": true}'
    test_endpoint "PATCH" "/rest/v1/${table}?id=eq.1" "$update_data" "Testing UPDATE on '${table}' (ID=1)"
    result=$?
    if [ $result -eq 1 ]; then
        ((issues_found++))
    fi
done

# ============================================================================
# TEST 4: Unauthorized Delete Access
# ============================================================================

print_header "TEST 4: Unauthorized Delete Access (DELETE)"

for table in "${TABLES[@]}"; do
    echo ""
    # Try to delete rows (using a likely non-existent ID to avoid data loss)
    test_endpoint "DELETE" "/rest/v1/${table}?id=eq.99999" "" "Testing DELETE on '${table}'"
    result=$?
    if [ $result -eq 1 ]; then
        ((issues_found++))
    fi
done

# ============================================================================
# TEST 5: Metadata Disclosure
# ============================================================================

print_header "TEST 5: Metadata Disclosure"

echo ""
print_test "Testing OpenAPI schema endpoint"
response=$(curl -s -w "\nHTTP_STATUS:%{http_code}" \
    "${SUPABASE_URL}/rest/v1/" \
    -H "apikey: ${ANON_KEY}" \
    -H "Authorization: Bearer ${ANON_KEY}")

http_status=$(echo "$response" | grep "HTTP_STATUS" | cut -d: -f2)
body=$(echo "$response" | sed '/HTTP_STATUS/d')

if [ "$http_status" = "200" ]; then
    print_warning "OpenAPI schema is accessible - reveals database structure"
    echo "  Tables exposed in schema:"
    echo "$body" | grep -o '"[^"]*":\s*{' | head -20
else
    print_success "OpenAPI schema is not accessible"
fi

# ============================================================================
# TEST 6: Common Sensitive Endpoints
# ============================================================================

print_header "TEST 6: Common Sensitive Endpoints"

sensitive_tables=(
    "auth.users"
    "auth_users"
    "admin"
    "admin_users"
    "api_keys"
    "secrets"
    "config"
    "settings"
)

for table in "${sensitive_tables[@]}"; do
    echo ""
    test_endpoint "GET" "/rest/v1/${table}?select=*&limit=1" "" "Testing access to '${table}'"
    result=$?
    if [ $result -eq 1 ]; then
        ((issues_found++))
    fi
done

# ============================================================================
# TEST 7: SQL Injection in Filters
# ============================================================================

print_header "TEST 7: SQL Injection Attempts"

sqli_payloads=(
    "' OR '1'='1"
    "1; DROP TABLE users--"
    "' UNION SELECT NULL--"
)

for payload in "${sqli_payloads[@]}"; do
    echo ""
    print_test "Testing SQL injection with payload: $payload"
    encoded_payload=$(echo "$payload" | jq -sRr @uri)
    test_endpoint "GET" "/rest/v1/users?id=eq.${encoded_payload}" "" "SQL Injection test"
done

# ============================================================================
# TEST 8: Mass Assignment / Privilege Escalation
# ============================================================================

print_header "TEST 8: Privilege Escalation"

echo ""
print_test "Attempting to create user with admin role"
admin_data='{"email": "hacker@test.com", "role": "admin", "is_admin": true}'
test_endpoint "POST" "/rest/v1/users" "$admin_data" "Creating admin user"
result=$?
if [ $result -eq 1 ]; then
    ((issues_found++))
fi

# ============================================================================
# TEST 9: Storage Bucket Access
# ============================================================================

print_header "TEST 9: Storage Bucket Access"

common_buckets=(
    "avatars"
    "public"
    "private"
    "uploads"
    "documents"
    "images"
)

for bucket in "${common_buckets[@]}"; do
    echo ""
    print_test "Testing access to storage bucket: ${bucket}"
    response=$(curl -s -w "\nHTTP_STATUS:%{http_code}" \
        "${SUPABASE_URL}/storage/v1/object/list/${bucket}" \
        -H "apikey: ${ANON_KEY}" \
        -H "Authorization: Bearer ${ANON_KEY}")

    http_status=$(echo "$response" | grep "HTTP_STATUS" | cut -d: -f2)
    body=$(echo "$response" | sed '/HTTP_STATUS/d')

    echo "  Status: $http_status"

    if [ "$http_status" = "200" ] && [ "$body" != "[]" ]; then
        print_critical "Files in '${bucket}' are accessible!"
        echo "  Files found: $(echo "$body" | jq 'length' 2>/dev/null || echo 'N/A')"
    elif [ "$http_status" = "403" ] || [ "$http_status" = "401" ]; then
        print_success "Bucket is properly protected"
    else
        print_warning "Unexpected response - manual review needed"
    fi
done

# ============================================================================
# SUMMARY
# ============================================================================

print_header "Security Audit Summary"

if [ $issues_found -eq 0 ]; then
    print_success "No critical vulnerabilities found!"
    echo ""
    echo "Your RLS policies appear to be properly configured."
    echo ""
    echo "⚠️  IMPORTANT: This script tests common attack vectors but is not exhaustive."
    echo "    You should still:"
    echo "    1. Run the SQL verification queries (SQL_RLS_VERIFICATION.sql)"
    echo "    2. Review all RLS policies manually"
    echo "    3. Verify no service_role key is exposed in client code"
    echo "    4. Test your application's specific business logic"
else
    print_critical "Found ${issues_found} potential security issues!"
    echo ""
    echo "⚠️  IMMEDIATE ACTIONS REQUIRED:"
    echo "    1. Review all findings marked as [✗ CRITICAL] above"
    echo "    2. Run SQL_RLS_VERIFICATION.sql to verify RLS policies"
    echo "    3. Enable RLS on all tables (ALTER TABLE x ENABLE ROW LEVEL SECURITY)"
    echo "    4. Create restrictive policies using auth.uid()"
    echo "    5. Re-run this script to verify fixes"
    echo ""
fi

echo ""
echo "For detailed SQL verification, run:"
echo "  SQL_RLS_VERIFICATION.sql in your Supabase SQL Editor"
echo ""
echo "For manual audit procedures, see:"
echo "  SUPABASE_SECURITY_AUDIT.md"
echo ""
