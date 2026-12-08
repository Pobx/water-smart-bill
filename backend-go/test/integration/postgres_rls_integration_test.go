package integration_test

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/pobx/water-smart-bill/backend-go/adapters/sqldb"
	"github.com/pobx/water-smart-bill/backend-go/application"
)

// TestPostgresRLSIsolationAndConcurrency runs against a real PostgreSQL instance
// when TEST_DATABASE_URL is provided (e.g. in GitHub Actions `services: postgres:16`).
// It verifies:
//   1. Multi-tenant RLS SELECT isolation under a non-superuser role (NOBYPASSRLS).
//   2. Cross-tenant UPDATE and DELETE attempts are blocked (0 rows affected).
//   3. Concurrent offline sync submissions with the same client_reading_id are idempotent.
func TestPostgresRLSIsolationAndConcurrency(t *testing.T) {
	adminDSN := strings.TrimSpace(os.Getenv("TEST_DATABASE_URL"))
	if adminDSN == "" {
		t.Skip("TEST_DATABASE_URL not set; skipping real PostgreSQL RLS integration tests")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	defer cancel()

	adminPool, err := pgxpool.New(ctx, adminDSN)
	if err != nil {
		t.Fatalf("connect admin pool: %v", err)
	}
	defer adminPool.Close()

	if err := adminPool.Ping(ctx); err != nil {
		t.Fatalf("ping postgres: %v", err)
	}

	applyAllMigrationsForRLS(t, ctx, adminPool)
	seedTwoTenantsAndRLSRole(t, ctx, adminPool)

	rlsDSN := buildRoleDSN(t, adminDSN, "rls_tester", "rls_tester_pw")
	rlsPool, err := pgxpool.New(ctx, rlsDSN)
	if err != nil {
		t.Fatalf("connect rls_tester pool: %v", err)
	}
	defer rlsPool.Close()

	t.Run("CrossTenantSelectIsolation", func(t *testing.T) {
		for _, tc := range []struct {
			orgID   int64
			wantMin int
		}{
			{orgID: 1, wantMin: 1},
			{orgID: 2, wantMin: 1},
		} {
			tx, err := rlsPool.Begin(ctx)
			if err != nil {
				t.Fatalf("begin tx for org %d: %v", tc.orgID, err)
			}
			if _, err := tx.Exec(ctx, "SELECT set_config('app.current_org_id', $1, true)", fmt.Sprintf("%d", tc.orgID)); err != nil {
				_ = tx.Rollback(ctx)
				t.Fatalf("set app.current_org_id=%d: %v", tc.orgID, err)
			}

			// Verify tw_meter_infos isolation
			rows, err := tx.Query(ctx, "SELECT org_id FROM tw_meter_infos")
			if err != nil {
				_ = tx.Rollback(ctx)
				t.Fatalf("query tw_meter_infos: %v", err)
			}
			meterCount := 0
			for rows.Next() {
				var gotOrg int64
				if err := rows.Scan(&gotOrg); err != nil {
					rows.Close()
					_ = tx.Rollback(ctx)
					t.Fatalf("scan meter org_id: %v", err)
				}
				if gotOrg != tc.orgID {
					rows.Close()
					_ = tx.Rollback(ctx)
					t.Fatalf("RLS BREACH on tw_meter_infos: context org=%d saw org=%d", tc.orgID, gotOrg)
				}
				meterCount++
			}
			rows.Close()
			if meterCount < tc.wantMin {
				_ = tx.Rollback(ctx)
				t.Fatalf("expected >= %d meters for org %d, got %d", tc.wantMin, tc.orgID, meterCount)
			}

			// Verify tw_invoice isolation
			invRows, err := tx.Query(ctx, "SELECT org_id FROM tw_invoice")
			if err != nil {
				_ = tx.Rollback(ctx)
				t.Fatalf("query tw_invoice: %v", err)
			}
			invCount := 0
			for invRows.Next() {
				var gotOrg int64
				if err := invRows.Scan(&gotOrg); err != nil {
					invRows.Close()
					_ = tx.Rollback(ctx)
					t.Fatalf("scan invoice org_id: %v", err)
				}
				if gotOrg != tc.orgID {
					invRows.Close()
					_ = tx.Rollback(ctx)
					t.Fatalf("RLS BREACH on tw_invoice: context org=%d saw org=%d", tc.orgID, gotOrg)
				}
				invCount++
			}
			invRows.Close()
			if invCount < tc.wantMin {
				_ = tx.Rollback(ctx)
				t.Fatalf("expected >= %d invoices for org %d, got %d", tc.wantMin, tc.orgID, invCount)
			}

			if err := tx.Rollback(ctx); err != nil {
				t.Fatalf("rollback tx: %v", err)
			}
		}
	})

	t.Run("CrossTenantUpdateAndDeleteBlocked", func(t *testing.T) {
		tx, err := rlsPool.Begin(ctx)
		if err != nil {
			t.Fatalf("begin tx: %v", err)
		}
		if _, err := tx.Exec(ctx, "SELECT set_config('app.current_org_id', '1', true)"); err != nil {
			_ = tx.Rollback(ctx)
			t.Fatalf("set app.current_org_id=1: %v", err)
		}

		updTag, err := tx.Exec(ctx, "UPDATE tw_meter_infos SET submeter_name = 'HACKED' WHERE org_id = 2")
		if err != nil {
			_ = tx.Rollback(ctx)
			t.Fatalf("cross-tenant update error: %v", err)
		}
		if updTag.RowsAffected() != 0 {
			_ = tx.Rollback(ctx)
			t.Fatalf("RLS BREACH: cross-tenant UPDATE affected %d rows, want 0", updTag.RowsAffected())
		}

		delTag, err := tx.Exec(ctx, "DELETE FROM tw_invoice WHERE org_id = 2")
		if err != nil {
			_ = tx.Rollback(ctx)
			t.Fatalf("cross-tenant delete error: %v", err)
		}
		if delTag.RowsAffected() != 0 {
			_ = tx.Rollback(ctx)
			t.Fatalf("RLS BREACH: cross-tenant DELETE affected %d rows, want 0", delTag.RowsAffected())
		}

		if err := tx.Commit(ctx); err != nil {
			t.Fatalf("commit tx: %v", err)
		}

		// Confirm org 2 data is still completely intact via adminPool
		var org2MeterName string
		if err := adminPool.QueryRow(ctx, "SELECT submeter_name FROM tw_meter_infos WHERE meter_id = 200").Scan(&org2MeterName); err != nil {
			t.Fatalf("verify org2 meter intact: %v", err)
		}
		if org2MeterName == "HACKED" {
			t.Fatal("org 2 meter was modified by org 1 context")
		}

		var org2InvCount int
		if err := adminPool.QueryRow(ctx, "SELECT COUNT(*) FROM tw_invoice WHERE org_id = 2").Scan(&org2InvCount); err != nil {
			t.Fatalf("verify org2 invoice count: %v", err)
		}
		if org2InvCount == 0 {
			t.Fatal("org 2 invoices were deleted by org 1 context")
		}
	})

	t.Run("ConcurrentIdempotentClientReadingID", func(t *testing.T) {
		syncID := fmt.Sprintf("rls-sync-%d", time.Now().UnixNano())
		const workers = 10

		var wg sync.WaitGroup
		errCh := make(chan error, workers)

		for i := 0; i < workers; i++ {
			wg.Add(1)
			go func(idx int) {
				defer wg.Done()
				invNo := fmt.Sprintf("INV-RACE-%d-%d", time.Now().UnixNano(), idx)
				_, execErr := adminPool.Exec(ctx, `
					INSERT INTO tw_invoice (
						inv_no, client_reading_id, org_id, meter_id_fk, inv_period_id_fk,
						lastmeter, currentmeter, water_used, inv_type,
						paid, reserve_meter, vat, totalpaid, status
					) VALUES (
						$1, $2, 1, 2, 1,
						85, 95, 10, 'r',
						50, 10, 4.2, 64.2, 'invoice'
					)
					ON CONFLICT (client_reading_id) DO NOTHING
				`, invNo, syncID)
				if execErr != nil {
					errCh <- execErr
				}
			}(i)
		}

		wg.Wait()
		close(errCh)
		for execErr := range errCh {
			t.Fatalf("concurrent idempotent insert returned unexpected error: %v", execErr)
		}

		var persisted int
		if err := adminPool.QueryRow(ctx, "SELECT COUNT(*) FROM tw_invoice WHERE client_reading_id = $1", syncID).Scan(&persisted); err != nil {
			t.Fatalf("count persisted invoices: %v", err)
		}
		if persisted != 1 {
			t.Fatalf("expected exactly 1 invoice for client_reading_id=%s, got %d", syncID, persisted)
		}
	})

	t.Run("ConcurrentMultiTabPeriodConflictAndOptimisticLock", func(t *testing.T) {
		store, err := sqldb.NewStore(ctx, adminDSN, "")
		if err != nil {
			t.Fatalf("create sqldb store: %v", err)
		}
		defer store.Close()
		orgID := int64(1)

		// Create a fresh active period for this race test
		p, err := store.CreatePeriod(ctx, orgID, application.CreateInvoicePeriodCommand{
			PeriodName: fmt.Sprintf("RACE-%d", time.Now().UnixNano()),
		})
		if err != nil {
			t.Fatalf("create race period: %v", err)
		}

		// 1. Fire 5 concurrent RecordMeterReading calls with DIFFERENT client_reading_id for same (meter=1, period=p.ID)
		const workers = 5
		startCh := make(chan struct{})
		var wg sync.WaitGroup
		type resItem struct {
			inv application.WaterInvoice
			err error
		}
		resCh := make(chan resItem, workers)
		for i := 0; i < workers; i++ {
			wg.Add(1)
			go func(idx int) {
				defer wg.Done()
				<-startCh
				inv, recErr := store.RecordMeterReading(ctx, orgID, 1, application.RecordMeterReadingCommand{
					ClientReadingID: fmt.Sprintf("race-tab-%d-%d", time.Now().UnixNano(), idx),
					InvoiceNo:       fmt.Sprintf("INV-MULTITAB-%d-%d", time.Now().UnixNano(), idx),
					MeterID:         1,
					PeriodID:        p.ID,
					CurrentMeter:    150 + float64(idx),
				})
				resCh <- resItem{inv: inv, err: recErr}
			}(i)
		}
		close(startCh)
		wg.Wait()
		close(resCh)

		var okCount, conflictCount int
		var winnerInv application.WaterInvoice
		for r := range resCh {
			if r.err == nil {
				okCount++
				winnerInv = r.inv
			} else if errors.Is(r.err, application.ErrConflict) {
				conflictCount++
			} else {
				t.Fatalf("unexpected error in concurrent RecordMeterReading: %v", r.err)
			}
		}
		if okCount != 1 || conflictCount != workers-1 {
			t.Fatalf("expected 1 success and %d conflicts, got ok=%d conflict=%d", workers-1, okCount, conflictCount)
		}

		// 2. Concurrent UpdateMeterReading with same version=1 -> 1 success, 4 conflicts
		startUpd := make(chan struct{})
		updCh := make(chan error, workers)
		ver1 := winnerInv.Version
		for i := 0; i < workers; i++ {
			wg.Add(1)
			go func(idx int) {
				defer wg.Done()
				<-startUpd
				_, uErr := store.UpdateMeterReading(ctx, &orgID, winnerInv.ID, application.UpdateMeterReadingCommand{
					CurrentMeter: winnerInv.CurrentMeter + float64(idx+1),
					Version:      &ver1,
				})
				updCh <- uErr
			}(i)
		}
		close(startUpd)
		wg.Wait()
		close(updCh)

		okCount, conflictCount = 0, 0
		for uErr := range updCh {
			if uErr == nil {
				okCount++
			} else if errors.Is(uErr, application.ErrConflict) {
				conflictCount++
			} else {
				t.Fatalf("unexpected error in concurrent UpdateMeterReading: %v", uErr)
			}
		}
		if okCount != 1 || conflictCount != workers-1 {
			t.Fatalf("expected 1 update success and %d version conflicts, got ok=%d conflict=%d", workers-1, okCount, conflictCount)
		}
	})
}

func applyAllMigrationsForRLS(t *testing.T, ctx context.Context, pool *pgxpool.Pool) {
	t.Helper()
	migDir := filepath.Join("..", "..", "db", "migrations")
	entries, err := os.ReadDir(migDir)
	if err != nil {
		t.Fatalf("read migrations dir %s: %v", migDir, err)
	}

	var upFiles []string
	for _, entry := range entries {
		if !entry.IsDir() && strings.HasSuffix(entry.Name(), ".up.sql") {
			upFiles = append(upFiles, entry.Name())
		}
	}
	sort.Strings(upFiles)
	if len(upFiles) == 0 {
		t.Fatalf("no .up.sql migrations found in %s", migDir)
	}

	for _, name := range upFiles {
		raw, err := os.ReadFile(filepath.Join(migDir, name))
		if err != nil {
			t.Fatalf("read migration %s: %v", name, err)
		}
		if _, err := pool.Exec(ctx, string(raw)); err != nil {
			t.Fatalf("execute migration %s: %v", name, err)
		}
	}
}

func seedTwoTenantsAndRLSRole(t *testing.T, ctx context.Context, pool *pgxpool.Pool) {
	t.Helper()

	seedSQL := `
-- Create non-superuser role with NOBYPASSRLS so PostgreSQL actually enforces RLS policies
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rls_tester') THEN
        CREATE ROLE rls_tester NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS LOGIN PASSWORD 'rls_tester_pw';
    END IF;
END $$;

GRANT USAGE ON SCHEMA public TO rls_tester;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO rls_tester;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO rls_tester;

-- Seed Tenant 2 (org_id = 2) alongside baseline Tenant 1 (org_id = 1)
INSERT INTO organizations (id, org_code, org_name, org_address, org_tambon_id_fk, org_district_id_fk, org_province_id_fk, org_zipcode, meternumbercode, vat)
VALUES (2, 'ORG2', 'อบต.ทดสอบที่สอง', '200 หมู่ 2', 350805, 3508, 35, '35120', 'ORG2', 7.0000)
ON CONFLICT (org_code) DO NOTHING;

INSERT INTO zones (id, org_id, tambon_id, moo_no, zone_name, location)
VALUES (200, 2, 350805, 1, 'หมู่ที่ 1 อบต.สอง', 'โซนทดสอบ 2')
ON CONFLICT (id) DO NOTHING;

INSERT INTO subzones (id, org_id, zone_id, subzone_name)
VALUES (200, 2, 200, 'สายจดทดสอบ 2')
ON CONFLICT (id) DO NOTHING;

INSERT INTO users (id, org_id, username, prefix, firstname, lastname, house_no, address, zone_id, subzone_id, tambon_code, district_code, province_code, phone, image)
VALUES (200, 2, 'rls_org2_user', 'นาย', 'ทดสอบ', 'องค์กรสอง', '200/1', '200/1 ต.ห้องแซง', 200, 200, 350805, 3508, 35, '080-000-0002', '')
ON CONFLICT (username) DO NOTHING;

INSERT INTO tw_meter_types (id, org_id, meter_type_name, metersize, reserve_fee)
VALUES (200, 2, 'ครัวเรือน อบต.2', 4, 10.0000)
ON CONFLICT (id) DO NOTHING;

INSERT INTO invoice_period (id, org_id, inv_p_name, startdate, enddate, status)
VALUES (200, 2, '11/2569', '2026-11-01', '2026-11-30', 'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO tw_meter_infos (meter_id, org_id, user_id, meternumber, factory_no, submeter_name, meter_address, undertake_zone_id, undertake_subzone_id, metertype_id, last_meter_recording)
VALUES (200, 2, 200, 'ORG2-0001', 'SN-ORG2-0001', 'นายทดสอบ องค์กรสอง', '200/1 อบต.สอง', 200, 200, 200, 50)
ON CONFLICT (meternumber) DO NOTHING;

-- Seed 1 invoice per org
INSERT INTO tw_invoice (inv_no, client_reading_id, org_id, meter_id_fk, inv_period_id_fk, lastmeter, currentmeter, water_used, inv_type, paid, reserve_meter, vat, totalpaid, status)
VALUES
  ('INV-RLS-ORG1-001', 'rls-seed-org1-001', 1, 1, 1, 100, 110, 10, 'r', 50, 10, 4.2, 64.2, 'invoice'),
  ('INV-RLS-ORG2-001', 'rls-seed-org2-001', 2, 200, 200, 40, 50, 10, 'r', 50, 10, 4.2, 64.2, 'invoice')
ON CONFLICT (inv_no) DO NOTHING;
`
	if _, err := pool.Exec(ctx, seedSQL); err != nil {
		t.Fatalf("seed two tenants and rls_tester role: %v", err)
	}
}

func buildRoleDSN(t *testing.T, baseDSN, user, pass string) string {
	t.Helper()
	parsed, err := url.Parse(baseDSN)
	if err != nil {
		t.Fatalf("parse TEST_DATABASE_URL: %v", err)
	}
	parsed.User = url.UserPassword(user, pass)
	return parsed.String()
}
