-- 000010_fix_rate_tier_constraint_sequences_and_indexes.down.sql
DROP INDEX IF EXISTS idx_tw_meter_infos_org_route_active;
DROP INDEX IF EXISTS idx_incidents_org_reporter_active;
DROP INDEX IF EXISTS idx_debt_notices_org_user_active;
DROP INDEX IF EXISTS idx_debt_notices_org_status_active;
