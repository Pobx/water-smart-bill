import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

// =============================================================================
// Water Smart Bill — Phase 5 k6 Load & Chaos Verification Script
//
// Scenarios:
//   1) realistic_peak: 25 concurrent VUs (field readers + web cashiers)
//      Verifies p95 <= 10s timeout budget and 0 HTTP 500 errors.
//   2) chaos_150rps: Spike to 150 req/s to prove graceful 429 / 503 + Retry-After
//      shedding without Postgres panic or VPS OOM.
//
// Usage:
//   k6 run \
//     -e TARGET_API_URL=https://staging.api.wsbill.tech \
//     -e BEARER_TOKEN="<STAGING_JWT>" \
//     deploy/loadtest/k6-staging-load-and-chaos.js
// =============================================================================

const BASE_URL = (__ENV.TARGET_API_URL || 'https://staging.api.wsbill.tech').replace(/\/+$/, '');
const TOKEN = __ENV.BEARER_TOKEN || '';
const DEVICE_ID = __ENV.DEVICE_ID || '';
const ALLOW_NON_STAGING = (__ENV.ALLOW_NON_STAGING || 'false').toLowerCase() === 'true';

if (!ALLOW_NON_STAGING && !BASE_URL.includes('staging') && !BASE_URL.includes('localhost')) {
  throw new Error(`Safety gate: refusing to run load test against non-staging URL (${BASE_URL}). Set ALLOW_NON_STAGING=true only for synthetic test orgs.`);
}

const server500Rate = new Rate('server_500_errors');
const politeShedRate = new Rate('polite_429_503_with_retry_after');
const bundleLatency = new Trend('offline_bundle_ms');

export const options = {
  scenarios: {
    realistic_peak: {
      executor: 'ramping-vus',
      exec: 'realisticPeak',
      startVUs: 5,
      stages: [
        { duration: '30s', target: 25 },
        { duration: '2m', target: 25 },
        { duration: '30s', target: 0 },
      ],
    },
    chaos_150rps: {
      executor: 'ramping-arrival-rate',
      exec: 'chaosSpike',
      startTime: '3m10s',
      startRate: 30,
      timeUnit: '1s',
      preAllocatedVUs: 60,
      maxVUs: 200,
      stages: [
        { duration: '30s', target: 150 },
        { duration: '1m', target: 150 },
        { duration: '20s', target: 0 },
      ],
    },
  },
  thresholds: {
    server_500_errors: ['rate==0'],
    'http_req_duration{scenario:realistic_peak}': ['p(95)<10000'],
  },
};

function authHeaders(extra = {}) {
  const h = { 'Content-Type': 'application/json', ...extra };
  if (TOKEN) {
    h.Authorization = `Bearer ${TOKEN}`;
  }
  if (DEVICE_ID) {
    h['X-Device-Id'] = DEVICE_ID;
  }
  return h;
}

export function realisticPeak() {
  const healthRes = http.get(`${BASE_URL}/healthz`, { timeout: '10s' });
  server500Rate.add(healthRes.status >= 500 && healthRes.status !== 503);
  check(healthRes, { 'healthz 200': (r) => r.status === 200 });

  if (TOKEN) {
    const bundleRes = http.get(`${BASE_URL}/api/v1/tabwater/offline-bundle`, {
      headers: authHeaders(),
      timeout: '12s',
    });
    bundleLatency.add(bundleRes.timings.duration);
    server500Rate.add(bundleRes.status >= 500 && bundleRes.status !== 503);
    if (bundleRes.status === 429 || bundleRes.status === 503) {
      politeShedRate.add(Boolean(bundleRes.headers['Retry-After']));
    }
    check(bundleRes, {
      'bundle 200/304/429/503': (r) => [200, 304, 429, 503].includes(r.status),
    });

    const today = new Date().toISOString().slice(0, 10);
    const reportRes = http.get(`${BASE_URL}/api/v1/tabwater/reports/collections?from=${today}&to=${today}`, {
      headers: authHeaders(),
      timeout: '12s',
    });
    server500Rate.add(reportRes.status >= 500 && reportRes.status !== 503);
    check(reportRes, {
      'report 200/403/429/503': (r) => [200, 403, 429, 503].includes(r.status),
    });
  }

  sleep(3 + Math.random() * 2);
}

export function chaosSpike() {
  const target = TOKEN
    ? `${BASE_URL}/api/v1/tabwater/offline-bundle`
    : `${BASE_URL}/healthz`;
  const res = http.get(target, {
    headers: TOKEN ? authHeaders() : {},
    timeout: '12s',
  });
  server500Rate.add(res.status >= 500 && res.status !== 503);
  if (res.status === 429 || res.status === 503) {
    politeShedRate.add(Boolean(res.headers['Retry-After']));
  }
  check(res, {
    'no 500 panic during 150 RPS spike': (r) => r.status < 500 || r.status === 503,
  });
}
