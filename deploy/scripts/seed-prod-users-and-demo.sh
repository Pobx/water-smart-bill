#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Idempotent Production Keycloak Users + Optional Demo Seed
#
# Run directly on Hostinger VPS (/opt/water-smart-bill):
#   SEED_USER_PASSWORD='YourStrongPassword!' bash deploy/scripts/seed-prod-users-and-demo.sh
#
# Options:
#   --with-200-meters   Also seed 200 demo households/meters + 4 routes into Supabase
#
# Security (evidence-hygiene):
#   - Never hardcodes passwords; requires SEED_USER_PASSWORD env var (min 8 chars).
#   - Never prints passwords or admin tokens to stdout.
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TARGET_ENV="prod"
ENV_FILE="${ENV_FILE:-}"
WITH_METERS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) TARGET_ENV="${2:-prod}"; shift 2 ;;
    --with-200-meters) WITH_METERS=1; shift ;;
    -h|--help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "[ERR] Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$ENV_FILE" ]]; then
  ENV_FILE="$ROOT/deploy/.env.${TARGET_ENV}"
fi

if [[ ! -f "$ENV_FILE" ]]; then
  echo "[ERR] Missing $ENV_FILE" >&2
  exit 1
fi

# shellcheck disable=SC1090
set -a && source "$ENV_FILE" && set +a

if [[ -z "${SEED_USER_PASSWORD:-}" || "${#SEED_USER_PASSWORD}" -lt 8 ]]; then
  echo "[ERR] Please set SEED_USER_PASSWORD (at least 8 characters)." >&2
  echo "Example: SEED_USER_PASSWORD='YourStrongPassword!' bash deploy/scripts/seed-prod-users-and-demo.sh --with-200-meters" >&2
  exit 1
fi

KC_URL="${KEYCLOAK_PUBLIC_URL:-https://auth.wsbill.tech}"
REALM="water-smart-bill"

echo "==> [1/3] Authenticating with Keycloak Admin ($KC_URL)..."
ADMIN_TOKEN=$(curl -fsS -X POST "${KC_URL}/realms/master/protocol/openid-connect/token" \
  -d "grant_type=password" \
  -d "client_id=admin-cli" \
  -d "username=${KEYCLOAK_ADMIN}" \
  -d "password=${KEYCLOAK_ADMIN_PASSWORD}" | jq -r '.access_token')

if [[ -z "$ADMIN_TOKEN" || "$ADMIN_TOKEN" == "null" ]]; then
  echo "[ERR] Failed to obtain Keycloak admin token." >&2
  exit 1
fi

# Ensure Keycloak 26 Declarative User Profile allows Admin-managed org_id BEFORE creating users
ENV_FILE="$ENV_FILE" bash "$ROOT/deploy/scripts/reconcile-keycloak-prod.sh"

create_or_update_user() {
  local username="$1"
  local first_name="$2"
  local last_name="$3"
  local email="$4"
  local role_name="$5"
  local org_id="$6"

  local existing_id
  existing_id=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id // empty')

  if [[ -z "$existing_id" ]]; then
    echo "  + Creating user: ${username} (role=${role_name}, org_id=${org_id})"
    curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/users" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$(jq -n \
        --arg u "$username" \
        --arg f "$first_name" \
        --arg l "$last_name" \
        --arg e "$email" \
        --arg o "$org_id" \
        '{username:$u, firstName:$f, lastName:$l, email:$e, enabled:true, emailVerified:true, attributes:{org_id:[$o]}}')"

    existing_id=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id')
  else
    echo "  = Updating existing user: ${username} (role=${role_name}, org_id=${org_id})"
    local curr_user updated_user
    curr_user=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/users/${existing_id}" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}")
    updated_user=$(printf '%s' "$curr_user" | jq \
      --arg f "$first_name" \
      --arg l "$last_name" \
      --arg e "$email" \
      --arg o "$org_id" \
      '.firstName = $f | .lastName = $l | .email = $e | .enabled = true | .emailVerified = true | .attributes = ((.attributes // {}) + {org_id: [$o]})')
    curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/users/${existing_id}" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$updated_user"
  fi

  # Set permanent password
  curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/users/${existing_id}/reset-password" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$(jq -n --arg p "$SEED_USER_PASSWORD" '{type:"password", value:$p, temporary:false}')"

  # Assign realm role
  local role_json
  role_json=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/roles/${role_name}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")

  curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/users/${existing_id}/role-mappings/realm" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "[${role_json}]"
}

echo "==> [2/3] Creating/updating 4 staff & test accounts in realm '${REALM}'..."
create_or_update_user "admin_hsg"       "ผู้ดูแลระบบ" "อบต.ห้องแซง" "admin@wsbill.tech"    "admin"          "1"
create_or_update_user "somchai_staff"   "สมชาย"       "การประปา"     "somchai@wsbill.tech"  "tabwater_staff" "1"
create_or_update_user "finance_naree"   "นารี"        "การเงิน"      "finance@wsbill.tech"  "finance_staff"  "1"
create_or_update_user "resident_sommai" "สมหมาย"      "ใจดี"         "sommai@wsbill.tech"   "user"           "1"

if [[ "$WITH_METERS" -eq 1 ]]; then
  echo "==> [3/3] Seeding 200 demo meters + 4 routes into Supabase PostgreSQL..."
  docker run --rm -i postgres:16-alpine \
    psql "$SUPABASE_DATABASE_URL" -v ON_ERROR_STOP=1 < "$ROOT/deploy/scripts/seed-demo-200-meters.sql"
  echo "==> 200 demo meters seeded successfully!"
else
  echo "==> [3/3] Skipping 200-meter demo seed (pass --with-200-meters to seed)."
fi

echo "==> Done! You can now sign in at ${WEB_PUBLIC_URL:-https://app.wsbill.tech} and the Flutter Mobile App."
