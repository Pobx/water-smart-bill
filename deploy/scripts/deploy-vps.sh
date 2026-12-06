#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Deploy / Rollback Isolated Backend Stack on Hostinger VPS
#
# Architecture on VPS:
#   - Shared Reverse Proxy: deploy/docker-compose.proxy.yml  (-p wsbill-proxy)
#   - Prod Stack:           deploy/docker-compose.stack.yml  (-p wsbill-prod,    deploy/.env.prod)
#   - Staging Stack:        deploy/docker-compose.stack.yml  (-p wsbill-staging, deploy/.env.staging)
#
# Modes:
#   1) Remote from laptop or CI (SSH into VPS):
#      VPS_HOST=<IP> VPS_USER=root ./deploy/scripts/deploy-vps.sh --env staging [--tag <sha|latest>]
#   2) Direct on VPS:
#      ./deploy/scripts/deploy-vps.sh --local --env staging [--tag <sha|latest>]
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
      sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "[ERR] Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ "$TARGET_ENV" != "staging" && "$TARGET_ENV" != "prod" ]]; then
  echo "[ERR] --env must be 'staging' or 'prod' (got: '$TARGET_ENV')" >&2
  exit 1
fi

run_deploy_on_vps() {
  cd "$APP_DIR"
  local env_file="deploy/.env.${TARGET_ENV}"
  if [[ ! -f "$env_file" ]]; then
    echo "[ERR] Missing $APP_DIR/$env_file — copy from deploy/.env.${TARGET_ENV}.example first." >&2
    exit 1
  fi

  # Determine default health URL from env file or environment
  local health_url="$HEALTH_URL"
  if [[ -z "$health_url" ]]; then
    if [[ "$TARGET_ENV" == "prod" ]]; then
      health_url="https://api.wsbill.tech/healthz"
    else
      health_url="https://staging.api.wsbill.tech/healthz"
    fi
  fi

  echo "==> Syncing deployment configs (deploy/)..."
  git fetch origin main --depth 1
  git checkout origin/main -- \
    deploy/docker-compose.proxy.yml \
    deploy/docker-compose.stack.yml \
    deploy/caddy/Caddyfile \
    deploy/keycloak/ \
    deploy/scripts/

  echo "==> Ensuring shared external network 'wsbill_proxy_net' exists..."
  docker network inspect wsbill_proxy_net >/dev/null 2>&1 || docker network create wsbill_proxy_net

  # One-time graceful cleanup if migrating from legacy single-stack containers
  local migrated_legacy=0
  if docker ps -a --format '{{.Names}}' | grep -qx 'wsbill-backend'; then
    echo "==> Migrating from legacy single-stack containers to isolated proxy + stacks..."
    docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env.prod down --remove-orphans || true
    migrated_legacy=1
  fi

  echo "==> Starting / updating Shared Caddy Reverse Proxy..."
  docker compose -p wsbill-proxy -f deploy/docker-compose.proxy.yml --env-file "$env_file" up -d --remove-orphans
  docker exec wsbill-caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1 || true

  # Keep Production online immediately if legacy prod was torn down during a staging deploy
  if [[ "$migrated_legacy" -eq 1 && "$TARGET_ENV" == "staging" && -f "deploy/.env.prod" ]]; then
    if grep -q '^REDIS_PASSWORD=' deploy/.env.prod && grep -q '^KEYCLOAK_PUBLIC_URL=' deploy/.env.prod; then
      echo "==> Bringing up isolated prod stack 'wsbill-prod' so Production stays online..."
      STACK_ENV="prod" IMAGE_TAG="$IMAGE_TAG" \
        docker compose -p wsbill-prod -f deploy/docker-compose.stack.yml --env-file deploy/.env.prod up -d --remove-orphans
    else
      echo "[WARN] Legacy prod stack stopped for Shared Caddy migration, but deploy/.env.prod is missing REDIS_PASSWORD or KEYCLOAK_PUBLIC_URL." >&2
      echo "       Add them to deploy/.env.prod and run deploy with target_env=prod to bring Production back up." >&2
    fi
  fi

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
      ENV_FILE="$APP_DIR/$env_file" bash deploy/scripts/reconcile-keycloak-prod.sh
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
