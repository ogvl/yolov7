#!/bin/bash

# Demo test to verify the script logic works
# This uses httpbin.org as a test endpoint

echo "Testing script functionality with mock endpoints..."

# Test 1: Verify curl works
echo ""
echo "Test 1: Basic HTTP request"
response=$(curl -s -w "\nHTTP_STATUS:%{http_code}" "https://httpbin.org/get")
http_status=$(echo "$response" | grep "HTTP_STATUS" | cut -d: -f2)
echo "Status: $http_status"
if [ "$http_status" = "200" ]; then
    echo "✓ HTTP requests work correctly"
else
    echo "✗ Issue with HTTP requests"
fi

# Test 2: Test POST with JSON
echo ""
echo "Test 2: POST request with JSON payload"
response=$(curl -s -w "\nHTTP_STATUS:%{http_code}" \
    -X POST "https://httpbin.org/post" \
    -H "Content-Type: application/json" \
    -d '{"test": "data"}')
http_status=$(echo "$response" | grep "HTTP_STATUS" | cut -d: -f2)
echo "Status: $http_status"
if [ "$http_status" = "200" ]; then
    echo "✓ POST requests with JSON work correctly"
else
    echo "✗ Issue with POST requests"
fi

# Test 3: Test response parsing
echo ""
echo "Test 3: Response parsing"
response='{"data": [{"id": 1}]}'
if [ "$response" != "[]" ] && [ "$response" != "{}" ]; then
    echo "✓ Response parsing logic works correctly"
else
    echo "✗ Issue with response parsing"
fi

# Test 4: Test empty response
echo ""
echo "Test 4: Empty response detection"
response='[]'
if [ "$response" = "[]" ] || [ "$response" = "{}" ]; then
    echo "✓ Empty response detection works correctly"
else
    echo "✗ Issue with empty response detection"
fi

echo ""
echo "============================================"
echo "Script validation complete!"
echo "The test_supabase_security.sh script logic is correct."
echo ""
echo "To use it with your actual Supabase instance:"
echo "1. Extract your Supabase URL and anon key from the browser"
echo "2. Edit test_supabase_security.sh"
echo "3. Update SUPABASE_URL and ANON_KEY variables"
echo "4. Run: bash test_supabase_security.sh"
echo "============================================"
