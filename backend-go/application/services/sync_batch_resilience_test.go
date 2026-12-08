package services_test

import (
	"context"
	"errors"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/services"
)

func TestSyncOfflineReadings_IsolatesInvalidItemsWithoutAbortingValidItems(t *testing.T) {
	repo := memory.NewStore()
	svc := services.NewWaterBillService(repo)
	orgID := int64(1)
	uid := int64(7)
	claims := application.Claims{
		Subject: "staff-1",
		OrgID:   &orgID,
		UserID:  &uid,
		Roles:   []string{application.RoleTabwaterStaff},
	}

	pNew, err := repo.CreatePeriod(context.Background(), orgID, application.CreateInvoicePeriodCommand{PeriodName: "12/2569"})
	if err != nil {
		t.Fatalf("create fresh period: %v", err)
	}
	res, err := svc.SyncOfflineReadings(context.Background(), claims, application.OfflineSyncBatchCommand{
		Readings: []application.RecordMeterReadingCommand{
			{
				ClientReadingID: "batch-ok-1",
				InvoiceNo:       "INV-BATCH-OK-1",
				MeterID:         1,
				PeriodID:        pNew.ID,
				CurrentMeter:    140, // valid (> 120)
			},
			{
				ClientReadingID: "batch-bad-lower",
				InvoiceNo:       "INV-BATCH-BAD-1",
				MeterID:         2,
				PeriodID:        pNew.ID,
				CurrentMeter:    10, // invalid (< 85)
			},
			{
				ClientReadingID: "batch-bad-missing",
				InvoiceNo:       "INV-BATCH-BAD-2",
				MeterID:         999999, // does not exist
				PeriodID:        pNew.ID,
				CurrentMeter:    50,
			},
		},
	})
	if err != nil {
		t.Fatalf("expected 200-style partial batch result, got err: %v", err)
	}
	if res.TotalReceived != 3 {
		t.Fatalf("expected TotalReceived=3, got %d", res.TotalReceived)
	}
	if res.SyncedCount != 1 || len(res.Invoices) != 1 {
		t.Fatalf("expected 1 synced invoice, got synced=%d invoices=%d", res.SyncedCount, len(res.Invoices))
	}
	if res.Invoices[0].ClientReadingID != "batch-ok-1" {
		t.Fatalf("expected batch-ok-1 to succeed, got %q", res.Invoices[0].ClientReadingID)
	}
	if len(res.FailedItems) != 2 {
		t.Fatalf("expected 2 failed_items, got %d", len(res.FailedItems))
	}
	if res.FailedItems[0].ClientReadingID != "batch-bad-lower" || res.FailedItems[0].Code != "INVALID_METER_READING" {
		t.Fatalf("unexpected first failed item: %+v", res.FailedItems[0])
	}
	if res.FailedItems[1].ClientReadingID != "batch-bad-missing" || res.FailedItems[1].Code != "METER_NOT_FOUND" {
		t.Fatalf("unexpected second failed item: %+v", res.FailedItems[1])
	}
}

func TestGetLiffPortalData_NoFallbackLeakOnUnknownResident(t *testing.T) {
	repo := memory.NewStore()
	svc := services.NewWaterBillService(repo)

	_, err := svc.GetLiffPortalData(context.Background(), "U_NON_EXISTENT_999", "", "")
	if !errors.Is(err, application.ErrNotFound) {
		t.Fatalf("expected ErrNotFound for unknown resident (no users[0] PII leak), got %v", err)
	}
}
