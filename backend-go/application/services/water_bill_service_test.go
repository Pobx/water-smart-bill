package services_test

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/ports"
	"github.com/pobx/water-smart-bill/backend-go/application/services"
)

func TestWaterBillServiceUseCases(t *testing.T) {
	ctx := context.Background()
	store := memory.NewStore()
	svc := services.NewWaterBillService(store)

	orgID := int64(1)
	claims := application.Claims{
		JTI:      "test-jti-1",
		Subject:  "staff-1",
		Username: "somchai_staff",
		Roles:    []string{application.RoleAdmin, application.RoleTabwaterStaff, application.RoleFinanceStaff},
		OrgID:    &orgID,
	}

	// 1. SAO Organization profile
	org, err := svc.GetOrganization(ctx, claims)
	if err != nil {
		t.Fatalf("get org: %v", err)
	}
	if org.Name == "" {
		t.Fatalf("expected seeded organization name, got empty")
	}

	// 2. Create Homeowner WITHOUT uploaded photo -> must get automatic Default Avatar URL
	owner, err := svc.CreateHomeowner(ctx, claims, application.CreateHomeownerCommand{
		Prefix:     "นางสาว",
		FirstName:  "กานดา",
		LastName:   "รักษ์น้ำ",
		HouseNo:    "99/8",
		ZoneID:     1,
		SubzoneID:  1,
		TambonCode: 350805,
		Phone:      "081-999-8888",
		LineUserID: "U_KANDA_99",
		ImageURL:   "",
	})
	if err != nil {
		t.Fatalf("create homeowner: %v", err)
	}
	if !strings.HasPrefix(owner.AvatarURL, "/api/v1/avatars/default?name=") {
		t.Fatalf("expected default avatar fallback for homeowner without photo, got %s", owner.AvatarURL)
	}

	// 3. Register Water Meter
	meter, err := svc.CreateMeter(ctx, claims, application.CreateWaterMeterCommand{
		UserID:         owner.ID,
		MeterNumber:    "HSG-0099",
		FactoryNo:      "FAC-9988",
		InitialReading: 100,
		ZoneID:         1,
		SubzoneID:      1,
		MeterTypeID:    1,
	})
	if err != nil {
		t.Fatalf("create meter: %v", err)
	}

	// 4. Record Meter Reading + Progressive Tariff Calculation + Idempotent Offline Sync
	readingCmd := application.RecordMeterReadingCommand{
		ClientReadingID: "offline-uuid-9988",
		InvoiceNo:       "INV-2569-11-0099",
		MeterID:         meter.MeterID,
		PeriodID:        1,
		CurrentMeter:    115,
		OCRText:         "00115",
		OCRConfidence:   97.4,
	}
	inv, err := svc.RecordMeterReading(ctx, claims, readingCmd)
	if err != nil {
		t.Fatalf("record meter reading: %v", err)
	}
	if inv.WaterUsed != 15 || inv.TotalPaid != 101.65 {
		t.Fatalf("expected 15 units & 101.65 THB, got units=%.2f total=%.2f", inv.WaterUsed, inv.TotalPaid)
	}

	// 5. Idempotency check via Offline Sync Batch
	syncRes, err := svc.SyncOfflineReadings(ctx, claims, application.OfflineSyncBatchCommand{
		Readings: []application.RecordMeterReadingCommand{readingCmd},
	})
	if err != nil {
		t.Fatalf("sync offline readings: %v", err)
	}
	if syncRes.SyncedCount != 1 || syncRes.Invoices[0].ID != inv.ID {
		t.Fatalf("expected idempotent sync to return existing invoice #%d, got %+v", inv.ID, syncRes)
	}

	// 6. LINE LIFF Resident Portal lookup
	portal, err := svc.GetLiffPortalData(ctx, "U_KANDA_99", "", "")
	if err != nil {
		t.Fatalf("get liff portal data: %v", err)
	}
	if portal.Homeowner.HouseNo != "99/8" || len(portal.Invoices) == 0 {
		t.Fatalf("expected LIFF portal data for 99/8 with invoice, got %+v", portal)
	}

	// 7. Finance & Cashier: Pay invoice at SAO desk
	paidInv, err := svc.PayInvoice(ctx, claims, application.PayWaterInvoiceCommand{
		InvoiceID:     inv.ID,
		CashierID:     1,
		PaymentMethod: "cash",
	})
	if err != nil {
		t.Fatalf("pay invoice: %v", err)
	}
	if paidInv.Status != "paid" || paidInv.ReceiptNo == "" || paidInv.PaymentMethod != "cash" {
		t.Fatalf("expected invoice paid with receipt_no, got %+v", paidInv)
	}

	// 8. Finance & Cashier: Generate Collection Summary Report & CSV Export
	periodID := int64(1)
	report, err := svc.GetCollectionReport(ctx, claims, application.CollectionReportFilter{
		PeriodID: &periodID,
	})
	if err != nil {
		t.Fatalf("get collection report: %v", err)
	}
	if report.TotalInvoices < 1 || report.PaidInvoices < 1 || report.TotalCash <= 0 {
		t.Fatalf("expected collection report to have paid cash invoice, got %+v", report)
	}

	csvData, err := svc.ExportCollectionReportCSV(ctx, claims, application.CollectionReportFilter{
		PeriodID: &periodID,
	})
	if err != nil {
		t.Fatalf("export collection report csv: %v", err)
	}
	csvStr := string(csvData)
	if !strings.Contains(csvStr, "เลขที่บิล") || !strings.Contains(csvStr, paidInv.InvoiceNo) || !strings.Contains(csvStr, "รวมทั้งสิ้น") {
		t.Fatalf("expected valid CSV with headers and invoice row, got %s", csvStr)
	}
}

type failingArrearsRepo struct {
	ports.WaterBillRepositoryInterface
	failArrears bool
	customInvs  []application.WaterInvoice
	getOrgCalls int
	listMtrCalls int
}

func (r *failingArrearsRepo) GetOrganization(ctx context.Context, orgID *int64) (application.Organization, error) {
	r.getOrgCalls++
	return r.WaterBillRepositoryInterface.GetOrganization(ctx, orgID)
}

func (r *failingArrearsRepo) ListMeters(ctx context.Context, orgID *int64, zoneID *int64, query string) ([]application.WaterMeter, error) {
	r.listMtrCalls++
	return r.WaterBillRepositoryInterface.ListMeters(ctx, orgID, zoneID, query)
}

func (r *failingArrearsRepo) ListUnpaidArrearsByOrg(ctx context.Context, orgID *int64, excludePeriodID *int64) ([]application.WaterInvoice, error) {
	if r.failArrears {
		return nil, errors.New("db timeout")
	}
	return r.WaterBillRepositoryInterface.ListUnpaidArrearsByOrg(ctx, orgID, excludePeriodID)
}

func (r *failingArrearsRepo) ListInvoicesByReportFilter(ctx context.Context, orgID *int64, filter application.CollectionReportFilter) ([]application.WaterInvoice, error) {
	if r.customInvs != nil {
		return r.customInvs, nil
	}
	return r.WaterBillRepositoryInterface.ListInvoicesByReportFilter(ctx, orgID, filter)
}

func TestGetOfflineBundle_DoesNotSwallowArrearsError(t *testing.T) {
	ctx := context.Background()
	repo := &failingArrearsRepo{
		WaterBillRepositoryInterface: memory.NewStore(),
		failArrears:                  true,
	}
	svc := services.NewWaterBillService(repo)
	orgID := int64(1)
	claims := application.Claims{Roles: []string{application.RoleAdmin}, OrgID: &orgID}

	if _, err := svc.GetOfflineBundle(ctx, claims, nil); err == nil {
		t.Fatalf("expected GetOfflineBundle to return error when ListUnpaidArrearsByOrg fails")
	}
}

func TestCacheInvalidation_UpdateRateConfigAndCreateDebtNotice(t *testing.T) {
	ctx := context.Background()
	repo := &failingArrearsRepo{
		WaterBillRepositoryInterface: memory.NewStore(),
	}
	svc := services.NewWaterBillService(repo)
	orgID := int64(1)
	claims := application.Claims{Roles: []string{application.RoleAdmin}, OrgID: &orgID}

	// Prime org info cache
	if _, err := svc.GetOrganization(ctx, claims); err != nil {
		t.Fatalf("get org: %v", err)
	}
	if repo.getOrgCalls != 1 {
		t.Fatalf("expected 1 GetOrganization call, got %d", repo.getOrgCalls)
	}

	// Update rate config with new VAT -> should invalidate org:<id>:info cache
	_, err := svc.UpdateRateConfig(ctx, claims, 1, application.UpdateRateConfigCommand{
		ReserveFee: 10,
		VatPercent: 10,
		Tiers:      []application.RateTier{{TierOrder: 1, MinUnits: 1, MaxUnits: nil, RatePerUnit: 5}},
	})
	if err != nil {
		t.Fatalf("update rate config: %v", err)
	}
	if _, err := svc.GetOrganization(ctx, claims); err != nil {
		t.Fatalf("get org after update: %v", err)
	}
	if repo.getOrgCalls != 2 {
		t.Fatalf("expected UpdateRateConfig to invalidate org:1:info cache (getOrgCalls=2), got %d", repo.getOrgCalls)
	}

	// Record an unpaid invoice in a new active period so we can create a debt notice
	pDebt, err := repo.CreatePeriod(ctx, 1, application.CreateInvoicePeriodCommand{PeriodName: "12/2569"})
	if err != nil {
		t.Fatalf("create period: %v", err)
	}
	inv, err := svc.RecordMeterReading(ctx, claims, application.RecordMeterReadingCommand{
		ClientReadingID: "debt-cache-test-1",
		InvoiceNo:       "INV-DEBT-1",
		MeterID:         1,
		PeriodID:        pDebt.ID,
		CurrentMeter:    140,
	})
	if err != nil {
		t.Fatalf("record reading: %v", err)
	}

	// Prime offline_bundle cache
	if _, err := svc.GetOfflineBundle(ctx, claims, nil); err != nil {
		t.Fatalf("get offline bundle: %v", err)
	}
	callsBefore := repo.listMtrCalls

	// Create debt notice -> must invalidate offline_bundle cache
	_, err = svc.CreateDebtNotice(ctx, claims, application.CreateDebtNoticeCommand{
		UserID:     1,
		InvoiceIDs: []int64{inv.ID},
	})
	if err != nil {
		t.Fatalf("create debt notice: %v", err)
	}
	if _, err := svc.GetOfflineBundle(ctx, claims, nil); err != nil {
		t.Fatalf("get offline bundle after debt notice: %v", err)
	}
	if repo.listMtrCalls <= callsBefore {
		t.Fatalf("expected CreateDebtNotice to invalidate org:1:offline_bundle cache")
	}
}

func TestCollectionReport_RoundingBucketingAndCSVSanitization(t *testing.T) {
	ctx := context.Background()
	repo := &failingArrearsRepo{
		WaterBillRepositoryInterface: memory.NewStore(),
		customInvs: []application.WaterInvoice{
			{
				ID:            1,
				InvoiceNo:     "=CMD|' /C calc'!A0",
				MeterID:       1,
				WaterUsed:     1.6,
				Paid:          10.0,
				ReserveMeter:  10.0,
				Vat:           1.4,
				TotalPaid:     21.4,
				Status:        "paid",
				PaymentMethod: "cash",
				ReceiptNo:     "+1234",
			},
			{
				ID:            2,
				InvoiceNo:     "@SUM(A1:A2)",
				MeterID:       2,
				WaterUsed:     1.6,
				Paid:          10.0,
				ReserveMeter:  10.0,
				Vat:           1.4,
				TotalPaid:     21.4,
				Status:        "paid",
				PaymentMethod: "promptpay",
				ReceiptNo:     "-RCP-2",
			},
			{
				ID:            3,
				InvoiceNo:     "INV-3",
				MeterID:       3,
				WaterUsed:     1.6,
				Paid:          10.0,
				ReserveMeter:  10.0,
				Vat:           1.4,
				TotalPaid:     21.4,
				Status:        "paid",
				PaymentMethod: "cheque",
				ReceiptNo:     "RCP-3",
			},
		},
	}
	svc := services.NewWaterBillService(repo)
	orgID := int64(1)
	claims := application.Claims{Roles: []string{application.RoleAdmin}, OrgID: &orgID}

	report, err := svc.GetCollectionReport(ctx, claims, application.CollectionReportFilter{})
	if err != nil {
		t.Fatalf("get collection report: %v", err)
	}
	// 1.6 * 3 = 4.8 -> rounded to 5 (not truncated to 1+1+1=3)
	if report.TotalUnitsUsed != 5 {
		t.Fatalf("expected TotalUnitsUsed=5 (rounded from 4.8), got %d", report.TotalUnitsUsed)
	}
	// cheque should not be misclassified as promptpay
	if report.TotalPromptPay != 21.4 {
		t.Fatalf("expected TotalPromptPay=21.4, got %.2f", report.TotalPromptPay)
	}
	if report.TotalCash != 21.4 {
		t.Fatalf("expected TotalCash=21.4, got %.2f", report.TotalCash)
	}

	csvBytes, err := svc.ExportCollectionReportCSV(ctx, claims, application.CollectionReportFilter{})
	if err != nil {
		t.Fatalf("export csv: %v", err)
	}
	csvStr := string(csvBytes)
	for _, unsafe := range []string{"\"=CMD", ",=CMD", ",+1234", ",@SUM", ",-RCP-2"} {
		if strings.Contains(csvStr, unsafe) {
			t.Fatalf("CSV contains unsanitized formula cell %q:\n%s", unsafe, csvStr)
		}
	}
	if !strings.Contains(csvStr, "'=CMD") || !strings.Contains(csvStr, "'+1234") || !strings.Contains(csvStr, "'@SUM") || !strings.Contains(csvStr, "'-RCP-2") {
		t.Fatalf("expected formula cells to be prefixed with single quote:\n%s", csvStr)
	}
}
