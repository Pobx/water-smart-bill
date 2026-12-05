#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Deploy / Rollback Backend Stack on Hostinger VPS (GHCR)
#
# Modes:
#   1) Remote from laptop or CI (SSH into VPS):
#      VPS_HOST=76.13.220.230 VPS_USER=root ./deploy/scripts/deploy-vps.sh [--tag <sha|latest>]
#   2) Direct on VPS:
#      ./deploy/scripts/deploy-vps.sh --local [--tag <sha|latest>]
# =============================================================================
set -euo pipefail

IMAGE_TAG="latest"
LOCAL_MODE=0
APP_DIR="${VPS_APP_DIR:-/opt/water-smart-bill}"
HEALTH_URL="${HEALTH_URL:-https://api.wsbill.tech/healthz}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tag|--rollback) IMAGE_TAG="${2:-latest}"; shift 2 ;;
    --local) LOCAL_MODE=1; shift ;;
    -h|--help)
      sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "[ERR] Unknown option: $1" >&2; exit 1 ;;
  esac
done

run_deploy_on_vps() {
  cd "$APP_DIR"
  if [[ ! -f "deploy/.env.prod" ]]; then
    echo "[ERR] Missing $APP_DIR/deploy/.env.prod — copy from deploy/.env.prod.example first." >&2
    exit 1
  fi

  echo "==> Syncing deployment configs (deploy/)..."
  git fetch origin main --depth 1
  git checkout origin/main -- deploy/docker-compose.prod.yml deploy/caddy/Caddyfile deploy/keycloak/ deploy/scripts/

  echo "==> Pulling backend image tag: $IMAGE_TAG"
  IMAGE_TAG="$IMAGE_TAG" docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env.prod pull backend

  echo "==> Starting / updating production stack..."
  IMAGE_TAG="$IMAGE_TAG" docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env.prod up -d --remove-orphans

  echo "==> Waiting for $HEALTH_URL ..."
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fsS --max-time 5 "$HEALTH_URL" >/dev/null 2>&1; then
      echo "==> Health check PASSED ($HEALTH_URL)"
      bash deploy/scripts/reconcile-keycloak-prod.sh
      docker compose -f deploy/docker-compose.prod.yml --env-file deploy/.env.prod ps
      return 0
    fi
    sleep 3
  done

  echo "[ERR] Health check failed after 30s! Recent backend logs:" >&2
  docker logs wsbill-backend --tail 30 >&2 || true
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

  echo "==> Deploying IMAGE_TAG=$IMAGE_TAG to ${VPS_USER}@${VPS_HOST}..."
  ssh "${SSH_OPTS[@]}" "${VPS_USER}@${VPS_HOST}" \
    "git -C '${APP_DIR}' fetch origin main --depth 1 && git -C '${APP_DIR}' checkout origin/main -- deploy/scripts/deploy-vps.sh && bash '${APP_DIR}/deploy/scripts/deploy-vps.sh' --local --tag '${IMAGE_TAG}'"
fi
