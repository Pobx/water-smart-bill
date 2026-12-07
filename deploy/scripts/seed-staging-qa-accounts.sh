#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Staging Automated QA Multi-Role Account Seeder
#
# Creates/reconciles 5 dedicated QA accounts on STAGING ONLY:
#   - qa_automate_super_admin    (role: super_admin)
#   - qa_automate_admin          (role: admin)
#   - qa_automate_tabwater_staff (role: tabwater_staff)
#   - qa_automate_finance_staff  (role: finance_staff)
#   - qa_automate_user           (role: user)
#
# What it does (idempotent):
#   1. Keycloak Staging: creates missing users; for existing users, tests login
#      first and patches/resets password ONLY if login with QA_AUTOMATE_PASSWORD fails.
#   2. Staging PostgreSQL (`users` table): inserts missing accounts with
#      ON CONFLICT (username) DO NOTHING (never overwrites existing DB rows).
#   3. Writes JSON credential manifest to /opt/water-smart-bill/qa-staging-accounts.json
#      (chmod 600) for automated smoke/E2E runners on the server.
#
# Usage on Staging VPS:
#   QA_AUTOMATE_PASSWORD='<staging-qa-password>' bash deploy/scripts/seed-staging-qa-accounts.sh
#
# Security (evidence-hygiene):
#   - Refuses to run on prod.
#   - Never hardcodes passwords; requires QA_AUTOMATE_PASSWORD env var.
#   - Never prints passwords, admin tokens, or DB URLs to stdout.
# =============================================================================
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TARGET_ENV="staging"
ENV_FILE="${ENV_FILE:-$ROOT/deploy/.env.staging}"
QA_ACCOUNTS_OUT="${QA_ACCOUNTS_OUT:-/opt/water-smart-bill/qa-staging-accounts.json}"
ORG_ID="${QA_ORG_ID:-1}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) TARGET_ENV="${2:-staging}"; shift 2 ;;
    --env-file) ENV_FILE="${2:-}"; shift 2 ;;
    --out) QA_ACCOUNTS_OUT="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "[ERR] Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if [[ "$TARGET_ENV" != "staging" ]]; then
  echo "[ERR] Refusing to run QA account seeder on non-staging environment: '$TARGET_ENV'" >&2
  exit 1
fi

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a && source "$ENV_FILE" && set +a
fi

if [[ -z "${QA_AUTOMATE_PASSWORD:-}" || "${#QA_AUTOMATE_PASSWORD}" -lt 8 ]]; then
  echo "[ERR] Please set QA_AUTOMATE_PASSWORD (at least 8 characters)." >&2
  exit 1
fi

if [[ -z "${KEYCLOAK_ADMIN:-}" || -z "${KEYCLOAK_ADMIN_PASSWORD:-}" ]]; then
  echo "[ERR] Missing KEYCLOAK_ADMIN or KEYCLOAK_ADMIN_PASSWORD (check $ENV_FILE or env)." >&2
  exit 1
fi

KC_URL="${KEYCLOAK_PUBLIC_URL:-https://staging.auth.wsbill.tech}"
KC_URL="${KC_URL%/}"
API_URL="${API_BASE_URL:-https://staging.api.wsbill.tech}"
API_URL="${API_URL%/}"
WEB_URL="${WEB_PUBLIC_URL:-https://staging.wsbill.tech}"
WEB_URL="${WEB_URL%/}"
REALM="${KEYCLOAK_REALM:-water-smart-bill}"
DB_URL="${SUPABASE_DATABASE_URL:-${DATABASE_URL:-}}"

echo "==> [1/4] Authenticating with Keycloak Staging Admin ($KC_URL)..."
ADMIN_TOKEN=$(curl -fsS --max-time 15 -X POST "${KC_URL}/realms/master/protocol/openid-connect/token" \
  -d "grant_type=password" \
  -d "client_id=admin-cli" \
  --data-urlencode "username=${KEYCLOAK_ADMIN}" \
  --data-urlencode "password=${KEYCLOAK_ADMIN_PASSWORD}" | jq -r '.access_token')

if [[ -z "$ADMIN_TOKEN" || "$ADMIN_TOKEN" == "null" ]]; then
  echo "[ERR] Failed to obtain Keycloak admin token." >&2
  exit 1
fi

if [[ -f "$ROOT/deploy/scripts/reconcile-keycloak-prod.sh" && -f "$ENV_FILE" ]]; then
  ENV_FILE="$ENV_FILE" bash "$ROOT/deploy/scripts/reconcile-keycloak-prod.sh" || true
fi

test_user_login() {
  local username="$1"
  local http_code
  http_code=$(curl -sS --max-time 10 -o /dev/null -w "%{http_code}" \
    -X POST "${API_URL}/api/v1/auth/login" \
    -H "Content-Type: application/json" \
    -H "X-Device-Id: qa-seed-verify-${username}" \
    -d "$(jq -n --arg u "$username" --arg p "$QA_AUTOMATE_PASSWORD" '{username:$u, password:$p}')" || echo "000")
  [[ "$http_code" == "200" ]]
}

patch_keycloak_password() {
  local user_id="$1"
  curl -fsS --max-time 15 -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/users/${user_id}/reset-password" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$(jq -n --arg p "$QA_AUTOMATE_PASSWORD" '{type:"password", value:$p, temporary:false}')"
}

ensure_keycloak_role() {
  local role_name="$1"
  local status
  status=$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" \
    "${KC_URL}/admin/realms/${REALM}/roles/${role_name}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")
  if [[ "$status" == "404" ]]; then
    curl -fsS --max-time 15 -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/roles" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$(jq -n --arg n "$role_name" '{name:$n}')"
  fi
}

ensure_keycloak_user() {
  local username="$1"
  local first_name="$2"
  local last_name="$3"
  local email="$4"
  local role_name="$5"

  ensure_keycloak_role "$role_name"

  local existing_id
  existing_id=$(curl -fsS --max-time 15 "${KC_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id // empty')

  if [[ -z "$existing_id" ]]; then
    echo "  + Creating Keycloak user: ${username} (role=${role_name}, org_id=${ORG_ID})"
    curl -fsS --max-time 15 -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/users" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$(jq -n \
        --arg u "$username" \
        --arg f "$first_name" \
        --arg l "$last_name" \
        --arg e "$email" \
        --arg o "$ORG_ID" \
        '{username:$u, firstName:$f, lastName:$l, email:$e, enabled:true, emailVerified:true, attributes:{org_id:[$o]}}')"

    existing_id=$(curl -fsS --max-time 15 "${KC_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id')
    patch_keycloak_password "$existing_id"
  else
    echo "  = Existing Keycloak user: ${username} (role=${role_name})"
    if test_user_login "$username"; then
      echo "    [OK] Login verified with current QA password."
    else
      echo "    [PATCH] Login failed — patching Keycloak password for ${username}..."
      patch_keycloak_password "$existing_id"
      if test_user_login "$username"; then
        echo "    [OK] Retry login succeeded after password patch."
      else
        echo "    [WARN] Retry login via ${API_URL} did not return 200 (API may still be starting)." >&2
      fi
    fi
  fi

  local role_json
  role_json=$(curl -fsS --max-time 15 "${KC_URL}/admin/realms/${REALM}/roles/${role_name}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")

  curl -fsS --max-time 15 -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/users/${existing_id}/role-mappings/realm" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "[${role_json}]"
}

echo "==> [2/4] Ensuring 5 QA accounts in Keycloak Staging realm '${REALM}'..."
ensure_keycloak_user "qa_automate_super_admin"    "QA SuperAdmin" "Automate" "qa_automate_super_admin@staging.wsbill.tech"    "super_admin"
ensure_keycloak_user "qa_automate_admin"          "QA Admin"      "Automate" "qa_automate_admin@staging.wsbill.tech"          "admin"
ensure_keycloak_user "qa_automate_tabwater_staff" "QA Tabwater"   "Automate" "qa_automate_tabwater_staff@staging.wsbill.tech" "tabwater_staff"
ensure_keycloak_user "qa_automate_finance_staff"  "QA Finance"    "Automate" "qa_automate_finance_staff@staging.wsbill.tech"  "finance_staff"
ensure_keycloak_user "qa_automate_user"           "QA Resident"   "Automate" "qa_automate_user@staging.wsbill.tech"           "user"

echo "==> [3/4] Ensuring 5 QA accounts exist in Staging PostgreSQL (INSERT ... ON CONFLICT DO NOTHING)..."
if [[ -n "$DB_URL" ]]; then
  SQL_PAYLOAD=$(cat <<'EOSQL'
WITH ctx AS (
  SELECT
    o.id AS org_id,
    z.id AS zone_id,
    sz.id AS subzone_id,
    t.id AS tambon_id,
    d.id AS district_id,
    p.id AS province_id
  FROM organizations o
  JOIN zones z ON z.org_id = o.id
  JOIN subzones sz ON sz.zone_id = z.id AND sz.org_id = o.id
  JOIN tambons t ON t.id = z.tambon_id
  JOIN districts d ON d.id = t.district_id
  JOIN provinces p ON p.id = d.province_id
  WHERE o.id = 1
  ORDER BY z.id ASC, sz.id ASC
  LIMIT 1
),
qa_rows(username, prefix, firstname, lastname, house_no, email) AS (
  VALUES
    ('qa_automate_super_admin',    'คุณ', 'QA SuperAdmin', 'Automate', 'QA-01', 'qa_automate_super_admin@staging.wsbill.tech'),
    ('qa_automate_admin',          'คุณ', 'QA Admin',      'Automate', 'QA-02', 'qa_automate_admin@staging.wsbill.tech'),
    ('qa_automate_tabwater_staff', 'คุณ', 'QA Tabwater',   'Automate', 'QA-03', 'qa_automate_tabwater_staff@staging.wsbill.tech'),
    ('qa_automate_finance_staff',  'คุณ', 'QA Finance',    'Automate', 'QA-04', 'qa_automate_finance_staff@staging.wsbill.tech'),
    ('qa_automate_user',           'คุณ', 'QA Resident',   'Automate', 'QA-05', 'qa_automate_user@staging.wsbill.tech')
)
INSERT INTO users (
  org_id, username, prefix, firstname, lastname, house_no, address,
  zone_id, subzone_id, tambon_code, district_code, province_code,
  phone, email, status
)
SELECT
  ctx.org_id, q.username, q.prefix, q.firstname, q.lastname, q.house_no, 'Staging QA Automated Account',
  ctx.zone_id, ctx.subzone_id, ctx.tambon_id, ctx.district_id, ctx.province_id,
  '0800000000', q.email, 'active'
FROM qa_rows q
CROSS JOIN ctx
ON CONFLICT (username) DO NOTHING;
EOSQL
)
  if [[ "$DB_URL" == *"@wsbill-postgres:"* || "$DB_URL" == *"@wsbill-postgres/"* ]] && command -v docker >/dev/null 2>&1 && docker ps --format '{{.Names}}' | grep -qx 'wsbill-postgres'; then
    LOCAL_DB_URL="${DB_URL/@wsbill-postgres:/@127.0.0.1:}"
    LOCAL_DB_URL="${LOCAL_DB_URL/@wsbill-postgres\//@127.0.0.1\/}"
    printf '%s\n' "$SQL_PAYLOAD" | docker exec -i wsbill-postgres psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 >/dev/null
  elif command -v psql >/dev/null 2>&1; then
    printf '%s\n' "$SQL_PAYLOAD" | psql "$DB_URL" -v ON_ERROR_STOP=1 >/dev/null
  else
    printf '%s\n' "$SQL_PAYLOAD" | docker run --rm -i postgres:16-alpine psql "$DB_URL" -v ON_ERROR_STOP=1 >/dev/null
  fi
  echo "  [OK] Staging DB users table synchronized (existing rows untouched)."
else
  echo "  [WARN] SUPABASE_DATABASE_URL / DATABASE_URL not set — skipping DB insert step." >&2
fi

echo "==> [4/4] Writing QA accounts JSON manifest to ${QA_ACCOUNTS_OUT} (chmod 600)..."
mkdir -p "$(dirname "$QA_ACCOUNTS_OUT")"
jq -n \
  --arg env "staging" \
  --arg api "$API_URL" \
  --arg web "$WEB_URL" \
  --arg kc "$KC_URL" \
  --arg realm "$REALM" \
  --argjson org_id "$ORG_ID" \
  --arg pwd "$QA_AUTOMATE_PASSWORD" \
  --arg updated_at "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" \
  '{
    environment: $env,
    updated_at: $updated_at,
    api_base_url: $api,
    web_base_url: $web,
    keycloak_url: $kc,
    realm: $realm,
    org_id: $org_id,
    accounts: {
      super_admin: {
        username: "qa_automate_super_admin",
        password: $pwd,
        role: "super_admin",
        org_id: $org_id,
        email: "qa_automate_super_admin@staging.wsbill.tech"
      },
      admin: {
        username: "qa_automate_admin",
        password: $pwd,
        role: "admin",
        org_id: $org_id,
        email: "qa_automate_admin@staging.wsbill.tech"
      },
      tabwater_staff: {
        username: "qa_automate_tabwater_staff",
        password: $pwd,
        role: "tabwater_staff",
        org_id: $org_id,
        email: "qa_automate_tabwater_staff@staging.wsbill.tech"
      },
      finance_staff: {
        username: "qa_automate_finance_staff",
        password: $pwd,
        role: "finance_staff",
        org_id: $org_id,
        email: "qa_automate_finance_staff@staging.wsbill.tech"
      },
      user: {
        username: "qa_automate_user",
        password: $pwd,
        role: "user",
        org_id: $org_id,
        email: "qa_automate_user@staging.wsbill.tech"
      }
    }
  }' > "$QA_ACCOUNTS_OUT"
chmod 600 "$QA_ACCOUNTS_OUT"

echo "==> Done! Staging QA accounts ready and manifest saved to ${QA_ACCOUNTS_OUT}."
