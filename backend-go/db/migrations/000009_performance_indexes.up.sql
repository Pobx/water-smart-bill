-- 000009_performance_indexes.up.sql
-- Performance indexes for high-concurrency reading sync, offline bundle arrears,
-- collection reports, and resident LIFF portal lookups.

CREATE INDEX IF NOT EXISTS idx_tw_invoice_org_period_active
  ON tw_invoice (org_id, inv_period_id_fk)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_tw_invoice_org_meter_status_active
  ON tw_invoice (org_id, meter_id_fk, status)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_tw_invoice_org_paid_at_active
  ON tw_invoice (org_id, paid_at DESC)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_tw_meter_infos_org_zone_active
  ON tw_meter_infos (org_id, undertake_zone_id)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_tw_meter_infos_user_org_active
  ON tw_meter_infos (user_id, org_id)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_users_org_line_user_id_active
  ON users (org_id, line_user_id)
  WHERE deleted_at IS NULL AND line_user_id <> '';
