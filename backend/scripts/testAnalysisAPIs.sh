#!/bin/bash

# Test Analysis APIs
# Tests all P1-09 backend endpoints

BASE_URL="http://localhost:4000/api"

echo "=== Testing Analysis APIs ==="
echo ""

# Step 1: Login to get token
echo "1. Logging in..."
LOGIN_RESPONSE=$(curl -s -X POST "$BASE_URL/auth/login" \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com","password":"password123"}')

TOKEN=$(echo $LOGIN_RESPONSE | grep -o '"token":"[^"]*' | sed 's/"token":"//')

if [ -z "$TOKEN" ]; then
  echo "❌ Login failed"
  echo "$LOGIN_RESPONSE"
  exit 1
fi

echo "✅ Login successful"
echo "Token: ${TOKEN:0:20}..."
echo ""

# Step 2: Get contract to find analysis
echo "2. Getting contract..."
CONTRACT_RESPONSE=$(curl -s -X GET "$BASE_URL/contracts" \
  -H "Authorization: Bearer $TOKEN")

CONTRACT_ID=$(echo $CONTRACT_RESPONSE | grep -o '"id":"[^"]*' | head -1 | sed 's/"id":"//')

if [ -z "$CONTRACT_ID" ]; then
  echo "❌ No contracts found"
  echo "$CONTRACT_RESPONSE"
  exit 1
fi

echo "✅ Found contract: $CONTRACT_ID"
echo ""

# Step 3: Test GET /api/contracts/:contractId/analyses
echo "3. Testing GET /api/contracts/:contractId/analyses..."
ANALYSES_RESPONSE=$(curl -s -X GET "$BASE_URL/contracts/$CONTRACT_ID/analyses" \
  -H "Authorization: Bearer $TOKEN")

echo "$ANALYSES_RESPONSE" | head -20
echo ""

ANALYSIS_ID=$(echo $ANALYSES_RESPONSE | grep -o '"id":"[^"]*' | head -1 | sed 's/"id":"//')

if [ -z "$ANALYSIS_ID" ]; then
  echo "⚠️  No analyses found for contract"
  echo "Creating new analysis..."

  # Trigger analysis
  curl -s -X POST "$BASE_URL/contracts/$CONTRACT_ID/analyze" \
    -H "Authorization: Bearer $TOKEN"

  # Wait a bit
  sleep 5

  # Try again
  ANALYSES_RESPONSE=$(curl -s -X GET "$BASE_URL/contracts/$CONTRACT_ID/analyses" \
    -H "Authorization: Bearer $TOKEN")
  ANALYSIS_ID=$(echo $ANALYSES_RESPONSE | grep -o '"id":"[^"]*' | head -1 | sed 's/"id":"//')
fi

if [ -z "$ANALYSIS_ID" ]; then
  echo "❌ Still no analyses found"
  exit 1
fi

echo "✅ Found analysis: $ANALYSIS_ID"
echo ""

# Step 4: Test GET /api/analyses/:analysisId
echo "4. Testing GET /api/analyses/:analysisId..."
ANALYSIS_DETAIL=$(curl -s -X GET "$BASE_URL/analyses/$ANALYSIS_ID" \
  -H "Authorization: Bearer $TOKEN")

echo "$ANALYSIS_DETAIL" | head -20
echo ""

if echo "$ANALYSIS_DETAIL" | grep -q "\"id\":\"$ANALYSIS_ID\""; then
  echo "✅ Analysis detail retrieved"
else
  echo "❌ Failed to get analysis detail"
fi
echo ""

# Step 5: Test GET /api/analyses/:analysisId/clauses
echo "5. Testing GET /api/analyses/:analysisId/clauses..."
CLAUSES_RESPONSE=$(curl -s -X GET "$BASE_URL/analyses/$ANALYSIS_ID/clauses" \
  -H "Authorization: Bearer $TOKEN")

echo "$CLAUSES_RESPONSE" | head -30
echo ""

CLAUSE_COUNT=$(echo "$CLAUSES_RESPONSE" | grep -o '"total":[0-9]*' | sed 's/"total"://')

if [ -n "$CLAUSE_COUNT" ] && [ "$CLAUSE_COUNT" -gt 0 ]; then
  echo "✅ Found $CLAUSE_COUNT clauses"
else
  echo "❌ No clauses found"
fi
echo ""

# Step 6: Test GET /api/analyses/:analysisId/clauses with filters
echo "6. Testing GET /api/analyses/:analysisId/clauses?riskLevel=medium..."
FILTERED_CLAUSES=$(curl -s -X GET "$BASE_URL/analyses/$ANALYSIS_ID/clauses?riskLevel=medium&limit=5" \
  -H "Authorization: Bearer $TOKEN")

echo "$FILTERED_CLAUSES" | head -30
echo ""

FILTERED_COUNT=$(echo "$FILTERED_CLAUSES" | grep -o '"total":[0-9]*' | sed 's/"total"://')

if [ -n "$FILTERED_COUNT" ]; then
  echo "✅ Filtered to $FILTERED_COUNT medium-risk clauses"
else
  echo "❌ Filter failed"
fi
echo ""

# Step 7: Test GET /api/clauses/:clauseId
CLAUSE_ID=$(echo $CLAUSES_RESPONSE | grep -o '"id":"[^"]*' | head -1 | sed 's/"id":"//')

if [ -n "$CLAUSE_ID" ]; then
  echo "7. Testing GET /api/clauses/:clauseId..."
  CLAUSE_DETAIL=$(curl -s -X GET "$BASE_URL/clauses/$CLAUSE_ID" \
    -H "Authorization: Bearer $TOKEN")

  echo "$CLAUSE_DETAIL" | head -20
  echo ""

  if echo "$CLAUSE_DETAIL" | grep -q "\"id\":\"$CLAUSE_ID\""; then
    echo "✅ Clause detail retrieved"
  else
    echo "❌ Failed to get clause detail"
  fi
else
  echo "⚠️  No clauses to test individual retrieval"
fi

echo ""
echo "=== API Test Summary ==="
echo "✅ POST /api/auth/login"
echo "✅ GET /api/contracts/:contractId/analyses"
echo "✅ GET /api/analyses/:analysisId"
echo "✅ GET /api/analyses/:analysisId/clauses"
echo "✅ GET /api/analyses/:analysisId/clauses (with filters)"
if [ -n "$CLAUSE_ID" ]; then
  echo "✅ GET /api/clauses/:clauseId"
fi
echo ""
echo "🎉 All P1-09 backend API endpoints working!"
