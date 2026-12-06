package sqldb

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/application"
)

// TestNoHardDeleteInSQLAdapter enforces soft-delete-only policy across the entire
// PostgreSQL adapter: no raw `DELETE FROM` statements are permitted.
func TestNoHardDeleteInSQLAdapter(t *testing.T) {
	entries, err := os.ReadDir(".")
	if err != nil {
		t.Fatalf("read sqldb dir: %v", err)
	}
	for _, entry := range entries {
		if entry.IsDir() || !strings.HasSuffix(entry.Name(), ".go") || strings.HasSuffix(entry.Name(), "_test.go") {
			continue
		}
		raw, err := os.ReadFile(entry.Name())
		if err != nil {
			t.Fatalf("read %s: %v", entry.Name(), err)
		}
		upper := strings.ToUpper(string(raw))
		if strings.Contains(upper, "DELETE FROM") {
			t.Fatalf("%s contains hard DELETE FROM; soft delete (SET deleted_at = NOW()) is mandatory", entry.Name())
		}
	}

	// Verify report-backing queries filter out soft-deleted rows (deleted_at IS NULL)
	storeSrc, err := os.ReadFile("store.go")
	if err != nil {
		t.Fatalf("read store.go: %v", err)
	}
	src := string(storeSrc)
	for _, required := range []string{
		"AND inv.deleted_at IS NULL",
		"AND deleted_at IS NULL",
		"SET deleted_at = NOW()",
	} {
		if !strings.Contains(src, required) {
			t.Fatalf("store.go missing required soft-delete clause %q", required)
		}
	}

	// Verify migration 000008 adds QR payment config + deleted_at columns
	migPath := filepath.Join("..", "..", "db", "migrations", "000008_add_org_qr_and_soft_delete.up.sql")
	migRaw, err := os.ReadFile(migPath)
	if err != nil {
		t.Fatalf("read migration 000008: %v", err)
	}
	migStr := string(migRaw)
	for _, col := range []string{"qr_payment_mode", "qr_biller_id", "qr_promptpay_id", "payment_due_days", "deleted_at"} {
		if !strings.Contains(migStr, col) {
			t.Fatalf("migration 000008 missing %q", col)
		}
	}
}

func TestOrganizationQrPaymentValidation(t *testing.T) {
	cases := []struct {
		name    string
		cmd     application.UpsertOrganizationCommand
		wantOK  bool
	}{
		{
			name:   "none mode allows empty IDs",
			cmd:    application.UpsertOrganizationCommand{Code: "HSG", Name: "อบต.ห้องแซง", QrPaymentMode: "none"},
			wantOK: true,
		},
		{
			name:   "promptpay_tag30 requires 15-digit biller ID",
			cmd:    application.UpsertOrganizationCommand{Code: "HSG", Name: "อบต.ห้องแซง", QrPaymentMode: "promptpay_tag30", QrBillerID: "099400035262000"},
			wantOK: true,
		},
		{
			name:   "promptpay_tag30 rejects invalid biller ID",
			cmd:    application.UpsertOrganizationCommand{Code: "HSG", Name: "อบต.ห้องแซง", QrPaymentMode: "promptpay_tag30", QrBillerID: "12345"},
			wantOK: false,
		},
		{
			name:   "bot_bill_payment accepts 15-digit biller ID",
			cmd:    application.UpsertOrganizationCommand{Code: "HSG", Name: "อบต.ห้องแซง", QrPaymentMode: "bot_bill_payment", QrBillerID: "099400035262000"},
			wantOK: true,
		},
		{
			name:   "promptpay_tag29 accepts 10-digit phone or 13-digit tax ID",
			cmd:    application.UpsertOrganizationCommand{Code: "HSG", Name: "อบต.ห้องแซง", QrPaymentMode: "promptpay_tag29", QrPromptpayID: "0812345678"},
			wantOK: true,
		},
		{
			name:   "promptpay_tag29 rejects non-numeric ID",
			cmd:    application.UpsertOrganizationCommand{Code: "HSG", Name: "อบต.ห้องแซง", QrPaymentMode: "promptpay_tag29", QrPromptpayID: "081-234-5678"},
			wantOK: false,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			ok, err := tc.cmd.IsValid()
			if ok != tc.wantOK || (tc.wantOK && err != nil) || (!tc.wantOK && err == nil) {
				t.Fatalf("IsValid() = (%v, %v), want ok=%v", ok, err, tc.wantOK)
			}
		})
	}
}
