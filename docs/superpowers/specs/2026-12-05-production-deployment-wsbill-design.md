# Production Deployment Architecture — `wsbill.tech` (Design Doc)

**Date:** 2026-12-05  
**Status:** Draft — Awaiting User Approval  
**Target Domain:** `wsbill.tech`  
**Selected Strategy:** **Approach 1 — GHCR Image Build + SSH Pull on Hostinger VPS** + Firebase Hosting (Web) + Firebase App Distribution (Mobile), dual-mode runnable via **GitHub Actions CI/CD** AND **local Bash scripts**.

---

## 1. High-Level Topology

```mermaid
flowchart LR
    UserWeb["Web Browser / LINE LIFF"] -->|"HTTPS"| FB["Firebase Hosting\napp.wsbill.tech / wsbill.tech"]
    UserMob["Flutter Android/iOS\n(Firebase App Distribution)"] -->|"HTTPS + X-Device-Id"| Caddy
    UserWeb -->|"HTTPS API"| Caddy
    UserWeb -->|"OIDC PKCE"| Caddy

    subgraph VPS["Hostinger VPS (2 vCPU, 8 GB RAM, 100 GB NVMe)"]
        Caddy["Caddy 2 (Auto-SSL Let's Encrypt)\napi.wsbill.tech & auth.wsbill.tech"]
        Go["Go Backend API (:8080)\nwater-smart-bill-backend"]
        KC["Keycloak 26 (Production Mode :8080)\nrealm: water-smart-bill"]
        Redis["Redis 7 (Internal + Password)\nJWT Blacklist + Single-Device Session"]
        Caddy -->|"api.wsbill.tech"| Go
        Caddy -->|"auth.wsbill.tech"| KC
        Go -->|"Internal HTTP Direct Grant / JWKS"| KC
        Go --> Redis
    end

    Go -->|"PostgreSQL TLS (sslmode=require)"| Supa["Supabase PostgreSQL\n(water_smart_bill + RLS)"]
    KC -->|"JDBC SSL"| Supa
```

---

## 2. Subdomain & DNS Mapping (`wsbill.tech`)

| Subdomain | DNS Type | Target | TLS / SSL |
| :--- | :--- | :--- | :--- |
| `wsbill.tech` / `app.wsbill.tech` | `A` + `TXT` (Firebase Hosting) | Firebase Hosting CDN | Firebase Auto-SSL |
| `api.wsbill.tech` | `A` | Hostinger VPS Public IPv4 | Caddy Auto-SSL (Let's Encrypt) |
| `auth.wsbill.tech` | `A` | Hostinger VPS Public IPv4 | Caddy Auto-SSL (Let's Encrypt) |

---

## 3. Component Design

### 3.1 Hostinger VPS — Backend, Keycloak, Redis (`deploy/docker-compose.prod.yml`)
- **Services (4 containers, internal bridge network `wsbill_net`):**
  1. **`caddy` (`caddy:2-alpine`):** Binds `80:80` and `443:443`. Serves `deploy/caddy/Caddyfile` routing `api.wsbill.tech -> backend:8080` and `auth.wsbill.tech -> keycloak:8080` with HSTS, security headers, and `X-Forwarded-*` headers.
  2. **`backend` (`ghcr.io/pobx/water-smart-bill-backend:${IMAGE_TAG:-latest}`):**
     - `APP_ENV=production`
     - `DATABASE_URL=${SUPABASE_DATABASE_URL}` (`sslmode=require`)
     - `REDIS_ADDR=redis:6379`, `REDIS_PASSWORD=${REDIS_PASSWORD}`
     - `KEYCLOAK_ISSUER=https://auth.wsbill.tech/realms/water-smart-bill`
     - `KEYCLOAK_JWKS_URL=http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/certs`
     - `KEYCLOAK_TOKEN_URL=http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/token`
     - `KEYCLOAK_AUDIENCE=water-api`
     - `KEYCLOAK_CLIENT_ID=water-web`
     - `CORS_ALLOWED_ORIGINS=https://wsbill.tech,https://app.wsbill.tech`
  3. **`keycloak` (`quay.io/keycloak/keycloak:26.0`):**
     - Runs in **production mode** (`start --optimized` or `start --import-realm` with `KC_PROXY_HEADERS=xforwarded`, `KC_HTTP_ENABLED=true`, `KC_HOSTNAME=https://auth.wsbill.tech`).
     - Connects to Supabase Postgres (separate schema `keycloak` or separate database via `KC_DB_URL` with `?sslmode=require`).
     - Mounts custom v0 theme (`deploy/keycloak/themes/water-smart-bill`) and production realm config (`deploy/keycloak/realm-water.prod.json` with `https://wsbill.tech/*`, `https://app.wsbill.tech/*`, `water-api-audience`, and `org-id-attribute` mappers).
  4. **`redis` (`redis:7-alpine`):** Internal only (no host port binding), `--requirepass ${REDIS_PASSWORD} --appendonly yes`.
- **VPS Bootstrap & Security:**
  - `deploy/scripts/vps-init.sh`: One-time VPS setup (install Docker + Compose plugin, configure UFW allowing only `22/tcp`, `80/tcp`, `443/tcp`, create `/opt/water-smart-bill` with `chmod 600 .env.prod`).
  - `deploy/scripts/deploy-vps.sh`: Reusable deploy script (works locally OR from GitHub Actions) that logs into GHCR, pulls the target image tag, runs `docker compose -f deploy/docker-compose.prod.yml up -d --remove-orphans`, verifies `https://api.wsbill.tech/healthz` returns `200 OK`, and supports `--rollback <tag>`.

### 3.2 Web (React) — Firebase Hosting
- **Files:**
  - `frontend-react/firebase.json`: Public dir `dist`, SPA rewrite `** -> /index.html`, immutable cache headers for `/assets/**`, `no-cache` for `/index.html`, security headers (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`).
  - `frontend-react/.firebaserc`: Configurable project ID placeholder (overridden by `FIREBASE_PROJECT_ID` in CI/script).
  - `deploy/scripts/deploy-web.sh`: Runs `npm ci && npm test && npm run build` with production `VITE_*` env vars (`https://api.wsbill.tech`, `https://auth.wsbill.tech`), then `firebase deploy --only hosting`.
- **CI/CD (`.github/workflows/deploy-web.yml`):**
  - Triggers on push to `main` (paths `frontend-react/**`) or `workflow_dispatch`.
  - Uses `FirebaseExtended/action-hosting-deploy@v0` with `FIREBASE_SERVICE_ACCOUNT`.

### 3.3 Mobile App (Flutter) — Firebase App Distribution
- **Builds on existing pipeline:** [release.sh](file:///Users/poppy.geidtiphong/Documents/workspace/homework/water-smart-bill/mobile-flutter/scripts/release.sh) and [mobile-release.yml](file:///Users/poppy.geidtiphong/Documents/workspace/homework/water-smart-bill/.github/workflows/mobile-release.yml).
- **Updates needed for `wsbill.tech`:**
  - Wire `PROD_API_URL=https://api.wsbill.tech` and `PROD_KEYCLOAK_ISSUER=https://auth.wsbill.tech/realms/water-smart-bill` into `release.sh` (`--dart-define` for `--env prod`) and `mobile-release.yml`.
  - Document one-time Android release keystore generation (`keytool`) + GitHub Secrets setup in `docs/ci-cd/production-deployment-guide.md`.

### 3.4 Backend CI/CD (`.github/workflows/deploy-backend.yml`)
- Triggers on push to `main` (paths `backend-go/**`, `deploy/**`) or `workflow_dispatch` (with optional `image_tag` for rollback).
- **Jobs:**
  1. `test-and-build`: Runs `cd backend-go && go test ./...`, builds multi-arch or `linux/amd64` Docker image, pushes `ghcr.io/pobx/water-smart-bill-backend:<sha>` and `:latest`.
  2. `deploy-vps`: SSHs into Hostinger VPS (`VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY`), pulls `<sha>`, restarts `backend` + updated compose stack, and verifies `https://api.wsbill.tech/healthz` returns `200 OK`.

---

## 4. Security Checklist (`claude-bughunter`)

- **`evidence-hygiene`:** Never commit `.env.prod`, `firebase-sa.json`, `upload-keystore.jks`, or Supabase credentials. Provide `.env.prod.example` only.
- **`hunt-cors`:** Explicit origin allowlist (`https://wsbill.tech,https://app.wsbill.tech`), never `*` with credentials.
- **`hunt-jwt` & `hunt-auth-bypass`:** Enforce `RS256`, `KEYCLOAK_AUDIENCE=water-api`, `jti` Redis blacklist, and `X-Device-Id` Single-Device verification.
- **`hunt-api-misconfig`:** Disable Swagger UI / dev demo tokens in `APP_ENV=production`; UFW blocks direct access to Redis/Keycloak/Go internal ports.
- **Zero-Storage Meter Photos:** No `/uploads` volume needed for meter photos (endpoint returns `410 Gone`).

---

## 5. Deliverables (What Will Be Created Upon Approval)

1. `deploy/caddy/Caddyfile`
2. `deploy/docker-compose.prod.yml` & `deploy/.env.prod.example`
3. `deploy/keycloak/realm-water.prod.json`
4. `deploy/scripts/vps-init.sh`, `deploy/scripts/deploy-vps.sh`, `deploy/scripts/deploy-web.sh`
5. `frontend-react/firebase.json` & `frontend-react/.firebaserc`
6. `.github/workflows/deploy-backend.yml` & `.github/workflows/deploy-web.yml`
7. Update `mobile-flutter/scripts/release.sh` & `.github/workflows/mobile-release.yml` for `https://api.wsbill.tech` / `https://auth.wsbill.tech`
8. `docs/ci-cd/production-deployment-guide.md` (step-by-step DNS, Supabase, VPS, Firebase, and GitHub Secrets checklist)
