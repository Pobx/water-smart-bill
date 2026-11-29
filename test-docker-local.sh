#!/usr/bin/env bash
# Water Smart Bill — One-click Docker Desktop Local Startup & Smoke Test (macOS / Linux / Git Bash)
# Usage:
#   ./test-docker-local.sh           # Start/update stack + verify DB migrations & API smoke tests
#   ./test-docker-local.sh rebuild   # Clean volumes, rebuild --no-cache, start + verify
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-up}"
PG_USER="${POSTGRES_USER:-water}"
PG_DB="${POSTGRES_DB:-water_smart_bill}"
API_BASE="${API_BASE:-http://localhost:8080}"
WEB_BASE="${WEB_BASE:-http://localhost}"

echo "============================================================"
echo "  Water Smart Bill — Local Docker Startup & Verification"
echo "============================================================"

# 1) Start full stack via docker-up.sh
if [ "$MODE" = "rebuild" ]; then
  ./docker-up.sh rebuild
else
  ./docker-up.sh up
fi

# 2) Wait for Backend /healthz
echo ""
echo "[1/3] Waiting for Backend API ($API_BASE/healthz)..."
READY=0
for _ in $(seq 1 30); do
  if curl -fsS "$API_BASE/healthz" >/dev/null 2>&1; then
    READY=1
    break
  fi
  sleep 2
done
if [ "$READY" -ne 1 ]; then
  echo "[FAIL] Backend did not become healthy in time. Check logs: ./docker-up.sh logs"
  exit 1
fi
echo "[PASS] Backend /healthz is OK"

# 3) Verify PostgreSQL migrations & new tables (000004 - 000007)
echo ""
echo "[2/3] Verifying PostgreSQL tables (000001 - 000007)..."
REQUIRED_TABLES=("tw_meter_routes" "payment_batches" "debt_notices" "incidents")
for tbl in "${REQUIRED_TABLES[@]}"; do
  EXISTS=$(docker exec water-postgres psql -U "$PG_USER" -d "$PG_DB" -tAc "SELECT to_regclass('public.$tbl');" | tr -d '[:space:]')
  if [ "$EXISTS" != "$tbl" ]; then
    echo "[FAIL] Missing table: $tbl"
    exit 1
  fi
  echo "  [PASS] Table exists: $tbl"
done

# 4) Smoke-test Gateway & Backend endpoints
echo ""
echo "[3/3] Running HTTP smoke tests..."
check_status() {
  local label="$1"
  local url="$2"
  local expected="$3"
  local auth_header="${4:-}"
  local code
  if [ -n "$auth_header" ]; then
    code=$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: $auth_header" "$url")
  else
    code=$(curl -s -o /dev/null -w "%{http_code}" "$url")
  fi
  if [ "$code" != "$expected" ]; then
    echo "  [FAIL] $label ($url) -> HTTP $code (expected $expected)"
    exit 1
  fi
  echo "  [PASS] $label -> HTTP $code"
}

check_status "Gateway Web UI" "$WEB_BASE/" "200"
check_status "Backend Healthz" "$API_BASE/healthz" "200"
check_status "Protected route rejects unauth" "$API_BASE/api/v1/tabwater/meter-routes" "401"
check_status "Admin Meter Routes" "$API_BASE/api/v1/tabwater/meter-routes" "200" "Bearer demo-jwt-role-admin-smoke"
check_status "Staff Readings Status" "$API_BASE/api/v1/tabwater/readings?status=pending" "200" "Bearer demo-jwt-role-tabwater_staff-smoke"
check_status "Admin Debt Notices" "$API_BASE/api/v1/debt-notices" "200" "Bearer demo-jwt-role-admin-smoke"
check_status "Finance Collection Report (date range)" "$API_BASE/api/v1/tabwater/reports/collections?from=2026-01-01&to=2026-12-31" "200" "Bearer demo-jwt-role-finance_staff-smoke"
check_status "Staff Incidents List" "$API_BASE/api/v1/incidents" "200" "Bearer demo-jwt-role-tabwater_staff-smoke"

echo ""
echo "============================================================"
echo "  [ALL PASS] ระบบพร้อมทดสอบแล้ว!"
echo "  - Web App:        $WEB_BASE"
echo "  - Backend API:    $API_BASE"
echo "  - Swagger UI:     $API_BASE/swagger/index.html"
echo "  - Keycloak Admin: http://localhost:8081 (admin / admin)"
echo "============================================================"
