-- 000008_add_org_qr_and_soft_delete.up.sql
-- 1. Organization QR Code Payment configuration (Multi-tenant, default 'none' = hidden on receipts)
ALTER TABLE organizations
  ADD COLUMN IF NOT EXISTS qr_payment_mode  VARCHAR(32) NOT NULL DEFAULT 'none'
    CHECK (qr_payment_mode IN ('none', 'promptpay_tag30', 'promptpay_tag29', 'bot_bill_payment')),
  ADD COLUMN IF NOT EXISTS qr_biller_id     VARCHAR(20) NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS qr_promptpay_id  VARCHAR(20) NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS qr_merchant_name VARCHAR(64) NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS payment_due_days INTEGER     NOT NULL DEFAULT 15
    CHECK (payment_due_days BETWEEN 1 AND 90);

-- 2. Enforce Soft Delete (deleted_at) across all core domain tables (no hard deletes)
ALTER TABLE organizations               ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE zones                       ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE subzones                    ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE users                       ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE tw_meter_types              ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE tw_meter_type_rate_configs  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE tw_meter_type_rate_tiers    ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE invoice_period              ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE tw_meter_infos              ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE tw_invoice                  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE tw_meter_routes             ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE debt_notices                ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;
ALTER TABLE incidents                   ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;

-- Replace full unique constraint on rate tiers with partial unique index (active rows only)
-- so soft-deleted tiers remain archived without blocking new tier_order inserts.
ALTER TABLE tw_meter_type_rate_tiers
  DROP CONSTRAINT IF EXISTS tw_meter_type_rate_tiers_meter_type_rate_config_id_tier_ord_key;
CREATE UNIQUE INDEX IF NOT EXISTS uq_rate_tiers_active_order
  ON tw_meter_type_rate_tiers (meter_type_rate_config_id, tier_order)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_tw_invoice_active_org_status
  ON tw_invoice (org_id, status)
  WHERE deleted_at IS NULL;
