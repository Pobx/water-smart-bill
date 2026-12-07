package sqldb

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestStoreImplementsPing(t *testing.T) {
	var pinger interface{ Ping(context.Context) error } = &Store{}
	if err := pinger.Ping(context.Background()); err == nil {
		t.Fatalf("expected Ping on uninitialized Store to return error")
	}
}

func TestSortAndDedupeInt64s(t *testing.T) {
	got := sortAndDedupeInt64s([]int64{9, 3, 5, 3, 1, 9})
	want := []int64{1, 3, 5, 9}
	if len(got) != len(want) {
		t.Fatalf("got %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("at %d: got %d, want %d (full=%v)", i, got[i], want[i], got)
		}
	}
}

func TestSQLAdapterHardeningInvariants(t *testing.T) {
	storeBytes, err := os.ReadFile("store.go")
	if err != nil {
		t.Fatalf("read store.go: %v", err)
	}
	storeSrc := string(storeBytes)

	// 1. RLS runtime context activation helper must exist
	if !strings.Contains(storeSrc, "set_config('app.current_org_id'") {
		t.Fatalf("store.go must activate RLS via set_config('app.current_org_id', ...)")
	}

	// 2. No ignored Exec errors (`_, _ = s.db.Exec`) anywhere in store.go
	if strings.Contains(storeSrc, "_, _ = s.db.Exec") {
		t.Fatalf("store.go must not ignore s.db.Exec errors")
	}

	// 3. GetOrganization / UpsertOrganization must include overdue_threshold
	if !strings.Contains(storeSrc, "overdue_threshold") {
		t.Fatalf("store.go must read and persist overdue_threshold")
	}

	// 4. GetActiveRateConfig must enforce is_active = TRUE
	if !strings.Contains(storeSrc, "rc.is_active = TRUE") {
		t.Fatalf("GetActiveRateConfig must filter rc.is_active = TRUE")
	}

	// 5. migrate.go must distinguish pgx.ErrNoRows from real DB errors
	migGoBytes, err := os.ReadFile("migrate.go")
	if err != nil {
		t.Fatalf("read migrate.go: %v", err)
	}
	if !strings.Contains(string(migGoBytes), "pgx.ErrNoRows") {
		t.Fatalf("migrate.go must check pgx.ErrNoRows instead of treating all scan errors as unapplied")
	}

	// 6. Migration 000010 must drop tier_order_unique_per_config, sync sequences, and add indexes
	mig10Path := filepath.Join("..", "..", "db", "migrations", "000010_fix_rate_tier_constraint_sequences_and_indexes.up.sql")
	mig10Bytes, err := os.ReadFile(mig10Path)
	if err != nil {
		t.Fatalf("read migration 000010: %v", err)
	}
	mig10 := string(mig10Bytes)
	for _, required := range []string{
		"DROP CONSTRAINT IF EXISTS tier_order_unique_per_config",
		"pg_get_serial_sequence('organizations', 'id')",
		"pg_get_serial_sequence('tw_meter_infos', 'meter_id')",
		"idx_debt_notices_org_status_active",
		"idx_debt_notices_org_user_active",
		"idx_incidents_org_reporter_active",
		"idx_tw_meter_infos_org_route_active",
	} {
		if !strings.Contains(mig10, required) {
			t.Fatalf("migration 000010 missing required statement %q", required)
		}
	}
}
