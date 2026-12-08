-- 000011_multi_tab_concurrency_and_optimistic_locking.down.sql

DROP INDEX IF EXISTS uq_invoice_period_active_org_name;
DROP INDEX IF EXISTS uq_zones_active_org_name;
DROP INDEX IF EXISTS uq_incidents_active_org_idempotency;
DROP INDEX IF EXISTS uq_debt_notices_active_org_idempotency;
DROP INDEX IF EXISTS uq_tw_invoice_active_org_meter_period;

ALTER TABLE incidents                   DROP COLUMN IF EXISTS idempotency_key;
ALTER TABLE debt_notices                DROP COLUMN IF EXISTS idempotency_key;

ALTER TABLE incidents                   DROP COLUMN IF EXISTS version;
ALTER TABLE debt_notices                DROP COLUMN IF EXISTS version;
ALTER TABLE users                       DROP COLUMN IF EXISTS version;
ALTER TABLE tw_meter_infos              DROP COLUMN IF EXISTS version;
ALTER TABLE tw_meter_type_rate_configs  DROP COLUMN IF EXISTS version;
ALTER TABLE organizations               DROP COLUMN IF EXISTS version;
ALTER TABLE tw_invoice                  DROP COLUMN IF EXISTS version;
