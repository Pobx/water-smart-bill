package memory_test

import (
	"context"
	"errors"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/application"
)

func int64Ptr(v int64) *int64 { return &v }

func TestMemoryStore_MeterReadingPeriodUniquenessAndUpdateOptimisticLock(t *testing.T) {
	store := memory.NewStore()
	ctx := context.Background()
	orgID := int64(1)

	// Create fresh active period so meter 1 & meter 2 have no existing invoices in it
	pNew, err := store.CreatePeriod(ctx, orgID, application.CreateInvoicePeriodCommand{PeriodName: "12/2569"})
	if err != nil {
		t.Fatalf("create fresh period: %v", err)
	}

	// 1. Record meter reading for meter 1, fresh period
	inv1, err := store.RecordMeterReading(ctx, orgID, 1, application.RecordMeterReadingCommand{
		ClientReadingID: "offline-tab1-001",
		InvoiceNo:       "INV-CONC-001",
		MeterID:         1,
		PeriodID:        pNew.ID,
		CurrentMeter:    140,
	})
	if err != nil {
		t.Fatalf("expected first reading to succeed, got %v", err)
	}
	if inv1.Version != 1 {
		t.Fatalf("expected initial invoice version=1, got %d", inv1.Version)
	}

	// 2. Retry with same client_reading_id -> idempotent
	invRetry, err := store.RecordMeterReading(ctx, orgID, 1, application.RecordMeterReadingCommand{
		ClientReadingID: "offline-tab1-001",
		InvoiceNo:       "INV-CONC-001",
		MeterID:         1,
		PeriodID:        pNew.ID,
		CurrentMeter:    140,
	})
	if err != nil || invRetry.ID != inv1.ID {
		t.Fatalf("expected idempotent retry to return invoice %d, got id=%d err=%v", inv1.ID, invRetry.ID, err)
	}

	// 3. Tab 2 submits DIFFERENT client_reading_id & inv_no for same (meter=1, period=pNew.ID) -> 409 Conflict
	_, err = store.RecordMeterReading(ctx, orgID, 1, application.RecordMeterReadingCommand{
		ClientReadingID: "offline-tab2-002",
		InvoiceNo:       "INV-CONC-002",
		MeterID:         1,
		PeriodID:        pNew.ID,
		CurrentMeter:    145,
	})
	if !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict for duplicate (meter, period), got %v", err)
	}

	// 4. SyncOfflineReadings with duplicate (meter=1, period=pNew.ID) and valid meter=2
	syncRes, err := store.SyncOfflineReadings(ctx, orgID, 1, []application.RecordMeterReadingCommand{
		{
			ClientReadingID: "offline-tab2-sync-m1",
			InvoiceNo:       "INV-CONC-003",
			MeterID:         1,
			PeriodID:        pNew.ID,
			CurrentMeter:    150,
		},
		{
			ClientReadingID: "offline-tab2-sync-m2",
			InvoiceNo:       "INV-CONC-004",
			MeterID:         2,
			PeriodID:        pNew.ID,
			CurrentMeter:    95,
		},
	})
	if err != nil {
		t.Fatalf("unexpected sync error: %v", err)
	}
	if syncRes.SyncedCount != 1 {
		t.Fatalf("expected 1 synced reading (meter 2), got %d", syncRes.SyncedCount)
	}
	if len(syncRes.FailedItems) != 1 || syncRes.FailedItems[0].Code != "DUPLICATE_PERIOD_READING" {
		t.Fatalf("expected 1 DUPLICATE_PERIOD_READING failed item, got %+v", syncRes.FailedItems)
	}

	// 5. UpdateMeterReading with valid version=1 -> version becomes 2
	updated, err := store.UpdateMeterReading(ctx, &orgID, inv1.ID, application.UpdateMeterReadingCommand{
		CurrentMeter: 145,
		Version:      int64Ptr(1),
	})
	if err != nil {
		t.Fatalf("expected UpdateMeterReading to succeed, got %v", err)
	}
	if updated.Version != 2 || updated.CurrentMeter != 145 {
		t.Fatalf("expected version=2 and currentmeter=145, got version=%d currentmeter=%v", updated.Version, updated.CurrentMeter)
	}

	// 6. Tab 2 attempts UpdateMeterReading with stale version=1 -> 409 Conflict
	_, err = store.UpdateMeterReading(ctx, &orgID, inv1.ID, application.UpdateMeterReadingCommand{
		CurrentMeter: 150,
		Version:      int64Ptr(1),
	})
	if !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict on stale version in UpdateMeterReading, got %v", err)
	}

	// 7. Pay invoice then attempt UpdateMeterReading -> 409 Conflict
	_, err = store.PayInvoice(ctx, &orgID, application.PayWaterInvoiceCommand{
		InvoiceID:     inv1.ID,
		CashierID:     1,
		PaymentMethod: "cash",
	})
	if err != nil {
		t.Fatalf("expected PayInvoice to succeed, got %v", err)
	}
	_, err = store.UpdateMeterReading(ctx, &orgID, inv1.ID, application.UpdateMeterReadingCommand{
		CurrentMeter: 155,
		Version:      int64Ptr(2),
	})
	if !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict when updating paid invoice, got %v", err)
	}
}

func TestMemoryStore_OptimisticLockingAndIdempotencyAcrossModules(t *testing.T) {
	store := memory.NewStore()
	ctx := context.Background()
	orgID := int64(1)

	// Organization optimistic lock
	org, err := store.GetOrganization(ctx, &orgID)
	if err != nil || org.Version != 1 {
		t.Fatalf("expected org version=1, got version=%d err=%v", org.Version, err)
	}
	orgUpdated, err := store.UpsertOrganization(ctx, orgID, application.UpsertOrganizationCommand{
		Code:    org.Code,
		Name:    "อบต.ห้องแซง (อัปเดต Tab 1)",
		Version: int64Ptr(1),
	})
	if err != nil || orgUpdated.Version != 2 {
		t.Fatalf("expected org version=2, got version=%d err=%v", orgUpdated.Version, err)
	}
	_, err = store.UpsertOrganization(ctx, orgID, application.UpsertOrganizationCommand{
		Code:    org.Code,
		Name:    "อบต.ห้องแซง (Tab 2 Stale)",
		Version: int64Ptr(1),
	})
	if !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict on stale org version, got %v", err)
	}

	// RateConfig optimistic lock
	rc, err := store.GetActiveRateConfig(ctx, &orgID)
	if err != nil || rc.Version != 1 {
		t.Fatalf("expected rate config version=1, got version=%d err=%v", rc.Version, err)
	}
	rcUpdated, err := store.UpdateRateConfig(ctx, &orgID, rc.ID, application.UpdateRateConfigCommand{
		ReserveFee: 15,
		VatPercent: 7,
		Tiers:      rc.Tiers,
		Version:    int64Ptr(1),
	})
	if err != nil || rcUpdated.Version != 2 {
		t.Fatalf("expected rate config version=2, got version=%d err=%v", rcUpdated.Version, err)
	}
	_, err = store.UpdateRateConfig(ctx, &orgID, rc.ID, application.UpdateRateConfigCommand{
		ReserveFee: 20,
		VatPercent: 7,
		Tiers:      rc.Tiers,
		Version:    int64Ptr(1),
	})
	if !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict on stale rate config version, got %v", err)
	}

	// Duplicate zone / period / meter -> ErrConflict
	if _, err := store.CreateZone(ctx, orgID, application.CreateZoneCommand{ZoneName: "หมู่ที่ 1 บ้านห้องแซงเหนือ"}); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict for duplicate zone name, got %v", err)
	}
	if _, err := store.CreatePeriod(ctx, orgID, application.CreateInvoicePeriodCommand{PeriodName: "11/2569"}); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict for duplicate period name, got %v", err)
	}
	if _, err := store.CreateMeter(ctx, orgID, application.CreateWaterMeterCommand{UserID: 1, MeterNumber: "HSG-0001"}); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict for duplicate meter number, got %v", err)
	}

	// Incident idempotency & assign optimistic lock
	inc1, err := store.InsertIncident(ctx, orgID, 1, application.CreateIncidentCommand{
		IncidentType:   application.IncidentTypeBrokenPipe,
		Description:    "ท่อแตกหน้าบ้าน",
		IdempotencyKey: "inc-idem-001",
	})
	if err != nil || inc1.Version != 1 {
		t.Fatalf("expected incident version=1, got version=%d err=%v", inc1.Version, err)
	}
	incDup, err := store.InsertIncident(ctx, orgID, 1, application.CreateIncidentCommand{
		IncidentType:   application.IncidentTypeBrokenPipe,
		Description:    "ท่อแตกหน้าบ้าน",
		IdempotencyKey: "inc-idem-001",
	})
	if err != nil || incDup.ID != inc1.ID {
		t.Fatalf("expected idempotent incident %s, got id=%s err=%v", inc1.ID, incDup.ID, err)
	}
	incAssigned, err := store.AssignIncident(ctx, &orgID, inc1.ID, 1, int64Ptr(1))
	if err != nil || incAssigned.Version != 2 {
		t.Fatalf("expected assigned incident version=2, got version=%d err=%v", incAssigned.Version, err)
	}
	if _, err := store.AssignIncident(ctx, &orgID, inc1.ID, 2, int64Ptr(1)); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict on stale incident assign version, got %v", err)
	}

	// Debt notice idempotency & overlap conflict
	pDebt, err := store.CreatePeriod(ctx, orgID, application.CreateInvoicePeriodCommand{PeriodName: "12/2569"})
	if err != nil {
		t.Fatalf("create period for debt notice: %v", err)
	}
	inv, err := store.RecordMeterReading(ctx, orgID, 1, application.RecordMeterReadingCommand{
		ClientReadingID: "offline-debt-test-m1",
		InvoiceNo:       "INV-DEBT-001",
		MeterID:         1,
		PeriodID:        pDebt.ID,
		CurrentMeter:    140,
	})
	if err != nil {
		t.Fatalf("expected reading for debt notice, got %v", err)
	}
	dn1, err := store.InsertDebtNotice(ctx, &orgID, application.CreateDebtNoticeCommand{
		UserID:         1,
		InvoiceIDs:     []int64{inv.ID},
		IdempotencyKey: "dn-idem-001",
	})
	if err != nil || dn1.Version != 1 {
		t.Fatalf("expected debt notice version=1, got version=%d err=%v", dn1.Version, err)
	}
	dnDup, err := store.InsertDebtNotice(ctx, &orgID, application.CreateDebtNoticeCommand{
		UserID:         1,
		InvoiceIDs:     []int64{inv.ID},
		IdempotencyKey: "dn-idem-001",
	})
	if err != nil || dnDup.ID != dn1.ID {
		t.Fatalf("expected idempotent debt notice %s, got id=%s err=%v", dn1.ID, dnDup.ID, err)
	}
	// Different idempotency key for overlapping active invoice -> ErrConflict
	if _, err := store.InsertDebtNotice(ctx, &orgID, application.CreateDebtNoticeCommand{
		UserID:         1,
		InvoiceIDs:     []int64{inv.ID},
		IdempotencyKey: "dn-idem-002",
	}); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict for overlapping active debt notice, got %v", err)
	}
	// Cut meter with stale version -> ErrConflict
	if _, err := store.CutMeterByDebtNotice(ctx, &orgID, dn1.ID, application.CutMeterCommand{
		MeterReading: 140,
		CutBy:        1,
		Version:      int64Ptr(99),
	}); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict on stale debt notice version, got %v", err)
	}
}
