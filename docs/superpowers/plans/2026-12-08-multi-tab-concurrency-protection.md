# Multi-Tab & Multi-Screen Concurrency Protection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement full-stack multi-tab and multi-screen concurrency protection across PostgreSQL, Go backend, and React web frontend, plus Playwright 2-Tab visual E2E evidence and Slack Artifact URL reporting.

**Architecture:** Database migration `000011` adds `version` columns, `idempotency_key` columns, and active-row `UNIQUE` indexes (`tw_invoice (org_id, meter_id_fk, inv_period_id_fk)`, `zones`, `invoice_period`). The Go backend enforces `FOR UPDATE` row locking, optional `version` optimistic locking (`409 Conflict`), `PUT /api/v1/tabwater/readings/:id`, `Idempotency-Key` deduplication, and unified `23505` -> `ErrConflict` mapping across both SQL and Memory stores. The React frontend introduces structured `ApiError`, a `BroadcastChannel` + `storage` + `visibilitychange` cross-tab sync utility, `navigator.locks` for `localStorage` offline queue, real API wiring for `useFieldReader` and `useMasterData`, and removes the `409`-swallowing `.catch()` fallback in `useFinanceCashier`.

**Tech Stack:** Go 1.24+, Echo v4, pgx/v5, PostgreSQL 16 (RLS), React 18, TypeScript, Vite, Vitest, Playwright (Chromium), GitHub Actions, Slack Block Kit (`notify-slack.sh`).

**Spec:** `docs/superpowers/specs/2026-12-08-multi-tab-concurrency-protection-design.md`

## Global Constraints

- Preserve multi-tenant `org_id` isolation and PostgreSQL RLS on every query, unique index, `ON CONFLICT` lookup, and `FOR UPDATE` lock (`hunt-idor`).
- Keep `version` (`*int64`) optional in update payloads so existing `mobile-flutter/` clients and legacy tests remain backward-compatible; always increment `version = version + 1` on successful update.
- Preserve unauthenticated/demo local fallback in React hooks strictly when `!token` so existing unit tests stay green.
- Never log raw JWTs, passwords, webhook URLs, or PII (`evidence-hygiene`).
- Keep `backend-go/db/migrations/000011_*`, `docs/database/schema.md`, `backend-go/api/openapi.yaml`, and `docs/adr/0017-*` + `docs/adr/README.md` synchronized.

## Review Focus

- **Concurrent `RecordMeterReading` with different `client_reading_id` for the same `(org_id, meter_id, period_id)`:** Only 1 request succeeds (`201`); all others receive `409 Conflict` and `owe_count` increments only once.
- **Stale `version` on `PUT /api/v1/tabwater/readings/:id` after another tab edited or paid the bill:** Returns `409 Conflict` without overwriting `currentmeter` or `last_meter_recording`.
- **`useFinanceCashier` receiving `409 Conflict` when `token` is present:** Must NOT show fake local receipt `RC-...`; must display Thai conflict alert, close modal, and call `loadData()`.
- **Two tabs writing to `offlineStore` concurrently or sequentially for the same `(meter_id, period_id)`:** Must use `navigator.locks` (with safe fallback) and upsert by `(meter_id, period_id)` while preserving `^offline-` `client_reading_id` format.
- **`PATCH /api/v1/debt-notices/:id/restore` called with empty body vs `{ "version": N }`:** Empty body must still succeed (backward-compatible), while mismatched `version` returns `409 Conflict`.

---

### Task 1: Database Migration `000011` & Schema Documentation

**Files:**
- Create: `backend-go/db/migrations/000011_multi_tab_concurrency_and_optimistic_locking.up.sql`
- Create: `backend-go/db/migrations/000011_multi_tab_concurrency_and_optimistic_locking.down.sql`
- Modify: `docs/database/schema.md`

- [ ] **Step 1:** Create `000011_multi_tab_concurrency_and_optimistic_locking.up.sql` adding:
  - `uq_tw_invoice_active_org_meter_period ON tw_invoice (org_id, meter_id_fk, inv_period_id_fk) WHERE deleted_at IS NULL`
  - `version BIGINT NOT NULL DEFAULT 1` on `tw_invoice`, `organizations`, `tw_meter_type_rate_configs`, `tw_meter_infos`, `users`, `debt_notices`, `incidents`
  - `idempotency_key VARCHAR(100) NULL` + active partial unique indexes on `debt_notices` and `incidents`
  - `uq_zones_active_org_name` on `zones (org_id, LOWER(BTRIM(zone_name))) WHERE deleted_at IS NULL`
  - `uq_invoice_period_active_org_name` on `invoice_period (org_id, LOWER(BTRIM(inv_p_name))) WHERE deleted_at IS NULL`
- [ ] **Step 2:** Create matching reversible `000011_multi_tab_concurrency_and_optimistic_locking.down.sql`.
- [ ] **Step 3:** Update `docs/database/schema.md` to document the new columns and partial unique indexes.
- [ ] **Step 4:** Commit migration and schema docs.

---

### Task 2: Backend Domain Models, DTOs, Ports & `UpdateMeterReading` Endpoint

**Files:**
- Modify: `backend-go/application/water_bill.go`
- Modify: `backend-go/application/ports/water_bill_persistence.go`
- Modify: `backend-go/application/ports/water_bill_services_port.go`
- Modify: `backend-go/application/services/water_bill_service.go`
- Modify: `backend-go/adapters/dto/water_bill_dto.go`
- Modify: `backend-go/adapters/web/rest/handler/water_bill_rest.go`
- Modify: `backend-go/adapters/web/rest/server.go`
- Test: `backend-go/adapters/memory/store_test.go`, `backend-go/test/integration/integration_test.go`

- [ ] **Step 1 (RED):** Add failing tests for:
  - `UpdateMeterReading` (`PUT /api/v1/tabwater/readings/:id`) updating an unpaid active-period invoice, incrementing `version`, recalculating bill, rejecting stale `version` (`409`), and rejecting `paid` invoice (`409`).
  - `RecordMeterReading` & `SyncOfflineReadings` rejecting duplicate `(org_id, meter_id, period_id)` with different `client_reading_id` (`409` / `DUPLICATE_PERIOD_READING`).
  - Optimistic locking `version` conflict (`409`) on `UpsertOrganization`, `UpdateRateConfig`, `SaveRateConfig`, `AssignIncident`, `ResolveIncident`, `CutMeterByDebtNotice`, `RestoreMeterByDebtNotice`.
  - Idempotency & duplicate prevention on `InsertDebtNotice` (same `Idempotency-Key` -> idempotent; overlapping active notice -> `409`), `InsertIncident` (`Idempotency-Key`), `CreateZone`, `CreatePeriod`, `CreateMeter`.
- [ ] **Step 2:** Run `cd backend-go && go test ./...` and confirm new tests fail.
- [ ] **Step 3 (GREEN):** Implement `Version` fields on domain/DTO structs, `IdempotencyKey` on `CreateDebtNotice`/`CreateIncident` DTOs (`Bind` reading `Idempotency-Key` header), `UpdateMeterReadingDTO`/`Command`, service & handler methods, and `PUT /api/v1/tabwater/readings/:id` route.
- [ ] **Step 4 (GREEN):** Implement full concurrency/version/idempotency/`23505`->`ErrConflict` logic in both `backend-go/adapters/memory/store.go` and `backend-go/adapters/sqldb/store.go`.
- [ ] **Step 5:** Add concurrent goroutine PostgreSQL integration tests to `backend-go/test/integration/postgres_rls_integration_test.go`.
- [ ] **Step 6:** Run `cd backend-go && go vet ./... && go test -race -v ./...` and confirm all pass.
- [ ] **Step 7:** Commit backend changes.

---

### Task 3: Frontend Shared Infrastructure (`ApiError`, `crossTabSync`, `offlineStore`)

**Files:**
- Modify: `frontend-react/src/shared/api/httpClient.ts`
- Create: `frontend-react/src/shared/api/httpClient.test.ts`
- Create: `frontend-react/src/shared/sync/crossTabSync.ts`
- Create: `frontend-react/src/shared/sync/crossTabSync.test.ts`
- Modify: `frontend-react/src/shared/types/waterSmartBill.ts`
- Modify: `frontend-react/src/features/offline/offlineStore.ts`
- Modify: `frontend-react/src/features/offline/offlineStore.test.ts`

- [ ] **Step 1 (RED):** Write failing unit tests for `ApiError` (`ProblemDetail` parsing, `isConflictError`, `Idempotency-Key` header), `crossTabSync` (`BroadcastChannel`, `storage` fallback, `visibilitychange` refresh, ignoring self `sourceTabId`), and `offlineStore` (`navigator.locks`, upsert by `(meter_id, period_id)`, preserving `^offline-` `client_reading_id`).
- [ ] **Step 2:** Run Vitest on those test files and confirm failure.
- [ ] **Step 3 (GREEN):** Implement `ApiError` & `idempotencyKey` in `httpClient.ts`, `crossTabSync.ts`, `version?: number` fields on shared types, and locked upsert in `offlineStore.ts`.
- [ ] **Step 4:** Run `cd frontend-react && npm test` and verify all pass.
- [ ] **Step 5:** Commit shared frontend infrastructure.

---

### Task 4: Frontend Finance Cashier & Field Reader Multi-Tab Protection

**Files:**
- Modify: `frontend-react/src/features/finance-cashier/financeCashierApi.ts`
- Modify: `frontend-react/src/features/finance-cashier/useFinanceCashier.ts`
- Create: `frontend-react/src/features/finance-cashier/useFinanceCashier.test.tsx`
- Modify: `frontend-react/src/features/field-reader/fieldReaderApi.ts`
- Modify: `frontend-react/src/features/field-reader/useFieldReader.ts`
- Modify: `frontend-react/src/features/field-reader/FieldReaderScreen.tsx`
- Modify: `frontend-react/src/features/field-reader/fieldReaderCamera.test.tsx`

- [ ] **Step 1 (RED):** Write failing unit tests for:
  - `useFinanceCashier`: when `token` is provided and `payInvoice` returns `409 Conflict`, error banner shows Thai conflict message, NO fake `RC-...` receipt modal opens, and `loadData()` is called; when `token` is absent, local demo fallback still works.
  - `useFieldReader`: when `token` is provided and online, `handleRecordReadingAndOpenBluetooth` calls `POST /api/v1/tabwater/readings` (and `PUT /api/v1/tabwater/readings/:id` with `version` in edit mode), surfaces `409 Conflict` alert + refreshes, and `handleSyncOfflineQueue` calls `POST /api/v1/tabwater/readings/sync`.
- [ ] **Step 2:** Run targeted Vitest tests and confirm failure.
- [ ] **Step 3 (GREEN):** Implement `useFinanceCashier` & `useFieldReader` + `FieldReaderScreen` (`isSubmitting` button disable + `readingError` alert banner) + `useCrossTabSync` wiring.
- [ ] **Step 4:** Run `cd frontend-react && npm test` and confirm all pass.
- [ ] **Step 5:** Commit cashier & field-reader changes.

---

### Task 5: Frontend Tariffs, Master Data, Debt Management & Incidents Multi-Tab Protection

**Files:**
- Modify: `frontend-react/src/features/tariffs-meters/tariffsMetersApi.ts`
- Modify: `frontend-react/src/features/tariffs-meters/useTariffsMeters.ts`
- Create: `frontend-react/src/features/master-data/masterDataApi.ts`
- Modify: `frontend-react/src/features/master-data/useMasterData.ts`
- Modify: `frontend-react/src/features/master-data/MasterDataScreen.tsx`
- Modify: `frontend-react/src/app/App.tsx`
- Modify: `frontend-react/src/e2e/__snapshots__/golden.test.tsx.snap`
- Modify: `frontend-react/src/features/debt-management/debtManagementApi.ts`
- Modify: `frontend-react/src/features/debt-management/useDebtManagement.ts`
- Modify: `frontend-react/src/features/debt-management/CreateDebtNoticeModal.tsx`
- Modify: `frontend-react/src/features/debt-management/MeterCutScreen.tsx`
- Modify: `frontend-react/src/features/incidents/incidentsApi.ts`
- Modify: `frontend-react/src/features/incidents/useIncidents.ts`
- Modify: `frontend-react/src/features/liff-portal/liffPortalApi.ts`
- Modify: `frontend-react/src/features/liff-portal/ReportIncidentForm.tsx`
- Modify: `frontend-react/src/features/incidents/IncidentDetailModal.tsx`
- Create: `frontend-react/src/features/tariffs-meters/useTariffsMeters.conflict.test.tsx`

- [ ] **Step 1 (RED):** Add unit tests verifying `version` passing, `Idempotency-Key` sending, `409 Conflict` alert + reload, and `broadcastDomainChange` across `useTariffsMeters`, `useMasterData`, `useDebtManagement`, and `useIncidents`.
- [ ] **Step 2:** Run Vitest and confirm failure.
- [ ] **Step 3 (GREEN):** Implement optimistic locking (`version`), `Idempotency-Key`, `409` handling, `useCrossTabSync`, `MasterDataScreen` `"บันทึกข้อมูล อบต."` button + alert banner, pass `auth.jwtToken` in `App.tsx`, and regenerate `golden.test.tsx.snap`.
- [ ] **Step 4:** Run `cd frontend-react && npm test && npm run build` and confirm all pass.
- [ ] **Step 5:** Commit feature changes.

---

### Task 6: Playwright 2-Tab E2E Visual Evidence, Staging Smoke `409` Checks & Slack Artifact Link

**Files:**
- Modify: `frontend-react/e2e/full_e2e_suite.py`
- Modify: `deploy/scripts/smoke-test-server.sh`
- Modify: `deploy/scripts/notify-slack.sh`
- Modify: `.github/workflows/deploy-web.yml`

- [ ] **Step 1:** Add 2-Tab Playwright E2E test cases (`TC-MULTI-01`..`03`) in `frontend-react/e2e/full_e2e_suite.py` using two real pages (`tab1`, `tab2`) in the same Chromium context (with `record_video_dir` enabled) covering Cashier 2-Tab conflict/sync, Field Reader 2-Tab reading/edit conflict, and Rate Config / Master Data 2-Tab optimistic locking, saving screenshots and WebM videos to `E2E_OUT_DIR`.
- [ ] **Step 2:** Add Staging API `409` concurrency/version checks to `deploy/scripts/smoke-test-server.sh`.
- [ ] **Step 3:** Enhance `deploy/scripts/notify-slack.sh` (`smoke:success` & `smoke:failed`) to accept `ARTIFACT_URL` and render a direct `"View Evidence Artifacts"` button linking to the GitHub Actions Artifact URL (falling back to `${RUN_URL}#artifacts`).
- [ ] **Step 4:** Update `.github/workflows/deploy-web.yml` to capture `steps.upload_e2e_artifacts.outputs.artifact-url` and pass `ARTIFACT_URL` into `notify-slack`.
- [ ] **Step 5:** Verify `notify-slack.sh --type smoke --status success --dry-run` outputs valid Block Kit JSON with the artifact button, and verify `python3 -m py_compile frontend-react/e2e/full_e2e_suite.py`.
- [ ] **Step 6:** Commit E2E, smoke, and Slack workflow changes.

---

### Task 7: OpenAPI, ADR 0017, Security Audit, Full Verification & Autonomous Git Integration

**Files:**
- Modify: `backend-go/api/openapi.yaml`
- Create: `docs/adr/0017-multi-tab-concurrency-and-optimistic-locking.md`
- Modify: `docs/adr/README.md`

- [ ] **Step 1:** Update `backend-go/api/openapi.yaml` with `version`, `Idempotency-Key`, `409 Conflict`, and `PUT /api/v1/tabwater/readings/:id`.
- [ ] **Step 2:** Write `docs/adr/0017-multi-tab-concurrency-and-optimistic-locking.md` following `docs/adr/template.md` and register it in `docs/adr/README.md`.
- [ ] **Step 3:** Run full verification suite:
  - `cd backend-go && go vet ./... && go test -race -v ./...`
  - `cd frontend-react && npm test && npm run build`
  - `bash -n deploy/scripts/smoke-test-server.sh deploy/scripts/notify-slack.sh`
  - Evidence hygiene grep check (zero hardcoded tokens/passwords/webhooks in diff).
- [ ] **Step 4:** Commit, push `feat/multi-tab-concurrency-protection`, merge into `main`, push `main` to `origin`, and trigger/monitor Staging CI/CD + E2E + Slack notification so the user receives the live GitHub Actions Artifact link in Slack.
