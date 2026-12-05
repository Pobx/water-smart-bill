#!/usr/bin/env bash
# =============================================================================
# One-time Hostinger VPS Bootstrap Script (Ubuntu 22.04 / 24.04)
# Installs Docker Engine + Compose v2, configures UFW firewall (22/80/443 only),
# and prepares /opt/water-smart-bill for GHCR deployments.
#
# Usage (run as root on VPS):
#   curl -fsSL https://raw.githubusercontent.com/Pobx/water-smart-bill/main/deploy/scripts/vps-init.sh | sudo bash
#   # OR after cloning:
#   sudo bash /opt/water-smart-bill/deploy/scripts/vps-init.sh
# =============================================================================
set -euo pipefail

APP_DIR="${APP_DIR:-/opt/water-smart-bill}"
REPO_URL="${REPO_URL:-https://github.com/Pobx/water-smart-bill.git}"

echo "==> [1/4] Updating apt and installing prerequisites..."
apt-get update -y
apt-get install -y ca-certificates curl gnupg git ufw

if ! command -v docker >/dev/null 2>&1; then
  echo "==> [2/4] Installing Docker Engine + Compose plugin..."
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg
  # shellcheck disable=SC1091
  . /etc/os-release
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  systemctl enable --now docker
else
  echo "==> [2/4] Docker already installed: $(docker --version)"
fi

echo "==> [3/4] Configuring UFW firewall (allow 22, 80, 443 only)..."
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 443/udp
ufw --force enable
ufw status verbose

echo "==> [4/4] Preparing $APP_DIR..."
if [[ ! -d "$APP_DIR/.git" ]]; then
  git clone --depth 1 "$REPO_URL" "$APP_DIR"
else
  git -C "$APP_DIR" pull --ff-only
fi

if [[ ! -f "$APP_DIR/deploy/.env.prod" ]]; then
  cp "$APP_DIR/deploy/.env.prod.example" "$APP_DIR/deploy/.env.prod"
  chmod 600 "$APP_DIR/deploy/.env.prod"
  echo ""
  echo "NEXT STEPS:"
  echo "  1. Edit $APP_DIR/deploy/.env.prod with your Supabase & Keycloak credentials."
  echo "  2. Login to GHCR (if package is private):"
  echo "       echo '<GITHUB_PAT_READ_PACKAGES>' | docker login ghcr.io -u Pobx --password-stdin"
  echo "  3. Deploy stack:"
  echo "       bash $APP_DIR/deploy/scripts/deploy-vps.sh --local"
fi
