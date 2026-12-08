package sqldb

import (
	"context"
	"errors"
	"fmt"
	"math"
	"os"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/pobx/water-smart-bill/backend-go/application"
)

type dbQuerier interface {
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
	Exec(ctx context.Context, sql string, arguments ...any) (pgconn.CommandTag, error)
}

type Store struct {
	db *pgxpool.Pool
}

func buildPoolConfig(databaseURL string) (*pgxpool.Config, error) {
	cfg, err := pgxpool.ParseConfig(databaseURL)
	if err != nil {
		return nil, err
	}
	maxConns := int32(8)
	if raw := strings.TrimSpace(os.Getenv("DB_MAX_CONNS")); raw != "" {
		if parsed, parseErr := strconv.Atoi(raw); parseErr == nil && parsed > 0 && parsed <= 100 {
			maxConns = int32(parsed)
		}
	}
	cfg.MaxConns = maxConns
	cfg.MinConns = 1
	cfg.MaxConnLifetime = 30 * time.Minute
	cfg.MaxConnIdleTime = 5 * time.Minute
	cfg.HealthCheckPeriod = 1 * time.Minute
	if strings.EqualFold(strings.TrimSpace(os.Getenv("DB_SIMPLE_PROTOCOL")), "true") {
		cfg.ConnConfig.DefaultQueryExecMode = pgx.QueryExecModeSimpleProtocol
	}
	return cfg, nil
}

func NewStore(ctx context.Context, databaseURL string, migrationsDir string) (*Store, error) {
	poolCfg, err := buildPoolConfig(databaseURL)
	if err != nil {
		return nil, fmt.Errorf("parse postgres config: %w", err)
	}
	pool, err := pgxpool.NewWithConfig(ctx, poolCfg)
	if err != nil {
		return nil, fmt.Errorf("connect postgres: %w", err)
	}
	if err := pool.Ping(ctx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("ping postgres: %w", err)
	}
	s := &Store{db: pool}
	if migrationsDir != "" {
		if err := s.runMigrations(ctx, migrationsDir); err != nil {
			pool.Close()
			return nil, fmt.Errorf("run migrations: %w", err)
		}
	}
	return s, nil
}

func (s *Store) Close() {
	if s.db != nil {
		s.db.Close()
	}
}

// Ping verifies database connectivity for readiness probes (/readyz).
func (s *Store) Ping(ctx context.Context) error {
	if s.db == nil {
		return errors.New("database pool not initialized")
	}
	return s.db.Ping(ctx)
}

// setOrgContext activates PostgreSQL Row-Level Security (RLS) for the current
// transaction by setting the transaction-local app.current_org_id GUC.
func setOrgContext(ctx context.Context, tx pgx.Tx, orgID *int64) error {
	if orgID == nil || *orgID <= 0 {
		return nil
	}
	_, err := tx.Exec(ctx, `SELECT set_config('app.current_org_id', $1, true)`, strconv.FormatInt(*orgID, 10))
	return err
}

// withOrgTx runs fn inside a transaction with PostgreSQL RLS tenant context set.
func (s *Store) withOrgTx(ctx context.Context, orgID *int64, fn func(tx pgx.Tx) error) error {
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return err
	}
	if err := fn(tx); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func sortAndDedupeInt64s(ids []int64) []int64 {
	if len(ids) == 0 {
		return nil
	}
	cp := make([]int64, len(ids))
	copy(cp, ids)
	sort.Slice(cp, func(i, j int) bool { return cp[i] < cp[j] })
	out := cp[:0]
	for _, id := range cp {
		if len(out) == 0 || out[len(out)-1] != id {
			out = append(out, id)
		}
	}
	return out
}

func (s *Store) GetOrganization(ctx context.Context, orgID *int64) (application.Organization, error) {
	const q = `
SELECT o.id, o.org_code, o.org_name, COALESCE(o.org_address, ''),
       COALESCE(o.org_tambon_id_fk, 350805), COALESCE(t.tambon_name, 'ห้องแซง'),
       COALESCE(o.org_district_id_fk, 3508), COALESCE(d.district_name, 'เลิงนกทา'),
       COALESCE(o.org_province_id_fk, 35), COALESCE(p.province_name, 'ยโสธร'),
       COALESCE(o.org_zipcode, '35120'), COALESCE(o.org_phone, ''),
       COALESCE(o.org_dept_name, ''), COALESCE(o.org_head_name, ''),
       COALESCE(o.fin_head_name, ''), COALESCE(o.tw_head_name, ''),
       COALESCE(o.org_logo_img, ''), COALESCE(o.meternumbercode, 'HSG'),
       COALESCE(o.cutmeter_count, 3), COALESCE(o.overdue_threshold, 2), COALESCE(o.vat, 7.0)::float8,
       COALESCE(o.qr_payment_mode, 'none'), COALESCE(o.qr_biller_id, ''),
       COALESCE(o.qr_promptpay_id, ''), COALESCE(o.qr_merchant_name, ''),
       COALESCE(o.payment_due_days, 15), COALESCE(o.version, 1)
FROM organizations o
LEFT JOIN tambons t ON t.id = o.org_tambon_id_fk
LEFT JOIN districts d ON d.id = o.org_district_id_fk
LEFT JOIN provinces p ON p.id = o.org_province_id_fk
WHERE ($1::bigint IS NULL OR o.id = $1)
  AND o.deleted_at IS NULL
ORDER BY o.id
LIMIT 1
`
	var org application.Organization
	err := s.db.QueryRow(ctx, q, orgID).Scan(
		&org.ID, &org.Code, &org.Name, &org.Address,
		&org.TambonID, &org.TambonName,
		&org.DistrictID, &org.DistrictName,
		&org.ProvinceID, &org.ProvinceName,
		&org.Zipcode, &org.Phone, &org.DeptName,
		&org.HeadName, &org.FinHeadName, &org.TwHeadName,
		&org.LogoImg, &org.MeterPrefix, &org.CutMeterThreshold, &org.OverdueThreshold, &org.VatRate,
		&org.QrPaymentMode, &org.QrBillerID, &org.QrPromptpayID, &org.QrMerchantName, &org.PaymentDueDays, &org.Version,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.Organization{}, application.ErrNotFound
	}
	return org, err
}

func (s *Store) UpsertOrganization(ctx context.Context, orgID int64, cmd application.UpsertOrganizationCommand) (application.Organization, error) {
	qrMode := strings.ToLower(strings.TrimSpace(cmd.QrPaymentMode))
	if qrMode == "" {
		qrMode = "none"
	}
	dueDays := cmd.PaymentDueDays
	if dueDays <= 0 {
		dueDays = 15
	}
	const q = `
UPDATE organizations
SET org_code = $2,
    org_name = $3,
    org_address = $4,
    org_phone = $5,
    org_dept_name = $6,
    org_head_name = $7,
    fin_head_name = $8,
    tw_head_name = $9,
    meternumbercode = COALESCE(NULLIF($10, ''), meternumbercode),
    vat = CASE WHEN $11::numeric >= 0 THEN $11::numeric ELSE vat END,
    org_logo_img = COALESCE($12, org_logo_img),
    qr_payment_mode = $13,
    qr_biller_id = $14,
    qr_promptpay_id = $15,
    qr_merchant_name = $16,
    payment_due_days = $17,
    org_tambon_id_fk = CASE WHEN $18::bigint > 0 THEN $18::bigint ELSE org_tambon_id_fk END,
    org_district_id_fk = CASE WHEN $19::bigint > 0 THEN $19::bigint ELSE org_district_id_fk END,
    org_province_id_fk = CASE WHEN $20::bigint > 0 THEN $20::bigint ELSE org_province_id_fk END,
    org_zipcode = COALESCE(NULLIF($21, ''), org_zipcode),
    overdue_threshold = CASE WHEN $22::int > 0 THEN $22::int ELSE overdue_threshold END,
    version = version + 1,
    updated_at = NOW()
WHERE id = $1 AND deleted_at IS NULL
  AND ($23::bigint IS NULL OR version = $23)
`
	tag, err := s.db.Exec(ctx, q,
		orgID, strings.TrimSpace(cmd.Code), strings.TrimSpace(cmd.Name),
		strings.TrimSpace(cmd.Address), strings.TrimSpace(cmd.Phone),
		strings.TrimSpace(cmd.DeptName), strings.TrimSpace(cmd.HeadName),
		strings.TrimSpace(cmd.FinHeadName), strings.TrimSpace(cmd.TwHeadName),
		strings.TrimSpace(cmd.MeterPrefix), cmd.VatRate,
		strings.TrimSpace(cmd.LogoImg), qrMode,
		strings.TrimSpace(cmd.QrBillerID), strings.TrimSpace(cmd.QrPromptpayID),
		strings.TrimSpace(cmd.QrMerchantName), dueDays,
		cmd.TambonID, cmd.DistrictID, cmd.ProvinceID,
		strings.TrimSpace(cmd.Zipcode), cmd.OverdueThreshold,
		cmd.Version,
	)
	if err != nil {
		if isUniqueViolation(err) {
			return application.Organization{}, fmt.Errorf("%w: organization code already exists", application.ErrConflict)
		}
		return application.Organization{}, err
	}
	if tag.RowsAffected() == 0 {
		if cmd.Version != nil {
			var exists bool
			if checkErr := s.db.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM organizations WHERE id = $1 AND deleted_at IS NULL)`, orgID).Scan(&exists); checkErr == nil && exists {
				return application.Organization{}, fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
			}
		}
		return application.Organization{}, application.ErrNotFound
	}
	return s.GetOrganization(ctx, &orgID)
}

func (s *Store) ListTambons(ctx context.Context) ([]application.TambonInfo, error) {
	const q = `
SELECT t.id, t.tambon_name, d.id, d.district_name, p.id, p.province_name, t.zipcode
FROM tambons t
JOIN districts d ON d.id = t.district_id
JOIN provinces p ON p.id = d.province_id
ORDER BY t.id
`
	rows, err := s.db.Query(ctx, q)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.TambonInfo{}
	for rows.Next() {
		var ti application.TambonInfo
		if err := rows.Scan(&ti.TambonID, &ti.TambonName, &ti.DistrictID, &ti.DistrictName, &ti.ProvinceID, &ti.ProvinceName, &ti.Zipcode); err != nil {
			return nil, err
		}
		out = append(out, ti)
	}
	return out, rows.Err()
}

func (s *Store) FindMeterRoutes(ctx context.Context, orgID *int64) ([]application.MeterRoute, error) {
	const q = `
SELECT id, org_id, name, staff_id
FROM tw_meter_routes
WHERE ($1::bigint IS NULL OR org_id = $1)
  AND deleted_at IS NULL
ORDER BY name, id
`
	rows, err := s.db.Query(ctx, q, orgID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]application.MeterRoute, 0)
	for rows.Next() {
		var r application.MeterRoute
		if err := rows.Scan(&r.ID, &r.OrgID, &r.Name, &r.StaffID); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *Store) ListZones(ctx context.Context, orgID *int64) ([]application.Zone, error) {
	const qZones = `
SELECT z.id, z.org_id, z.tambon_id, COALESCE(t.tambon_name, ''), z.moo_no, z.zone_name, z.location, z.status
FROM zones z
LEFT JOIN tambons t ON t.id = z.tambon_id
WHERE ($1::bigint IS NULL OR z.org_id = $1)
  AND z.deleted_at IS NULL
ORDER BY z.moo_no, z.id
`
	rows, err := s.db.Query(ctx, qZones, orgID)
	if err != nil {
		return nil, err
	}
	zones := []application.Zone{}
	idxByID := map[int64]int{}
	for rows.Next() {
		var z application.Zone
		z.Subzones = []application.Subzone{}
		if err := rows.Scan(&z.ID, &z.OrgID, &z.TambonID, &z.TambonName, &z.MooNo, &z.ZoneName, &z.Location, &z.Status); err != nil {
			rows.Close()
			return nil, err
		}
		idxByID[z.ID] = len(zones)
		zones = append(zones, z)
	}
	if err := rows.Err(); err != nil {
		rows.Close()
		return nil, err
	}
	rows.Close()

	const qSub = `
SELECT id, org_id, zone_id, subzone_name, status
FROM subzones
WHERE ($1::bigint IS NULL OR org_id = $1)
  AND deleted_at IS NULL
ORDER BY id
`
	sRows, err := s.db.Query(ctx, qSub, orgID)
	if err != nil {
		return nil, err
	}
	defer sRows.Close()
	for sRows.Next() {
		var sz application.Subzone
		if err := sRows.Scan(&sz.ID, &sz.OrgID, &sz.ZoneID, &sz.SubzoneName, &sz.Status); err != nil {
			return nil, err
		}
		if idx, ok := idxByID[sz.ZoneID]; ok {
			zones[idx].Subzones = append(zones[idx].Subzones, sz)
		}
	}
	return zones, sRows.Err()
}

func (s *Store) CreateZone(ctx context.Context, orgID int64, cmd application.CreateZoneCommand) (application.Zone, error) {
	tambonID := cmd.TambonID
	if tambonID <= 0 {
		tambonID = 350805
	}
	moo := cmd.MooNo
	if moo <= 0 {
		moo = 1
	}
	var z application.Zone
	err := s.withOrgTx(ctx, &orgID, func(tx pgx.Tx) error {
		const qIns = `
INSERT INTO zones (org_id, tambon_id, moo_no, zone_name, location, status)
VALUES ($1, $2, $3, $4, $5, 'active')
RETURNING id, org_id, tambon_id, COALESCE((SELECT tambon_name FROM tambons WHERE id = $2), ''), moo_no, zone_name, location, status
`
		if err := tx.QueryRow(ctx, qIns, orgID, tambonID, moo, strings.TrimSpace(cmd.ZoneName), strings.TrimSpace(cmd.Location)).
			Scan(&z.ID, &z.OrgID, &z.TambonID, &z.TambonName, &z.MooNo, &z.ZoneName, &z.Location, &z.Status); err != nil {
			return err
		}
		subName := strings.TrimSpace(cmd.SubzoneName)
		if subName == "" {
			subName = "สายจดหลัก (" + z.ZoneName + ")"
		}
		var sz application.Subzone
		const qSub = `
INSERT INTO subzones (org_id, zone_id, subzone_name, status)
VALUES ($1, $2, $3, 'active')
RETURNING id, org_id, zone_id, subzone_name, status
`
		if err := tx.QueryRow(ctx, qSub, orgID, z.ID, subName).Scan(&sz.ID, &sz.OrgID, &sz.ZoneID, &sz.SubzoneName, &sz.Status); err != nil {
			return err
		}
		z.Subzones = []application.Subzone{sz}
		return nil
	})
	if err != nil {
		if isUniqueViolation(err) {
			return application.Zone{}, fmt.Errorf("%w: zone name already exists", application.ErrConflict)
		}
		return application.Zone{}, err
	}
	return z, nil
}

func (s *Store) ListHomeowners(ctx context.Context, orgID *int64, query string) ([]application.HomeownerUser, error) {
	const q = `
SELECT u.id, u.org_id, u.username, u.prefix, u.firstname, u.lastname, u.house_no, u.address,
       u.zone_id, COALESCE(z.zone_name, ''), u.subzone_id, COALESCE(sz.subzone_name, ''),
       u.tambon_code, COALESCE(t.tambon_name, 'ห้องแซง'), u.district_code, u.province_code,
       u.phone, u.line_user_id, u.image, u.status
FROM users u
LEFT JOIN zones z ON z.id = u.zone_id
LEFT JOIN subzones sz ON sz.id = u.subzone_id
LEFT JOIN tambons t ON t.id = u.tambon_code
WHERE ($1::bigint IS NULL OR u.org_id = $1)
  AND u.deleted_at IS NULL
  AND ($2::text = '' OR u.firstname ILIKE '%' || $2 || '%' OR u.lastname ILIKE '%' || $2 || '%' OR u.house_no ILIKE '%' || $2 || '%')
ORDER BY u.id
`
	rows, err := s.db.Query(ctx, q, orgID, strings.TrimSpace(query))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.HomeownerUser{}
	for rows.Next() {
		var u application.HomeownerUser
		if err := rows.Scan(
			&u.ID, &u.OrgID, &u.Username, &u.Prefix, &u.FirstName, &u.LastName, &u.HouseNo, &u.Address,
			&u.ZoneID, &u.ZoneName, &u.SubzoneID, &u.SubzoneName,
			&u.TambonCode, &u.TambonName, &u.DistrictCode, &u.ProvinceCode,
			&u.Phone, &u.LineUserID, &u.ImageURL, &u.Status,
		); err != nil {
			return nil, err
		}
		u.AvatarURL = application.ResolveAvatarURL(u.ImageURL, u.FirstName, u.LastName)
		out = append(out, u)
	}
	return out, rows.Err()
}

func (s *Store) CreateHomeowner(ctx context.Context, orgID int64, cmd application.CreateHomeownerCommand) (application.HomeownerUser, error) {
	username := strings.TrimSpace(cmd.Username)
	if username == "" {
		username = fmt.Sprintf("user_%d", time.Now().UnixNano())
	}
	zoneID := cmd.ZoneID
	if zoneID <= 0 {
		zoneID = 1
	}
	subzoneID := cmd.SubzoneID
	if subzoneID <= 0 {
		subzoneID = 1
	}
	tambonCode := cmd.TambonCode
	if tambonCode <= 0 {
		tambonCode = 350805
	}
	const q = `
INSERT INTO users (org_id, username, prefix, firstname, lastname, house_no, address, zone_id, subzone_id, tambon_code, district_code, province_code, phone, line_user_id, image)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 3508, 35, $11, $12, $13)
RETURNING id
`
	var id int64
	err := s.db.QueryRow(ctx, q,
		orgID, username, strings.TrimSpace(cmd.Prefix), strings.TrimSpace(cmd.FirstName),
		strings.TrimSpace(cmd.LastName), strings.TrimSpace(cmd.HouseNo), strings.TrimSpace(cmd.Address),
		zoneID, subzoneID, tambonCode, strings.TrimSpace(cmd.Phone), strings.TrimSpace(cmd.LineUserID), strings.TrimSpace(cmd.ImageURL),
	).Scan(&id)
	if err != nil {
		if isUniqueViolation(err) {
			return application.HomeownerUser{}, fmt.Errorf("%w: homeowner username already exists", application.ErrConflict)
		}
		return application.HomeownerUser{}, err
	}
	return s.getHomeownerByID(ctx, &orgID, id)
}

func (s *Store) getHomeownerByID(ctx context.Context, orgID *int64, userID int64) (application.HomeownerUser, error) {
	const q = `
SELECT u.id, u.org_id, u.username, u.prefix, u.firstname, u.lastname, u.house_no, u.address,
       u.zone_id, COALESCE(z.zone_name, ''), u.subzone_id, COALESCE(sz.subzone_name, ''),
       u.tambon_code, COALESCE(t.tambon_name, 'ห้องแซง'), u.district_code, u.province_code,
       u.phone, u.line_user_id, u.image, u.status
FROM users u
LEFT JOIN zones z ON z.id = u.zone_id
LEFT JOIN subzones sz ON sz.id = u.subzone_id
LEFT JOIN tambons t ON t.id = u.tambon_code
WHERE u.id = $1
  AND ($2::bigint IS NULL OR u.org_id = $2)
  AND u.deleted_at IS NULL
LIMIT 1
`
	var u application.HomeownerUser
	err := s.db.QueryRow(ctx, q, userID, orgID).Scan(
		&u.ID, &u.OrgID, &u.Username, &u.Prefix, &u.FirstName, &u.LastName, &u.HouseNo, &u.Address,
		&u.ZoneID, &u.ZoneName, &u.SubzoneID, &u.SubzoneName,
		&u.TambonCode, &u.TambonName, &u.DistrictCode, &u.ProvinceCode,
		&u.Phone, &u.LineUserID, &u.ImageURL, &u.Status,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.HomeownerUser{}, application.ErrNotFound
	}
	if err != nil {
		return application.HomeownerUser{}, err
	}
	u.AvatarURL = application.ResolveAvatarURL(u.ImageURL, u.FirstName, u.LastName)
	return u, nil
}

func (s *Store) UpdateHomeownerAvatar(ctx context.Context, orgID *int64, userID int64, avatarURL string) (application.HomeownerUser, error) {
	const q = `UPDATE users SET image = $3, updated_at = NOW() WHERE id = $2 AND ($1::bigint IS NULL OR org_id = $1) AND deleted_at IS NULL`
	_, err := s.db.Exec(ctx, q, orgID, userID, strings.TrimSpace(avatarURL))
	if err != nil {
		return application.HomeownerUser{}, err
	}
	return s.getHomeownerByID(ctx, orgID, userID)
}

func (s *Store) GetActiveRateConfig(ctx context.Context, orgID *int64) (application.MeterRateConfig, error) {
	const qCfg = `
SELECT rc.id, rc.org_id, rc.meter_type_id_fk, COALESCE(mt.meter_type_name, 'ประปาครัวเรือน'),
       COALESCE(pt.name, 'progressive'), COALESCE(mt.reserve_fee, 10)::float8, COALESCE(rc.vat, 7)::float8,
       COALESCE(rc.version, 1)
FROM tw_meter_type_rate_configs rc
LEFT JOIN tw_meter_types mt ON mt.id = rc.meter_type_id_fk
LEFT JOIN tw_pricing_types pt ON pt.id = rc.pricing_type_id
WHERE ($1::bigint IS NULL OR rc.org_id = $1)
  AND rc.deleted_at IS NULL
  AND rc.is_active = TRUE
ORDER BY rc.id
LIMIT 1
`
	var rc application.MeterRateConfig
	err := s.db.QueryRow(ctx, qCfg, orgID).Scan(
		&rc.ID, &rc.OrgID, &rc.MeterTypeID, &rc.MeterTypeName, &rc.PricingType, &rc.ReserveFee, &rc.VatPercent, &rc.Version,
	)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	const qTiers = `
SELECT tier_order, min_units, max_units, rate_per_unit::float8, COALESCE(comment, '')
FROM tw_meter_type_rate_tiers
WHERE meter_type_rate_config_id = $1
  AND deleted_at IS NULL
ORDER BY tier_order
`
	rows, err := s.db.Query(ctx, qTiers, rc.ID)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	defer rows.Close()
	rc.Tiers = []application.RateTier{}
	for rows.Next() {
		var t application.RateTier
		if err := rows.Scan(&t.TierOrder, &t.MinUnits, &t.MaxUnits, &t.RatePerUnit, &t.Comment); err != nil {
			return application.MeterRateConfig{}, err
		}
		rc.Tiers = append(rc.Tiers, t)
	}
	return rc, rows.Err()
}

func (s *Store) SaveRateConfig(ctx context.Context, orgID int64, cmd application.SaveRateConfigCommand) (application.MeterRateConfig, error) {
	rc, err := s.GetActiveRateConfig(ctx, &orgID)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	err = s.withOrgTx(ctx, &orgID, func(tx pgx.Tx) error {
		var curVersion int64
		if err := tx.QueryRow(ctx, `SELECT COALESCE(version, 1) FROM tw_meter_type_rate_configs WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL FOR UPDATE`, rc.ID, orgID).Scan(&curVersion); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return application.ErrNotFound
			}
			return err
		}
		if cmd.Version != nil && curVersion != *cmd.Version {
			return fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
		}
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_types SET reserve_fee = $2, meter_type_name = COALESCE(NULLIF($3, ''), meter_type_name), updated_at = NOW() WHERE id = $1 AND deleted_at IS NULL`, rc.MeterTypeID, cmd.ReserveFee, strings.TrimSpace(cmd.MeterTypeName)); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_type_rate_configs SET vat = $2, version = version + 1, updated_at = NOW() WHERE id = $1 AND deleted_at IS NULL`, rc.ID, cmd.VatPercent); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE organizations SET vat = $2, updated_at = NOW() WHERE id = $1 AND deleted_at IS NULL`, orgID, cmd.VatPercent); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_type_rate_tiers SET deleted_at = NOW() WHERE meter_type_rate_config_id = $1 AND deleted_at IS NULL`, rc.ID); err != nil {
			return err
		}
		for _, t := range cmd.Tiers {
			if _, err := tx.Exec(ctx, `
INSERT INTO tw_meter_type_rate_tiers (meter_type_rate_config_id, tier_order, min_units, max_units, rate_per_unit, comment)
VALUES ($1, $2, $3, $4, $5, $6)
`, rc.ID, t.TierOrder, t.MinUnits, t.MaxUnits, t.RatePerUnit, t.Comment); err != nil {
				if isUniqueViolation(err) {
					return fmt.Errorf("%w: concurrent rate tier update conflict", application.ErrConflict)
				}
				return err
			}
		}
		return nil
	})
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	return s.GetActiveRateConfig(ctx, &orgID)
}

func (s *Store) UpdateRateConfig(ctx context.Context, orgID *int64, configID int64, cmd application.UpdateRateConfigCommand) (application.MeterRateConfig, error) {
	const qCheck = `
SELECT rc.id, rc.org_id, rc.meter_type_id_fk
FROM tw_meter_type_rate_configs rc
WHERE rc.id = $1 AND ($2::bigint IS NULL OR rc.org_id = $2) AND rc.deleted_at IS NULL
`
	var foundID, foundOrgID, meterTypeID int64
	if err := s.db.QueryRow(ctx, qCheck, configID, orgID).Scan(&foundID, &foundOrgID, &meterTypeID); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return application.MeterRateConfig{}, application.ErrNotFound
		}
		return application.MeterRateConfig{}, err
	}

	if cmd.PeriodID != nil {
		var status string
		err := s.db.QueryRow(ctx, `SELECT status FROM invoice_period WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL`, *cmd.PeriodID, foundOrgID).Scan(&status)
		if err == nil {
			normalized := strings.ToLower(strings.TrimSpace(status))
			if normalized == "closed" || normalized == "finalized" {
				return application.MeterRateConfig{}, fmt.Errorf("%w: cannot edit rate config for a finalized period", application.ErrConflict)
			}
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return application.MeterRateConfig{}, err
		}
	}

	err := s.withOrgTx(ctx, &foundOrgID, func(tx pgx.Tx) error {
		var curVersion int64
		if err := tx.QueryRow(ctx, `SELECT COALESCE(version, 1) FROM tw_meter_type_rate_configs WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL FOR UPDATE`, foundID, foundOrgID).Scan(&curVersion); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return application.ErrNotFound
			}
			return err
		}
		if cmd.Version != nil && curVersion != *cmd.Version {
			return fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
		}
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_types SET reserve_fee = $2, meter_type_name = COALESCE(NULLIF($3, ''), meter_type_name), updated_at = NOW() WHERE id = $1 AND deleted_at IS NULL`, meterTypeID, cmd.ReserveFee, strings.TrimSpace(cmd.MeterTypeName)); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_type_rate_configs SET vat = $2, version = version + 1, updated_at = NOW() WHERE id = $1 AND deleted_at IS NULL`, foundID, cmd.VatPercent); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE organizations SET vat = $2, updated_at = NOW() WHERE id = $1 AND deleted_at IS NULL`, foundOrgID, cmd.VatPercent); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_type_rate_tiers SET deleted_at = NOW() WHERE meter_type_rate_config_id = $1 AND deleted_at IS NULL`, foundID); err != nil {
			return err
		}
		for _, t := range cmd.Tiers {
			if _, err := tx.Exec(ctx, `
INSERT INTO tw_meter_type_rate_tiers (meter_type_rate_config_id, tier_order, min_units, max_units, rate_per_unit, comment)
VALUES ($1, $2, $3, $4, $5, $6)
`, foundID, t.TierOrder, t.MinUnits, t.MaxUnits, t.RatePerUnit, t.Comment); err != nil {
				if isUniqueViolation(err) {
					return fmt.Errorf("%w: concurrent rate tier update conflict", application.ErrConflict)
				}
				return err
			}
		}
		return nil
	})
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	return s.GetActiveRateConfig(ctx, &foundOrgID)
}

func (s *Store) ListPeriods(ctx context.Context, orgID *int64) ([]application.InvoicePeriod, error) {
	const q = `
SELECT id, org_id, inv_p_name, startdate::text, enddate::text, status
FROM invoice_period
WHERE ($1::bigint IS NULL OR org_id = $1)
  AND deleted_at IS NULL
ORDER BY id DESC
`
	rows, err := s.db.Query(ctx, q, orgID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.InvoicePeriod{}
	for rows.Next() {
		var p application.InvoicePeriod
		if err := rows.Scan(&p.ID, &p.OrgID, &p.PeriodName, &p.StartDate, &p.EndDate, &p.Status); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (s *Store) CreatePeriod(ctx context.Context, orgID int64, cmd application.CreateInvoicePeriodCommand) (application.InvoicePeriod, error) {
	const q = `
INSERT INTO invoice_period (org_id, inv_p_name, startdate, enddate, status)
VALUES ($1, $2, COALESCE(NULLIF($3, '')::date, CURRENT_DATE), COALESCE(NULLIF($4, '')::date, (CURRENT_DATE + INTERVAL '30 days')::date), 'active')
RETURNING id, org_id, inv_p_name, startdate::text, enddate::text, status
`
	var p application.InvoicePeriod
	err := s.db.QueryRow(ctx, q, orgID, strings.TrimSpace(cmd.PeriodName), strings.TrimSpace(cmd.StartDate), strings.TrimSpace(cmd.EndDate)).
		Scan(&p.ID, &p.OrgID, &p.PeriodName, &p.StartDate, &p.EndDate, &p.Status)
	if err != nil && isUniqueViolation(err) {
		return application.InvoicePeriod{}, fmt.Errorf("%w: billing period already exists", application.ErrConflict)
	}
	return p, err
}

func (s *Store) ListMeters(ctx context.Context, orgID *int64, zoneID *int64, query string) ([]application.WaterMeter, error) {
	const q = `
SELECT m.meter_id, m.org_id, m.user_id,
       COALESCE(u.prefix || u.firstname || ' ' || u.lastname, m.submeter_name),
       COALESCE(u.image, ''), COALESCE(u.firstname, ''), COALESCE(u.lastname, ''),
       COALESCE(u.house_no, ''), m.meternumber, m.factory_no, m.submeter_name, m.meter_address,
       m.undertake_zone_id, COALESCE(z.zone_name, ''),
       m.undertake_subzone_id, COALESCE(sz.subzone_name, ''),
       COALESCE(m.metertype_id, 1), COALESCE(mt.meter_type_name, 'ประปาครัวเรือน'),
       m.status, m.owe_count, m.cutmeter, m.last_meter_recording::float8
FROM tw_meter_infos m
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN subzones sz ON sz.id = m.undertake_subzone_id
LEFT JOIN tw_meter_types mt ON mt.id = m.metertype_id
WHERE ($1::bigint IS NULL OR m.org_id = $1)
  AND m.deleted_at IS NULL
  AND ($2::bigint IS NULL OR m.undertake_zone_id = $2)
  AND ($3::text = '' OR m.meternumber ILIKE '%' || $3 || '%' OR m.submeter_name ILIKE '%' || $3 || '%' OR m.meter_address ILIKE '%' || $3 || '%')
ORDER BY m.meter_id
`
	rows, err := s.db.Query(ctx, q, orgID, zoneID, strings.TrimSpace(query))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.WaterMeter{}
	for rows.Next() {
		var m application.WaterMeter
		var img, fn, ln string
		if err := rows.Scan(
			&m.MeterID, &m.OrgID, &m.UserID, &m.HomeownerName,
			&img, &fn, &ln, &m.HouseNo, &m.MeterNumber, &m.FactoryNo, &m.SubmeterName, &m.MeterAddress,
			&m.UndertakeZoneID, &m.ZoneName, &m.UndertakeSubzoneID, &m.SubzoneName,
			&m.MeterTypeID, &m.MeterTypeName, &m.Status, &m.OweCount, &m.CutMeter, &m.LastMeterRecording,
		); err != nil {
			return nil, err
		}
		m.HomeownerAvatarURL = application.ResolveAvatarURL(img, fn, ln)
		out = append(out, m)
	}
	return out, rows.Err()
}

func (s *Store) CreateMeter(ctx context.Context, orgID int64, cmd application.CreateWaterMeterCommand) (application.WaterMeter, error) {
	zoneID := cmd.ZoneID
	if zoneID <= 0 {
		zoneID = 1
	}
	subID := cmd.SubzoneID
	if subID <= 0 {
		subID = 1
	}
	meterTypeID := cmd.MeterTypeID
	if meterTypeID <= 0 {
		meterTypeID = 1
	}
	const q = `
INSERT INTO tw_meter_infos (org_id, user_id, meternumber, factory_no, submeter_name, meter_address, undertake_zone_id, undertake_subzone_id, metertype_id, last_meter_recording)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
RETURNING meter_id
`
	var meterID int64
	err := s.db.QueryRow(ctx, q,
		orgID, cmd.UserID, strings.TrimSpace(cmd.MeterNumber), strings.TrimSpace(cmd.FactoryNo),
		strings.TrimSpace(cmd.SubmeterName), strings.TrimSpace(cmd.MeterAddress),
		zoneID, subID, meterTypeID, int(math.Round(cmd.InitialReading)),
	).Scan(&meterID)
	if err != nil {
		if isUniqueViolation(err) {
			return application.WaterMeter{}, fmt.Errorf("%w: meter number already exists", application.ErrConflict)
		}
		return application.WaterMeter{}, err
	}
	return s.getMeterByID(ctx, &orgID, meterID)
}

func (s *Store) getMeterByID(ctx context.Context, orgID *int64, meterID int64) (application.WaterMeter, error) {
	const q = `
SELECT m.meter_id, m.org_id, m.user_id,
       COALESCE(u.prefix || u.firstname || ' ' || u.lastname, m.submeter_name),
       COALESCE(u.image, ''), COALESCE(u.firstname, ''), COALESCE(u.lastname, ''),
       COALESCE(u.house_no, ''), m.meternumber, m.factory_no, m.submeter_name, m.meter_address,
       m.undertake_zone_id, COALESCE(z.zone_name, ''),
       m.undertake_subzone_id, COALESCE(sz.subzone_name, ''),
       COALESCE(m.metertype_id, 1), COALESCE(mt.meter_type_name, 'ประปาครัวเรือน'),
       m.status, m.owe_count, m.cutmeter, m.last_meter_recording::float8
FROM tw_meter_infos m
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN subzones sz ON sz.id = m.undertake_subzone_id
LEFT JOIN tw_meter_types mt ON mt.id = m.metertype_id
WHERE m.meter_id = $1
  AND ($2::bigint IS NULL OR m.org_id = $2)
  AND m.deleted_at IS NULL
LIMIT 1
`
	var m application.WaterMeter
	var img, fn, ln string
	err := s.db.QueryRow(ctx, q, meterID, orgID).Scan(
		&m.MeterID, &m.OrgID, &m.UserID, &m.HomeownerName,
		&img, &fn, &ln, &m.HouseNo, &m.MeterNumber, &m.FactoryNo, &m.SubmeterName, &m.MeterAddress,
		&m.UndertakeZoneID, &m.ZoneName, &m.UndertakeSubzoneID, &m.SubzoneName,
		&m.MeterTypeID, &m.MeterTypeName, &m.Status, &m.OweCount, &m.CutMeter, &m.LastMeterRecording,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.WaterMeter{}, application.ErrNotFound
	}
	if err != nil {
		return application.WaterMeter{}, err
	}
	m.HomeownerAvatarURL = application.ResolveAvatarURL(img, fn, ln)
	return m, nil
}

const invoiceSelectCols = `
SELECT inv.id, inv.inv_no, COALESCE(inv.client_reading_id, ''), inv.org_id, COALESCE(o.org_name, 'อบต.ห้องแซง'),
       inv.meter_id_fk, COALESCE(m.meternumber, ''), COALESCE(m.submeter_name, ''),
       COALESCE(u.house_no, ''), COALESCE(z.zone_name, ''),
       inv.inv_period_id_fk, COALESCE(p.inv_p_name, ''),
       inv.lastmeter::float8, inv.currentmeter::float8, inv.water_used::float8,
       inv.paid::float8, inv.reserve_meter::float8, inv.vat::float8, inv.totalpaid::float8,
       inv.reading_photo_url, inv.ocr_text, inv.ocr_confidence::float8, inv.status,
       COALESCE(inv.payment_method, ''), COALESCE(inv.receipt_no, ''), COALESCE(inv.paid_at::text, ''), COALESCE(inv.cashier_id, 0),
       inv.recorded_at::text, COALESCE(inv.version, 1)
FROM tw_invoice inv
LEFT JOIN organizations o ON o.id = inv.org_id
LEFT JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN invoice_period p ON p.id = inv.inv_period_id_fk
`

func scanInvoiceRow(row pgx.Row) (application.WaterInvoice, error) {
	var inv application.WaterInvoice
	err := row.Scan(
		&inv.ID, &inv.InvoiceNo, &inv.ClientReadingID, &inv.OrgID, &inv.OrgName,
		&inv.MeterID, &inv.MeterNumber, &inv.HomeownerName, &inv.HouseNo, &inv.ZoneName,
		&inv.PeriodID, &inv.PeriodName, &inv.LastMeter, &inv.CurrentMeter, &inv.WaterUsed,
		&inv.Paid, &inv.ReserveMeter, &inv.Vat, &inv.TotalPaid,
		&inv.ReadingPhotoURL, &inv.OCRText, &inv.OCRConfidence, &inv.Status,
		&inv.PaymentMethod, &inv.ReceiptNo, &inv.PaidAt, &inv.CashierID,
		&inv.RecordedAt, &inv.Version,
	)
	return inv, err
}

func (s *Store) getInvoiceByID(ctx context.Context, q dbQuerier, orgID *int64, invID int64) (application.WaterInvoice, error) {
	inv, err := scanInvoiceRow(q.QueryRow(ctx, invoiceSelectCols+`
WHERE inv.id = $1
  AND ($2::bigint IS NULL OR inv.org_id = $2)
  AND inv.deleted_at IS NULL
LIMIT 1
`, invID, orgID))
	if errors.Is(err, pgx.ErrNoRows) {
		return application.WaterInvoice{}, application.ErrNotFound
	}
	return inv, err
}

func (s *Store) getInvoiceByClientReadingID(ctx context.Context, q dbQuerier, orgID int64, clientReadingID string) (application.WaterInvoice, error) {
	inv, err := scanInvoiceRow(q.QueryRow(ctx, invoiceSelectCols+`
WHERE inv.org_id = $1
  AND inv.client_reading_id = $2
  AND inv.deleted_at IS NULL
LIMIT 1
`, orgID, clientReadingID))
	if errors.Is(err, pgx.ErrNoRows) {
		return application.WaterInvoice{}, application.ErrNotFound
	}
	return inv, err
}

func isUniqueClientReadingViolation(err error) bool {
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) || pgErr.Code != "23505" {
		return false
	}
	return strings.Contains(strings.ToLower(pgErr.ConstraintName), "client_reading_id")
}

func isUniquePeriodReadingViolation(err error) bool {
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) || pgErr.Code != "23505" {
		return false
	}
	return strings.Contains(strings.ToLower(pgErr.ConstraintName), "uq_tw_invoice_active_org_meter_period")
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23505"
}

func (s *Store) RecordMeterReading(ctx context.Context, orgID int64, recorderID int64, cmd application.RecordMeterReadingCommand) (application.WaterInvoice, error) {
	clientID := strings.TrimSpace(cmd.ClientReadingID)
	if clientID != "" {
		if existing, err := s.getInvoiceByClientReadingID(ctx, s.db, orgID, clientID); err == nil {
			return existing, nil
		}
	}

	rc, err := s.GetActiveRateConfig(ctx, &orgID)
	if err != nil {
		return application.WaterInvoice{}, err
	}

	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, &orgID); err != nil {
		return application.WaterInvoice{}, err
	}

	var periodStatus string
	err = tx.QueryRow(ctx, `
SELECT status
FROM invoice_period
WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL
`, cmd.PeriodID, orgID).Scan(&periodStatus)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.WaterInvoice{}, fmt.Errorf("%w: billing period %d not found", application.ErrNotFound, cmd.PeriodID)
	}
	if err != nil {
		return application.WaterInvoice{}, err
	}
	if !strings.EqualFold(strings.TrimSpace(periodStatus), "active") {
		return application.WaterInvoice{}, fmt.Errorf("%w: billing period %d is not active", application.ErrConflict, cmd.PeriodID)
	}

	var lastReading float64
	err = tx.QueryRow(ctx, `
SELECT last_meter_recording::float8
FROM tw_meter_infos
WHERE meter_id = $1 AND org_id = $2 AND deleted_at IS NULL
FOR UPDATE
`, cmd.MeterID, orgID).Scan(&lastReading)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.WaterInvoice{}, application.ErrNotFound
	}
	if err != nil {
		return application.WaterInvoice{}, err
	}

	// Check duplicate period reading while holding FOR UPDATE lock on the meter row,
	// before comparing CurrentMeter < lastReading, so a slower concurrent tab always gets
	// 409 Conflict (DUPLICATE_PERIOD_READING) rather than 400 Bad Request.
	var existingInvID int64
	var existingClientID string
	dupErr := tx.QueryRow(ctx, `
SELECT id, COALESCE(client_reading_id, '')
FROM tw_invoice
WHERE org_id = $1 AND meter_id_fk = $2 AND inv_period_id_fk = $3
  AND deleted_at IS NULL AND status <> 'deleted'
LIMIT 1
`, orgID, cmd.MeterID, cmd.PeriodID).Scan(&existingInvID, &existingClientID)
	if dupErr == nil {
		if clientID != "" && existingClientID == clientID {
			inv, getErr := s.getInvoiceByID(ctx, tx, &orgID, existingInvID)
			if getErr != nil {
				return application.WaterInvoice{}, getErr
			}
			return inv, nil
		}
		return application.WaterInvoice{}, fmt.Errorf("%w: meter reading already recorded for this period", application.ErrConflict)
	} else if !errors.Is(dupErr, pgx.ErrNoRows) {
		return application.WaterInvoice{}, dupErr
	}

	if cmd.CurrentMeter < lastReading {
		return application.WaterInvoice{}, application.ErrBadRequest
	}

	unitsUsed := math.Max(0, cmd.CurrentMeter-lastReading)
	// Always use authoritative organization rate config; ignore client-supplied ReserveFee/VatPercent.
	bill := application.CalculateProgressiveWaterBill(unitsUsed, rc.Tiers, rc.ReserveFee, rc.VatPercent)

	const qIns = `
WITH ins AS (
    INSERT INTO tw_invoice (
        inv_no, client_reading_id, org_id, meter_id_fk, inv_period_id_fk,
        lastmeter, currentmeter, water_used, paid, reserve_meter, vat, totalpaid,
        reading_photo_url, ocr_text, ocr_confidence, status, recorder_id
    ) VALUES (
        $1, NULLIF($2, ''), $3, $4, $5,
        $6, $7, $8, $9, $10, $11, $12,
        $13, $14, $15, 'invoice', $16
    ) RETURNING id
), upd AS (
    UPDATE tw_meter_infos
    SET last_meter_recording = $17, owe_count = owe_count + 1, updated_at = NOW()
    WHERE meter_id = $4 AND org_id = $3 AND deleted_at IS NULL
)
SELECT id FROM ins
`
	var invID int64
	err = tx.QueryRow(ctx, qIns,
		strings.TrimSpace(cmd.InvoiceNo), clientID, orgID, cmd.MeterID, cmd.PeriodID,
		lastReading, cmd.CurrentMeter, bill.UnitsUsed, bill.WaterCharge, bill.ReserveFee, bill.VatAmount, bill.TotalPayable,
		strings.TrimSpace(cmd.ReadingPhotoURL), strings.TrimSpace(cmd.OCRText), cmd.OCRConfidence, recorderID,
		int(math.Round(cmd.CurrentMeter)),
	).Scan(&invID)
	if err != nil {
		if clientID != "" && isUniqueClientReadingViolation(err) {
			_ = tx.Rollback(ctx)
			return s.getInvoiceByClientReadingID(ctx, s.db, orgID, clientID)
		}
		if isUniquePeriodReadingViolation(err) {
			return application.WaterInvoice{}, fmt.Errorf("%w: meter reading already recorded for this period", application.ErrConflict)
		}
		if isUniqueViolation(err) {
			return application.WaterInvoice{}, fmt.Errorf("%w: duplicate invoice number", application.ErrConflict)
		}
		return application.WaterInvoice{}, err
	}

	inv, err := s.getInvoiceByID(ctx, tx, &orgID, invID)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.WaterInvoice{}, err
	}
	return inv, nil
}

func (s *Store) UpdateMeterReading(ctx context.Context, orgID *int64, invoiceID int64, cmd application.UpdateMeterReadingCommand) (application.WaterInvoice, error) {
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.WaterInvoice{}, err
	}

	var invOrgID, meterID, periodID, curVersion int64
	var lastMeter float64
	var status string
	err = tx.QueryRow(ctx, `
SELECT org_id, meter_id_fk, inv_period_id_fk, lastmeter::float8, status, COALESCE(version, 1)
FROM tw_invoice
WHERE id = $1 AND ($2::bigint IS NULL OR org_id = $2) AND deleted_at IS NULL
FOR UPDATE
`, invoiceID, orgID).Scan(&invOrgID, &meterID, &periodID, &lastMeter, &status, &curVersion)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.WaterInvoice{}, application.ErrNotFound
	}
	if err != nil {
		return application.WaterInvoice{}, err
	}

	st := strings.ToLower(strings.TrimSpace(status))
	if st == "paid" || st == "deleted" {
		return application.WaterInvoice{}, fmt.Errorf("%w: cannot edit invoice with status %q", application.ErrConflict, status)
	}

	var periodStatus string
	err = tx.QueryRow(ctx, `
SELECT status FROM invoice_period
WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL
`, periodID, invOrgID).Scan(&periodStatus)
	if err == nil && !strings.EqualFold(strings.TrimSpace(periodStatus), "active") {
		return application.WaterInvoice{}, fmt.Errorf("%w: billing period %d is not active", application.ErrConflict, periodID)
	} else if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return application.WaterInvoice{}, err
	}

	if cmd.Version != nil && curVersion != *cmd.Version {
		return application.WaterInvoice{}, fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
	}
	if cmd.CurrentMeter < lastMeter {
		return application.WaterInvoice{}, fmt.Errorf("%w: current_meter must be >= last_meter", application.ErrBadRequest)
	}

	// Lock meter row before updating last_meter_recording
	var lockedMeterID int64
	if err := tx.QueryRow(ctx, `SELECT meter_id FROM tw_meter_infos WHERE meter_id = $1 AND org_id = $2 AND deleted_at IS NULL FOR UPDATE`, meterID, invOrgID).Scan(&lockedMeterID); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return application.WaterInvoice{}, application.ErrNotFound
		}
		return application.WaterInvoice{}, err
	}

	rc, err := s.GetActiveRateConfig(ctx, &invOrgID)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	unitsUsed := math.Max(0, cmd.CurrentMeter-lastMeter)
	bill := application.CalculateProgressiveWaterBill(unitsUsed, rc.Tiers, rc.ReserveFee, rc.VatPercent)

	if _, err := tx.Exec(ctx, `
UPDATE tw_invoice
SET currentmeter = $2,
    water_used = $3,
    paid = $4,
    reserve_meter = $5,
    vat = $6,
    totalpaid = $7,
    ocr_text = COALESCE(NULLIF($8, ''), ocr_text),
    ocr_confidence = CASE WHEN $9::numeric > 0 THEN $9::numeric ELSE ocr_confidence END,
    version = version + 1,
    updated_at = NOW()
WHERE id = $1 AND org_id = $10 AND deleted_at IS NULL
`, invoiceID, cmd.CurrentMeter, bill.UnitsUsed, bill.WaterCharge, bill.ReserveFee, bill.VatAmount, bill.TotalPayable, strings.TrimSpace(cmd.OCRText), cmd.OCRConfidence, invOrgID); err != nil {
		return application.WaterInvoice{}, err
	}

	var latestInvID int64
	if err := tx.QueryRow(ctx, `SELECT id FROM tw_invoice WHERE meter_id_fk = $1 AND org_id = $2 AND deleted_at IS NULL ORDER BY id DESC LIMIT 1`, meterID, invOrgID).Scan(&latestInvID); err == nil && latestInvID == invoiceID {
		if _, err := tx.Exec(ctx, `UPDATE tw_meter_infos SET last_meter_recording = $1, updated_at = NOW() WHERE meter_id = $2 AND org_id = $3 AND deleted_at IS NULL`, int(math.Round(cmd.CurrentMeter)), meterID, invOrgID); err != nil {
			return application.WaterInvoice{}, err
		}
	}

	updated, err := s.getInvoiceByID(ctx, tx, &invOrgID, invoiceID)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.WaterInvoice{}, err
	}
	return updated, nil
}

func (s *Store) SyncOfflineReadings(ctx context.Context, orgID int64, recorderID int64, readings []application.RecordMeterReadingCommand) (application.OfflineSyncBatchResult, error) {
	res := application.OfflineSyncBatchResult{
		TotalReceived: len(readings),
		Invoices:      make([]application.WaterInvoice, 0, len(readings)),
	}
	if len(readings) == 0 {
		return res, nil
	}

	rc, err := s.GetActiveRateConfig(ctx, &orgID)
	if err != nil {
		return application.OfflineSyncBatchResult{}, err
	}

	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.OfflineSyncBatchResult{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, &orgID); err != nil {
		return application.OfflineSyncBatchResult{}, err
	}

	// Preload valid active periods for this org so each item's PeriodID is verified.
	activePeriods := make(map[int64]bool)
	pRows, pErr := tx.Query(ctx, `
SELECT id
FROM invoice_period
WHERE org_id = $1 AND deleted_at IS NULL AND LOWER(status) = 'active'
`, orgID)
	if pErr != nil {
		return application.OfflineSyncBatchResult{}, pErr
	}
	for pRows.Next() {
		var pid int64
		if scanErr := pRows.Scan(&pid); scanErr != nil {
			pRows.Close()
			return application.OfflineSyncBatchResult{}, scanErr
		}
		activePeriods[pid] = true
	}
	if err := pRows.Err(); err != nil {
		pRows.Close()
		return application.OfflineSyncBatchResult{}, err
	}
	pRows.Close()

	// Lock all distinct meters in this batch in ascending meter_id order (deadlock-free + org_id scoped).
	meterSet := make(map[int64]struct{}, len(readings))
	meterIDs := make([]int64, 0, len(readings))
	for _, r := range readings {
		if r.MeterID > 0 {
			if _, seen := meterSet[r.MeterID]; !seen {
				meterSet[r.MeterID] = struct{}{}
				meterIDs = append(meterIDs, r.MeterID)
			}
		}
	}
	sort.Slice(meterIDs, func(i, j int) bool { return meterIDs[i] < meterIDs[j] })

	lastReadingByMeter := make(map[int64]float64, len(meterIDs))
	if len(meterIDs) > 0 {
		rows, lockErr := tx.Query(ctx, `
SELECT meter_id, last_meter_recording::float8
FROM tw_meter_infos
WHERE meter_id = ANY($1::bigint[])
  AND org_id = $2
  AND deleted_at IS NULL
ORDER BY meter_id ASC
FOR UPDATE
`, meterIDs, orgID)
		if lockErr != nil {
			return application.OfflineSyncBatchResult{}, lockErr
		}
		for rows.Next() {
			var mid int64
			var lastVal float64
			if scanErr := rows.Scan(&mid, &lastVal); scanErr != nil {
				rows.Close()
				return application.OfflineSyncBatchResult{}, scanErr
			}
			lastReadingByMeter[mid] = lastVal
		}
		if err := rows.Err(); err != nil {
			rows.Close()
			return application.OfflineSyncBatchResult{}, err
		}
		rows.Close()
	}

	const qIns = `
WITH ins AS (
    INSERT INTO tw_invoice (
        inv_no, client_reading_id, org_id, meter_id_fk, inv_period_id_fk,
        lastmeter, currentmeter, water_used, paid, reserve_meter, vat, totalpaid,
        reading_photo_url, ocr_text, ocr_confidence, status, recorder_id
    ) VALUES (
        $1, NULLIF($2, ''), $3, $4, $5,
        $6, $7, $8, $9, $10, $11, $12,
        $13, $14, $15, 'invoice', $16
    ) RETURNING id
), upd AS (
    UPDATE tw_meter_infos
    SET last_meter_recording = $17, owe_count = owe_count + 1, updated_at = NOW()
    WHERE meter_id = $4 AND org_id = $3 AND deleted_at IS NULL
)
SELECT id FROM ins
`

	for _, cmd := range readings {
		clientID := strings.TrimSpace(cmd.ClientReadingID)
		if _, validErr := cmd.IsValid(); validErr != nil {
			res.FailedItems = append(res.FailedItems, application.OfflineSyncFailedItem{
				ClientReadingID: clientID,
				MeterID:         cmd.MeterID,
				Code:            "INVALID_READING",
				Message:         validErr.Error(),
			})
			continue
		}

		// Idempotent fast-path inside the outer transaction.
		if clientID != "" {
			if existing, findErr := s.getInvoiceByClientReadingID(ctx, tx, orgID, clientID); findErr == nil {
				res.SyncedCount++
				res.Invoices = append(res.Invoices, existing)
				continue
			}
		}

		if !activePeriods[cmd.PeriodID] {
			res.FailedItems = append(res.FailedItems, application.OfflineSyncFailedItem{
				ClientReadingID: clientID,
				MeterID:         cmd.MeterID,
				Code:            "INVALID_PERIOD",
				Message:         "billing period not found or not active in organization",
			})
			continue
		}

		lastReading, exists := lastReadingByMeter[cmd.MeterID]
		if !exists {
			res.FailedItems = append(res.FailedItems, application.OfflineSyncFailedItem{
				ClientReadingID: clientID,
				MeterID:         cmd.MeterID,
				Code:            "METER_NOT_FOUND",
				Message:         "meter not found in organization",
			})
			continue
		}
		if cmd.CurrentMeter < lastReading {
			res.FailedItems = append(res.FailedItems, application.OfflineSyncFailedItem{
				ClientReadingID: clientID,
				MeterID:         cmd.MeterID,
				Code:            "INVALID_METER_READING",
				Message:         "current meter reading is less than last recorded reading",
			})
			continue
		}

		unitsUsed := math.Max(0, cmd.CurrentMeter-lastReading)
		// Always use authoritative organization rate config; ignore client-supplied ReserveFee/VatPercent.
		bill := application.CalculateProgressiveWaterBill(unitsUsed, rc.Tiers, rc.ReserveFee, rc.VatPercent)

		// Per-item SAVEPOINT (pgx nested sub-tx) prevents a single bad item from aborting the batch TX.
		subTx, spErr := tx.Begin(ctx)
		if spErr != nil {
			return application.OfflineSyncBatchResult{}, spErr
		}

		var invID int64
		insErr := subTx.QueryRow(ctx, qIns,
			strings.TrimSpace(cmd.InvoiceNo), clientID, orgID, cmd.MeterID, cmd.PeriodID,
			lastReading, cmd.CurrentMeter, bill.UnitsUsed, bill.WaterCharge, bill.ReserveFee, bill.VatAmount, bill.TotalPayable,
			strings.TrimSpace(cmd.ReadingPhotoURL), strings.TrimSpace(cmd.OCRText), cmd.OCRConfidence, recorderID,
			int(math.Round(cmd.CurrentMeter)),
		).Scan(&invID)
		if insErr != nil {
			_ = subTx.Rollback(ctx)
			if clientID != "" && isUniqueClientReadingViolation(insErr) {
				if existing, findErr := s.getInvoiceByClientReadingID(ctx, tx, orgID, clientID); findErr == nil {
					res.SyncedCount++
					res.Invoices = append(res.Invoices, existing)
					continue
				}
			}
			code := "SYNC_ERROR"
			msg := "failed to record meter reading"
			if isUniquePeriodReadingViolation(insErr) {
				code = "DUPLICATE_PERIOD_READING"
				msg = "meter reading already recorded for this period"
			} else if isUniqueViolation(insErr) {
				code = "DUPLICATE_INVOICE_NO"
				msg = "duplicate invoice number"
			}
			res.FailedItems = append(res.FailedItems, application.OfflineSyncFailedItem{
				ClientReadingID: clientID,
				MeterID:         cmd.MeterID,
				Code:            code,
				Message:         msg,
			})
			continue
		}

		if commitErr := subTx.Commit(ctx); commitErr != nil {
			return application.OfflineSyncBatchResult{}, commitErr
		}
		lastReadingByMeter[cmd.MeterID] = float64(int(math.Round(cmd.CurrentMeter)))

		inv, fetchErr := s.getInvoiceByID(ctx, tx, &orgID, invID)
		if fetchErr != nil {
			return application.OfflineSyncBatchResult{}, fetchErr
		}
		res.SyncedCount++
		res.Invoices = append(res.Invoices, inv)
	}

	if err := tx.Commit(ctx); err != nil {
		return application.OfflineSyncBatchResult{}, err
	}
	return res, nil
}

func (s *Store) ListReadings(ctx context.Context, orgID *int64, filter application.MeterReadingFilter) ([]application.MeterReadingItem, error) {
	status := strings.ToLower(strings.TrimSpace(filter.Status))
	out := []application.MeterReadingItem{}

	resolvedPeriodID := filter.PeriodID
	var resolvedPeriodName string
	if resolvedPeriodID == nil || *resolvedPeriodID <= 0 {
		const qActivePeriod = `
SELECT id, COALESCE(inv_p_name, '')
FROM invoice_period
WHERE ($1::bigint IS NULL OR org_id = $1)
  AND deleted_at IS NULL
  AND LOWER(status) = 'active'
ORDER BY id DESC
LIMIT 1
`
		var activeID int64
		if err := s.db.QueryRow(ctx, qActivePeriod, orgID).Scan(&activeID, &resolvedPeriodName); err == nil && activeID > 0 {
			resolvedPeriodID = &activeID
		}
	} else {
		const qPeriodName = `
SELECT COALESCE(inv_p_name, '')
FROM invoice_period
WHERE id = $1
  AND ($2::bigint IS NULL OR org_id = $2)
  AND deleted_at IS NULL
LIMIT 1
`
		_ = s.db.QueryRow(ctx, qPeriodName, *resolvedPeriodID, orgID).Scan(&resolvedPeriodName)
	}

	if status == "" || status == "recorded" {
		const qRecorded = `
SELECT inv.id, inv.inv_no, inv.org_id, inv.meter_id_fk,
       COALESCE(m.meternumber, ''), COALESCE(m.submeter_name, ''),
       COALESCE(u.house_no, ''), COALESCE(z.zone_name, ''), m.route_id,
       inv.inv_period_id_fk, COALESCE(p.inv_p_name, ''),
       inv.lastmeter::float8, inv.currentmeter::float8, inv.water_used::float8,
       inv.totalpaid::float8, inv.status, COALESCE(inv.recorded_at::text, ''), COALESCE(inv.version, 1)
FROM tw_invoice inv
INNER JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk AND m.deleted_at IS NULL
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN invoice_period p ON p.id = inv.inv_period_id_fk
WHERE ($1::bigint IS NULL OR inv.org_id = $1)
  AND inv.deleted_at IS NULL
  AND ($2::bigint IS NULL OR inv.inv_period_id_fk = $2)
  AND ($3::bigint IS NULL OR m.route_id = $3)
ORDER BY inv.id DESC
`
		rows, err := s.db.Query(ctx, qRecorded, orgID, resolvedPeriodID, filter.RouteID)
		if err != nil {
			return nil, err
		}
		for rows.Next() {
			var item application.MeterReadingItem
			var current float64
			if err := rows.Scan(
				&item.ID, &item.InvoiceNo, &item.OrgID, &item.MeterID,
				&item.MeterNumber, &item.HomeownerName,
				&item.HouseNo, &item.ZoneName, &item.RouteID,
				&item.PeriodID, &item.PeriodName,
				&item.LastMeter, &current, &item.WaterUsed,
				&item.TotalPaid, &item.InvoiceStatus, &item.RecordedAt, &item.Version,
			); err != nil {
				rows.Close()
				return nil, err
			}
			item.CurrentMeter = &current
			item.ReadingStatus = "recorded"
			out = append(out, item)
		}
		if err := rows.Err(); err != nil {
			rows.Close()
			return nil, err
		}
		rows.Close()
	}

	if status == "" || status == "pending" {
		const qPending = `
SELECT m.org_id, m.meter_id, COALESCE(m.meternumber, ''), COALESCE(m.submeter_name, ''),
       COALESCE(u.house_no, ''), COALESCE(z.zone_name, ''), m.route_id,
       m.last_meter_recording::float8
FROM tw_meter_infos m
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN tw_invoice inv
  ON inv.meter_id_fk = m.meter_id
  AND inv.org_id = m.org_id
  AND inv.deleted_at IS NULL
  AND ($2::bigint IS NOT NULL AND inv.inv_period_id_fk = $2)
WHERE ($1::bigint IS NULL OR m.org_id = $1)
  AND m.deleted_at IS NULL
  AND ($3::bigint IS NULL OR m.route_id = $3)
  AND inv.id IS NULL
ORDER BY m.meter_id ASC
`
		rows, err := s.db.Query(ctx, qPending, orgID, resolvedPeriodID, filter.RouteID)
		if err != nil {
			return nil, err
		}
		for rows.Next() {
			var item application.MeterReadingItem
			if err := rows.Scan(
				&item.OrgID, &item.MeterID, &item.MeterNumber, &item.HomeownerName,
				&item.HouseNo, &item.ZoneName, &item.RouteID,
				&item.LastMeter,
			); err != nil {
				rows.Close()
				return nil, err
			}
			if resolvedPeriodID != nil {
				item.PeriodID = *resolvedPeriodID
			}
			item.PeriodName = resolvedPeriodName
			item.ReadingStatus = "pending"
			out = append(out, item)
		}
		if err := rows.Err(); err != nil {
			rows.Close()
			return nil, err
		}
		rows.Close()
	}

	return out, nil
}

func (s *Store) ListInvoices(ctx context.Context, orgID *int64, status string, periodID *int64) ([]application.WaterInvoice, error) {
	const q = `
SELECT inv.id, inv.inv_no, COALESCE(inv.client_reading_id, ''), inv.org_id, COALESCE(o.org_name, 'อบต.ห้องแซง'),
       inv.meter_id_fk, COALESCE(m.meternumber, ''), COALESCE(m.submeter_name, ''),
       COALESCE(u.house_no, ''), COALESCE(z.zone_name, ''),
       inv.inv_period_id_fk, COALESCE(p.inv_p_name, ''),
       inv.lastmeter::float8, inv.currentmeter::float8, inv.water_used::float8,
       inv.paid::float8, inv.reserve_meter::float8, inv.vat::float8, inv.totalpaid::float8,
       inv.reading_photo_url, inv.ocr_text, inv.ocr_confidence::float8, inv.status,
       COALESCE(inv.payment_method, ''), COALESCE(inv.receipt_no, ''), COALESCE(inv.paid_at::text, ''), COALESCE(inv.cashier_id, 0),
       inv.recorded_at::text, COALESCE(inv.version, 1)
FROM tw_invoice inv
LEFT JOIN organizations o ON o.id = inv.org_id
LEFT JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN invoice_period p ON p.id = inv.inv_period_id_fk
WHERE ($1::bigint IS NULL OR inv.org_id = $1)
  AND inv.deleted_at IS NULL
  AND ($2::text = '' OR inv.status = $2)
  AND ($3::bigint IS NULL OR inv.inv_period_id_fk = $3)
ORDER BY inv.id DESC
`
	rows, err := s.db.Query(ctx, q, orgID, strings.TrimSpace(status), periodID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.WaterInvoice{}
	for rows.Next() {
		var inv application.WaterInvoice
		if err := rows.Scan(
			&inv.ID, &inv.InvoiceNo, &inv.ClientReadingID, &inv.OrgID, &inv.OrgName,
			&inv.MeterID, &inv.MeterNumber, &inv.HomeownerName, &inv.HouseNo, &inv.ZoneName,
			&inv.PeriodID, &inv.PeriodName, &inv.LastMeter, &inv.CurrentMeter, &inv.WaterUsed,
			&inv.Paid, &inv.ReserveMeter, &inv.Vat, &inv.TotalPaid,
			&inv.ReadingPhotoURL, &inv.OCRText, &inv.OCRConfidence, &inv.Status,
			&inv.PaymentMethod, &inv.ReceiptNo, &inv.PaidAt, &inv.CashierID,
			&inv.RecordedAt,
		); err != nil {
			return nil, err
		}
		out = append(out, inv)
	}
	return out, rows.Err()
}

func (s *Store) ListUnpaidArrearsByOrg(ctx context.Context, orgID *int64, excludePeriodID *int64) ([]application.WaterInvoice, error) {
	q := invoiceSelectCols + `
WHERE ($1::bigint IS NULL OR inv.org_id = $1)
  AND inv.deleted_at IS NULL
  AND inv.status IN ('invoice', 'owe')
  AND ($2::bigint IS NULL OR inv.inv_period_id_fk <> $2)
ORDER BY inv.inv_period_id_fk ASC, inv.id ASC
`
	rows, err := s.db.Query(ctx, q, orgID, excludePeriodID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.WaterInvoice{}
	for rows.Next() {
		inv, err := scanInvoiceRow(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, inv)
	}
	return out, rows.Err()
}

func (s *Store) ListInvoicesByReportFilter(ctx context.Context, orgID *int64, filter application.CollectionReportFilter) ([]application.WaterInvoice, error) {
	q := invoiceSelectCols + `
WHERE ($1::bigint IS NULL OR inv.org_id = $1)
  AND inv.deleted_at IS NULL
  AND ($2::text = '' OR inv.status = $2)
  AND ($3::bigint IS NULL OR inv.inv_period_id_fk = $3)
  AND ($4::timestamptz IS NULL OR COALESCE(inv.paid_at, inv.recorded_at) >= $4)
  AND ($5::timestamptz IS NULL OR COALESCE(inv.paid_at, inv.recorded_at) <= $5)
ORDER BY inv.id DESC
`
	rows, err := s.db.Query(ctx, q, orgID, strings.TrimSpace(filter.Status), filter.PeriodID, filter.FromDate, filter.ToDate)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []application.WaterInvoice{}
	for rows.Next() {
		inv, err := scanInvoiceRow(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, inv)
	}
	return out, rows.Err()
}

func (s *Store) PayInvoice(ctx context.Context, orgID *int64, cmd application.PayWaterInvoiceCommand) (application.WaterInvoice, error) {
	method := strings.TrimSpace(cmd.PaymentMethod)
	if method == "" {
		method = "cash"
	}

	var updated application.WaterInvoice
	err := s.withOrgTx(ctx, orgID, func(tx pgx.Tx) error {
		// Look up meter_id first so we always lock tw_meter_infos before tw_invoice
		// (consistent global lock order with RecordMeterReading/SyncOfflineReadings/PayInvoicesBulk).
		var invOrgID, meterID int64
		err := tx.QueryRow(ctx, `
SELECT org_id, meter_id_fk
FROM tw_invoice
WHERE id = $1 AND ($2::bigint IS NULL OR org_id = $2) AND deleted_at IS NULL
`, cmd.InvoiceID, orgID).Scan(&invOrgID, &meterID)
		if errors.Is(err, pgx.ErrNoRows) {
			return application.ErrNotFound
		}
		if err != nil {
			return err
		}

		// Lock meter row first
		var lockedMeterID int64
		if err := tx.QueryRow(ctx, `
SELECT meter_id
FROM tw_meter_infos
WHERE meter_id = $1 AND org_id = $2 AND deleted_at IS NULL
FOR UPDATE
`, meterID, invOrgID).Scan(&lockedMeterID); err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}

		// Lock invoice row and verify it is unpaid
		var paid, vat, reserveMeter, totalPaid float64
		var status string
		err = tx.QueryRow(ctx, `
SELECT paid::float8, vat::float8, reserve_meter::float8, totalpaid::float8, status
FROM tw_invoice
WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL
FOR UPDATE
`, cmd.InvoiceID, invOrgID).Scan(&paid, &vat, &reserveMeter, &totalPaid, &status)
		if errors.Is(err, pgx.ErrNoRows) {
			return application.ErrNotFound
		}
		if err != nil {
			return err
		}
		st := strings.ToLower(strings.TrimSpace(status))
		if st != "invoice" && st != "owe" {
			return fmt.Errorf("%w: invoice %d is already paid or not payable", application.ErrConflict, cmd.InvoiceID)
		}

		var accID int64
		if err := tx.QueryRow(ctx, `
INSERT INTO tw_acc_transactions (org_id, meter_id_fk, paidsum, vatsum, reserve_meter_sum, totalpaidsum, payment_method, status, cashier)
VALUES ($1, $2, $3, $4, $5, $6, $7, '1', $8)
RETURNING id
`, invOrgID, meterID, paid, vat, reserveMeter, totalPaid, method, cmd.CashierID).Scan(&accID); err != nil {
			return err
		}

		if _, err := tx.Exec(ctx, `
UPDATE tw_invoice
SET status = 'paid',
    payment_method = $2,
    receipt_no = 'RC-' || TO_CHAR(NOW(), 'YYYYMM') || '-' || LPAD(id::text, 4, '0'),
    paid_at = NOW(),
    cashier_id = $3,
    acc_trans_id_fk = $4,
    updated_at = NOW()
WHERE id = $1 AND org_id = $5 AND deleted_at IS NULL
`, cmd.InvoiceID, method, cmd.CashierID, accID, invOrgID); err != nil {
			return err
		}

		if _, err := tx.Exec(ctx, `
UPDATE tw_meter_infos
SET owe_count = GREATEST(0, owe_count - 1), updated_at = NOW()
WHERE meter_id = $1 AND org_id = $2 AND deleted_at IS NULL
`, meterID, invOrgID); err != nil {
			return err
		}

		updated, err = s.getInvoiceByID(ctx, tx, &invOrgID, cmd.InvoiceID)
		return err
	})
	if err != nil {
		return application.WaterInvoice{}, err
	}
	return updated, nil
}

func (s *Store) FindUnpaidInvoices(ctx context.Context, orgID *int64, userID int64) ([]application.WaterInvoice, error) {
	const q = `
SELECT inv.id, inv.inv_no, COALESCE(inv.client_reading_id, ''), inv.org_id, COALESCE(o.org_name, 'อบต.ห้องแซง'),
       inv.meter_id_fk, COALESCE(m.meternumber, ''), COALESCE(m.submeter_name, ''),
       COALESCE(u.house_no, ''), COALESCE(z.zone_name, ''),
       inv.inv_period_id_fk, COALESCE(p.inv_p_name, ''),
       inv.lastmeter::float8, inv.currentmeter::float8, inv.water_used::float8,
       inv.paid::float8, inv.reserve_meter::float8, inv.vat::float8, inv.totalpaid::float8,
       inv.reading_photo_url, inv.ocr_text, inv.ocr_confidence::float8, inv.status,
       COALESCE(inv.payment_method, ''), COALESCE(inv.receipt_no, ''), COALESCE(inv.paid_at::text, ''), COALESCE(inv.cashier_id, 0),
       inv.recorded_at::text, COALESCE(inv.version, 1)
FROM tw_invoice inv
INNER JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk
LEFT JOIN organizations o ON o.id = inv.org_id
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN invoice_period p ON p.id = inv.inv_period_id_fk
WHERE m.user_id = $1
  AND ($2::bigint IS NULL OR inv.org_id = $2)
  AND inv.deleted_at IS NULL
  AND inv.status IN ('invoice', 'owe')
ORDER BY inv.inv_period_id_fk ASC, inv.id ASC
`
	rows, err := s.db.Query(ctx, q, userID, orgID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]application.WaterInvoice, 0)
	for rows.Next() {
		var inv application.WaterInvoice
		if err := rows.Scan(
			&inv.ID, &inv.InvoiceNo, &inv.ClientReadingID, &inv.OrgID, &inv.OrgName,
			&inv.MeterID, &inv.MeterNumber, &inv.HomeownerName, &inv.HouseNo, &inv.ZoneName,
			&inv.PeriodID, &inv.PeriodName, &inv.LastMeter, &inv.CurrentMeter, &inv.WaterUsed,
			&inv.Paid, &inv.ReserveMeter, &inv.Vat, &inv.TotalPaid,
			&inv.ReadingPhotoURL, &inv.OCRText, &inv.OCRConfidence, &inv.Status,
			&inv.PaymentMethod, &inv.ReceiptNo, &inv.PaidAt, &inv.CashierID,
			&inv.RecordedAt,
		); err != nil {
			return nil, err
		}
		out = append(out, inv)
	}
	return out, rows.Err()
}

func (s *Store) createPaymentBatch(ctx context.Context, tx pgx.Tx, batchID string, orgID, userID int64, totalAmount float64, receivedBy int64) (string, error) {
	const q = `
INSERT INTO payment_batches (id, org_id, user_id, total_amount, paid_at, received_by)
VALUES ($1::uuid, $2, $3, $4, NOW(), $5)
RETURNING paid_at::text
`
	var paidAt string
	err := tx.QueryRow(ctx, q, batchID, orgID, userID, totalAmount, receivedBy).Scan(&paidAt)
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" {
			return "", fmt.Errorf("%w: duplicate batch_id", application.ErrConflict)
		}
		return "", err
	}
	return paidAt, nil
}

func (s *Store) PayInvoicesBulk(ctx context.Context, orgID *int64, cmd application.BulkPaymentCommand) (application.PaymentBatchResult, error) {
	batchID := strings.ToLower(strings.TrimSpace(cmd.BatchID))
	method := strings.TrimSpace(cmd.PaymentMethod)
	if method == "" {
		method = "cash"
	}
	cashierID := cmd.CashierID
	if cashierID <= 0 {
		cashierID = 1
	}

	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.PaymentBatchResult{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.PaymentBatchResult{}, err
	}

	// Idempotency guard: check if batch_id already exists (scoped by org_id when tenant-bound)
	var exists bool
	if err := tx.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM payment_batches WHERE id = $1::uuid AND ($2::bigint IS NULL OR org_id = $2))`, batchID, orgID).Scan(&exists); err != nil {
		return application.PaymentBatchResult{}, err
	}
	if exists {
		return application.PaymentBatchResult{}, fmt.Errorf("%w: duplicate batch_id", application.ErrConflict)
	}

	// Deterministic ascending lock order:
	// 1. Sort & deduplicate invoice IDs
	// 2. Lock referenced tw_meter_infos in ascending meter_id order FIRST
	// 3. Lock tw_invoice rows in ascending id order SECOND
	// This matches RecordMeterReading / SyncOfflineReadings / PayInvoice and eliminates AB-BA deadlocks.
	sortedInvIDs := sortAndDedupeInt64s(cmd.InvoiceIDs)
	meterIDSet := make(map[int64]struct{}, len(sortedInvIDs))
	meterIDs := make([]int64, 0, len(sortedInvIDs))
	mLookupRows, err := tx.Query(ctx, `
SELECT DISTINCT meter_id_fk
FROM tw_invoice
WHERE id = ANY($1::bigint[])
  AND ($2::bigint IS NULL OR org_id = $2)
  AND deleted_at IS NULL
ORDER BY meter_id_fk ASC
`, sortedInvIDs, orgID)
	if err != nil {
		return application.PaymentBatchResult{}, err
	}
	for mLookupRows.Next() {
		var mid int64
		if scanErr := mLookupRows.Scan(&mid); scanErr != nil {
			mLookupRows.Close()
			return application.PaymentBatchResult{}, scanErr
		}
		if _, seen := meterIDSet[mid]; !seen {
			meterIDSet[mid] = struct{}{}
			meterIDs = append(meterIDs, mid)
		}
	}
	if err := mLookupRows.Err(); err != nil {
		mLookupRows.Close()
		return application.PaymentBatchResult{}, err
	}
	mLookupRows.Close()

	if len(meterIDs) > 0 {
		mLockRows, lockErr := tx.Query(ctx, `
SELECT meter_id
FROM tw_meter_infos
WHERE meter_id = ANY($1::bigint[])
  AND ($2::bigint IS NULL OR org_id = $2)
  AND deleted_at IS NULL
ORDER BY meter_id ASC
FOR UPDATE
`, meterIDs, orgID)
		if lockErr != nil {
			return application.PaymentBatchResult{}, lockErr
		}
		for mLockRows.Next() {
			var mid int64
			if scanErr := mLockRows.Scan(&mid); scanErr != nil {
				mLockRows.Close()
				return application.PaymentBatchResult{}, scanErr
			}
		}
		if err := mLockRows.Err(); err != nil {
			mLockRows.Close()
			return application.PaymentBatchResult{}, err
		}
		mLockRows.Close()
	}

	type lockedInvoice struct {
		id           int64
		orgID        int64
		meterID      int64
		userID       int64
		paid         float64
		vat          float64
		reserveMeter float64
		totalPaid    float64
		status       string
	}

	var resolvedOrgID int64
	if orgID != nil {
		resolvedOrgID = *orgID
	}

	locked := make([]lockedInvoice, 0, len(sortedInvIDs))
	foundByID := make(map[int64]bool, len(sortedInvIDs))
	var serverTotal float64
	const qLockBatch = `
SELECT inv.id, inv.org_id, inv.meter_id_fk, m.user_id,
       inv.paid::float8, inv.vat::float8, inv.reserve_meter::float8, inv.totalpaid::float8, inv.status
FROM tw_invoice inv
INNER JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk AND m.org_id = inv.org_id AND m.deleted_at IS NULL
WHERE inv.id = ANY($1::bigint[])
  AND ($2::bigint IS NULL OR inv.org_id = $2)
  AND inv.deleted_at IS NULL
ORDER BY inv.id ASC
FOR UPDATE OF inv
`
	lockRows, err := tx.Query(ctx, qLockBatch, sortedInvIDs, orgID)
	if err != nil {
		return application.PaymentBatchResult{}, err
	}
	for lockRows.Next() {
		var row lockedInvoice
		if scanErr := lockRows.Scan(
			&row.id, &row.orgID, &row.meterID, &row.userID,
			&row.paid, &row.vat, &row.reserveMeter, &row.totalPaid, &row.status,
		); scanErr != nil {
			lockRows.Close()
			return application.PaymentBatchResult{}, scanErr
		}
		foundByID[row.id] = true
		locked = append(locked, row)
	}
	if err := lockRows.Err(); err != nil {
		lockRows.Close()
		return application.PaymentBatchResult{}, err
	}
	lockRows.Close()

	for _, invID := range sortedInvIDs {
		if !foundByID[invID] {
			return application.PaymentBatchResult{}, fmt.Errorf("%w: invoice %d not found", application.ErrNotFound, invID)
		}
	}

	oweDecByMeter := make(map[int64]int, len(locked))
	for _, row := range locked {
		if resolvedOrgID == 0 {
			resolvedOrgID = row.orgID
		} else if row.orgID != resolvedOrgID {
			return application.PaymentBatchResult{}, fmt.Errorf("%w: invoice %d belongs to another organization", application.ErrForbidden, row.id)
		}
		if row.userID != cmd.UserID {
			return application.PaymentBatchResult{}, fmt.Errorf("%w: invoice %d does not belong to user %d", application.ErrForbidden, row.id, cmd.UserID)
		}
		st := strings.ToLower(strings.TrimSpace(row.status))
		if st != "invoice" && st != "owe" {
			return application.PaymentBatchResult{}, fmt.Errorf("%w: invoice %d is already paid or not payable", application.ErrConflict, row.id)
		}
		serverTotal += row.totalPaid
		oweDecByMeter[row.meterID]++
	}

	serverTotal = math.Round(serverTotal*100) / 100
	if cmd.Amount+0.01 < serverTotal {
		return application.PaymentBatchResult{}, fmt.Errorf("%w: payment amount %.2f is less than total due %.2f", application.ErrBadRequest, cmd.Amount, serverTotal)
	}

	paidAt, err := s.createPaymentBatch(ctx, tx, batchID, resolvedOrgID, cmd.UserID, serverTotal, cashierID)
	if err != nil {
		return application.PaymentBatchResult{}, err
	}

	receiptNo := fmt.Sprintf("RC-BATCH-%s-%s", time.Now().UTC().Format("200601"), strings.ToUpper(batchID[:8]))
	const qInsAcc = `
INSERT INTO tw_acc_transactions (
    org_id, meter_id_fk, paidsum, vatsum, reserve_meter_sum, totalpaidsum,
    payment_method, status, cashier, batch_payment_id
) VALUES ($1, $2, $3, $4, $5, $6, $7, '1', $8, $9::uuid)
RETURNING id
`
	const qUpdInv = `
UPDATE tw_invoice
SET status = 'paid',
    payment_method = $2,
    receipt_no = $3,
    paid_at = NOW(),
    cashier_id = $4,
    acc_trans_id_fk = $5,
    updated_at = NOW()
WHERE id = $1 AND org_id = $6 AND deleted_at IS NULL
`
	const qUpdMeter = `
UPDATE tw_meter_infos
SET owe_count = GREATEST(0, owe_count - $3), updated_at = NOW()
WHERE meter_id = $1 AND org_id = $2 AND deleted_at IS NULL
`
	for _, row := range locked {
		var accID int64
		if err := tx.QueryRow(ctx, qInsAcc,
			resolvedOrgID, row.meterID, row.paid, row.vat, row.reserveMeter, row.totalPaid,
			method, cashierID, batchID,
		).Scan(&accID); err != nil {
			return application.PaymentBatchResult{}, err
		}
		if _, err := tx.Exec(ctx, qUpdInv, row.id, method, receiptNo, cashierID, accID, resolvedOrgID); err != nil {
			return application.PaymentBatchResult{}, err
		}
	}
	// Update meters in deterministic ascending meter_id order
	for _, mid := range meterIDs {
		if dec := oweDecByMeter[mid]; dec > 0 {
			if _, err := tx.Exec(ctx, qUpdMeter, mid, resolvedOrgID, dec); err != nil {
				return application.PaymentBatchResult{}, err
			}
		}
	}

	const qFetch = `
SELECT inv.id, inv.inv_no, COALESCE(inv.client_reading_id, ''), inv.org_id, COALESCE(o.org_name, 'อบต.ห้องแซง'),
       inv.meter_id_fk, COALESCE(m.meternumber, ''), COALESCE(m.submeter_name, ''),
       COALESCE(u.house_no, ''), COALESCE(z.zone_name, ''),
       inv.inv_period_id_fk, COALESCE(p.inv_p_name, ''),
       inv.lastmeter::float8, inv.currentmeter::float8, inv.water_used::float8,
       inv.paid::float8, inv.reserve_meter::float8, inv.vat::float8, inv.totalpaid::float8,
       inv.reading_photo_url, inv.ocr_text, inv.ocr_confidence::float8, inv.status,
       COALESCE(inv.payment_method, ''), COALESCE(inv.receipt_no, ''), COALESCE(inv.paid_at::text, ''), COALESCE(inv.cashier_id, 0),
       inv.recorded_at::text, COALESCE(inv.version, 1)
FROM tw_invoice inv
LEFT JOIN organizations o ON o.id = inv.org_id
LEFT JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN invoice_period p ON p.id = inv.inv_period_id_fk
WHERE inv.id = ANY($1::bigint[]) AND inv.org_id = $2
ORDER BY inv.inv_period_id_fk ASC, inv.id ASC
`
	rows, err := tx.Query(ctx, qFetch, cmd.InvoiceIDs, resolvedOrgID)
	if err != nil {
		return application.PaymentBatchResult{}, err
	}
	paidInvoices := make([]application.WaterInvoice, 0, len(locked))
	for rows.Next() {
		var inv application.WaterInvoice
		if err := rows.Scan(
			&inv.ID, &inv.InvoiceNo, &inv.ClientReadingID, &inv.OrgID, &inv.OrgName,
			&inv.MeterID, &inv.MeterNumber, &inv.HomeownerName, &inv.HouseNo, &inv.ZoneName,
			&inv.PeriodID, &inv.PeriodName, &inv.LastMeter, &inv.CurrentMeter, &inv.WaterUsed,
			&inv.Paid, &inv.ReserveMeter, &inv.Vat, &inv.TotalPaid,
			&inv.ReadingPhotoURL, &inv.OCRText, &inv.OCRConfidence, &inv.Status,
			&inv.PaymentMethod, &inv.ReceiptNo, &inv.PaidAt, &inv.CashierID,
			&inv.RecordedAt,
		); err != nil {
			rows.Close()
			return application.PaymentBatchResult{}, err
		}
		paidInvoices = append(paidInvoices, inv)
	}
	if err := rows.Err(); err != nil {
		rows.Close()
		return application.PaymentBatchResult{}, err
	}
	rows.Close()

	if err := tx.Commit(ctx); err != nil {
		return application.PaymentBatchResult{}, err
	}

	return application.PaymentBatchResult{
		BatchID:       batchID,
		OrgID:         resolvedOrgID,
		UserID:        cmd.UserID,
		TotalAmount:   serverTotal,
		PaymentMethod: method,
		ReceiptNo:     receiptNo,
		PaidAt:        paidAt,
		ReceivedBy:    cashierID,
		Invoices:      paidInvoices,
	}, nil
}

const debtNoticeSelectCols = `
SELECT dn.id::text, dn.org_id, dn.user_id,
       COALESCE(TRIM(CONCAT(u.prefix, u.firstname, ' ', u.lastname)), ''),
       COALESCE(u.house_no, ''),
       COALESCE((SELECT m.meternumber FROM tw_meter_infos m WHERE m.user_id = dn.user_id AND m.org_id = dn.org_id ORDER BY m.meter_id ASC LIMIT 1), ''),
       dn.invoice_ids, dn.total_overdue_amount::float8, dn.status,
       COALESCE(dn.notice_sent_at::text, ''),
       COALESCE(dn.cut_at::text, ''), dn.cut_by, dn.cut_meter_reading::float8,
       COALESCE(dn.restored_at::text, ''), dn.restored_by,
       dn.created_at::text, COALESCE(dn.version, 1)
FROM debt_notices dn
LEFT JOIN users u ON u.id = dn.user_id AND u.org_id = dn.org_id
`

func scanDebtNotice(row pgx.Row) (application.DebtNotice, error) {
	var n application.DebtNotice
	if err := row.Scan(
		&n.ID, &n.OrgID, &n.UserID,
		&n.HomeownerName, &n.HouseNo, &n.MeterNumber,
		&n.InvoiceIDs, &n.TotalOverdueAmount, &n.Status,
		&n.NoticeSentAt,
		&n.CutAt, &n.CutBy, &n.CutMeterReading,
		&n.RestoredAt, &n.RestoredBy,
		&n.CreatedAt, &n.Version,
	); err != nil {
		return application.DebtNotice{}, err
	}
	if n.InvoiceIDs == nil {
		n.InvoiceIDs = []int64{}
	}
	return n, nil
}

func (s *Store) InsertDebtNotice(ctx context.Context, orgID *int64, cmd application.CreateDebtNoticeCommand) (application.DebtNotice, error) {
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.DebtNotice{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.DebtNotice{}, err
	}

	var resolvedOrgID int64
	if orgID != nil {
		resolvedOrgID = *orgID
	}

	idemKey := strings.TrimSpace(cmd.IdempotencyKey)
	if idemKey != "" && resolvedOrgID > 0 {
		existing, findErr := scanDebtNotice(tx.QueryRow(ctx, debtNoticeSelectCols+`WHERE dn.org_id = $1 AND dn.idempotency_key = $2 AND dn.deleted_at IS NULL LIMIT 1`, resolvedOrgID, idemKey))
		if findErr == nil {
			return existing, nil
		}
	}

	sortedInvIDs := sortAndDedupeInt64s(cmd.InvoiceIDs)
	var totalOverdue float64
	const qInv = `
SELECT inv.org_id, m.user_id, inv.totalpaid::float8, inv.status
FROM tw_invoice inv
INNER JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk AND m.org_id = inv.org_id AND m.deleted_at IS NULL
WHERE inv.id = $1 AND ($2::bigint IS NULL OR inv.org_id = $2) AND inv.deleted_at IS NULL
FOR UPDATE OF inv
`
	for _, invID := range sortedInvIDs {
		var invOrgID, invUserID int64
		var totalPaid float64
		var status string
		err := tx.QueryRow(ctx, qInv, invID, orgID).Scan(&invOrgID, &invUserID, &totalPaid, &status)
		if errors.Is(err, pgx.ErrNoRows) {
			return application.DebtNotice{}, fmt.Errorf("%w: invoice %d not found", application.ErrNotFound, invID)
		}
		if err != nil {
			return application.DebtNotice{}, err
		}
		if resolvedOrgID == 0 {
			resolvedOrgID = invOrgID
		} else if invOrgID != resolvedOrgID {
			return application.DebtNotice{}, fmt.Errorf("%w: invoice %d belongs to another organization", application.ErrForbidden, invID)
		}
		if invUserID != cmd.UserID {
			return application.DebtNotice{}, fmt.Errorf("%w: invoice %d does not belong to user %d", application.ErrForbidden, invID, cmd.UserID)
		}
		st := strings.ToLower(strings.TrimSpace(status))
		if st != "invoice" && st != "owe" {
			return application.DebtNotice{}, fmt.Errorf("%w: invoice %d is already paid", application.ErrConflict, invID)
		}
		totalOverdue += totalPaid
	}
	totalOverdue = math.Round(totalOverdue*100) / 100

	if idemKey != "" {
		existing, findErr := scanDebtNotice(tx.QueryRow(ctx, debtNoticeSelectCols+`WHERE dn.org_id = $1 AND dn.idempotency_key = $2 AND dn.deleted_at IS NULL LIMIT 1`, resolvedOrgID, idemKey))
		if findErr == nil {
			return existing, nil
		}
	}

	var overlapExists bool
	if err := tx.QueryRow(ctx, `
SELECT EXISTS(
  SELECT 1 FROM debt_notices
  WHERE org_id = $1 AND user_id = $2 AND deleted_at IS NULL
    AND status IN ('pending', 'sent', 'cut')
    AND invoice_ids && $3::bigint[]
)
`, resolvedOrgID, cmd.UserID, sortedInvIDs).Scan(&overlapExists); err != nil {
		return application.DebtNotice{}, err
	}
	if overlapExists {
		return application.DebtNotice{}, fmt.Errorf("%w: an active debt notice already exists for one or more selected invoices", application.ErrConflict)
	}

	const qIns = `
INSERT INTO debt_notices (org_id, user_id, invoice_ids, total_overdue_amount, status, notice_sent_at, idempotency_key)
VALUES ($1, $2, $3::bigint[], $4, 'sent', NOW(), NULLIF($5, ''))
RETURNING id::text
`
	var newID string
	if err := tx.QueryRow(ctx, qIns, resolvedOrgID, cmd.UserID, sortedInvIDs, totalOverdue, idemKey).Scan(&newID); err != nil {
		if idemKey != "" && isUniqueViolation(err) {
			_ = tx.Rollback(ctx)
			return scanDebtNotice(s.db.QueryRow(ctx, debtNoticeSelectCols+`WHERE dn.org_id = $1 AND dn.idempotency_key = $2 AND dn.deleted_at IS NULL LIMIT 1`, resolvedOrgID, idemKey))
		}
		if isUniqueViolation(err) {
			return application.DebtNotice{}, fmt.Errorf("%w: duplicate debt notice", application.ErrConflict)
		}
		return application.DebtNotice{}, err
	}

	notice, err := scanDebtNotice(tx.QueryRow(ctx, debtNoticeSelectCols+`WHERE dn.id = $1::uuid AND dn.org_id = $2`, newID, resolvedOrgID))
	if err != nil {
		return application.DebtNotice{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.DebtNotice{}, err
	}
	return notice, nil
}

func (s *Store) FindDebtNotices(ctx context.Context, orgID *int64, filter application.DebtNoticeFilter) ([]application.DebtNotice, error) {
	q := debtNoticeSelectCols + `
WHERE ($1::bigint IS NULL OR dn.org_id = $1)
  AND dn.deleted_at IS NULL
  AND ($2 = '' OR LOWER(dn.status) = LOWER($2))
  AND ($3::bigint IS NULL OR dn.user_id = $3)
ORDER BY dn.created_at DESC
`
	rows, err := s.db.Query(ctx, q, orgID, strings.TrimSpace(filter.Status), filter.UserID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]application.DebtNotice, 0)
	for rows.Next() {
		n, err := scanDebtNotice(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, rows.Err()
}

func (s *Store) FindDebtNoticeByID(ctx context.Context, orgID *int64, id string) (application.DebtNotice, error) {
	if !application.IsValidUUID(id) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	q := debtNoticeSelectCols + `WHERE dn.id = $1::uuid AND ($2::bigint IS NULL OR dn.org_id = $2) AND dn.deleted_at IS NULL`
	n, err := scanDebtNotice(s.db.QueryRow(ctx, q, strings.TrimSpace(id), orgID))
	if errors.Is(err, pgx.ErrNoRows) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	if err != nil {
		return application.DebtNotice{}, err
	}
	return n, nil
}

func (s *Store) CutMeterByDebtNotice(ctx context.Context, orgID *int64, id string, cmd application.CutMeterCommand) (application.DebtNotice, error) {
	if !application.IsValidUUID(id) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.DebtNotice{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.DebtNotice{}, err
	}

	var noticeOrgID, noticeUserID, curVersion int64
	var status string
	err = tx.QueryRow(ctx, `
SELECT org_id, user_id, status, COALESCE(version, 1)
FROM debt_notices
WHERE id = $1::uuid AND ($2::bigint IS NULL OR org_id = $2) AND deleted_at IS NULL
FOR UPDATE
`, strings.TrimSpace(id), orgID).Scan(&noticeOrgID, &noticeUserID, &status, &curVersion)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	if err != nil {
		return application.DebtNotice{}, err
	}
	if status != application.DebtNoticeStatusSent && status != application.DebtNoticeStatusPending {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice status %q cannot be cut", application.ErrConflict, status)
	}
	if cmd.Version != nil && curVersion != *cmd.Version {
		return application.DebtNotice{}, fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
	}

	// Lock active non-deleted meters for this user in ascending meter_id order before updating.
	mRows, err := tx.Query(ctx, `
SELECT meter_id
FROM tw_meter_infos
WHERE user_id = $1 AND org_id = $2 AND deleted_at IS NULL AND status = 'active'
ORDER BY meter_id ASC
FOR UPDATE
`, noticeUserID, noticeOrgID)
	if err != nil {
		return application.DebtNotice{}, err
	}
	targetMeterIDs := make([]int64, 0)
	for mRows.Next() {
		var mid int64
		if scanErr := mRows.Scan(&mid); scanErr != nil {
			mRows.Close()
			return application.DebtNotice{}, scanErr
		}
		targetMeterIDs = append(targetMeterIDs, mid)
	}
	if err := mRows.Err(); err != nil {
		mRows.Close()
		return application.DebtNotice{}, err
	}
	mRows.Close()

	if _, err := tx.Exec(ctx, `
UPDATE debt_notices
SET status = 'cut', cut_meter_reading = $2, cut_by = $3, cut_at = NOW(), version = version + 1
WHERE id = $1::uuid AND org_id = $4 AND deleted_at IS NULL
`, strings.TrimSpace(id), cmd.MeterReading, cmd.CutBy, noticeOrgID); err != nil {
		return application.DebtNotice{}, err
	}

	if len(targetMeterIDs) > 0 {
		if _, err := tx.Exec(ctx, `
UPDATE tw_meter_infos
SET status = 'disconnected', cutmeter = '1', debt_notice_id = $1::uuid, updated_at = NOW()
WHERE meter_id = ANY($2::bigint[]) AND org_id = $3 AND deleted_at IS NULL AND status = 'active'
`, strings.TrimSpace(id), targetMeterIDs, noticeOrgID); err != nil {
			return application.DebtNotice{}, err
		}
	}

	updated, err := scanDebtNotice(tx.QueryRow(ctx, debtNoticeSelectCols+`WHERE dn.id = $1::uuid AND dn.org_id = $2`, strings.TrimSpace(id), noticeOrgID))
	if err != nil {
		return application.DebtNotice{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.DebtNotice{}, err
	}
	return updated, nil
}

func (s *Store) RestoreMeterByDebtNotice(ctx context.Context, orgID *int64, id string, restoredBy int64, version *int64) (application.DebtNotice, error) {
	if !application.IsValidUUID(id) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.DebtNotice{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.DebtNotice{}, err
	}

	var noticeOrgID, noticeUserID, curVersion int64
	var status string
	err = tx.QueryRow(ctx, `
SELECT org_id, user_id, status, COALESCE(version, 1)
FROM debt_notices
WHERE id = $1::uuid AND ($2::bigint IS NULL OR org_id = $2) AND deleted_at IS NULL
FOR UPDATE
`, strings.TrimSpace(id), orgID).Scan(&noticeOrgID, &noticeUserID, &status, &curVersion)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	if err != nil {
		return application.DebtNotice{}, err
	}
	if status != application.DebtNoticeStatusCut {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice status %q cannot be restored", application.ErrConflict, status)
	}
	if version != nil && curVersion != *version {
		return application.DebtNotice{}, fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
	}

	var unpaidCount int
	if err := tx.QueryRow(ctx, `
SELECT COUNT(*)
FROM tw_invoice inv
INNER JOIN tw_meter_infos m ON m.meter_id = inv.meter_id_fk AND m.org_id = inv.org_id AND m.deleted_at IS NULL
WHERE inv.org_id = $1 AND m.org_id = $1 AND m.user_id = $2 AND inv.deleted_at IS NULL AND LOWER(inv.status) IN ('invoice', 'owe')
`, noticeOrgID, noticeUserID).Scan(&unpaidCount); err != nil {
		return application.DebtNotice{}, err
	}
	if unpaidCount > 0 {
		return application.DebtNotice{}, fmt.Errorf("%w: outstanding balance remaining", application.ErrBadRequest)
	}

	// Lock only disconnected non-deleted meters for this user in ascending meter_id order.
	mRows, err := tx.Query(ctx, `
SELECT meter_id
FROM tw_meter_infos
WHERE user_id = $1 AND org_id = $2 AND deleted_at IS NULL
  AND (debt_notice_id = $3::uuid OR (status = 'disconnected' AND cutmeter = '1'))
ORDER BY meter_id ASC
FOR UPDATE
`, noticeUserID, noticeOrgID, strings.TrimSpace(id))
	if err != nil {
		return application.DebtNotice{}, err
	}
	targetMeterIDs := make([]int64, 0)
	for mRows.Next() {
		var mid int64
		if scanErr := mRows.Scan(&mid); scanErr != nil {
			mRows.Close()
			return application.DebtNotice{}, scanErr
		}
		targetMeterIDs = append(targetMeterIDs, mid)
	}
	if err := mRows.Err(); err != nil {
		mRows.Close()
		return application.DebtNotice{}, err
	}
	mRows.Close()

	if _, err := tx.Exec(ctx, `
UPDATE debt_notices
SET status = 'restored', restored_by = $2, restored_at = NOW(), version = version + 1
WHERE id = $1::uuid AND org_id = $3 AND deleted_at IS NULL
`, strings.TrimSpace(id), restoredBy, noticeOrgID); err != nil {
		return application.DebtNotice{}, err
	}

	if len(targetMeterIDs) > 0 {
		if _, err := tx.Exec(ctx, `
UPDATE tw_meter_infos
SET status = 'active', cutmeter = '0', updated_at = NOW()
WHERE meter_id = ANY($1::bigint[]) AND org_id = $2 AND deleted_at IS NULL AND status = 'disconnected'
`, targetMeterIDs, noticeOrgID); err != nil {
			return application.DebtNotice{}, err
		}
	}

	updated, err := scanDebtNotice(tx.QueryRow(ctx, debtNoticeSelectCols+`WHERE dn.id = $1::uuid AND dn.org_id = $2`, strings.TrimSpace(id), noticeOrgID))
	if err != nil {
		return application.DebtNotice{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.DebtNotice{}, err
	}
	return updated, nil
}

const incidentListSelectCols = `
SELECT i.id::text, i.org_id, i.reporter_user_id,
       COALESCE(TRIM(CONCAT(u.prefix, u.firstname, ' ', u.lastname)), ''),
       i.incident_type, COALESCE(i.description, ''),
       COALESCE(i.photo_url, ''), i.status,
       i.assigned_to, COALESCE(i.assigned_at::text, ''),
       COALESCE(i.resolved_at::text, ''), COALESCE(i.resolution_note, ''),
       i.created_at::text, COALESCE(i.version, 1)
FROM incidents i
LEFT JOIN users u ON u.id = i.reporter_user_id AND u.org_id = i.org_id
`

const incidentDetailSelectCols = `
SELECT i.id::text, i.org_id, i.reporter_user_id,
       COALESCE(TRIM(CONCAT(u.prefix, u.firstname, ' ', u.lastname)), ''),
       i.incident_type, COALESCE(i.description, ''),
       i.lat::float8, i.lng::float8,
       COALESCE(i.photo_url, ''), i.status,
       i.assigned_to, COALESCE(i.assigned_at::text, ''),
       COALESCE(i.resolved_at::text, ''), COALESCE(i.resolution_note, ''),
       i.created_at::text, COALESCE(i.version, 1)
FROM incidents i
LEFT JOIN users u ON u.id = i.reporter_user_id AND u.org_id = i.org_id
`

func scanIncidentList(row pgx.Row) (application.Incident, error) {
	var inc application.Incident
	if err := row.Scan(
		&inc.ID, &inc.OrgID, &inc.ReporterUserID,
		&inc.ReporterName,
		&inc.IncidentType, &inc.Description,
		&inc.PhotoURL, &inc.Status,
		&inc.AssignedTo, &inc.AssignedAt,
		&inc.ResolvedAt, &inc.ResolutionNote,
		&inc.CreatedAt, &inc.Version,
	); err != nil {
		return application.Incident{}, err
	}
	return inc, nil
}

func scanIncidentDetail(row pgx.Row) (application.Incident, error) {
	var inc application.Incident
	if err := row.Scan(
		&inc.ID, &inc.OrgID, &inc.ReporterUserID,
		&inc.ReporterName,
		&inc.IncidentType, &inc.Description,
		&inc.Lat, &inc.Lng,
		&inc.PhotoURL, &inc.Status,
		&inc.AssignedTo, &inc.AssignedAt,
		&inc.ResolvedAt, &inc.ResolutionNote,
		&inc.CreatedAt, &inc.Version,
	); err != nil {
		return application.Incident{}, err
	}
	return inc, nil
}

func (s *Store) InsertIncident(ctx context.Context, orgID int64, reporterUserID int64, cmd application.CreateIncidentCommand) (application.Incident, error) {
	idemKey := strings.TrimSpace(cmd.IdempotencyKey)
	if idemKey != "" {
		if existing, findErr := scanIncidentDetail(s.db.QueryRow(ctx, incidentDetailSelectCols+`WHERE i.org_id = $1 AND i.idempotency_key = $2 AND i.deleted_at IS NULL LIMIT 1`, orgID, idemKey)); findErr == nil {
			return existing, nil
		}
	}
	var newID string
	err := s.db.QueryRow(ctx, `
INSERT INTO incidents (org_id, reporter_user_id, incident_type, description, lat, lng, photo_url, status, idempotency_key)
VALUES ($1, $2, $3, $4, $5, $6, NULLIF($7, ''), 'open', NULLIF($8, ''))
RETURNING id::text
`, orgID, reporterUserID, strings.ToLower(strings.TrimSpace(cmd.IncidentType)), strings.TrimSpace(cmd.Description), cmd.Lat, cmd.Lng, strings.TrimSpace(cmd.PhotoURL), idemKey).Scan(&newID)
	if err != nil {
		if idemKey != "" && isUniqueViolation(err) {
			return scanIncidentDetail(s.db.QueryRow(ctx, incidentDetailSelectCols+`WHERE i.org_id = $1 AND i.idempotency_key = $2 AND i.deleted_at IS NULL LIMIT 1`, orgID, idemKey))
		}
		if isUniqueViolation(err) {
			return application.Incident{}, fmt.Errorf("%w: duplicate incident", application.ErrConflict)
		}
		return application.Incident{}, err
	}
	return scanIncidentDetail(s.db.QueryRow(ctx, incidentDetailSelectCols+`WHERE i.id = $1::uuid AND i.org_id = $2`, newID, orgID))
}

func (s *Store) FindIncidents(ctx context.Context, orgID *int64, filter application.IncidentFilter) ([]application.Incident, error) {
	q := incidentListSelectCols + `
WHERE ($1::bigint IS NULL OR i.org_id = $1)
  AND i.deleted_at IS NULL
  AND ($2 = '' OR LOWER(i.status) = LOWER($2))
  AND ($3::bigint IS NULL OR i.assigned_to = $3)
ORDER BY i.created_at DESC
`
	rows, err := s.db.Query(ctx, q, orgID, strings.TrimSpace(filter.Status), filter.AssignedTo)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]application.Incident, 0)
	for rows.Next() {
		inc, err := scanIncidentList(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, inc)
	}
	return out, rows.Err()
}

func (s *Store) FindMyIncidents(ctx context.Context, orgID *int64, reporterUserID int64) ([]application.Incident, error) {
	q := incidentListSelectCols + `
WHERE ($1::bigint IS NULL OR i.org_id = $1)
  AND i.deleted_at IS NULL
  AND i.reporter_user_id = $2
ORDER BY i.created_at DESC
`
	rows, err := s.db.Query(ctx, q, orgID, reporterUserID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]application.Incident, 0)
	for rows.Next() {
		inc, err := scanIncidentList(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, inc)
	}
	return out, rows.Err()
}

func (s *Store) FindIncidentByID(ctx context.Context, orgID *int64, id string) (application.Incident, error) {
	trimmed := strings.TrimSpace(id)
	if !application.IsValidUUID(trimmed) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	q := incidentDetailSelectCols + `WHERE i.id = $1::uuid AND ($2::bigint IS NULL OR i.org_id = $2) AND i.deleted_at IS NULL`
	inc, err := scanIncidentDetail(s.db.QueryRow(ctx, q, trimmed, orgID))
	if errors.Is(err, pgx.ErrNoRows) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	if err != nil {
		return application.Incident{}, err
	}
	return inc, nil
}

func (s *Store) AssignIncident(ctx context.Context, orgID *int64, id string, staffID int64, version *int64) (application.Incident, error) {
	trimmed := strings.TrimSpace(id)
	if !application.IsValidUUID(trimmed) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.Incident{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.Incident{}, err
	}

	var incOrgID, curVersion int64
	var status, desc string
	var prevAssigned *int64
	err = tx.QueryRow(ctx, `
SELECT org_id, status, assigned_to, COALESCE(description, ''), COALESCE(version, 1)
FROM incidents
WHERE id = $1::uuid AND ($2::bigint IS NULL OR org_id = $2) AND deleted_at IS NULL
FOR UPDATE
`, trimmed, orgID).Scan(&incOrgID, &status, &prevAssigned, &desc, &curVersion)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	if err != nil {
		return application.Incident{}, err
	}
	if status != application.IncidentStatusOpen && status != application.IncidentStatusInProgress {
		return application.Incident{}, fmt.Errorf("%w: incident status %q cannot be assigned", application.ErrBadRequest, status)
	}
	if version != nil && curVersion != *version {
		return application.Incident{}, fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
	}

	var staffExists bool
	if err := tx.QueryRow(ctx, `
SELECT EXISTS(SELECT 1 FROM users WHERE id = $1 AND org_id = $2 AND deleted_at IS NULL)
`, staffID, incOrgID).Scan(&staffExists); err != nil {
		return application.Incident{}, err
	}
	if !staffExists {
		return application.Incident{}, fmt.Errorf("%w: staff_id not found in organization", application.ErrBadRequest)
	}

	if prevAssigned != nil && *prevAssigned != staffID {
		note := fmt.Sprintf("[reassigned from staff #%d]", *prevAssigned)
		if strings.TrimSpace(desc) == "" {
			desc = note
		} else {
			desc = desc + "\n" + note
		}
	}

	if _, err := tx.Exec(ctx, `
UPDATE incidents
SET status = 'in_progress', assigned_to = $2, assigned_at = NOW(), description = $3, version = version + 1
WHERE id = $1::uuid AND org_id = $4
`, trimmed, staffID, desc, incOrgID); err != nil {
		return application.Incident{}, err
	}

	updated, err := scanIncidentDetail(tx.QueryRow(ctx, incidentDetailSelectCols+`WHERE i.id = $1::uuid AND i.org_id = $2`, trimmed, incOrgID))
	if err != nil {
		return application.Incident{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.Incident{}, err
	}
	return updated, nil
}

func (s *Store) ResolveIncident(ctx context.Context, orgID *int64, id string, resolutionNote string, version *int64) (application.Incident, error) {
	trimmed := strings.TrimSpace(id)
	if !application.IsValidUUID(trimmed) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return application.Incident{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := setOrgContext(ctx, tx, orgID); err != nil {
		return application.Incident{}, err
	}

	var incOrgID, curVersion int64
	var status string
	err = tx.QueryRow(ctx, `
SELECT org_id, status, COALESCE(version, 1)
FROM incidents
WHERE id = $1::uuid AND ($2::bigint IS NULL OR org_id = $2) AND deleted_at IS NULL
FOR UPDATE
`, trimmed, orgID).Scan(&incOrgID, &status, &curVersion)
	if errors.Is(err, pgx.ErrNoRows) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	if err != nil {
		return application.Incident{}, err
	}
	if status != application.IncidentStatusInProgress {
		return application.Incident{}, fmt.Errorf("%w: incident status %q must be in_progress to resolve", application.ErrBadRequest, status)
	}
	if version != nil && curVersion != *version {
		return application.Incident{}, fmt.Errorf("%w: record was modified by another screen; please refresh", application.ErrConflict)
	}

	if _, err := tx.Exec(ctx, `
UPDATE incidents
SET status = 'resolved', resolved_at = NOW(), resolution_note = $2, version = version + 1
WHERE id = $1::uuid AND org_id = $3
`, trimmed, strings.TrimSpace(resolutionNote), incOrgID); err != nil {
		return application.Incident{}, err
	}

	updated, err := scanIncidentDetail(tx.QueryRow(ctx, incidentDetailSelectCols+`WHERE i.id = $1::uuid AND i.org_id = $2`, trimmed, incOrgID))
	if err != nil {
		return application.Incident{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return application.Incident{}, err
	}
	return updated, nil
}

func (s *Store) GetLiffPortalData(ctx context.Context, lineUserID, meterNumber, houseNo string) (application.LiffResidentPortalData, error) {
	trimmedLine := strings.TrimSpace(lineUserID)
	trimmedMeter := strings.TrimSpace(meterNumber)
	trimmedHouse := strings.TrimSpace(houseNo)
	if trimmedLine == "" && trimmedMeter == "" && trimmedHouse == "" {
		return application.LiffResidentPortalData{}, application.ErrNotFound
	}

	const qUserBase = `
SELECT u.id, u.org_id, u.username, u.prefix, u.firstname, u.lastname, u.house_no, u.address,
       u.zone_id, COALESCE(z.zone_name, ''), u.subzone_id, COALESCE(sz.subzone_name, ''),
       u.tambon_code, COALESCE(t.tambon_name, 'ห้องแซง'), u.district_code, u.province_code,
       u.phone, u.line_user_id, u.image, u.status
FROM users u
LEFT JOIN zones z ON z.id = u.zone_id
LEFT JOIN subzones sz ON sz.id = u.subzone_id
LEFT JOIN tambons t ON t.id = u.tambon_code
`
	var owner application.HomeownerUser
	var found bool

	scanOwner := func(row pgx.Row) error {
		return row.Scan(
			&owner.ID, &owner.OrgID, &owner.Username, &owner.Prefix, &owner.FirstName, &owner.LastName, &owner.HouseNo, &owner.Address,
			&owner.ZoneID, &owner.ZoneName, &owner.SubzoneID, &owner.SubzoneName,
			&owner.TambonCode, &owner.TambonName, &owner.DistrictCode, &owner.ProvinceCode,
			&owner.Phone, &owner.LineUserID, &owner.ImageURL, &owner.Status,
		)
	}

	if trimmedLine != "" {
		if err := scanOwner(s.db.QueryRow(ctx, qUserBase+`WHERE LOWER(u.line_user_id) = LOWER($1) AND u.deleted_at IS NULL LIMIT 1`, trimmedLine)); err == nil {
			found = true
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return application.LiffResidentPortalData{}, err
		}
	}
	if !found && trimmedMeter != "" {
		const qByMeter = `
SELECT u.id, u.org_id, u.username, u.prefix, u.firstname, u.lastname, u.house_no, u.address,
       u.zone_id, COALESCE(z.zone_name, ''), u.subzone_id, COALESCE(sz.subzone_name, ''),
       u.tambon_code, COALESCE(t.tambon_name, 'ห้องแซง'), u.district_code, u.province_code,
       u.phone, u.line_user_id, u.image, u.status
FROM tw_meter_infos m
INNER JOIN users u ON u.id = m.user_id AND u.org_id = m.org_id
LEFT JOIN zones z ON z.id = u.zone_id
LEFT JOIN subzones sz ON sz.id = u.subzone_id
LEFT JOIN tambons t ON t.id = u.tambon_code
WHERE LOWER(m.meternumber) = LOWER($1)
  AND m.deleted_at IS NULL
  AND u.deleted_at IS NULL
LIMIT 1
`
		if err := scanOwner(s.db.QueryRow(ctx, qByMeter, trimmedMeter)); err == nil {
			found = true
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return application.LiffResidentPortalData{}, err
		}
	}
	if !found && trimmedHouse != "" {
		if err := scanOwner(s.db.QueryRow(ctx, qUserBase+`WHERE LOWER(u.house_no) = LOWER($1) AND u.deleted_at IS NULL LIMIT 1`, trimmedHouse)); err == nil {
			found = true
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return application.LiffResidentPortalData{}, err
		}
	}
	if !found {
		return application.LiffResidentPortalData{}, application.ErrNotFound
	}
	owner.AvatarURL = application.ResolveAvatarURL(owner.ImageURL, owner.FirstName, owner.LastName)

	const qMeters = `
SELECT m.meter_id, m.org_id, m.user_id,
       COALESCE(u.prefix || u.firstname || ' ' || u.lastname, m.submeter_name),
       COALESCE(u.image, ''), COALESCE(u.firstname, ''), COALESCE(u.lastname, ''),
       COALESCE(u.house_no, ''), m.meternumber, m.factory_no, m.submeter_name, m.meter_address,
       m.undertake_zone_id, COALESCE(z.zone_name, ''),
       m.undertake_subzone_id, COALESCE(sz.subzone_name, ''),
       COALESCE(m.metertype_id, 1), COALESCE(mt.meter_type_name, 'ประปาครัวเรือน'),
       m.status, m.owe_count, m.cutmeter, m.last_meter_recording::float8
FROM tw_meter_infos m
LEFT JOIN users u ON u.id = m.user_id
LEFT JOIN zones z ON z.id = m.undertake_zone_id
LEFT JOIN subzones sz ON sz.id = m.undertake_subzone_id
LEFT JOIN tw_meter_types mt ON mt.id = m.metertype_id
WHERE m.user_id = $1 AND m.org_id = $2 AND m.deleted_at IS NULL
ORDER BY m.meter_id
`
	mRows, err := s.db.Query(ctx, qMeters, owner.ID, owner.OrgID)
	if err != nil {
		return application.LiffResidentPortalData{}, err
	}
	defer mRows.Close()

	userMeters := make([]application.WaterMeter, 0)
	meterIDs := make([]int64, 0)
	for mRows.Next() {
		var m application.WaterMeter
		var img, fn, ln string
		if err := mRows.Scan(
			&m.MeterID, &m.OrgID, &m.UserID, &m.HomeownerName,
			&img, &fn, &ln, &m.HouseNo, &m.MeterNumber, &m.FactoryNo, &m.SubmeterName, &m.MeterAddress,
			&m.UndertakeZoneID, &m.ZoneName, &m.UndertakeSubzoneID, &m.SubzoneName,
			&m.MeterTypeID, &m.MeterTypeName, &m.Status, &m.OweCount, &m.CutMeter, &m.LastMeterRecording,
		); err != nil {
			return application.LiffResidentPortalData{}, err
		}
		m.HomeownerAvatarURL = application.ResolveAvatarURL(img, fn, ln)
		userMeters = append(userMeters, m)
		meterIDs = append(meterIDs, m.MeterID)
	}
	if err := mRows.Err(); err != nil {
		return application.LiffResidentPortalData{}, err
	}

	userInvoices := make([]application.WaterInvoice, 0)
	var unpaidTotal float64
	if len(meterIDs) > 0 {
		iRows, err := s.db.Query(ctx, invoiceSelectCols+`
WHERE inv.org_id = $1
  AND inv.meter_id_fk = ANY($2::bigint[])
  AND inv.deleted_at IS NULL
ORDER BY inv.id DESC
`, owner.OrgID, meterIDs)
		if err != nil {
			return application.LiffResidentPortalData{}, err
		}
		defer iRows.Close()
		for iRows.Next() {
			inv, err := scanInvoiceRow(iRows)
			if err != nil {
				return application.LiffResidentPortalData{}, err
			}
			userInvoices = append(userInvoices, inv)
			if inv.Status != "paid" {
				unpaidTotal += inv.TotalPaid
			}
		}
		if err := iRows.Err(); err != nil {
			return application.LiffResidentPortalData{}, err
		}
	}

	return application.LiffResidentPortalData{
		Homeowner:   owner,
		Meters:      userMeters,
		Invoices:    userInvoices,
		UnpaidTotal: math.Round(unpaidTotal*100) / 100,
	}, nil
}

func (s *Store) LinkLiffAccount(ctx context.Context, cmd application.LiffLinkAccountCommand) (application.LiffResidentPortalData, error) {
	tag, err := s.db.Exec(ctx, `
UPDATE users u
SET line_user_id = $1, updated_at = NOW()
FROM tw_meter_infos m
WHERE m.user_id = u.id
  AND m.org_id = u.org_id
  AND LOWER(m.meternumber) = LOWER($2)
  AND u.deleted_at IS NULL
  AND m.deleted_at IS NULL
`, strings.TrimSpace(cmd.LineUserID), strings.TrimSpace(cmd.MeterNumber))
	if err != nil {
		return application.LiffResidentPortalData{}, err
	}
	if tag.RowsAffected() == 0 {
		return application.LiffResidentPortalData{}, application.ErrNotFound
	}
	return s.GetLiffPortalData(ctx, cmd.LineUserID, cmd.MeterNumber, cmd.HouseNo)
}
