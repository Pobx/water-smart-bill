package sqldb

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestListUpMigrationsSortedAndCRLFStable(t *testing.T) {
	dir := t.TempDir()
	os.WriteFile(filepath.Join(dir, "000002_b.up.sql"), []byte("SELECT 2;\r\n"), 0o644)
	os.WriteFile(filepath.Join(dir, "000001_a.up.sql"), []byte("SELECT 1;\n"), 0o644)
	os.WriteFile(filepath.Join(dir, "000001_a.down.sql"), []byte("x"), 0o644)
	got, err := listUpMigrations(dir)
	if err != nil || len(got) != 2 {
		t.Fatalf("got %v err %v", got, err)
	}
	if got[0].Name != "000001_a.up.sql" || got[1].Name != "000002_b.up.sql" {
		t.Fatalf("bad order: %v", got)
	}
	os.WriteFile(filepath.Join(dir, "000002_b.up.sql"), []byte("SELECT 2;\n"), 0o644)
	again, _ := listUpMigrations(dir)
	if again[1].Checksum != got[1].Checksum {
		t.Fatal("CRLF must not change checksum")
	}
}

func TestActualMigrationFilesIntegrity(t *testing.T) {
	dir := filepath.Join("..", "..", "db", "migrations")
	ups, err := listUpMigrations(dir)
	if err != nil {
		t.Fatalf("listUpMigrations(%s) failed: %v", dir, err)
	}
	expectedUp := []string{
		"000001_water_smart_bill_schema.up.sql",
		"000002_enable_rls.up.sql",
		"000003_add_payment_receipt_fields.up.sql",
		"000004_add_meter_routes.up.sql",
		"000005_add_payment_batches_debt_notices.up.sql",
		"000006_add_meter_status_org_threshold.up.sql",
		"000007_add_incidents.up.sql",
		"000008_add_org_qr_and_soft_delete.up.sql",
		"000009_performance_indexes.up.sql",
		"000010_fix_rate_tier_constraint_sequences_and_indexes.up.sql",
		"000011_multi_tab_concurrency_and_optimistic_locking.up.sql",
	}
	if len(ups) != len(expectedUp) {
		t.Fatalf("expected %d up migrations, got %d: %v", len(expectedUp), len(ups), ups)
	}
	for i, want := range expectedUp {
		if ups[i].Name != want {
			t.Fatalf("migration[%d] expected %s, got %s", i, want, ups[i].Name)
		}
		if strings.TrimSpace(ups[i].SQL) == "" {
			t.Fatalf("up migration %s is empty", want)
		}
		downName := strings.Replace(want, ".up.sql", ".down.sql", 1)
		downBytes, err := os.ReadFile(filepath.Join(dir, downName))
		if err != nil {
			t.Fatalf("missing matching down migration %s: %v", downName, err)
		}
		if strings.TrimSpace(string(downBytes)) == "" {
			t.Fatalf("down migration %s is empty", downName)
		}
	}

	// Verify RLS safety pattern on all newly added tenant tables (000004, 000005, 000007)
	rlsMigrations := []string{
		"000004_add_meter_routes.up.sql",
		"000005_add_payment_batches_debt_notices.up.sql",
		"000007_add_incidents.up.sql",
	}
	for _, name := range rlsMigrations {
		raw, err := os.ReadFile(filepath.Join(dir, name))
		if err != nil {
			t.Fatalf("read %s failed: %v", name, err)
		}
		sql := string(raw)
		if !strings.Contains(sql, "ENABLE ROW LEVEL SECURITY") {
			t.Fatalf("%s missing ENABLE ROW LEVEL SECURITY", name)
		}
		if !strings.Contains(sql, "current_setting('app.current_org_id', true)") {
			t.Fatalf("%s must use missing_ok=true current_setting('app.current_org_id', true)", name)
		}
	}
}
