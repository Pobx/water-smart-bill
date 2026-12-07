#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Automated Encrypted PostgreSQL Backup -> Cloudflare R2
#
# Recommended Cron (RPO <= 6h on VPS):
#   0  2 * * * /opt/water-smart-bill/deploy/scripts/backup-postgres-r2.sh >> /var/log/wsbill-backup.log 2>&1
#   30 12 * * * /opt/water-smart-bill/deploy/scripts/backup-postgres-r2.sh >> /var/log/wsbill-backup.log 2>&1
#   30 18 * * * /opt/water-smart-bill/deploy/scripts/backup-postgres-r2.sh >> /var/log/wsbill-backup.log 2>&1
#
# Graceful No-Op:
#   If deploy/.env.backup is missing, BACKUP_ENABLED != true, or any required
#   R2 / encryption secret is unset or placeholder, this script logs a clean
#   skip message and exits 0 so cron/CI never fails prematurely.
#
# Security (evidence-hygiene):
#   - Uses umask 077 and cleans up temp dumps on EXIT.
#   - Never prints credentials or passphrases to stdout/stderr/logs.
# =============================================================================
set -euo pipefail
umask 077

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${BACKUP_ENV_FILE:-$ROOT/deploy/.env.backup}"

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a && source "$ENV_FILE" && set +a
fi

is_unset_or_placeholder() {
  local val="${1:-}"
  [[ -z "$val" || "$val" == REPLACE_WITH_* || "$val" == *"REPLACE_WITH_"* ]]
}

# ---- Graceful No-Op Gate (do nothing when not configured) -------------------
BACKUP_ENABLED_NORM="$(printf '%s' "${BACKUP_ENABLED:-false}" | tr '[:upper:]' '[:lower:]')"
if [[ "$BACKUP_ENABLED_NORM" != "true" && "$BACKUP_ENABLED_NORM" != "1" && "$BACKUP_ENABLED_NORM" != "yes" ]]; then
  echo "[INFO] Cloudflare R2 backup skipped: BACKUP_ENABLED is not true (graceful no-op)."
  exit 0
fi

if is_unset_or_placeholder "${R2_ENDPOINT:-}" \
  || is_unset_or_placeholder "${R2_BUCKET:-}" \
  || is_unset_or_placeholder "${R2_ACCESS_KEY_ID:-}" \
  || is_unset_or_placeholder "${R2_SECRET_ACCESS_KEY:-}" \
  || is_unset_or_placeholder "${BACKUP_ENCRYPTION_PASSPHRASE:-}"; then
  echo "[INFO] Cloudflare R2 backup skipped: R2 config or encryption passphrase not configured yet (graceful no-op)."
  exit 0
fi

PG_CONTAINER_NAME="${PG_CONTAINER_NAME:-wsbill-postgres}"
PG_SUPERUSER="${PG_SUPERUSER:-postgres}"
VPS_TAG="${VPS_TAG:-vps1}"
BACKUP_DATABASES="${BACKUP_DATABASES:-staging_db prod_site1_db prod_site2_db keycloak_db}"

if ! command -v docker >/dev/null 2>&1; then
  echo "[INFO] Cloudflare R2 backup skipped: docker CLI not available on host (graceful no-op)."
  exit 0
fi

if ! docker ps --format '{{.Names}}' | grep -qx "$PG_CONTAINER_NAME"; then
  echo "[INFO] Cloudflare R2 backup skipped: PostgreSQL container '${PG_CONTAINER_NAME}' is not running yet (graceful no-op)."
  exit 0
fi

for cmd in openssl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "[ERR] Required command '$cmd' not found in PATH." >&2
    exit 1
  fi
done

UPLOADER=""
if command -v aws >/dev/null 2>&1; then
  UPLOADER="aws"
elif command -v rclone >/dev/null 2>&1; then
  UPLOADER="rclone"
else
  echo "[ERR] Neither 'aws' CLI nor 'rclone' is installed for Cloudflare R2 upload." >&2
  exit 1
fi

WORK_DIR="$(mktemp -d -t wsbill-r2-backup.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DATE_PREFIX="$(date -u +%Y/%m/%d)"

export AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
export AWS_DEFAULT_REGION="auto"
export BACKUP_ENCRYPTION_PASSPHRASE

upload_to_r2() {
  local local_file="$1"
  local remote_key="$2"
  if [[ "$UPLOADER" == "aws" ]]; then
    aws s3 cp "$local_file" "s3://${R2_BUCKET}/${remote_key}" \
      --endpoint-url "$R2_ENDPOINT" \
      --only-show-errors
  else
    RCLONE_CONFIG_R2_TYPE="s3" \
    RCLONE_CONFIG_R2_PROVIDER="Cloudflare" \
    RCLONE_CONFIG_R2_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" \
    RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY" \
    RCLONE_CONFIG_R2_ENDPOINT="$R2_ENDPOINT" \
    RCLONE_CONFIG_R2_ACL="private" \
      rclone copyto "$local_file" "r2:${R2_BUCKET}/${remote_key}" --quiet
  fi
}

notify_slack_backup() {
  local status="$1"
  local summary="$2"
  local webhook="${SLACK_WEBHOOK_URL:-}"
  if [[ "$status" != "success" && -n "${SLACK_ALERT_WEBHOOK_URL:-}" ]]; then
    webhook="$SLACK_ALERT_WEBHOOK_URL"
  fi
  if [[ -z "$webhook" ]]; then
    return 0
  fi
  local emoji="✅"
  [[ "$status" != "success" ]] && emoji="🚨"
  local payload
  payload=$(printf '{"text":"%s *Water Smart Bill R2 Backup (%s)* [%s]\\n%s"}' "$emoji" "$VPS_TAG" "$status" "$summary")
  curl -fsS -X POST -H 'Content-Type: application/json' -d "$payload" "$webhook" >/dev/null 2>&1 || true
}

DUMPED_COUNT=0
UPLOADED_LIST=""

for db in $BACKUP_DATABASES; do
  # Check if database exists in container before dumping
  if ! docker exec "$PG_CONTAINER_NAME" psql -U "$PG_SUPERUSER" -tAc "SELECT 1 FROM pg_database WHERE datname='${db}'" | grep -qx '1'; then
    echo "[INFO] Database '${db}' does not exist in '${PG_CONTAINER_NAME}'; skipping."
    continue
  fi

  RAW_DUMP="${WORK_DIR}/${db}_${TIMESTAMP}.dump"
  ENC_DUMP="${RAW_DUMP}.enc"
  SHA_FILE="${ENC_DUMP}.sha256"

  echo "==> Dumping database '${db}'..."
  docker exec "$PG_CONTAINER_NAME" pg_dump -U "$PG_SUPERUSER" -Fc --no-owner --no-acl "$db" > "$RAW_DUMP"

  if [[ ! -s "$RAW_DUMP" ]]; then
    notify_slack_backup "failed" "Empty dump generated for database ${db}"
    echo "[ERR] Dump file for '${db}' is empty." >&2
    exit 1
  fi

  # Verify archive TOC integrity before encrypting & uploading
  if ! docker exec -i "$PG_CONTAINER_NAME" pg_restore --list < "$RAW_DUMP" >/dev/null 2>&1; then
    notify_slack_backup "failed" "pg_restore --list integrity check failed for ${db}"
    echo "[ERR] Dump integrity check failed for '${db}'." >&2
    exit 1
  fi

  # Encrypt with AES-256-CBC + PBKDF2 (100k iterations)
  openssl enc -aes-256-cbc -salt -pbkdf2 -iter 100000 \
    -in "$RAW_DUMP" \
    -out "$ENC_DUMP" \
    -pass env:BACKUP_ENCRYPTION_PASSPHRASE

  rm -f "$RAW_DUMP"

  if command -v sha256sum >/dev/null 2>&1; then
    ( cd "$WORK_DIR" && sha256sum "$(basename "$ENC_DUMP")" > "$SHA_FILE" )
  else
    ( cd "$WORK_DIR" && shasum -a 256 "$(basename "$ENC_DUMP")" > "$SHA_FILE" )
  fi

  REMOTE_ENC_KEY="${VPS_TAG}/${DATE_PREFIX}/$(basename "$ENC_DUMP")"
  REMOTE_SHA_KEY="${VPS_TAG}/${DATE_PREFIX}/$(basename "$SHA_FILE")"

  echo "==> Uploading '${REMOTE_ENC_KEY}' to R2 bucket '${R2_BUCKET}'..."
  upload_to_r2 "$ENC_DUMP" "$REMOTE_ENC_KEY"
  upload_to_r2 "$SHA_FILE" "$REMOTE_SHA_KEY"

  rm -f "$ENC_DUMP" "$SHA_FILE"
  DUMPED_COUNT=$((DUMPED_COUNT + 1))
  UPLOADED_LIST="${UPLOADED_LIST}${db} "
done

if [[ "$DUMPED_COUNT" -eq 0 ]]; then
  echo "[INFO] No configured databases found in '${PG_CONTAINER_NAME}'; nothing uploaded."
  exit 0
fi

SUMMARY="Backed up ${DUMPED_COUNT} DB(s): ${UPLOADED_LIST}(${DATE_PREFIX}, UTC ${TIMESTAMP})"
echo "[OK] ${SUMMARY}"
notify_slack_backup "success" "$SUMMARY"
