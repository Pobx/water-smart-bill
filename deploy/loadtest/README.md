# Phase 5 Load & Chaos Verification (`k6`)

Run **after** Sprint 3 VPS Postgres 16 + Shared Keycloak 3 Realms deployment is live on Staging:

```bash
# 1. Obtain a Staging access token with device_id (never commit or log tokens)
K6_DEVICE_ID="k6-loadtest-local"
TOKEN="$(curl -fsS -X POST https://staging.api.wsbill.tech/api/v1/auth/login \
  -H 'Content-Type: application/json' \
  -H "X-Device-Id: ${K6_DEVICE_ID}" \
  -d "{\"username\":\"qa_automate_admin\",\"password\":\"${STAGING_TEST_PASSWORD}\",\"device_id\":\"${K6_DEVICE_ID}\"}" | jq -r '.access_token')"

# 2. Execute Realistic Peak + 150 RPS Chaos Test
k6 run \
  -e TARGET_API_URL=https://staging.api.wsbill.tech \
  -e BEARER_TOKEN="$TOKEN" \
  -e DEVICE_ID="$K6_DEVICE_ID" \
  deploy/loadtest/k6-staging-load-and-chaos.js
```

> **CI Automation:** This test runs automatically after `post-deploy-smoke` on every Staging deployment in `.github/workflows/deploy-backend.yml` (`post-deploy-loadtest` job), uploads `k6-summary.json` as an artifact, and posts the summary to GitHub Step Summary and Slack. Use `skip_loadtest: true` on `workflow_dispatch` only for emergency hotfixes.

## Pass Criteria & VPS Sizing Gate (KVM 2 -> KVM 4)
- `server_500_errors == 0` (no panics or DB pool exhaustion)
- `http_req_duration{scenario:realistic_peak} p(95) <= 10000ms` (strict `<= 10s` Timeout Budget)
- During `chaos_150rps`, shed requests return `429` / `503` with `Retry-After` header
- Monitor VPS CPU & RAM (`docker stats --no-stream`): if KVM 2 (`2 vCPU / 8 GB`) sustains `CPU > 80%` or misses `p95 <= 10s` under 3-site load, upgrade Production VPS to **Hostinger KVM 4 (`4 vCPU / 16 GB RAM`)** and bump `PG_SHARED_BUFFERS=3GB`, `PG_EFFECTIVE_CACHE_SIZE=10GB`, `PG_MAX_CONNECTIONS=150`, `DB_MAX_CONNS=12`, `KC_DB_POOL_MAX_SIZE=25`.
