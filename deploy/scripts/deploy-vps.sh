#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Deploy / Rollback Isolated Site Stack on Hostinger VPS
#
# Architecture on VPS (up to 3 sites / VPS):
#   - Shared Reverse Proxy: deploy/docker-compose.proxy.yml    (-p wsbill-proxy)
#   - Shared PostgreSQL 16: deploy/docker-compose.postgres.yml (-p wsbill-postgres)
#   - Shared Keycloak 26:   deploy/docker-compose.keycloak.yml (-p wsbill-keycloak)
#   - Isolated Site Stacks: deploy/docker-compose.stack.yml    (-p wsbill-<env>)
#       VPS #1: staging, prod_site1, prod_site2
#       VPS #2: prod_site1, prod_site2, prod_site3
#
# Usage:
#   VPS_HOST=<IP> VPS_USER=root ./deploy/scripts/deploy-vps.sh --env staging [--tag <sha|latest>]
#   ./deploy/scripts/deploy-vps.sh --local --env prod_site1 [--tag <sha|latest>]
# =============================================================================
set -euo pipefail

IMAGE_TAG="latest"
TARGET_ENV="staging"
LOCAL_MODE=0
APP_DIR="${VPS_APP_DIR:-/opt/water-smart-bill}"
HEALTH_URL="${HEALTH_URL:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tag|--rollback) IMAGE_TAG="${2:-latest}"; shift 2 ;;
    --env) TARGET_ENV="${2:-staging}"; shift 2 ;;
    --local) LOCAL_MODE=1; shift ;;
    -h|--help)
      sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "[ERR] Unknown option: $1" >&2; exit 1 ;;
  esac
done

case "$TARGET_ENV" in
  staging|prod_site1|prod_site2|prod_site3) ;;
  *)
    echo "[ERR] --env must be 'staging', 'prod_site1', 'prod_site2', or 'prod_site3' (got: '$TARGET_ENV')" >&2
    exit 1
    ;;
esac

run_deploy_on_vps() {
  cd "$APP_DIR"
  local env_file="deploy/.env.${TARGET_ENV}"
  if [[ ! -f "$env_file" ]]; then
    echo "[ERR] Missing $APP_DIR/$env_file — copy from deploy/.env.${TARGET_ENV}.example first." >&2
    exit 1
  fi

  # shellcheck disable=SC1090
  set -a && source "$env_file" && set +a

  local health_url="$HEALTH_URL"
  if [[ -z "$health_url" ]]; then
    if [[ -n "${API_PUBLIC_URL:-}" ]]; then
      health_url="${API_PUBLIC_URL%/}/healthz"
    else
      case "$TARGET_ENV" in
        staging)    health_url="https://staging.api.wsbill.tech/healthz" ;;
        prod_site1) health_url="https://prod-site1.api.wsbill.tech/healthz" ;;
        prod_site2) health_url="https://prod-site2.api.wsbill.tech/healthz" ;;
        prod_site3) health_url="https://prod-site3.api.wsbill.tech/healthz" ;;
      esac
    fi
  fi

  echo "==> Syncing deployment configs (deploy/)..."
  git fetch origin main --depth 1
  git checkout origin/main -- \
    deploy/docker-compose.proxy.yml \
    deploy/docker-compose.postgres.yml \
    deploy/docker-compose.keycloak.yml \
    deploy/docker-compose.stack.yml \
    deploy/caddy/Caddyfile \
    deploy/keycloak/ \
    deploy/postgres/ \
    deploy/scripts/

  echo "==> Ensuring shared Docker networks exist..."
  docker network inspect wsbill_proxy_net >/dev/null 2>&1 || docker network create wsbill_proxy_net
  docker network inspect wsbill_db_net    >/dev/null 2>&1 || docker network create --internal wsbill_db_net

  if [[ -f "deploy/.env.postgres" ]]; then
    echo "==> Starting / verifying Shared PostgreSQL 16 (wsbill-postgres)..."
    docker compose -p wsbill-postgres -f deploy/docker-compose.postgres.yml --env-file deploy/.env.postgres up -d --remove-orphans
  fi

  if [[ -f "deploy/.env.keycloak" ]]; then
    echo "==> Starting / verifying Shared Keycloak 26 (wsbill-keycloak)..."
    docker compose -p wsbill-keycloak -f deploy/docker-compose.keycloak.yml --env-file deploy/.env.keycloak up -d --remove-orphans
  fi

  echo "==> Starting / updating Shared Caddy Reverse Proxy..."
  docker compose -p wsbill-proxy -f deploy/docker-compose.proxy.yml --env-file "$env_file" up -d --remove-orphans
  docker exec wsbill-caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1 || true

  echo "==> Pulling backend image tag: $IMAGE_TAG (env=$TARGET_ENV)"
  STACK_ENV="$TARGET_ENV" IMAGE_TAG="$IMAGE_TAG" \
    docker compose -p "wsbill-${TARGET_ENV}" -f deploy/docker-compose.stack.yml --env-file "$env_file" pull backend

  echo "==> Starting / updating isolated stack 'wsbill-${TARGET_ENV}'..."
  STACK_ENV="$TARGET_ENV" IMAGE_TAG="$IMAGE_TAG" \
    docker compose -p "wsbill-${TARGET_ENV}" -f deploy/docker-compose.stack.yml --env-file "$env_file" up -d --remove-orphans

  echo "==> Waiting for $health_url ..."
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fsS --max-time 5 "$health_url" >/dev/null 2>&1; then
      echo "==> Health check PASSED ($health_url)"
      ENV_FILE="$APP_DIR/$env_file" bash deploy/scripts/reconcile-keycloak-prod.sh --realm "${KEYCLOAK_REALM:-$TARGET_ENV}"
      STACK_ENV="$TARGET_ENV" docker compose -p "wsbill-${TARGET_ENV}" -f deploy/docker-compose.stack.yml --env-file "$env_file" ps
      return 0
    fi
    sleep 3
  done

  echo "[ERR] Health check failed after 30s! Recent backend logs (wsbill-${TARGET_ENV}-backend):" >&2
  docker logs "wsbill-${TARGET_ENV}-backend" --tail 30 >&2 || true
  exit 1
}

if [[ "$LOCAL_MODE" -eq 1 ]]; then
  run_deploy_on_vps
else
  VPS_HOST="${VPS_HOST:?Set VPS_HOST (e.g. 76.13.220.230)}"
  VPS_USER="${VPS_USER:-root}"
  SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)
  if [[ -n "${VPS_SSH_KEY_PATH:-}" ]]; then
    SSH_OPTS+=(-i "$VPS_SSH_KEY_PATH")
  fi

  echo "==> Deploying IMAGE_TAG=$IMAGE_TAG (env=$TARGET_ENV) to ${VPS_USER}@${VPS_HOST}..."
  ssh "${SSH_OPTS[@]}" "${VPS_USER}@${VPS_HOST}" \
    "git -C '${APP_DIR}' fetch origin main --depth 1 && git -C '${APP_DIR}' checkout origin/main -- deploy/scripts/deploy-vps.sh && bash '${APP_DIR}/deploy/scripts/deploy-vps.sh' --local --env '${TARGET_ENV}' --tag '${IMAGE_TAG}'"
fi
