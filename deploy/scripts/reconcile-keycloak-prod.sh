#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Idempotent Keycloak 26 Realm & User Attribute Reconciler
#
# Why this exists:
#   Keycloak 26 enables Declarative User Profile by default with unmanaged
#   attributes disabled, which silently strips `attributes.org_id` on Admin
#   REST API user creation (`POST /admin/realms/.../users`) and skips `--import-realm`
#   once the realm already exists in PostgreSQL.
#
# What it reconciles idempotently (zero password changes, zero secret logging):
#   1. Sets `unmanagedAttributePolicy: "ADMIN_EDIT"` + `org_id` admin-only
#      attribute on `/admin/realms/water-smart-bill/users/profile` (blocks
#      end-user self-edit per hunt-idor while allowing Admin API provisioning).
#   2. Ensures `org-id-attribute` and `water-api-audience` protocol mappers
#      exist on `water-web` and `water-mobile`.
#   3. Backfills `attributes.org_id = ["1"]` and realm role mappings on any
#      existing standard accounts (`admin_hsg`, `somchai_staff`,
#      `finance_naree`, `resident_sommai`) without touching their passwords.
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/deploy/.env.staging}"
REALM_OVERRIDE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --realm) REALM_OVERRIDE="${2:-}"; shift 2 ;;
    --env-file) ENV_FILE="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a && source "$ENV_FILE" && set +a
fi

KC_URL="${KEYCLOAK_PUBLIC_URL:-https://auth.wsbill.tech}"
KC_URL="${KC_URL%/}"
REALM="${REALM_OVERRIDE:-${KEYCLOAK_REALM:-staging}}"
KC_ADMIN="${KEYCLOAK_ADMIN:-}"
KC_ADMIN_PW="${KEYCLOAK_ADMIN_PASSWORD:-}"

if [[ -z "$KC_ADMIN" || -z "$KC_ADMIN_PW" ]]; then
  echo "[ERR] Missing KEYCLOAK_ADMIN or KEYCLOAK_ADMIN_PASSWORD for reconciliation." >&2
  exit 1
fi

echo "==> [Keycloak Reconcile] Waiting for $KC_URL/realms/master ..."
for _ in $(seq 1 30); do
  if curl -fsS --max-time 5 "$KC_URL/realms/master" >/dev/null 2>&1; then
    break
  fi
  sleep 3
done

ADMIN_TOKEN=$(curl -fsS -X POST "${KC_URL}/realms/master/protocol/openid-connect/token" \
  -d "grant_type=password" \
  -d "client_id=admin-cli" \
  --data-urlencode "username=${KC_ADMIN}" \
  --data-urlencode "password=${KC_ADMIN_PW}" | jq -r '.access_token')

if [[ -z "$ADMIN_TOKEN" || "$ADMIN_TOKEN" == "null" ]]; then
  echo "[ERR] Failed to authenticate with Keycloak master realm." >&2
  exit 1
fi

# 0. Ensure realm exists (create from template if missing on Shared Keycloak)
if ! curl -fsS -o /dev/null "${KC_URL}/admin/realms/${REALM}" -H "Authorization: Bearer ${ADMIN_TOKEN}"; then
  echo "==> [Keycloak Reconcile] Realm '${REALM}' not found; importing from realm-water.prod.json..."
  REALM_PAYLOAD=$(jq --arg r "$REALM" '.realm = $r | .bruteForceProtected = true' "$ROOT/deploy/keycloak/realm-water.prod.json")
  curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$REALM_PAYLOAD"
else
  # Ensure brute-force protection is enabled on existing realm
  curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{"bruteForceProtected":true,"failureFactor":5,"waitIncrementSeconds":60,"maxFailureWaitSeconds":900}'
fi

# 1. Reconcile Declarative User Profile: ADMIN_EDIT + explicit admin-only org_id
echo "==> [Keycloak Reconcile] Ensuring UserProfile allows admin-managed org_id..."
PROFILE_JSON=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/users/profile" \
  -H "Authorization: Bearer ${ADMIN_TOKEN}")

UPDATED_PROFILE=$(printf '%s' "$PROFILE_JSON" | jq '
  .unmanagedAttributePolicy = "ADMIN_EDIT" |
  if ([.attributes[]? | select(.name == "org_id")] | length) == 0 then
    .attributes += [{
      name: "org_id",
      displayName: "Organization ID",
      permissions: { view: ["admin"], edit: ["admin"] },
      multivalued: false
    }]
  else
    .
  end
')

curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/users/profile" \
  -H "Authorization: Bearer ${ADMIN_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "$UPDATED_PROFILE"

# 2. Ensure water-web redirectUris/webOrigins match CORS_ALLOWED_ORIGINS & protocol mappers exist
if [[ -n "${CORS_ALLOWED_ORIGINS:-}" ]]; then
  WEB_CLIENT_UUID=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/clients?clientId=water-web" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id // empty')
  if [[ -n "$WEB_CLIENT_UUID" ]]; then
    WEB_CLIENT_JSON=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/clients/${WEB_CLIENT_UUID}" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}")
    UPDATED_WEB_CLIENT=$(printf '%s' "$WEB_CLIENT_JSON" | jq --arg origins "$CORS_ALLOWED_ORIGINS" '
      ($origins | split(",") | map(gsub("^\\s+|\\s+$"; "") | sub("/+$"; "")) | map(select(length > 0))) as $list |
      .webOrigins = ((.webOrigins // []) + $list | unique) |
      .redirectUris = ((.redirectUris // []) + ($list | map(. + "/*")) | unique)
    ')
    curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/clients/${WEB_CLIENT_UUID}" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$UPDATED_WEB_CLIENT"
    echo "  = Reconciled water-web redirectUris & webOrigins for ${CORS_ALLOWED_ORIGINS}"
  fi
fi

REALM_CLIENT_SCOPES=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/client-scopes" \
  -H "Authorization: Bearer ${ADMIN_TOKEN}")
BASIC_SCOPE_ID=$(printf '%s' "$REALM_CLIENT_SCOPES" | jq -r '.[] | select(.name == "basic") | .id' | head -n 1)
BASIC_HAS_SUB_MAPPER=$(printf '%s' "$REALM_CLIENT_SCOPES" | jq '[.[] | select(.name == "basic") | (.protocolMappers // [])[] | select(.protocolMapper == "oidc-sub-mapper" and ((.config["access.token.claim"] // "true") != "false"))] | length')

for CLIENT_ID in "water-web" "water-mobile"; do
  CLIENT_UUID=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/clients?clientId=${CLIENT_ID}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id // empty')
  if [[ -z "$CLIENT_UUID" ]]; then
    continue
  fi

  # Ensure Keycloak 26 built-in 'basic' default client scope (emits OIDC 'sub' claim in access tokens)
  if [[ -n "$BASIC_SCOPE_ID" ]]; then
    DEFAULT_SCOPES=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/default-client-scopes" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}")
    if [[ $(printf '%s' "$DEFAULT_SCOPES" | jq '[.[] | select(.name == "basic")] | length') -eq 0 ]]; then
      OPTIONAL_SCOPES=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/optional-client-scopes" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}")
      if [[ $(printf '%s' "$OPTIONAL_SCOPES" | jq '[.[] | select(.name == "basic")] | length') -gt 0 ]]; then
        curl -fsS -o /dev/null -X DELETE "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/optional-client-scopes/${BASIC_SCOPE_ID}" \
          -H "Authorization: Bearer ${ADMIN_TOKEN}"
      fi
      echo "  + Attaching default client scope 'basic' (sub claim) to ${CLIENT_ID}"
      curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/default-client-scopes/${BASIC_SCOPE_ID}" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}"
    fi
  fi

  MAPPERS=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/protocol-mappers/models" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")

  if [[ -z "$BASIC_SCOPE_ID" || "$BASIC_HAS_SUB_MAPPER" -eq 0 ]]; then
    if [[ $(printf '%s' "$MAPPERS" | jq '[.[] | select(.protocolMapper == "oidc-sub-mapper")] | length') -eq 0 ]]; then
      echo "  + Adding fallback oidc-sub-mapper to ${CLIENT_ID}"
      curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/protocol-mappers/models" \
        -H "Authorization: Bearer ${ADMIN_TOKEN}" \
        -H "Content-Type: application/json" \
        -d '{
          "name": "subject-sub",
          "protocol": "openid-connect",
          "protocolMapper": "oidc-sub-mapper",
          "consentRequired": false,
          "config": {
            "id.token.claim": "true",
            "access.token.claim": "true",
            "userinfo.token.claim": "true",
            "introspection.token.claim": "true"
          }
        }'
    fi
  fi

  if [[ $(printf '%s' "$MAPPERS" | jq '[.[] | select(.name == "water-api-audience")] | length') -eq 0 ]]; then
    echo "  + Adding water-api-audience mapper to ${CLIENT_ID}"
    curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/protocol-mappers/models" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d '{
        "name": "water-api-audience",
        "protocol": "openid-connect",
        "protocolMapper": "oidc-audience-mapper",
        "consentRequired": false,
        "config": {
          "included.client.audience": "water-api",
          "id.token.claim": "false",
          "access.token.claim": "true"
        }
      }'
  fi

  if [[ $(printf '%s' "$MAPPERS" | jq '[.[] | select(.name == "org-id-attribute")] | length') -eq 0 ]]; then
    echo "  + Adding org-id-attribute mapper to ${CLIENT_ID}"
    curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/clients/${CLIENT_UUID}/protocol-mappers/models" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d '{
        "name": "org-id-attribute",
        "protocol": "openid-connect",
        "protocolMapper": "oidc-usermodel-attribute-mapper",
        "consentRequired": false,
        "config": {
          "user.attribute": "org_id",
          "claim.name": "org_id",
          "jsonType.label": "long",
          "id.token.claim": "true",
          "access.token.claim": "true",
          "userinfo.token.claim": "true"
        }
      }'
  fi
done

# 3. Reconcile org_id=["1"] and realm role on existing standard accounts
reconcile_existing_user() {
  local username="$1"
  local role_name="$2"
  local org_id="$3"

  local user_id
  user_id=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/users?username=${username}&exact=true" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" | jq -r '.[0].id // empty')

  if [[ -z "$user_id" ]]; then
    return 0
  fi

  local user_json current_org
  user_json=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/users/${user_id}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")
  current_org=$(printf '%s' "$user_json" | jq -r '.attributes.org_id[0] // empty')

  if [[ "$current_org" != "$org_id" ]]; then
    echo "  ~ Backfilling attributes.org_id=${org_id} for user '${username}'"
    local updated_user
    updated_user=$(printf '%s' "$user_json" | jq --arg o "$org_id" '.attributes = ((.attributes // {}) + {org_id: [$o]})')
    curl -fsS -o /dev/null -X PUT "${KC_URL}/admin/realms/${REALM}/users/${user_id}" \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$updated_user"
  else
    echo "  = Verified '${username}' has org_id=${current_org}"
  fi

  local role_json
  role_json=$(curl -fsS "${KC_URL}/admin/realms/${REALM}/roles/${role_name}" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}")
  curl -fsS -o /dev/null -X POST "${KC_URL}/admin/realms/${REALM}/users/${user_id}/role-mappings/realm" \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "[${role_json}]"
}

echo "==> [Keycloak Reconcile] Verifying standard accounts org_id & roles..."
reconcile_existing_user "admin_hsg"       "admin"          "1"
reconcile_existing_user "somchai_staff"   "tabwater_staff" "1"
reconcile_existing_user "finance_naree"   "finance_staff"  "1"
reconcile_existing_user "resident_sommai" "user"           "1"

echo "==> [Keycloak Reconcile] Completed cleanly."
