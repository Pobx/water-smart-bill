package services

import (
	"bytes"
	"context"
	"encoding/csv"
	"fmt"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/adapters/cache"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/ports"
)

// WaterBillService implements ports.WaterBillServiceInterface.
type WaterBillService struct {
	Repository ports.WaterBillRepositoryInterface
	Cache      *cache.OrgCache
}

func NewWaterBillService(repo ports.WaterBillRepositoryInterface) *WaterBillService {
	return &WaterBillService{
		Repository: repo,
		Cache:      cache.NewOrgCache(1024),
	}
}

func orgCacheSegment(scoped *int64) string {
	if scoped == nil {
		return "all"
	}
	return strconv.FormatInt(*scoped, 10)
}

func (s *WaterBillService) invalidateOrgKeys(orgID int64, suffixes ...string) {
	if s.Cache == nil {
		return
	}
	keys := make([]string, 0, len(suffixes)*2)
	idStr := strconv.FormatInt(orgID, 10)
	for _, suf := range suffixes {
		keys = append(keys, "org:"+idStr+":"+suf, "org:all:"+suf)
	}
	s.Cache.InvalidateKey(keys...)
}

func (s *WaterBillService) invalidateScopedBundle(scoped *int64, fallbackOrgID int64) {
	if scoped != nil {
		s.invalidateOrgKeys(*scoped, "offline_bundle")
		return
	}
	if fallbackOrgID > 0 {
		s.invalidateOrgKeys(fallbackOrgID, "offline_bundle")
		return
	}
	if s.Cache != nil {
		s.Cache.InvalidatePrefix("org:")
	}
}

func resolveTenantOrgID(claims application.Claims, requested *int64) (int64, *int64, error) {
	scoped, err := claims.ResolveOrgScope(requested)
	if err != nil {
		return 0, nil, err
	}
	if scoped != nil {
		return *scoped, scoped, nil
	}
	return 1, nil, nil
}

func (s *WaterBillService) GetOrganization(ctx context.Context, claims application.Claims) (application.Organization, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.Organization{}, err
	}
	key := "org:" + orgCacheSegment(scoped) + ":info"
	return cache.GetOrLoad(s.Cache, ctx, key, 10*time.Minute, func(ctx context.Context) (application.Organization, error) {
		return s.Repository.GetOrganization(ctx, scoped)
	})
}

func (s *WaterBillService) UpsertOrganization(ctx context.Context, claims application.Claims, cmd application.UpsertOrganizationCommand) (application.Organization, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.Organization{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.Organization{}, err
	}
	org, err := s.Repository.UpsertOrganization(ctx, orgID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "info", "offline_bundle")
	}
	return org, err
}

func (s *WaterBillService) ListTambons(ctx context.Context) ([]application.TambonInfo, error) {
	return s.Repository.ListTambons(ctx)
}

func (s *WaterBillService) ListZones(ctx context.Context, claims application.Claims) ([]application.Zone, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return nil, err
	}
	key := "org:" + orgCacheSegment(scoped) + ":zones"
	return cache.GetOrLoad(s.Cache, ctx, key, 10*time.Minute, func(ctx context.Context) ([]application.Zone, error) {
		return s.Repository.ListZones(ctx, scoped)
	})
}

func (s *WaterBillService) ListMeterRoutes(ctx context.Context, claims application.Claims, requestedOrgID *int64) ([]application.MeterRoute, error) {
	scoped, err := claims.ResolveOrgScope(requestedOrgID)
	if err != nil {
		return nil, err
	}
	key := "org:" + orgCacheSegment(scoped) + ":routes"
	return cache.GetOrLoad(s.Cache, ctx, key, 5*time.Minute, func(ctx context.Context) ([]application.MeterRoute, error) {
		return s.Repository.FindMeterRoutes(ctx, scoped)
	})
}

func (s *WaterBillService) CreateZone(ctx context.Context, claims application.Claims, cmd application.CreateZoneCommand) (application.Zone, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.Zone{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.Zone{}, err
	}
	z, err := s.Repository.CreateZone(ctx, orgID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "zones", "offline_bundle")
	}
	return z, err
}

func (s *WaterBillService) ListHomeowners(ctx context.Context, claims application.Claims, query string) ([]application.HomeownerUser, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return nil, err
	}
	return s.Repository.ListHomeowners(ctx, scoped, query)
}

func (s *WaterBillService) CreateHomeowner(ctx context.Context, claims application.Claims, cmd application.CreateHomeownerCommand) (application.HomeownerUser, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.HomeownerUser{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.HomeownerUser{}, err
	}
	u, err := s.Repository.CreateHomeowner(ctx, orgID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "offline_bundle")
	}
	return u, err
}

func (s *WaterBillService) UpdateHomeownerAvatar(ctx context.Context, claims application.Claims, userID int64, avatarURL string) (application.HomeownerUser, error) {
	if userID <= 0 {
		return application.HomeownerUser{}, application.ErrBadRequest
	}
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.HomeownerUser{}, err
	}
	u, err := s.Repository.UpdateHomeownerAvatar(ctx, scoped, userID, avatarURL)
	if err == nil {
		s.invalidateScopedBundle(scoped, u.OrgID)
	}
	return u, err
}

func (s *WaterBillService) GetActiveRateConfig(ctx context.Context, claims application.Claims) (application.MeterRateConfig, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	key := "org:" + orgCacheSegment(scoped) + ":rate_config"
	return cache.GetOrLoad(s.Cache, ctx, key, 10*time.Minute, func(ctx context.Context) (application.MeterRateConfig, error) {
		return s.Repository.GetActiveRateConfig(ctx, scoped)
	})
}

func (s *WaterBillService) SaveRateConfig(ctx context.Context, claims application.Claims, cmd application.SaveRateConfigCommand) (application.MeterRateConfig, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.MeterRateConfig{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	rc, err := s.Repository.SaveRateConfig(ctx, orgID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "rate_config", "info", "offline_bundle")
	}
	return rc, err
}

func (s *WaterBillService) UpdateRateConfig(ctx context.Context, claims application.Claims, configID int64, cmd application.UpdateRateConfigCommand) (application.MeterRateConfig, error) {
	if configID <= 0 {
		return application.MeterRateConfig{}, fmt.Errorf("%w: invalid rate config id", application.ErrBadRequest)
	}
	if _, err := cmd.IsValid(); err != nil {
		return application.MeterRateConfig{}, err
	}
	normalizedTiers, err := application.ValidateRateTiers(cmd.Tiers)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	cmd.Tiers = normalizedTiers
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.MeterRateConfig{}, err
	}
	rc, err := s.Repository.UpdateRateConfig(ctx, scoped, configID, cmd)
	if err == nil {
		s.invalidateOrgKeys(rc.OrgID, "rate_config", "info", "offline_bundle")
	}
	return rc, err
}

func (s *WaterBillService) ListPeriods(ctx context.Context, claims application.Claims) ([]application.InvoicePeriod, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return nil, err
	}
	key := "org:" + orgCacheSegment(scoped) + ":periods"
	return cache.GetOrLoad(s.Cache, ctx, key, 5*time.Minute, func(ctx context.Context) ([]application.InvoicePeriod, error) {
		return s.Repository.ListPeriods(ctx, scoped)
	})
}

func (s *WaterBillService) CreatePeriod(ctx context.Context, claims application.Claims, cmd application.CreateInvoicePeriodCommand) (application.InvoicePeriod, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.InvoicePeriod{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.InvoicePeriod{}, err
	}
	p, err := s.Repository.CreatePeriod(ctx, orgID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "periods", "offline_bundle")
	}
	return p, err
}

func (s *WaterBillService) ListMeters(ctx context.Context, claims application.Claims, zoneID *int64, query string) ([]application.WaterMeter, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return nil, err
	}
	return s.Repository.ListMeters(ctx, scoped, zoneID, query)
}

func (s *WaterBillService) CreateMeter(ctx context.Context, claims application.Claims, cmd application.CreateWaterMeterCommand) (application.WaterMeter, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.WaterMeter{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.WaterMeter{}, err
	}
	m, err := s.Repository.CreateMeter(ctx, orgID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "routes", "offline_bundle")
	}
	return m, err
}

func (s *WaterBillService) RecordMeterReading(ctx context.Context, claims application.Claims, cmd application.RecordMeterReadingCommand) (application.WaterInvoice, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.WaterInvoice{}, err
	}
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	recorderID := int64(1)
	if uid, ok := claims.ResolvedUserID(); ok && uid > 0 {
		recorderID = uid
	}
	inv, err := s.Repository.RecordMeterReading(ctx, orgID, recorderID, cmd)
	if err == nil {
		s.invalidateOrgKeys(orgID, "offline_bundle")
	}
	return inv, err
}

func (s *WaterBillService) UpdateMeterReading(ctx context.Context, claims application.Claims, invoiceID int64, cmd application.UpdateMeterReadingCommand) (application.WaterInvoice, error) {
	if invoiceID <= 0 {
		return application.WaterInvoice{}, fmt.Errorf("%w: invalid invoice id", application.ErrBadRequest)
	}
	if _, err := cmd.IsValid(); err != nil {
		return application.WaterInvoice{}, err
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	inv, err := s.Repository.UpdateMeterReading(ctx, scoped, invoiceID, cmd)
	if err == nil {
		s.invalidateScopedBundle(scoped, inv.OrgID)
	}
	return inv, err
}

func (s *WaterBillService) ListReadings(ctx context.Context, claims application.Claims, requestedOrgID *int64, filter application.MeterReadingFilter) ([]application.MeterReadingItem, error) {
	status := strings.ToLower(strings.TrimSpace(filter.Status))
	if status != "" && status != "recorded" && status != "pending" {
		return nil, application.ErrBadRequest
	}
	filter.Status = status
	scoped, err := claims.ResolveOrgScope(requestedOrgID)
	if err != nil {
		return nil, err
	}
	return s.Repository.ListReadings(ctx, scoped, filter)
}

func (s *WaterBillService) SyncOfflineReadings(ctx context.Context, claims application.Claims, batch application.OfflineSyncBatchCommand) (application.OfflineSyncBatchResult, error) {
	orgID, _, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.OfflineSyncBatchResult{}, err
	}
	recorderID := int64(1)
	if uid, ok := claims.ResolvedUserID(); ok && uid > 0 {
		recorderID = uid
	}
	res, err := s.Repository.SyncOfflineReadings(ctx, orgID, recorderID, batch.Readings)
	if err == nil && res.SyncedCount > 0 {
		s.invalidateOrgKeys(orgID, "offline_bundle")
	}
	return res, err
}

func (s *WaterBillService) GetOfflineBundle(ctx context.Context, claims application.Claims, zoneID *int64) (application.OfflineBundle, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.OfflineBundle{}, err
	}
	key := "org:" + orgCacheSegment(scoped) + ":offline_bundle"
	bundle, err := cache.GetOrLoad(s.Cache, ctx, key, 3*time.Minute, func(ctx context.Context) (application.OfflineBundle, error) {
		org, err := s.GetOrganization(ctx, claims)
		if err != nil {
			return application.OfflineBundle{}, err
		}
		periods, err := s.ListPeriods(ctx, claims)
		if err != nil {
			return application.OfflineBundle{}, err
		}
		rateCfg, err := s.GetActiveRateConfig(ctx, claims)
		if err != nil {
			return application.OfflineBundle{}, err
		}
		zones, err := s.ListZones(ctx, claims)
		if err != nil {
			return application.OfflineBundle{}, err
		}
		meters, err := s.ListMeters(ctx, claims, nil, "")
		if err != nil {
			return application.OfflineBundle{}, err
		}
		// Attach unpaid arrears per meter for offline receipt printing (prior unpaid invoices).
		var activePeriodPtr *int64
		for _, p := range periods {
			if strings.EqualFold(p.Status, "active") {
				id := p.ID
				activePeriodPtr = &id
				break
			}
		}
		invoices, invErr := s.Repository.ListUnpaidArrearsByOrg(ctx, scoped, activePeriodPtr)
		if invErr != nil {
			return application.OfflineBundle{}, invErr
		}
		arrearsByMeter := make(map[int64][]application.MeterArrear)
		for _, inv := range invoices {
			arrearsByMeter[inv.MeterID] = append(arrearsByMeter[inv.MeterID], application.MeterArrear{
				InvoiceID:  inv.ID,
				InvoiceNo:  inv.InvoiceNo,
				PeriodName: inv.PeriodName,
				TotalPaid:  inv.TotalPaid,
			})
		}
		for i := range meters {
			if list := arrearsByMeter[meters[i].MeterID]; len(list) > 0 {
				meters[i].Arrears = list
			}
		}
		return application.OfflineBundle{
			Organization: org,
			Periods:      periods,
			RateConfig:   rateCfg,
			Zones:        zones,
			Meters:       meters,
		}, nil
	})
	if err != nil {
		return application.OfflineBundle{}, err
	}
	if zoneID != nil && *zoneID > 0 {
		filtered := make([]application.WaterMeter, 0, len(bundle.Meters))
		for _, m := range bundle.Meters {
			if m.UndertakeZoneID == *zoneID {
				filtered = append(filtered, m)
			}
		}
		bundle.Meters = filtered
	}
	return bundle, nil
}

func (s *WaterBillService) ListInvoices(ctx context.Context, claims application.Claims, status string, periodID *int64) ([]application.WaterInvoice, error) {
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return nil, err
	}
	return s.Repository.ListInvoices(ctx, scoped, status, periodID)
}

func (s *WaterBillService) GetOutstandingBalance(ctx context.Context, claims application.Claims, userID int64) (application.OutstandingBalance, error) {
	if userID <= 0 {
		return application.OutstandingBalance{}, fmt.Errorf("%w: invalid user id", application.ErrBadRequest)
	}
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.OutstandingBalance{}, err
	}
	invoices, err := s.Repository.FindUnpaidInvoices(ctx, scoped, userID)
	if err != nil {
		return application.OutstandingBalance{}, err
	}
	if invoices == nil {
		invoices = []application.WaterInvoice{}
	}
	var total float64
	for _, inv := range invoices {
		total += inv.TotalPaid
	}
	return application.OutstandingBalance{
		Invoices: invoices,
		Total:    math.Round(total*100) / 100,
	}, nil
}

func (s *WaterBillService) PayInvoice(ctx context.Context, claims application.Claims, cmd application.PayWaterInvoiceCommand) (application.WaterInvoice, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.WaterInvoice{}, err
	}
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.WaterInvoice{}, err
	}
	inv, err := s.Repository.PayInvoice(ctx, scoped, cmd)
	if err == nil {
		s.invalidateScopedBundle(scoped, inv.OrgID)
	}
	return inv, err
}

func (s *WaterBillService) PayInvoicesBulk(ctx context.Context, claims application.Claims, cmd application.BulkPaymentCommand) (application.PaymentBatchResult, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.PaymentBatchResult{}, err
	}
	scoped, err := claims.ResolveOrgScope(cmd.OrgID)
	if err != nil {
		return application.PaymentBatchResult{}, err
	}
	if cmd.CashierID <= 0 {
		cmd.CashierID = 1
	}
	if strings.TrimSpace(cmd.PaymentMethod) == "" {
		cmd.PaymentMethod = "cash"
	}
	res, err := s.Repository.PayInvoicesBulk(ctx, scoped, cmd)
	if err == nil {
		s.invalidateScopedBundle(scoped, res.OrgID)
	}
	return res, err
}

func (s *WaterBillService) CreateDebtNotice(ctx context.Context, claims application.Claims, cmd application.CreateDebtNoticeCommand) (application.DebtNotice, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.DebtNotice{}, err
	}
	scoped, err := claims.ResolveOrgScope(cmd.OrgID)
	if err != nil {
		return application.DebtNotice{}, err
	}
	notice, err := s.Repository.InsertDebtNotice(ctx, scoped, cmd)
	if err == nil {
		s.invalidateScopedBundle(scoped, notice.OrgID)
	}
	return notice, err
}

func (s *WaterBillService) ListDebtNotices(ctx context.Context, claims application.Claims, filter application.DebtNoticeFilter) ([]application.DebtNotice, error) {
	status := strings.ToLower(strings.TrimSpace(filter.Status))
	if status != "" &&
		status != application.DebtNoticeStatusPending &&
		status != application.DebtNoticeStatusSent &&
		status != application.DebtNoticeStatusCut &&
		status != application.DebtNoticeStatusRestored {
		return nil, fmt.Errorf("%w: invalid debt notice status", application.ErrBadRequest)
	}
	filter.Status = status
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return nil, err
	}
	items, err := s.Repository.FindDebtNotices(ctx, scoped, filter)
	if err != nil {
		return nil, err
	}
	if items == nil {
		return []application.DebtNotice{}, nil
	}
	return items, nil
}

func (s *WaterBillService) GetUserDebtNotices(ctx context.Context, claims application.Claims, userID int64) ([]application.DebtNotice, error) {
	if userID <= 0 {
		return nil, fmt.Errorf("%w: invalid user id", application.ErrBadRequest)
	}
	if !claims.HasAnyRole(application.RoleTabwaterStaff, application.RoleAdmin, application.RoleSuperAdmin) {
		callerID, ok := claims.ResolvedUserID()
		if !ok || callerID != userID {
			return nil, fmt.Errorf("%w: residents can only view their own debt notices", application.ErrForbidden)
		}
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return nil, err
	}
	uid := userID
	items, err := s.Repository.FindDebtNotices(ctx, scoped, application.DebtNoticeFilter{UserID: &uid})
	if err != nil {
		return nil, err
	}
	if items == nil {
		return []application.DebtNotice{}, nil
	}
	return items, nil
}

func (s *WaterBillService) CutMeter(ctx context.Context, claims application.Claims, debtNoticeID string, cmd application.CutMeterCommand) (application.DebtNotice, error) {
	id := strings.TrimSpace(debtNoticeID)
	if !application.IsValidUUID(id) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	if _, err := cmd.IsValid(); err != nil {
		return application.DebtNotice{}, err
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.DebtNotice{}, err
	}
	notice, err := s.Repository.FindDebtNoticeByID(ctx, scoped, id)
	if err != nil {
		return application.DebtNotice{}, err
	}
	if notice.Status != application.DebtNoticeStatusSent && notice.Status != application.DebtNoticeStatusPending {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice status %q cannot be cut", application.ErrConflict, notice.Status)
	}
	if cmd.CutBy <= 0 {
		if uid, ok := claims.ResolvedUserID(); ok {
			cmd.CutBy = uid
		} else {
			cmd.CutBy = 1
		}
	}
	updated, err := s.Repository.CutMeterByDebtNotice(ctx, scoped, id, cmd)
	if err == nil {
		s.invalidateScopedBundle(scoped, updated.OrgID)
	}
	return updated, err
}

func (s *WaterBillService) RestoreMeter(ctx context.Context, claims application.Claims, debtNoticeID string, version *int64) (application.DebtNotice, error) {
	id := strings.TrimSpace(debtNoticeID)
	if !application.IsValidUUID(id) {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice not found", application.ErrNotFound)
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.DebtNotice{}, err
	}
	notice, err := s.Repository.FindDebtNoticeByID(ctx, scoped, id)
	if err != nil {
		return application.DebtNotice{}, err
	}
	if notice.Status != application.DebtNoticeStatusCut {
		return application.DebtNotice{}, fmt.Errorf("%w: debt notice status %q cannot be restored", application.ErrConflict, notice.Status)
	}
	noticeOrgID := notice.OrgID
	unpaid, err := s.Repository.FindUnpaidInvoices(ctx, &noticeOrgID, notice.UserID)
	if err != nil {
		return application.DebtNotice{}, err
	}
	if len(unpaid) > 0 {
		return application.DebtNotice{}, fmt.Errorf("%w: outstanding balance remaining", application.ErrBadRequest)
	}
	restoredBy := int64(1)
	if uid, ok := claims.ResolvedUserID(); ok {
		restoredBy = uid
	}
	updated, err := s.Repository.RestoreMeterByDebtNotice(ctx, scoped, id, restoredBy, version)
	if err == nil {
		s.invalidateScopedBundle(scoped, updated.OrgID)
	}
	return updated, err
}

func (s *WaterBillService) GetLiffPortalData(ctx context.Context, lineUserID, meterNumber, houseNo string) (application.LiffResidentPortalData, error) {
	return s.Repository.GetLiffPortalData(ctx, lineUserID, meterNumber, houseNo)
}

func (s *WaterBillService) LinkLiffAccount(ctx context.Context, cmd application.LiffLinkAccountCommand) (application.LiffResidentPortalData, error) {
	if _, err := cmd.IsValid(); err != nil {
		return application.LiffResidentPortalData{}, err
	}
	return s.Repository.LinkLiffAccount(ctx, cmd)
}

func parseInvoiceTimestamp(inv application.WaterInvoice) (time.Time, bool) {
	raw := strings.TrimSpace(inv.PaidAt)
	if raw == "" {
		raw = strings.TrimSpace(inv.RecordedAt)
	}
	if raw == "" {
		return time.Time{}, false
	}
	for _, layout := range []string{time.RFC3339Nano, time.RFC3339, "2006-01-02 15:04:05-07", "2006-01-02"} {
		if ts, err := time.Parse(layout, raw); err == nil {
			return ts, true
		}
	}
	if len(raw) >= 10 {
		if ts, err := time.Parse("2006-01-02", raw[:10]); err == nil {
			return ts, true
		}
	}
	return time.Time{}, false
}

func (s *WaterBillService) GetCollectionReport(ctx context.Context, claims application.Claims, filter application.CollectionReportFilter) (application.CollectionSummaryReport, error) {
	if filter.FromDate != nil && filter.ToDate != nil && filter.FromDate.After(*filter.ToDate) {
		return application.CollectionSummaryReport{}, application.ErrBadRequest
	}
	_, scoped, err := resolveTenantOrgID(claims, nil)
	if err != nil {
		return application.CollectionSummaryReport{}, err
	}
	invoices, err := s.Repository.ListInvoicesByReportFilter(ctx, scoped, filter)
	if err != nil {
		return application.CollectionSummaryReport{}, err
	}

	report := application.CollectionSummaryReport{
		GeneratedAt: time.Now().Format(time.RFC3339),
		Invoices:    invoices,
	}
	if filter.PeriodID != nil {
		report.PeriodID = *filter.PeriodID
		report.PeriodName = fmt.Sprintf("งวดที่ %d", *filter.PeriodID)
	}

	var totalUnits float64
	for _, inv := range invoices {
		report.TotalInvoices++
		totalUnits += inv.WaterUsed
		report.TotalWaterCharge += inv.Paid
		report.TotalReserveFee += inv.ReserveMeter
		report.TotalVatAmount += inv.Vat

		if strings.EqualFold(inv.Status, "paid") {
			report.PaidInvoices++
			report.TotalCollected += inv.TotalPaid
			switch strings.ToLower(strings.TrimSpace(inv.PaymentMethod)) {
			case "cash":
				report.TotalCash += inv.TotalPaid
			case "promptpay", "qr", "bank_transfer", "transfer":
				report.TotalPromptPay += inv.TotalPaid
			}
		} else {
			report.UnpaidInvoices++
		}
	}

	report.TotalUnitsUsed = int64(math.Round(totalUnits))
	report.TotalWaterCharge = math.Round(report.TotalWaterCharge*100) / 100
	report.TotalReserveFee = math.Round(report.TotalReserveFee*100) / 100
	report.TotalVatAmount = math.Round(report.TotalVatAmount*100) / 100
	report.TotalCollected = math.Round(report.TotalCollected*100) / 100
	report.TotalCash = math.Round(report.TotalCash*100) / 100
	report.TotalPromptPay = math.Round(report.TotalPromptPay*100) / 100

	return report, nil
}

// sanitizeCSVCell neutralizes spreadsheet formula injection (CSV/DDE injection)
// by prefixing cells that start with =, +, -, @, \t, or \r with a single quote.
func sanitizeCSVCell(s string) string {
	if s == "" {
		return s
	}
	switch s[0] {
	case '=', '+', '-', '@', '\t', '\r':
		return "'" + s
	}
	return s
}

func (s *WaterBillService) ExportCollectionReportCSV(ctx context.Context, claims application.Claims, filter application.CollectionReportFilter) ([]byte, error) {
	report, err := s.GetCollectionReport(ctx, claims, filter)
	if err != nil {
		return nil, err
	}

	var buf bytes.Buffer
	// UTF-8 BOM for Thai text in Excel
	buf.WriteString("\xef\xbb\xbf")

	writer := csv.NewWriter(&buf)

	// Write header
	headers := []string{
		"เลขที่บิล",
		"รหัสมิเตอร์",
		"เลขครั้งก่อน",
		"เลขครั้งนี้",
		"หน่วยที่ใช้",
		"ค่าน้ำ (บาท)",
		"ค่ารักษามิเตอร์ (บาท)",
		"ภาษีมูลค่าเพิ่ม (บาท)",
		"ยอดรวมสุทธิ (บาท)",
		"สถานะ",
		"วิธีชำระเงิน",
		"เลขที่ใบเสร็จ",
		"วันที่ชำระเงิน",
	}
	if err := writer.Write(headers); err != nil {
		return nil, err
	}

	for _, inv := range report.Invoices {
		row := []string{
			sanitizeCSVCell(inv.InvoiceNo),
			strconv.FormatInt(inv.MeterID, 10),
			strconv.FormatFloat(inv.LastMeter, 'f', 2, 64),
			strconv.FormatFloat(inv.CurrentMeter, 'f', 2, 64),
			strconv.FormatFloat(inv.WaterUsed, 'f', 2, 64),
			strconv.FormatFloat(inv.Paid, 'f', 2, 64),
			strconv.FormatFloat(inv.ReserveMeter, 'f', 2, 64),
			strconv.FormatFloat(inv.Vat, 'f', 2, 64),
			strconv.FormatFloat(inv.TotalPaid, 'f', 2, 64),
			sanitizeCSVCell(inv.Status),
			sanitizeCSVCell(inv.PaymentMethod),
			sanitizeCSVCell(inv.ReceiptNo),
			sanitizeCSVCell(inv.PaidAt),
		}
		if err := writer.Write(row); err != nil {
			return nil, err
		}
	}

	// Write summary row
	summaryRow := []string{
		"รวมทั้งสิ้น",
		fmt.Sprintf("จำนวน %d บิล", report.TotalInvoices),
		"-",
		"-",
		strconv.FormatInt(report.TotalUnitsUsed, 10),
		strconv.FormatFloat(report.TotalWaterCharge, 'f', 2, 64),
		strconv.FormatFloat(report.TotalReserveFee, 'f', 2, 64),
		strconv.FormatFloat(report.TotalVatAmount, 'f', 2, 64),
		strconv.FormatFloat(report.TotalCollected, 'f', 2, 64),
		fmt.Sprintf("ชำระแล้ว %d / ค้าง %d", report.PaidInvoices, report.UnpaidInvoices),
		fmt.Sprintf("เงินสด: %.2f | QR: %.2f", report.TotalCash, report.TotalPromptPay),
		"-",
		report.GeneratedAt,
	}
	_ = writer.Write(summaryRow)

	writer.Flush()
	if err := writer.Error(); err != nil {
		return nil, err
	}

	return buf.Bytes(), nil
}

func (s *WaterBillService) CreateIncident(ctx context.Context, claims application.Claims, cmd application.CreateIncidentCommand) (application.Incident, error) {
	cmd.IncidentType = strings.ToLower(strings.TrimSpace(cmd.IncidentType))
	cmd.Description = strings.TrimSpace(cmd.Description)
	if _, err := cmd.IsValid(); err != nil {
		return application.Incident{}, err
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.Incident{}, err
	}
	orgID := int64(1)
	if scoped != nil {
		orgID = *scoped
	}
	reporterUserID, ok := claims.ResolvedUserID()
	if !ok || reporterUserID <= 0 {
		return application.Incident{}, fmt.Errorf("%w: unable to resolve caller user id", application.ErrForbidden)
	}
	return s.Repository.InsertIncident(ctx, orgID, reporterUserID, cmd)
}

func (s *WaterBillService) ListIncidents(ctx context.Context, claims application.Claims, filter application.IncidentFilter) ([]application.Incident, error) {
	status := strings.ToLower(strings.TrimSpace(filter.Status))
	if status != "" && !application.IsValidIncidentStatus(status) {
		return nil, fmt.Errorf("%w: invalid incident status %q", application.ErrBadRequest, filter.Status)
	}
	filter.Status = status
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return nil, err
	}
	items, err := s.Repository.FindIncidents(ctx, scoped, filter)
	if err != nil {
		return nil, err
	}
	if items == nil {
		return []application.Incident{}, nil
	}
	return items, nil
}

func (s *WaterBillService) GetMyIncidents(ctx context.Context, claims application.Claims) ([]application.Incident, error) {
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return nil, err
	}
	reporterUserID, ok := claims.ResolvedUserID()
	if !ok || reporterUserID <= 0 {
		return nil, fmt.Errorf("%w: unable to resolve caller user id", application.ErrForbidden)
	}
	items, err := s.Repository.FindMyIncidents(ctx, scoped, reporterUserID)
	if err != nil {
		return nil, err
	}
	if items == nil {
		return []application.Incident{}, nil
	}
	return items, nil
}

func (s *WaterBillService) GetIncidentByID(ctx context.Context, claims application.Claims, id string) (application.Incident, error) {
	trimmed := strings.TrimSpace(id)
	if !application.IsValidUUID(trimmed) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.Incident{}, err
	}
	inc, err := s.Repository.FindIncidentByID(ctx, scoped, trimmed)
	if err != nil {
		return application.Incident{}, err
	}
	if !claims.HasAnyRole(application.RoleTabwaterStaff, application.RoleAdmin, application.RoleSuperAdmin) {
		callerID, ok := claims.ResolvedUserID()
		if !ok || inc.ReporterUserID != callerID {
			return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
		}
	}
	return inc, nil
}

func (s *WaterBillService) AssignIncident(ctx context.Context, claims application.Claims, id string, cmd application.AssignIncidentCommand) (application.Incident, error) {
	trimmed := strings.TrimSpace(id)
	if !application.IsValidUUID(trimmed) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	if _, err := cmd.IsValid(); err != nil {
		return application.Incident{}, err
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.Incident{}, err
	}
	return s.Repository.AssignIncident(ctx, scoped, trimmed, cmd.StaffID, cmd.Version)
}

func (s *WaterBillService) ResolveIncident(ctx context.Context, claims application.Claims, id string, cmd application.ResolveIncidentCommand) (application.Incident, error) {
	trimmed := strings.TrimSpace(id)
	if !application.IsValidUUID(trimmed) {
		return application.Incident{}, fmt.Errorf("%w: incident not found", application.ErrNotFound)
	}
	if _, err := cmd.IsValid(); err != nil {
		return application.Incident{}, err
	}
	scoped, err := claims.ResolveOrgScope(nil)
	if err != nil {
		return application.Incident{}, err
	}
	return s.Repository.ResolveIncident(ctx, scoped, trimmed, strings.TrimSpace(cmd.ResolutionNote), cmd.Version)
}
