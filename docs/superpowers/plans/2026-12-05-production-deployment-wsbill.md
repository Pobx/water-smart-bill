# Production Deployment (`wsbill.tech`) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver complete, production-ready deployment configs, bash scripts, and GitHub Actions CI/CD workflows for `wsbill.tech` (Web on Firebase Hosting, Mobile on Firebase App Distribution, Backend + Keycloak + Redis on Hostinger VPS connected to Supabase Postgres).

**Architecture:** Caddy 2 terminates TLS (Let's Encrypt Auto-SSL) on Hostinger VPS for `api.wsbill.tech` and `auth.wsbill.tech`, proxying to Go Backend (pulled from GHCR) and Keycloak 26 (production mode), both connected over TLS to Supabase Postgres (Session Pooler port 5432, `keycloak` schema separated from `public`). React Web builds `dist/config.js` (`window.__APP_CONFIG__`) and deploys to Firebase Hosting (`app.wsbill.tech`, project `water-smart-bill`). Flutter Mobile uses existing Fastlane/Firebase App Distribution pipeline updated with `wsbill.tech` production URLs.

**Tech Stack:** Docker Compose v2, Caddy 2, GHCR (`ghcr.io`), Keycloak 26, Redis 7, Supabase PostgreSQL, Firebase Hosting, Firebase App Distribution, GitHub Actions, Bash (POSIX/macOS bash 3.2 compatible).

**Spec:** `docs/superpowers/specs/2026-12-05-production-deployment-wsbill-design.md`

---

- [x] **Task 1:** Create VPS production stack (`deploy/caddy/Caddyfile`, `deploy/docker-compose.prod.yml`, `deploy/.env.prod.example`, `deploy/keycloak/realm-water.prod.json`)
- [x] **Task 2:** Create reusable Bash scripts (`deploy/scripts/vps-init.sh`, `deploy/scripts/deploy-vps.sh`, `deploy/scripts/deploy-web.sh`) and Firebase Hosting configs (`frontend-react/firebase.json`, `frontend-react/.firebaserc`)
- [x] **Task 3:** Create GitHub Actions CI/CD workflows (`.github/workflows/deploy-backend.yml`, `.github/workflows/deploy-web.yml`) and update Flutter production env (`mobile-flutter/app/env/server.example.json`, `mobile-flutter/scripts/release.sh`, `.github/workflows/mobile-release.yml`)
- [x] **Task 4:** Write complete step-by-step guide (`docs/ci-cd/production-deployment-guide.md`) and run all verification checks (`bash -n`, `docker compose config`, `jq`, `go test`, `npm test`)
