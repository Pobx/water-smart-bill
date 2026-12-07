-- 000010_fix_rate_tier_constraint_sequences_and_indexes.up.sql
-- 1. Drop legacy full unique constraint on tw_meter_type_rate_tiers that 000008 missed
--    due to a mismatched constraint name, allowing soft-delete partial unique index
--    uq_rate_tiers_active_order to work as intended.
ALTER TABLE tw_meter_type_rate_tiers
  DROP CONSTRAINT IF EXISTS tier_order_unique_per_config;

CREATE UNIQUE INDEX IF NOT EXISTS uq_rate_tiers_active_order
  ON tw_meter_type_rate_tiers (meter_type_rate_config_id, tier_order)
  WHERE deleted_at IS NULL;

-- 2. Synchronize identity sequences for all tables seeded with explicit IDs in 000001
--    so new inserts never collide with seed rows (SQLSTATE 23505).
SELECT setval(
  pg_get_serial_sequence('organizations', 'id'),
  COALESCE((SELECT MAX(id) FROM organizations), 1),
  (SELECT MAX(id) FROM organizations) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('zones', 'id'),
  COALESCE((SELECT MAX(id) FROM zones), 1),
  (SELECT MAX(id) FROM zones) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('subzones', 'id'),
  COALESCE((SELECT MAX(id) FROM subzones), 1),
  (SELECT MAX(id) FROM subzones) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('users', 'id'),
  COALESCE((SELECT MAX(id) FROM users), 1),
  (SELECT MAX(id) FROM users) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('tw_pricing_types', 'id'),
  COALESCE((SELECT MAX(id) FROM tw_pricing_types), 1),
  (SELECT MAX(id) FROM tw_pricing_types) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('tw_meter_types', 'id'),
  COALESCE((SELECT MAX(id) FROM tw_meter_types), 1),
  (SELECT MAX(id) FROM tw_meter_types) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('tw_meter_type_rate_configs', 'id'),
  COALESCE((SELECT MAX(id) FROM tw_meter_type_rate_configs), 1),
  (SELECT MAX(id) FROM tw_meter_type_rate_configs) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('tw_meter_type_rate_tiers', 'id'),
  COALESCE((SELECT MAX(id) FROM tw_meter_type_rate_tiers), 1),
  (SELECT MAX(id) FROM tw_meter_type_rate_tiers) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('invoice_period', 'id'),
  COALESCE((SELECT MAX(id) FROM invoice_period), 1),
  (SELECT MAX(id) FROM invoice_period) IS NOT NULL
);
SELECT setval(
  pg_get_serial_sequence('tw_meter_infos', 'meter_id'),
  COALESCE((SELECT MAX(meter_id) FROM tw_meter_infos), 1),
  (SELECT MAX(meter_id) FROM tw_meter_infos) IS NOT NULL
);

-- 3. Add missing performance indexes for debt notices, incidents, and meter routes.
CREATE INDEX IF NOT EXISTS idx_debt_notices_org_status_active
  ON debt_notices (org_id, status)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_debt_notices_org_user_active
  ON debt_notices (org_id, user_id)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_incidents_org_reporter_active
  ON incidents (org_id, reporter_user_id)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_tw_meter_infos_org_route_active
  ON tw_meter_infos (org_id, route_id)
  WHERE deleted_at IS NULL AND route_id IS NOT NULL;
