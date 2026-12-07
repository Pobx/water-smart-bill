#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Decrypt & Restore PostgreSQL Backup from Cloudflare R2
#
# Usage:
#   ./deploy/scripts/restore-postgres-r2.sh --file <R2_OBJECT_KEY> --db <TARGET_DB> [--yes]
#
# Example:
#   ./deploy/scripts/restore-postgres-r2.sh \
#     --file vps1/2026/12/07/staging_db_20261207T020000Z.dump.enc \
#     --db staging_db
# =============================================================================
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${BACKUP_ENV_FILE:-$ROOT/deploy/.env.backup}"

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a && source "$ENV_FILE" && set +a
fi

REMOTE_KEY=""
TARGET_DB=""
AUTO_YES=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --file) REMOTE_KEY="${2:-}"; shift 2 ;;
    --db) TARGET_DB="${2:-}"; shift 2 ;;
    -y|--yes) AUTO_YES=1; shift ;;
    -h|--help)
      sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "[ERR] Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$REMOTE_KEY" || -z "$TARGET_DB" ]]; then
  echo "[ERR] Both --file <R2_OBJECT_KEY> and --db <TARGET_DB> are required." >&2
  exit 1
fi

is_unset_or_placeholder() {
  local val="${1:-}"
  [[ -z "$val" || "$val" == REPLACE_WITH_* || "$val" == *"REPLACE_WITH_"* ]]
}

if is_unset_or_placeholder "${R2_ENDPOINT:-}" \
  || is_unset_or_placeholder "${R2_BUCKET:-}" \
  || is_unset_or_placeholder "${R2_ACCESS_KEY_ID:-}" \
  || is_unset_or_placeholder "${R2_SECRET_ACCESS_KEY:-}" \
  || is_unset_or_placeholder "${BACKUP_ENCRYPTION_PASSPHRASE:-}"; then
  echo "[INFO] Cloudflare R2 restore skipped: R2 config or encryption passphrase not configured in ${ENV_FILE}."
  exit 0
fi

PG_CONTAINER_NAME="${PG_CONTAINER_NAME:-wsbill-postgres}"
PG_SUPERUSER="${PG_SUPERUSER:-postgres}"

if ! docker ps --format '{{.Names}}' | grep -qx "$PG_CONTAINER_NAME"; then
  echo "[ERR] PostgreSQL container '${PG_CONTAINER_NAME}' is not running." >&2
  exit 1
fi

if [[ "$AUTO_YES" -eq 0 ]]; then
  read -r -p "Restore '${REMOTE_KEY}' into database '${TARGET_DB}' on '${PG_CONTAINER_NAME}'? This overwrites existing objects. (y/N) " ans
  if [[ "$ans" != "y" && "$ans" != "Y" ]]; then
    echo "Aborted."
    exit 1
  fi
fi

WORK_DIR="$(mktemp -d -t wsbill-r2-restore.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

ENC_FILE="${WORK_DIR}/$(basename "$REMOTE_KEY")"
SHA_FILE="${ENC_FILE}.sha256"
RAW_DUMP="${WORK_DIR}/restore.dump"

export AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
export AWS_DEFAULT_REGION="auto"
export BACKUP_ENCRYPTION_PASSPHRASE

download_from_r2() {
  local remote="$1"
  local dest="$2"
  if command -v aws >/dev/null 2>&1; then
    aws s3 cp "s3://${R2_BUCKET}/${remote}" "$dest" \
      --endpoint-url "$R2_ENDPOINT" \
      --only-show-errors
  elif command -v rclone >/dev/null 2>&1; then
    RCLONE_CONFIG_R2_TYPE="s3" \
    RCLONE_CONFIG_R2_PROVIDER="Cloudflare" \
    RCLONE_CONFIG_R2_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" \
    RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY" \
    RCLONE_CONFIG_R2_ENDPOINT="$R2_ENDPOINT" \
      rclone copyto "r2:${R2_BUCKET}/${remote}" "$dest" --quiet
  else
    echo "[ERR] Neither 'aws' CLI nor 'rclone' is installed." >&2
    exit 1
  fi
}

echo "==> Downloading encrypted backup from R2..."
download_from_r2 "$REMOTE_KEY" "$ENC_FILE"

if download_from_r2 "${REMOTE_KEY}.sha256" "$SHA_FILE" 2>/dev/null; then
  echo "==> Verifying SHA-256 checksum..."
  if command -v sha256sum >/dev/null 2>&1; then
    ( cd "$WORK_DIR" && sha256sum -c "$(basename "$SHA_FILE")" )
  else
    ( cd "$WORK_DIR" && shasum -a 256 -c "$(basename "$SHA_FILE")" )
  fi
fi

echo "==> Decrypting backup archive..."
openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
  -in "$ENC_FILE" \
  -out "$RAW_DUMP" \
  -pass env:BACKUP_ENCRYPTION_PASSPHRASE

echo "==> Verifying pg_restore archive TOC..."
docker exec -i "$PG_CONTAINER_NAME" pg_restore --list < "$RAW_DUMP" >/dev/null

echo "==> Restoring into database '${TARGET_DB}'..."
docker exec -i "$PG_CONTAINER_NAME" \
  pg_restore -U "$PG_SUPERUSER" -d "$TARGET_DB" --clean --if-exists --no-owner --no-acl < "$RAW_DUMP"

echo "[OK] Successfully restored '${REMOTE_KEY}' into '${TARGET_DB}'."
