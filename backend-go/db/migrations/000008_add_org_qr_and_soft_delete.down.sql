-- 000008_add_org_qr_and_soft_delete.down.sql
DROP INDEX IF EXISTS idx_tw_invoice_active_org_status;
DROP INDEX IF EXISTS uq_rate_tiers_active_order;

ALTER TABLE organizations
  DROP COLUMN IF EXISTS qr_payment_mode,
  DROP COLUMN IF EXISTS qr_biller_id,
  DROP COLUMN IF EXISTS qr_promptpay_id,
  DROP COLUMN IF EXISTS qr_merchant_name,
  DROP COLUMN IF EXISTS payment_due_days,
  DROP COLUMN IF EXISTS deleted_at;

ALTER TABLE zones                      DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE subzones                   DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE users                      DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE tw_meter_types             DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE tw_meter_type_rate_configs DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE tw_meter_type_rate_tiers   DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE invoice_period             DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE tw_meter_infos             DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE tw_invoice                 DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE tw_meter_routes            DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE debt_notices               DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE incidents                  DROP COLUMN IF EXISTS deleted_at;
