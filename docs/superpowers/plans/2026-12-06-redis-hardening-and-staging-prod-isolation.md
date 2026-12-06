# Implementation Plan: Redis 3-Layer Hardening + Staging/Prod Full Isolation (VPS & Firebase Multi-Site)

> **Date:** 2026-12-06  
> **Target Infrastructure:** Hostinger VPS (2 vCPU AMD EPYC, 8 GB RAM, 100 GB NVMe), Supabase (2 separate projects: Prod & Staging), Firebase Hosting Multi-Site (`water-smart-bill` & `water-smart-bill-staging`)  
> **Related Docs:** `tmp/firebase-multisite-plan.md`, `docs/adr/0004-keycloak-oidc-redis-jwt-blacklist-and-tailwind-theme.md`

---

## Architecture Summary

| Layer | Production (`prod`) | Staging (`staging`) |
| :--- | :--- | :--- |
| **Web (Firebase Hosting)** | `https://app.wsbill.tech` (Site: `water-smart-bill`) | `https://staging.wsbill.tech` (Site: `water-smart-bill-staging`) |
| **API (VPS via Shared Caddy)** | `https://api.wsbill.tech` → `wsbill-prod-backend:8080` | `https://staging.api.wsbill.tech` → `wsbill-staging-backend:8080` |
| **Auth (VPS via Shared Caddy)** | `https://auth.wsbill.tech` → `wsbill-prod-keycloak:8080` | `https://staging.auth.wsbill.tech` → `wsbill-staging-keycloak:8080` |
| **Redis (Internal Only)** | `wsbill-prod-redis` (`redis_net`, `internal: true`, ACL + `volatile-ttl`) | `wsbill-staging-redis` (`redis_net`, `internal: true`, ACL + `volatile-ttl`) |
| **Database** | Supabase Prod (`deploy/.env.prod`) | Supabase Staging (`deploy/.env.staging`) |

### Redis 3-Layer Defense-in-Depth
1. **Network Isolation:** Each stack has its own `redis_net` (`internal: true`) shared strictly between `backend` and `redis`. Neither `caddy` nor `keycloak` can route to `redis:6379`.
2. **Authentication + Least-Privilege ACL + Eviction Policy:**
   - `user default off`
   - `user backend on >$REDIS_PASSWORD ~blacklist:* ~active_session:* +ping +get +setex +exists +del`
   - Blocks `FLUSHALL`, `FLUSHDB`, `CONFIG`, `SHUTDOWN`, `DEBUG`, `EVAL`, and keyspace outside `blacklist:*` / `active_session:*`.
   - `--maxmemory 256mb --maxmemory-policy volatile-ttl --appendonly yes`.
3. **Go Redis Client (`github.com/redis/go-redis/v9`):**
   - Replaces raw TCP RESP strings with pooled `go-redis/v9` client (`REDIS_ADDR`, `REDIS_USER`, `REDIS_PASSWORD`, timeouts).
   - Preserves thread-safe in-memory fallback when `REDIS_ADDR == ""` (unit tests / non-Docker local).

---

## Phase 0: Manual Prerequisites (User Actions Before Merge)

1. **DNS (`wsbill.tech`):**
   - `A` `staging` → `199.36.158.100` (Firebase Hosting — already configured)
   - `A` `staging.api` → `<Hostinger VPS IP>`
   - `A` `staging.auth` → `<Hostinger VPS IP>`
2. **Supabase Staging Project:**
   - Create separate Supabase project for Staging.
   - Run once in Supabase SQL Editor: `CREATE SCHEMA IF NOT EXISTS keycloak;`
   - Copy Session Pooler (`:5432`) connection details.
3. **Hostinger VPS (`/opt/water-smart-bill/deploy/`):**
   - Create `deploy/.env.staging` (`chmod 600`) with Staging Supabase URL, Staging Keycloak DB/Admin, `REDIS_PASSWORD` (`openssl rand -hex 24`), `KEYCLOAK_PUBLIC_URL=https://staging.auth.wsbill.tech`, `CORS_ALLOWED_ORIGINS=https://staging.wsbill.tech,https://water-smart-bill-staging.web.app`.
   - Add `REDIS_PASSWORD` (`openssl rand -hex 24`, different password from staging) and `KEYCLOAK_PUBLIC_URL=https://auth.wsbill.tech` to `deploy/.env.prod`.

---

## Phase 1: Go Backend `go-redis/v9` Migration & Tests
**Branch:** `feat/redis-hardening-and-staging-prod-isolation`

- **Task 1.1:** Add `github.com/redis/go-redis/v9` to `backend-go/go.mod`.
- **Task 1.2:** Refactor `backend-go/adapters/blacklist/blacklist.go` and `backend-go/adapters/session/session_registry.go` to accept `Options` (or `NewStoreWithAuth(addr, username, password)` while keeping `NewStore(addr)` backward-compatible) backed by `*redis.Client` with connection pool + 1.5s dial/read/write timeouts + automatic in-memory fallback.
- **Task 1.3:** Update `backend-go/cmd/api/main.go` to read `REDIS_ADDR`, `REDIS_USER` (default `backend` when `REDIS_PASSWORD != ""`), and `REDIS_PASSWORD`.
- **Task 1.4:** Update `backend-go/adapters/blacklist/blacklist_test.go` and `backend-go/adapters/session/session_registry_test.go` (TDD) to test Redis auth, command execution, and fallback behavior. Run `cd backend-go && go test -race -v ./...`.

---

## Phase 2: VPS Multi-Stack Docker Compose (Shared Caddy + Prod + Staging) & Redis ACL
- **Task 2.1:** Create `deploy/docker-compose.proxy.yml` (Shared Caddy on `80`/`443` + external `wsbill_proxy_net`).
- **Task 2.2:** Update `deploy/caddy/Caddyfile` to proxy all 4 domains (`api.wsbill.tech`, `auth.wsbill.tech`, `staging.api.wsbill.tech`, `staging.auth.wsbill.tech`).
- **Task 2.3:** Create `deploy/docker-compose.stack.yml` parameterized by `STACK_ENV` (`prod` / `staging`) with isolated `redis_net` (`internal: true`), Redis ACL (`default off`, `backend` least-privilege), and `volatile-ttl`.
- **Task 2.4:** Update `deploy/.env.prod.example` and add `deploy/.env.staging.example`.
- **Task 2.5:** Update `deploy/scripts/deploy-vps.sh` to accept `--env <staging|prod>` (default `staging`), create `wsbill_proxy_net`, start Shared Caddy, deploy stack `-p wsbill-${TARGET_ENV}`, run healthcheck on `https://staging.api.wsbill.tech/healthz` or `https://api.wsbill.tech/healthz`, and pass `ENV_FILE` to `reconcile-keycloak-prod.sh`.
- **Task 2.6:** Update `deploy/scripts/reconcile-keycloak-prod.sh` to also reconcile `water-web` `redirectUris` and `webOrigins` from `WEB_PUBLIC_URL` / `CORS_ALLOWED_ORIGINS`.
- **Task 2.7:** Update `.github/workflows/deploy-backend.yml` to pass `--env "${{ github.event.inputs.target_env || 'staging' }}"`.

---

## Phase 3: Firebase Hosting Multi-Site & Mobile CI/CD Environment Alignment
- **Task 3.1:** Update `frontend-react/.firebaserc` (`prod` → `water-smart-bill`, `staging` → `water-smart-bill-staging`) and `frontend-react/firebase.json` (array of 2 hosting targets with identical security headers & cache rules).
- **Task 3.2:** Update `.github/workflows/deploy-web.yml` to deploy `--only "hosting:${TARGET_ENV}"`, inject `staging.api.wsbill.tech` / `staging.auth.wsbill.tech` for `staging` and `api.wsbill.tech` / `auth.wsbill.tech` for `prod`, and send environment-matched Slack URLs.
- **Task 3.3:** Update `.github/workflows/mobile-release.yml` so `staging` mobile builds default to `https://staging.api.wsbill.tech` and `https://staging.auth.wsbill.tech/realms/water-smart-bill`.

---

## Phase 4: ADR, Local Docker Sync & Verification
- **Task 4.1:** Write `docs/adr/0013-redis-hardening-and-staging-prod-isolation.md` (following `docs/adr/template.md`) and update `docs/adr/README.md`.
- **Task 4.2:** Run full verification:
  - `cd backend-go && go test -race -v ./...`
  - `cd frontend-react && npm test && npm run build`
  - `bash -n deploy/scripts/deploy-vps.sh deploy/scripts/reconcile-keycloak-prod.sh`
  - Validate `docker compose` YAML syntax (`docker compose -f deploy/docker-compose.proxy.yml config`, `docker compose -f deploy/docker-compose.stack.yml config`).
- **Task 4.3:** Push branch; merge to `main` once user confirms Phase 0 (DNS + Supabase Staging + `.env.staging`/`.env.prod` on VPS) is ready.
