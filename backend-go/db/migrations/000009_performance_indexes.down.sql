-- 000009_performance_indexes.down.sql

DROP INDEX IF EXISTS idx_users_org_line_user_id_active;
DROP INDEX IF EXISTS idx_tw_meter_infos_user_org_active;
DROP INDEX IF EXISTS idx_tw_meter_infos_org_zone_active;
DROP INDEX IF EXISTS idx_tw_invoice_org_paid_at_active;
DROP INDEX IF EXISTS idx_tw_invoice_org_meter_status_active;
DROP INDEX IF EXISTS idx_tw_invoice_org_period_active;
