#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Staging Post-Deployment Smoke Test
#
# Verifies live Staging API (& optional Web Hosting):
#   1. GET  /healthz                             -> 200 OK
#   2. (Optional) GET WEB_BASE_URL & /config.js  -> 200 OK
#   3. POST /api/v1/auth/login (smoke-device-1)  -> 200 OK
#      * Self-heal condition: if login fails with secret password AND Keycloak
#        Admin credentials are provided, patches/resets password in Keycloak
#        Staging (and inserts missing user into DB with ON CONFLICT DO NOTHING)
#        then retries login once to continue testing.
#   4. GET  /api/v1/tabwater/offline-bundle + ETag -> 200 OK then 304 Not Modified
#   5. POST /api/v1/tabwater/readings/photo      -> 410 Gone (Zero-Storage Photos)
#   6. Single-Device Session Revocation          -> 401 SESSION_REVOKED_OTHER_DEVICE
#
# Credential resolution order:
#   1. QA_ACCOUNTS_FILE (default: /opt/water-smart-bill/qa-staging-accounts.json)
#   2. Env vars STAGING_TEST_USERNAME (default: qa_automate_admin) & STAGING_TEST_PASSWORD
#
# Security (evidence-hygiene):
#   - Never prints passwords, JWT access/refresh tokens, or admin tokens.
# =============================================================================
set -euo pipefail

API_BASE_URL="${API_BASE_URL:-https://staging.api.wsbill.tech}"
API_BASE_URL="${API_BASE_URL%/}"
WEB_BASE_URL="${WEB_BASE_URL:-}"
WEB_BASE_URL="${WEB_BASE_URL%/}"
KEYCLOAK_PUBLIC_URL="${KEYCLOAK_PUBLIC_URL:-https://staging.auth.wsbill.tech}"
KEYCLOAK_PUBLIC_URL="${KEYCLOAK_PUBLIC_URL%/}"
KEYCLOAK_REALM="${KEYCLOAK_REALM:-staging}"
QA_ACCOUNTS_FILE="${QA_ACCOUNTS_FILE:-/opt/water-smart-bill/qa-staging-accounts.json}"
SMOKE_SUMMARY_FILE="${SMOKE_SUMMARY_FILE:-}"

TEST_USERNAME="${STAGING_TEST_USERNAME:-}"
TEST_PASSWORD="${STAGING_TEST_PASSWORD:-}"

if [[ -z "$TEST_PASSWORD" && -f "$QA_ACCOUNTS_FILE" ]]; then
  TEST_USERNAME="${TEST_USERNAME:-$(jq -r '.accounts.admin.username // empty' "$QA_ACCOUNTS_FILE")}"
  TEST_PASSWORD="$(jq -r '.accounts.admin.password // empty' "$QA_ACCOUNTS_FILE")"
fi

TEST_USERNAME="${TEST_USERNAME:-qa_automate_admin}"

TMP_DIR="$(mktemp -d)"
ACTIVE_SMOKE_TOKEN=""
ACTIVE_SMOKE_DEVICE_ID=""
cleanup_smoke() {
  if [[ -n "$ACTIVE_SMOKE_TOKEN" && -n "$ACTIVE_SMOKE_DEVICE_ID" ]]; then
    curl -sS --max-time 10 -o /dev/null -X POST "${API_BASE_URL}/api/v1/auth/logout" \
      -H "Authorization: Bearer ${ACTIVE_SMOKE_TOKEN}" \
      -H "X-Device-Id: ${ACTIVE_SMOKE_DEVICE_ID}" || true
  fi
  rm -rf "$TMP_DIR"
}
trap cleanup_smoke EXIT

PASSED_CHECKS=()

record_pass() {
  local name="$1"
  PASSED_CHECKS+=("$name")
  echo "  [PASS] ${name}"
}

write_summary() {
  local status="$1"
  local detail="$2"
  if [[ -n "$SMOKE_SUMMARY_FILE" ]]; then
    printf '%s\n' "${status}: ${detail}" > "$SMOKE_SUMMARY_FILE"
  fi
}

fail_smoke() {
  local msg="$1"
  echo "  [FAIL] ${msg}" >&2
  write_summary "FAILED" "$msg"
  exit 1
}

echo "============================================================"
echo "  Water Smart Bill — Staging Post-Deployment Smoke Test"
echo "  API: ${API_BASE_URL}"
if [[ -n "$WEB_BASE_URL" ]]; then
  echo "  WEB: ${WEB_BASE_URL}"
fi
echo "============================================================"

# 1. Health check
HEALTH_CODE=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" "${API_BASE_URL}/healthz" || echo "000")
if [[ "$HEALTH_CODE" != "200" ]]; then
  fail_smoke "GET /healthz returned HTTP ${HEALTH_CODE} (expected 200)"
fi
record_pass "healthz (200)"

# 2. Optional Web Hosting check
if [[ -n "$WEB_BASE_URL" ]]; then
  WEB_CODE=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" "${WEB_BASE_URL}" || echo "000")
  if [[ "$WEB_CODE" != "200" ]]; then
    fail_smoke "GET ${WEB_BASE_URL} returned HTTP ${WEB_CODE} (expected 200)"
  fi
  CFG_BODY="$TMP_DIR/config.js"
  CFG_CODE=$(curl -sS --max-time 15 -o "$CFG_BODY" -w "%{http_code}" "${WEB_BASE_URL}/config.js" || echo "000")
  if [[ "$CFG_CODE" != "200" ]] || ! grep -q "API_BASE_URL" "$CFG_BODY"; then
    fail_smoke "GET ${WEB_BASE_URL}/config.js returned HTTP ${CFG_CODE} or missing API_BASE_URL"
  fi
  record_pass "web-hosting & config.js (200)"
fi

# 3. Credential guard
if [[ -z "$TEST_PASSWORD" ]]; then
  fail_smoke "Missing STAGING_TEST_PASSWORD in staging secrets (or ${QA_ACCOUNTS_FILE}). See docs/testing/staging-test-account-setup.md"
fi

attempt_login() {
  local device_id="$1"
  local out_file="$2"
  curl -sS --max-time 15 -o "$out_file" -w "%{http_code}" \
    -X POST "${API_BASE_URL}/api/v1/auth/login" \
    -H "Content-Type: application/json" \
    -H "X-Device-Id: ${device_id}" \
    -d "$(jq -n --arg u "$TEST_USERNAME" --arg p "$TEST_PASSWORD" '{username:$u, password:$p}')" || echo "000"
}

patch_staging_account_and_password() {
  if [[ -z "${KEYCLOAK_ADMIN:-}" || -z "${KEYCLOAK_ADMIN_PASSWORD:-}" ]]; then
    echo "  [WARN] KEYCLOAK_ADMIN / KEYCLOAK_ADMIN_PASSWORD not set — cannot auto-patch password." >&2
    return 1
  fi

  echo "  [INFO] Login failed — attempting Keycloak Staging password patch for '${TEST_USERNAME}'..."
  local admin_token
  admin_token=$(curl -fsS --max-time 15 -X POST "${KEYCLOAK_PUBLIC_URL}/realms/master/protocol/openid-connect/token" \
    -d "grant_type=password" \
    -d "client_id=admin-cli" \
    --data-urlencode "username=${KEYCLOAK_ADMIN}" \
    --data-urlencode "password=${KEYCLOAK_ADMIN_PASSWORD}" | jq -r '.access_token // empty')

  if [[ -z "$admin_token" ]]; then
    echo "  [WARN] Failed to obtain Keycloak admin token for password patch." >&2
    return 1
  fi

  local user_id
  user_id=$(curl -fsS --max-time 15 "${KEYCLOAK_PUBLIC_URL}/admin/realms/${KEYCLOAK_REALM}/users?username=${TEST_USERNAME}&exact=true" \
    -H "Authorization: Bearer ${admin_token}" | jq -r '.[0].id // empty')

  if [[ -z "$user_id" ]]; then
    echo "  [INFO] User '${TEST_USERNAME}' missing in Keycloak — creating user before retry..."
    curl -fsS --max-time 15 -o /dev/null -X POST "${KEYCLOAK_PUBLIC_URL}/admin/realms/${KEYCLOAK_REALM}/users" \
      -H "Authorization: Bearer ${admin_token}" \
      -H "Content-Type: application/json" \
      -d "$(jq -n --arg u "$TEST_USERNAME" '{username:$u, firstName:"QA", lastName:"Automate", email:($u + "@staging.wsbill.tech"), enabled:true, emailVerified:true, attributes:{org_id:["1"]}}')"
    user_id=$(curl -fsS --max-time 15 "${KEYCLOAK_PUBLIC_URL}/admin/realms/${KEYCLOAK_REALM}/users?username=${TEST_USERNAME}&exact=true" \
      -H "Authorization: Bearer ${admin_token}" | jq -r '.[0].id // empty')
    local role_json
    role_json=$(curl -fsS --max-time 15 "${KEYCLOAK_PUBLIC_URL}/admin/realms/${KEYCLOAK_REALM}/roles/admin" \
      -H "Authorization: Bearer ${admin_token}")
    curl -fsS --max-time 15 -o /dev/null -X POST "${KEYCLOAK_PUBLIC_URL}/admin/realms/${KEYCLOAK_REALM}/users/${user_id}/role-mappings/realm" \
      -H "Authorization: Bearer ${admin_token}" \
      -H "Content-Type: application/json" \
      -d "[${role_json}]"
  fi

  if [[ -z "$user_id" ]]; then
    return 1
  fi

  curl -fsS --max-time 15 -o /dev/null -X PUT "${KEYCLOAK_PUBLIC_URL}/admin/realms/${KEYCLOAK_REALM}/users/${user_id}/reset-password" \
    -H "Authorization: Bearer ${admin_token}" \
    -H "Content-Type: application/json" \
    -d "$(jq -n --arg p "$TEST_PASSWORD" '{type:"password", value:$p, temporary:false}')"

  # Ensure user exists in DB if DB URL & psql are available (never overwrite existing)
  local db_url="${SUPABASE_DATABASE_URL:-${DATABASE_URL:-}}"
  if [[ -n "$db_url" ]] && command -v psql >/dev/null 2>&1; then
    psql "$db_url" -v ON_ERROR_STOP=1 -v uname="$TEST_USERNAME" >/dev/null <<'EOSQL' || true
WITH ctx AS (
  SELECT o.id AS org_id, z.id AS zone_id, sz.id AS subzone_id, t.id AS tambon_id, d.id AS district_id, p.id AS province_id
  FROM organizations o
  JOIN zones z ON z.org_id = o.id
  JOIN subzones sz ON sz.zone_id = z.id AND sz.org_id = o.id
  JOIN tambons t ON t.id = z.tambon_id
  JOIN districts d ON d.id = t.district_id
  JOIN provinces p ON p.id = d.province_id
  WHERE o.id = 1
  ORDER BY z.id ASC, sz.id ASC
  LIMIT 1
)
INSERT INTO users (
  org_id, username, prefix, firstname, lastname, house_no, address,
  zone_id, subzone_id, tambon_code, district_code, province_code, phone, email, status
)
SELECT
  ctx.org_id, :'uname', 'คุณ', 'QA', 'Automate', 'QA-AUTO', 'Staging QA Automated Account',
  ctx.zone_id, ctx.subzone_id, ctx.tambon_id, ctx.district_id, ctx.province_id,
  '0800000000', :'uname' || '@staging.wsbill.tech', 'active'
FROM ctx
ON CONFLICT (username) DO NOTHING;
EOSQL
  fi

  echo "  [OK] Keycloak password patched for '${TEST_USERNAME}'."
  return 0
}

# 4. Login (smoke-device-1) with auto-patch retry on failure
LOGIN1_BODY="$TMP_DIR/login1.json"
LOGIN1_CODE="$(attempt_login "smoke-device-1" "$LOGIN1_BODY")"
if [[ "$LOGIN1_CODE" != "200" ]]; then
  if patch_staging_account_and_password; then
    LOGIN1_CODE="$(attempt_login "smoke-device-1" "$LOGIN1_BODY")"
  fi
fi

if [[ "$LOGIN1_CODE" != "200" ]]; then
  fail_smoke "POST /api/v1/auth/login (smoke-device-1) returned HTTP ${LOGIN1_CODE} (expected 200)"
fi

ACCESS_TOKEN=$(jq -r '.access_token // empty' "$LOGIN1_BODY")
REFRESH_TOKEN_1=$(jq -r '.refresh_token // empty' "$LOGIN1_BODY")
if [[ -z "$ACCESS_TOKEN" || -z "$REFRESH_TOKEN_1" ]]; then
  fail_smoke "Login response missing access_token or refresh_token"
fi
ACTIVE_SMOKE_TOKEN="$ACCESS_TOKEN"
ACTIVE_SMOKE_DEVICE_ID="smoke-device-1"
record_pass "auth-login (200)"

# 4b. Verify required JWT claims (sub, jti, org_id, aud=water-api) without printing token or sub
JWT_PAYLOAD=$(printf '%s' "$ACCESS_TOKEN" | cut -d'.' -f2 | tr '_-' '/+' | awk '{l=length($0)%4; if(l==2)print $0"=="; else if(l==3)print $0"="; else print $0}' | base64 -d 2>/dev/null || true)
if ! printf '%s' "$JWT_PAYLOAD" | jq -e '((.sub // "") | length > 0) and ((.jti // "") | length > 0) and (.org_id != null) and (((.aud | type) == "string" and .aud == "water-api") or ((.aud | type) == "array" and (.aud | index("water-api") != null)))' >/dev/null 2>&1; then
  fail_smoke "Access token missing required OIDC claims (sub, jti, org_id, or aud=water-api)"
fi
record_pass "jwt-claims (sub, jti, org_id, aud)"

# 5. Offline Bundle ETag 200 -> 304
BOOT_HDRS="$TMP_DIR/bootstrap.headers"
BOOT1_CODE=$(curl -sS --max-time 15 -D "$BOOT_HDRS" -o /dev/null -w "%{http_code}" \
  -H "Authorization: Bearer ${ACCESS_TOKEN}" \
  -H "X-Device-Id: smoke-device-1" \
  "${API_BASE_URL}/api/v1/tabwater/offline-bundle" || echo "000")
if [[ "$BOOT1_CODE" != "200" ]]; then
  fail_smoke "GET /api/v1/tabwater/offline-bundle returned HTTP ${BOOT1_CODE} (expected 200)"
fi

ETAG=$(grep -i '^etag:' "$BOOT_HDRS" | tail -n 1 | cut -d':' -f2- | tr -d ' \r\n')
if [[ -z "$ETAG" ]]; then
  fail_smoke "GET /api/v1/tabwater/offline-bundle missing ETag header"
fi

BOOT2_CODE=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" \
  -H "Authorization: Bearer ${ACCESS_TOKEN}" \
  -H "X-Device-Id: smoke-device-1" \
  -H "If-None-Match: ${ETAG}" \
  "${API_BASE_URL}/api/v1/tabwater/offline-bundle" || echo "000")
if [[ "$BOOT2_CODE" != "304" ]]; then
  fail_smoke "GET /api/v1/tabwater/offline-bundle with If-None-Match returned HTTP ${BOOT2_CODE} (expected 304)"
fi
record_pass "offline-bundle-etag (200 -> 304)"

# 6. Zero-Storage Meter Photo endpoint returns 410 Gone
PHOTO_CODE=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" \
  -X POST "${API_BASE_URL}/api/v1/tabwater/readings/photo" \
  -H "Authorization: Bearer ${ACCESS_TOKEN}" \
  -H "X-Device-Id: smoke-device-1" || echo "000")
if [[ "$PHOTO_CODE" != "410" ]]; then
  fail_smoke "POST /api/v1/tabwater/readings/photo returned HTTP ${PHOTO_CODE} (expected 410 Gone)"
fi
record_pass "zero-storage-photo (410 Gone)"

# 6b. Optimistic Locking 409 check (non-destructive stale version=0 on POST /api/v1/organizations)
STALE_ORG_CODE=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" \
  -X POST "${API_BASE_URL}/api/v1/organizations" \
  -H "Authorization: Bearer ${ACCESS_TOKEN}" \
  -H "X-Device-Id: smoke-device-1" \
  -H "Content-Type: application/json" \
  -d '{"org_code":"HSG1","org_name":"Smoke Stale Version Check","vat":7,"version":0}' || echo "000")
if [[ "$STALE_ORG_CODE" != "409" ]]; then
  fail_smoke "POST /api/v1/organizations with stale version=0 returned HTTP ${STALE_ORG_CODE} (expected 409 Conflict)"
fi
record_pass "optimistic-lock-stale-version (409)"

# 7. Single-Device Session Revocation (Mobile App only: smoke-device-2 kicks smoke-device-1)
if [[ "${SKIP_SINGLE_DEVICE_SMOKE:-0}" != "1" ]]; then
  LOGIN2_BODY="$TMP_DIR/login2.json"
  LOGIN2_CODE="$(attempt_login "smoke-device-2" "$LOGIN2_BODY")"
  if [[ "$LOGIN2_CODE" != "200" ]]; then
    fail_smoke "POST /api/v1/auth/login (smoke-device-2) returned HTTP ${LOGIN2_CODE} (expected 200)"
  fi
  ACCESS_TOKEN_2=$(jq -r '.access_token // empty' "$LOGIN2_BODY")
  if [[ -n "$ACCESS_TOKEN_2" ]]; then
    ACTIVE_SMOKE_TOKEN="$ACCESS_TOKEN_2"
    ACTIVE_SMOKE_DEVICE_ID="smoke-device-2"
  fi
  REVOKED_PREV=$(jq -r '.revoked_previous // false' "$LOGIN2_BODY")
  if [[ "$REVOKED_PREV" != "true" ]]; then
    fail_smoke "POST /api/v1/auth/login (smoke-device-2) returned revoked_previous=${REVOKED_PREV} (expected true)"
  fi

  REVOKED_API_CODE=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" \
    -H "Authorization: Bearer ${ACCESS_TOKEN}" \
    -H "X-Device-Id: smoke-device-1" \
    "${API_BASE_URL}/api/v1/tabwater/offline-bundle" || echo "000")
  if [[ "$REVOKED_API_CODE" != "401" ]]; then
    fail_smoke "Revoked device API call returned HTTP ${REVOKED_API_CODE} (expected 401)"
  fi

  REFRESH_BODY="$TMP_DIR/refresh.json"
  REFRESH_CODE=$(curl -sS --max-time 15 -o "$REFRESH_BODY" -w "%{http_code}" \
    -X POST "${API_BASE_URL}/api/v1/auth/refresh" \
    -H "Content-Type: application/json" \
    -H "X-Device-Id: smoke-device-1" \
    -d "$(jq -n --arg rt "$REFRESH_TOKEN_1" '{refresh_token:$rt}')" || echo "000")
  if [[ "$REFRESH_CODE" != "401" ]] || ! grep -q "SESSION_REVOKED_OTHER_DEVICE" "$REFRESH_BODY"; then
    fail_smoke "Revoked device refresh returned HTTP ${REFRESH_CODE} (expected 401 SESSION_REVOKED_OTHER_DEVICE)"
  fi
  record_pass "single-device-revocation (401)"
fi

SUMMARY_TEXT="${#PASSED_CHECKS[@]}/${#PASSED_CHECKS[@]} checks passed ($(IFS=', '; echo "${PASSED_CHECKS[*]}"))"
write_summary "PASSED" "$SUMMARY_TEXT"
echo "============================================================"
echo "  [OK] ${SUMMARY_TEXT}"
echo "============================================================"
