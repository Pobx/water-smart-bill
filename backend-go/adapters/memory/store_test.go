package memory_test

import (
	"context"
	"errors"
	"sync"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/application"
)

func ptr64(v int64) *int64 { return &v }

func TestStore_OrgIsolation(t *testing.T) {
	ctx := context.Background()
	s := memory.NewStore()

	// Seed Org 2 records
	s.SeedCrossOrgHomeowner(application.HomeownerUser{
		ID:        200,
		OrgID:     2,
		Username:  "org2_user",
		FirstName: "Org2",
		LastName:  "User",
		HouseNo:   "200/1",
		Status:    "active",
	})
	s.SeedCrossOrgMeterAndInvoice(
		application.WaterMeter{
			MeterID:            200,
			OrgID:              2,
			UserID:             200,
			MeterNumber:        "ORG2-0001",
			Status:             "active",
			OweCount:           1,
			LastMeterRecording: 50,
		},
		application.WaterInvoice{
			ID:              200,
			InvoiceNo:       "INV-ORG2-200",
			ClientReadingID: "shared-client-id-1",
			OrgID:           2,
			MeterID:         200,
			PeriodID:        1,
			TotalPaid:       100,
			Status:          "invoice",
		},
	)

	// GetOrganization scoped to org 2 should not return org 1
	if _, err := s.GetOrganization(ctx, ptr64(2)); !errors.Is(err, application.ErrNotFound) {
		t.Fatalf("expected ErrNotFound for org 2 GetOrganization, got %v", err)
	}

	// ListZones scoped to org 2 should be empty
	zones, err := s.ListZones(ctx, ptr64(2))
	if err != nil {
		t.Fatalf("ListZones: %v", err)
	}
	if len(zones) != 0 {
		t.Fatalf("expected 0 zones for org 2, got %d", len(zones))
	}

	// ListHomeowners scoped to org 1 should not include org 2 user
	homeowners, err := s.ListHomeowners(ctx, ptr64(1), "")
	if err != nil {
		t.Fatalf("ListHomeowners: %v", err)
	}
	for _, h := range homeowners {
		if h.OrgID != 1 {
			t.Fatalf("org 1 ListHomeowners leaked org %d homeowner %d", h.OrgID, h.ID)
		}
	}

	// UpdateHomeownerAvatar scoped to org 1 must reject org 2 user
	if _, err := s.UpdateHomeownerAvatar(ctx, ptr64(1), 200, "/evil.png"); !errors.Is(err, application.ErrNotFound) {
		t.Fatalf("expected ErrNotFound when org 1 updates org 2 homeowner avatar, got %v", err)
	}

	// GetActiveRateConfig scoped to org 2 must not return org 1 config
	if _, err := s.GetActiveRateConfig(ctx, ptr64(2)); !errors.Is(err, application.ErrNotFound) {
		t.Fatalf("expected ErrNotFound for org 2 GetActiveRateConfig, got %v", err)
	}

	// ListPeriods scoped to org 2 must be empty
	periods, err := s.ListPeriods(ctx, ptr64(2))
	if err != nil {
		t.Fatalf("ListPeriods: %v", err)
	}
	if len(periods) != 0 {
		t.Fatalf("expected 0 periods for org 2, got %d", len(periods))
	}

	// ListMeters scoped to org 1 must not leak org 2 meters
	meters, err := s.ListMeters(ctx, ptr64(1), nil, "")
	if err != nil {
		t.Fatalf("ListMeters: %v", err)
	}
	for _, m := range meters {
		if m.OrgID != 1 {
			t.Fatalf("org 1 ListMeters leaked org %d meter %d", m.OrgID, m.MeterID)
		}
	}

	// ListInvoices scoped to org 1 must not leak org 2 invoices
	invs, err := s.ListInvoices(ctx, ptr64(1), "", nil)
	if err != nil {
		t.Fatalf("ListInvoices: %v", err)
	}
	for _, inv := range invs {
		if inv.OrgID != 1 {
			t.Fatalf("org 1 ListInvoices leaked org %d invoice %d", inv.OrgID, inv.ID)
		}
	}

	// PayInvoice scoped to org 1 must not pay org 2 invoice
	if _, err := s.PayInvoice(ctx, ptr64(1), application.PayWaterInvoiceCommand{
		InvoiceID:     200,
		CashierID:     1,
		PaymentMethod: "cash",
	}); !errors.Is(err, application.ErrNotFound) {
		t.Fatalf("expected ErrNotFound when org 1 pays org 2 invoice, got %v", err)
	}

	// ClientReadingID dedup must be scoped per org (org 1 must not receive org 2's invoice)
	inv1, err := s.RecordMeterReading(ctx, 1, 1, application.RecordMeterReadingCommand{
		ClientReadingID: "shared-client-id-1",
		InvoiceNo:       "INV-ORG1-SHARED",
		MeterID:         2,
		PeriodID:        1,
		CurrentMeter:    100,
	})
	if err != nil {
		t.Fatalf("org 1 RecordMeterReading with same ClientReadingID as org 2 failed: %v", err)
	}
	if inv1.OrgID != 1 || inv1.ID == 200 {
		t.Fatalf("ClientReadingID dedup leaked org 2 invoice %+v to org 1", inv1)
	}
}

func TestStore_PayInvoice_StatusGuardAndNoDoubleOweDecrement(t *testing.T) {
	ctx := context.Background()
	s := memory.NewStore()

	// Meter 1 starts with OweCount=1 and Invoice 1 is unpaid ("invoice")
	paid, err := s.PayInvoice(ctx, ptr64(1), application.PayWaterInvoiceCommand{
		InvoiceID:     1,
		CashierID:     1,
		PaymentMethod: "cash",
	})
	if err != nil {
		t.Fatalf("first PayInvoice failed: %v", err)
	}
	if paid.Status != "paid" {
		t.Fatalf("expected status paid, got %s", paid.Status)
	}

	// Second payment on same invoice must return ErrConflict
	if _, err := s.PayInvoice(ctx, ptr64(1), application.PayWaterInvoiceCommand{
		InvoiceID:     1,
		CashierID:     1,
		PaymentMethod: "cash",
	}); !errors.Is(err, application.ErrConflict) {
		t.Fatalf("expected ErrConflict on double PayInvoice, got %v", err)
	}
}

func TestStore_CreateMeter_UsesMeterTypeID(t *testing.T) {
	ctx := context.Background()
	s := memory.NewStore()

	mCustom, err := s.CreateMeter(ctx, 1, application.CreateWaterMeterCommand{
		UserID:      1,
		MeterNumber: "HSG-COMM-1",
		MeterTypeID: 2,
	})
	if err != nil {
		t.Fatalf("CreateMeter custom type: %v", err)
	}
	if mCustom.MeterTypeID != 2 {
		t.Fatalf("expected MeterTypeID=2, got %d", mCustom.MeterTypeID)
	}

	mDefault, err := s.CreateMeter(ctx, 1, application.CreateWaterMeterCommand{
		UserID:      1,
		MeterNumber: "HSG-DEF-1",
		MeterTypeID: 0,
	})
	if err != nil {
		t.Fatalf("CreateMeter default type: %v", err)
	}
	if mDefault.MeterTypeID != 1 {
		t.Fatalf("expected default MeterTypeID=1 when <=0, got %d", mDefault.MeterTypeID)
	}
}

func TestStore_RecordMeterReading_AuthoritativeRatesAndActivePeriod(t *testing.T) {
	ctx := context.Background()
	s := memory.NewStore()

	// Closed period (ID=2) must be rejected
	if _, err := s.RecordMeterReading(ctx, 1, 1, application.RecordMeterReadingCommand{
		InvoiceNo:    "INV-CLOSED-1",
		MeterID:      1,
		PeriodID:     2,
		CurrentMeter: 130,
	}); !errors.Is(err, application.ErrConflict) && !errors.Is(err, application.ErrBadRequest) {
		t.Fatalf("expected error when billing against closed period 2, got %v", err)
	}

	// Client-supplied ReserveFee/VatPercent must NOT override org config (10.0 / 7.0)
	inv, err := s.RecordMeterReading(ctx, 1, 1, application.RecordMeterReadingCommand{
		InvoiceNo:    "INV-AUTH-RATE-1",
		MeterID:      2,
		PeriodID:     1,
		CurrentMeter: 100, // 15 units (85 -> 100)
		ReserveFee:   0.01,
		VatPercent:   0.01,
	})
	if err != nil {
		t.Fatalf("RecordMeterReading: %v", err)
	}
	if inv.ReserveMeter != 10.0 || inv.TotalPaid != 101.65 {
		t.Fatalf("expected authoritative org rates (reserve=10, total=101.65), got reserve=%.2f total=%.2f", inv.ReserveMeter, inv.TotalPaid)
	}
}

func TestStore_DeepCopyReturnedSlices_NoDataRace(t *testing.T) {
	ctx := context.Background()
	s := memory.NewStore()

	// Create a debt notice so FindDebtNotices/FindDebtNoticeByID have data
	dn, err := s.InsertDebtNotice(ctx, ptr64(1), application.CreateDebtNoticeCommand{
		UserID:     1,
		InvoiceIDs: []int64{1},
	})
	if err != nil {
		t.Fatalf("InsertDebtNotice: %v", err)
	}

	// Mutating returned slices must not mutate internal store state or race
	rc, err := s.GetActiveRateConfig(ctx, ptr64(1))
	if err != nil {
		t.Fatalf("GetActiveRateConfig: %v", err)
	}
	rc.Tiers[0].RatePerUnit = 9999

	rc2, _ := s.GetActiveRateConfig(ctx, ptr64(1))
	if rc2.Tiers[0].RatePerUnit == 9999 {
		t.Fatalf("mutating returned RateConfig.Tiers mutated internal store state")
	}

	zones, _ := s.ListZones(ctx, ptr64(1))
	zones[0].Subzones[0].SubzoneName = "MUTATED"
	zones2, _ := s.ListZones(ctx, ptr64(1))
	if zones2[0].Subzones[0].SubzoneName == "MUTATED" {
		t.Fatalf("mutating returned Zone.Subzones mutated internal store state")
	}

	fetchedDN, _ := s.FindDebtNoticeByID(ctx, ptr64(1), dn.ID)
	fetchedDN.InvoiceIDs[0] = 99999
	fetchedDN2, _ := s.FindDebtNoticeByID(ctx, ptr64(1), dn.ID)
	if fetchedDN2.InvoiceIDs[0] == 99999 {
		t.Fatalf("mutating returned DebtNotice.InvoiceIDs mutated internal store state")
	}

	// Concurrent read + mutation stress test under -race
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < 20; j++ {
				if cfg, err := s.GetActiveRateConfig(ctx, ptr64(1)); err == nil && len(cfg.Tiers) > 0 {
					cfg.Tiers[0].RatePerUnit = float64(j)
				}
				if zs, err := s.ListZones(ctx, ptr64(1)); err == nil && len(zs) > 0 && len(zs[0].Subzones) > 0 {
					zs[0].Subzones[0].SubzoneName = "x"
				}
				if dns, err := s.FindDebtNotices(ctx, ptr64(1), application.DebtNoticeFilter{}); err == nil && len(dns) > 0 && len(dns[0].InvoiceIDs) > 0 {
					dns[0].InvoiceIDs[0] = int64(j)
				}
			}
		}()
	}
	wg.Wait()
}
