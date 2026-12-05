-- Water Smart Bill — Idempotent 200-Meter Demo Seed Script (org_id = 1)
-- Safe to run multiple times on local/staging Postgres (never runs in production migrations).
-- Creates 4 zones, 4 subzones, 4 meter routes, and 200 Thai households/meters (HSG-0001..HSG-0200).

BEGIN;

-- 1. Ensure 4 zones exist for org_id = 1
INSERT INTO zones (id, org_id, tambon_id, moo_no, zone_name, location, status)
VALUES
  (1, 1, 350805, 1, 'หมู่ที่ 1 บ้านห้องแซงเหนือ', 'ต.ห้องแซง อ.เลิงนกทา', 'active'),
  (2, 1, 350805, 2, 'หมู่ที่ 2 บ้านห้องแซงใต้', 'ต.ห้องแซง อ.เลิงนกทา', 'active'),
  (3, 1, 350805, 3, 'หมู่ที่ 3 บ้านหนองบัว', 'ต.ห้องแซง อ.เลิงนกทา', 'active'),
  (4, 1, 350805, 4, 'หมู่ที่ 4 บ้านโคกสูง', 'ต.ห้องแซง อ.เลิงนกทา', 'active')
ON CONFLICT (id) DO NOTHING;

SELECT setval(pg_get_serial_sequence('zones', 'id'), GREATEST((SELECT COALESCE(MAX(id), 1) FROM zones), 4));

-- 2. Ensure 4 subzones exist
INSERT INTO subzones (id, org_id, zone_id, subzone_name, status)
VALUES
  (1, 1, 1, 'สายจดที่ 1 (คุ้มวัดเหนือ)', 'active'),
  (2, 1, 2, 'สายจดที่ 2 (คุ้มตลาดใต้)', 'active'),
  (3, 1, 3, 'สายจดที่ 3 (คุ้มหนองบัว)', 'active'),
  (4, 1, 4, 'สายจดที่ 4 (คุ้มโคกสูง)', 'active')
ON CONFLICT (id) DO NOTHING;

SELECT setval(pg_get_serial_sequence('subzones', 'id'), GREATEST((SELECT COALESCE(MAX(id), 1) FROM subzones), 4));

-- 3. Ensure 4 meter routes exist
INSERT INTO tw_meter_routes (id, org_id, name)
VALUES
  (1, 1, 'สายจด A • หมู่ 1 บ้านห้องแซงเหนือ'),
  (2, 1, 'สายจด B • หมู่ 2 บ้านห้องแซงใต้'),
  (3, 1, 'สายจด C • หมู่ 3 บ้านหนองบัว'),
  (4, 1, 'สายจด D • หมู่ 4 บ้านโคกสูง')
ON CONFLICT (id) DO NOTHING;

SELECT setval(pg_get_serial_sequence('tw_meter_routes', 'id'), GREATEST((SELECT COALESCE(MAX(id), 1) FROM tw_meter_routes), 4));

-- Assign existing HSG-0001 / HSG-0002 to routes 1 & 2 if unassigned
UPDATE tw_meter_infos SET route_id = 1 WHERE meternumber = 'HSG-0001' AND route_id IS NULL;
UPDATE tw_meter_infos SET route_id = 2 WHERE meternumber = 'HSG-0002' AND route_id IS NULL;

-- Sync identity sequences past any initial seeded rows
SELECT setval(pg_get_serial_sequence('users', 'id'), GREATEST((SELECT COALESCE(MAX(id), 1) FROM users), 1));
SELECT setval(pg_get_serial_sequence('tw_meter_infos', 'meter_id'), GREATEST((SELECT COALESCE(MAX(meter_id), 1) FROM tw_meter_infos), 1));

-- 4. Seed 200 households & meters (HSG-0001 .. HSG-0200, 50 meters per route)
DO $$
DECLARE
  i INTEGER;
  v_route_id BIGINT;
  v_zone_id BIGINT;
  v_subzone_id BIGINT;
  v_user_id BIGINT;
  v_username TEXT;
  v_meternum TEXT;
  v_house_no TEXT;
  v_prefix TEXT;
  v_fname TEXT;
  v_lname TEXT;
  v_last_rec INTEGER;
  prefixes TEXT[] := ARRAY['นาย', 'นาง', 'นางสาว'];
  fnames TEXT[] := ARRAY[
    'สมชาย', 'สมหญิง', 'ประสิทธิ์', 'สุภาพร', 'วิชัย', 'นารี', 'บุญมี', 'ทองดี',
    'ประเสริฐ', 'วันเพ็ญ', 'สมบัติ', 'กัญญา', 'สุรชัย', 'พิมพ์ใจ', 'อนันต์', 'มาลี',
    'เกรียงไกร', 'จันทร์เพ็ญ', 'ธนพล', 'อรทัย', 'วีระ', 'ศิริพร', 'อำนาจ', 'ดวงใจ'
  ];
  lnames TEXT[] := ARRAY[
    'ใจดี', 'รักถิ่น', 'สุขสมบูรณ์', 'ทองคำ', 'ศรีสุข', 'มีทรัพย์', 'บุญเรือง', 'แก้วมณี',
    'พงษ์พันธ์', 'วงศ์ษา', 'คำดี', 'เจริญสุข', 'อินทร์แก้ว', 'โพธิ์ทอง', 'แสงสว่าง', 'รุ่งเรือง'
  ];
BEGIN
  FOR i IN 1..200 LOOP
    v_meternum := 'HSG-' || LPAD(i::TEXT, 4, '0');
    IF EXISTS (SELECT 1 FROM tw_meter_infos WHERE meternumber = v_meternum) THEN
      CONTINUE;
    END IF;

    v_route_id := ((i - 1) / 50) + 1;
    v_zone_id := v_route_id;
    v_subzone_id := v_route_id;
    v_username := 'demo_resident_' || LPAD(i::TEXT, 4, '0');
    v_house_no := (((i - 1) % 50) + 1)::TEXT || '/' || v_zone_id::TEXT;
    v_prefix := prefixes[(i % array_length(prefixes, 1)) + 1];
    v_fname := fnames[(i % array_length(fnames, 1)) + 1];
    v_lname := lnames[((i * 3) % array_length(lnames, 1)) + 1];
    v_last_rec := 60 + ((i * 17) % 1140);

    INSERT INTO users (
      org_id, username, prefix, firstname, lastname,
      house_no, address, zone_id, subzone_id,
      tambon_code, district_code, province_code, phone, status
    )
    VALUES (
      1, v_username, v_prefix, v_fname, v_lname,
      v_house_no,
      'บ้านเลขที่ ' || v_house_no || ' หมู่ ' || v_zone_id || ' ต.ห้องแซง',
      v_zone_id, v_subzone_id,
      350805, 3508, 35,
      '08' || LPAD((10000000 + i * 7919 % 89999999)::TEXT, 8, '0'),
      'active'
    )
    ON CONFLICT (username) DO UPDATE SET updated_at = now()
    RETURNING id INTO v_user_id;

    INSERT INTO tw_meter_infos (
      org_id, user_id, meternumber, factory_no, submeter_name,
      meter_address, undertake_zone_id, undertake_subzone_id,
      metertype_id, status, owe_count, cutmeter, last_meter_recording, route_id
    )
    VALUES (
      1, v_user_id, v_meternum, 'FAC-' || LPAD(i::TEXT, 5, '0'),
      v_prefix || v_fname || ' ' || v_lname,
      v_house_no || ' หมู่ ' || v_zone_id,
      v_zone_id, v_subzone_id,
      1, 'active', 0, '0', v_last_rec, v_route_id
    )
    ON CONFLICT (meternumber) DO NOTHING;
  END LOOP;
END $$;

COMMIT;
