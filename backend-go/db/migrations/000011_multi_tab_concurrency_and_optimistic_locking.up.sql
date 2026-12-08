-- 000011_multi_tab_concurrency_and_optimistic_locking.up.sql
-- Multi-tab & multi-screen concurrency protection:
-- 1. Prevent duplicate active invoices per (org_id, meter_id_fk, inv_period_id_fk)
-- 2. Add optimistic locking version columns to mutable domain tables
-- 3. Add idempotency_key + active unique indexes on debt_notices, incidents, zones, invoice_period

-- 1. Prevent duplicate invoices for the same meter within the same billing period
CREATE UNIQUE INDEX IF NOT EXISTS uq_tw_invoice_active_org_meter_period
  ON tw_invoice (org_id, meter_id_fk, inv_period_id_fk)
  WHERE deleted_at IS NULL;

-- 2. Optimistic locking version columns
ALTER TABLE tw_invoice                  ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE organizations               ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE tw_meter_type_rate_configs  ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE tw_meter_infos              ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE users                       ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE debt_notices                ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE incidents                   ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;

-- 3. Idempotency keys & master-data uniqueness (multi-tenant org_id scoped)
ALTER TABLE debt_notices ADD COLUMN IF NOT EXISTS idempotency_key VARCHAR(100) NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_debt_notices_active_org_idempotency
  ON debt_notices (org_id, idempotency_key)
  WHERE deleted_at IS NULL AND idempotency_key IS NOT NULL;

ALTER TABLE incidents ADD COLUMN IF NOT EXISTS idempotency_key VARCHAR(100) NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_incidents_active_org_idempotency
  ON incidents (org_id, idempotency_key)
  WHERE deleted_at IS NULL AND idempotency_key IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_zones_active_org_name
  ON zones (org_id, LOWER(BTRIM(zone_name)))
  WHERE deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_invoice_period_active_org_name
  ON invoice_period (org_id, LOWER(BTRIM(inv_p_name)))
  WHERE deleted_at IS NULL;
