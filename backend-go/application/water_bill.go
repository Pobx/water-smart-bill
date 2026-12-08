package application

import (
	"fmt"
	"math"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

// DomainValidatableInterface follows vinisantos.dev Hexagonal Architecture entity validation contract.
type DomainValidatableInterface interface {
	IsValid() (bool, error)
}

// ---- Master Data: SAO (อบต.), Tambons, Villages (Zones/Subzones) & Homeowners ----

type TambonInfo struct {
	TambonID     int64  `json:"tambon_id"`
	TambonName   string `json:"tambon_name"`
	DistrictID   int64  `json:"district_id"`
	DistrictName string `json:"district_name"`
	ProvinceID   int64  `json:"province_id"`
	ProvinceName string `json:"province_name"`
	Zipcode      string `json:"zipcode"`
}

type Organization struct {
	ID                int64   `json:"id"`
	Code              string  `json:"org_code"`
	Name              string  `json:"org_name"`
	Address           string  `json:"org_address"`
	TambonID          int64   `json:"org_tambon_id"`
	TambonName        string  `json:"tambon_name"`
	DistrictID        int64   `json:"org_district_id"`
	DistrictName      string  `json:"district_name"`
	ProvinceID        int64   `json:"org_province_id"`
	ProvinceName      string  `json:"province_name"`
	Zipcode           string  `json:"org_zipcode"`
	Phone             string  `json:"org_phone"`
	DeptName          string  `json:"org_dept_name"`
	HeadName          string  `json:"org_head_name"`
	FinHeadName       string  `json:"fin_head_name"`
	TwHeadName        string  `json:"tw_head_name"`
	LogoImg           string  `json:"org_logo_img"`
	MeterPrefix       string  `json:"meternumbercode"`
	CutMeterThreshold int     `json:"cutmeter_count"`
	OverdueThreshold  int     `json:"overdue_threshold"`
	VatRate           float64 `json:"vat"`
	QrPaymentMode     string  `json:"qr_payment_mode"`
	QrBillerID        string  `json:"qr_biller_id"`
	QrPromptpayID     string  `json:"qr_promptpay_id"`
	QrMerchantName    string  `json:"qr_merchant_name"`
	PaymentDueDays    int     `json:"payment_due_days"`
	Version           int64   `json:"version"`
}

type UpsertOrganizationCommand struct {
	Code             string  `json:"org_code"`
	Name             string  `json:"org_name"`
	Address          string  `json:"org_address"`
	TambonID         int64   `json:"org_tambon_id"`
	DistrictID       int64   `json:"org_district_id"`
	ProvinceID       int64   `json:"org_province_id"`
	Zipcode          string  `json:"org_zipcode"`
	Phone            string  `json:"org_phone"`
	DeptName         string  `json:"org_dept_name"`
	HeadName         string  `json:"org_head_name"`
	FinHeadName      string  `json:"fin_head_name"`
	TwHeadName       string  `json:"tw_head_name"`
	LogoImg          string  `json:"org_logo_img"`
	MeterPrefix      string  `json:"meternumbercode"`
	OverdueThreshold int     `json:"overdue_threshold"`
	VatRate          float64 `json:"vat"`
	QrPaymentMode    string  `json:"qr_payment_mode"`
	QrBillerID       string  `json:"qr_biller_id"`
	QrPromptpayID    string  `json:"qr_promptpay_id"`
	QrMerchantName   string  `json:"qr_merchant_name"`
	PaymentDueDays   int     `json:"payment_due_days"`
	Version          *int64  `json:"version,omitempty"`
}

var digitsOnlyRegex = regexp.MustCompile(`^\d+$`)

func (cmd UpsertOrganizationCommand) IsValid() (bool, error) {
	if strings.TrimSpace(cmd.Code) == "" || strings.TrimSpace(cmd.Name) == "" {
		return false, ErrBadRequest
	}
	mode := strings.ToLower(strings.TrimSpace(cmd.QrPaymentMode))
	switch mode {
	case "", "none":
		// QR payment disabled
	case "promptpay_tag30", "bot_bill_payment":
		biller := strings.TrimSpace(cmd.QrBillerID)
		if len(biller) != 15 || !digitsOnlyRegex.MatchString(biller) {
			return false, fmt.Errorf("%w: qr_biller_id must be 15 digits (13-digit tax ID + 2-digit suffix)", ErrBadRequest)
		}
	case "promptpay_tag29":
		pp := strings.TrimSpace(cmd.QrPromptpayID)
		if !digitsOnlyRegex.MatchString(pp) || !(len(pp) == 10 || len(pp) == 13 || len(pp) == 15) {
			return false, fmt.Errorf("%w: qr_promptpay_id must be 10, 13, or 15 digits", ErrBadRequest)
		}
	default:
		return false, fmt.Errorf("%w: unsupported qr_payment_mode %q", ErrBadRequest, cmd.QrPaymentMode)
	}
	if cmd.PaymentDueDays < 0 || cmd.PaymentDueDays > 90 {
		return false, fmt.Errorf("%w: payment_due_days must be between 1 and 90", ErrBadRequest)
	}
	return true, nil
}

func (cmd UpsertOrganizationCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type Subzone struct {
	ID          int64  `json:"id"`
	OrgID       int64  `json:"org_id"`
	ZoneID      int64  `json:"zone_id"`
	SubzoneName string `json:"subzone_name"`
	Status      string `json:"status"`
}

type Zone struct {
	ID         int64     `json:"id"`
	OrgID      int64     `json:"org_id"`
	TambonID   int64     `json:"tambon_id"`
	TambonName string    `json:"tambon_name"`
	MooNo      int       `json:"moo_no"`
	ZoneName   string    `json:"zone_name"`
	Location   string    `json:"location"`
	Status     string    `json:"status"`
	Subzones   []Subzone `json:"subzones"`
}

type CreateZoneCommand struct {
	TambonID    int64  `json:"tambon_id"`
	MooNo       int    `json:"moo_no"`
	ZoneName    string `json:"zone_name"`
	SubzoneName string `json:"subzone_name"`
	Location    string `json:"location"`
}

func (cmd CreateZoneCommand) IsValid() (bool, error) {
	if strings.TrimSpace(cmd.ZoneName) == "" {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd CreateZoneCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type HomeownerUser struct {
	ID           int64  `json:"id"`
	OrgID        int64  `json:"org_id"`
	Username     string `json:"username"`
	Prefix       string `json:"prefix"`
	FirstName    string `json:"firstname"`
	LastName     string `json:"lastname"`
	HouseNo      string `json:"house_no"`
	Address      string `json:"address"`
	ZoneID       int64  `json:"zone_id"`
	ZoneName     string `json:"zone_name"`
	SubzoneID    int64  `json:"subzone_id"`
	SubzoneName  string `json:"subzone_name"`
	TambonCode   int64  `json:"tambon_code"`
	TambonName   string `json:"tambon_name"`
	DistrictCode int64  `json:"district_code"`
	ProvinceCode int64  `json:"province_code"`
	Phone        string `json:"phone"`
	LineUserID   string `json:"line_user_id"`
	ImageURL     string `json:"image"`
	AvatarURL    string `json:"avatar_url"`
	Status       string `json:"status"`
	Version      int64  `json:"version"`
}

type CreateHomeownerCommand struct {
	Username   string `json:"username"`
	Prefix     string `json:"prefix"`
	FirstName  string `json:"firstname"`
	LastName   string `json:"lastname"`
	HouseNo    string `json:"house_no"`
	Address    string `json:"address"`
	ZoneID     int64  `json:"zone_id"`
	SubzoneID  int64  `json:"subzone_id"`
	TambonCode int64  `json:"tambon_code"`
	Phone      string `json:"phone"`
	LineUserID string `json:"line_user_id"`
	ImageURL   string `json:"image"`
}

func (cmd CreateHomeownerCommand) IsValid() (bool, error) {
	if strings.TrimSpace(cmd.FirstName) == "" || strings.TrimSpace(cmd.HouseNo) == "" {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd CreateHomeownerCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

// ---- Water Tariff, Rate Tiers & Billing Periods -----------------------------

type RateTier struct {
	TierOrder   int     `json:"tier_order"`
	MinUnits    int     `json:"min_units"`
	MaxUnits    *int    `json:"max_units,omitempty"`
	RatePerUnit float64 `json:"rate_per_unit"`
	Comment     string  `json:"comment,omitempty"`
}

type MeterRateConfig struct {
	ID            int64      `json:"id"`
	OrgID         int64      `json:"org_id"`
	MeterTypeID   int64      `json:"meter_type_id"`
	MeterTypeName string     `json:"meter_type_name"`
	PricingType   string     `json:"pricing_type"`
	ReserveFee    float64    `json:"reserve_fee"`
	VatPercent    float64    `json:"vat"`
	Tiers         []RateTier `json:"tiers"`
	Version       int64      `json:"version"`
}

type SaveRateConfigCommand struct {
	MeterTypeName string     `json:"meter_type_name"`
	ReserveFee    float64    `json:"reserve_fee"`
	VatPercent    float64    `json:"vat"`
	Tiers         []RateTier `json:"tiers"`
	Version       *int64     `json:"version,omitempty"`
}

func isFiniteFloat(v float64) bool {
	return !math.IsNaN(v) && !math.IsInf(v, 0)
}

func (cmd SaveRateConfigCommand) IsValid() (bool, error) {
	if !isFiniteFloat(cmd.ReserveFee) || cmd.ReserveFee < 0 {
		return false, fmt.Errorf("%w: reserve_fee must be >= 0", ErrBadRequest)
	}
	if !isFiniteFloat(cmd.VatPercent) || cmd.VatPercent < 0 || cmd.VatPercent > 100 {
		return false, fmt.Errorf("%w: vat must be between 0 and 100", ErrBadRequest)
	}
	if _, err := ValidateRateTiers(cmd.Tiers); err != nil {
		return false, err
	}
	return true, nil
}

func (cmd SaveRateConfigCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type UpdateRateConfigCommand struct {
	PeriodID      *int64     `json:"period_id,omitempty"`
	MeterTypeName string     `json:"meter_type_name,omitempty"`
	ReserveFee    float64    `json:"reserve_fee"`
	VatPercent    float64    `json:"vat"`
	Tiers         []RateTier `json:"tiers"`
	Version       *int64     `json:"version,omitempty"`
}

// ValidateRateTiers validates and sorts progressive water rate tiers,
// rejecting negative values, invalid ranges, gaps, or overlaps.
func ValidateRateTiers(tiers []RateTier) ([]RateTier, error) {
	if len(tiers) == 0 {
		return nil, fmt.Errorf("%w: at least one tier is required", ErrBadRequest)
	}
	sorted := make([]RateTier, len(tiers))
	copy(sorted, tiers)

	for _, t := range sorted {
		if t.MinUnits < 0 {
			return nil, fmt.Errorf("%w: tier min_units must be >= 0", ErrBadRequest)
		}
		if t.RatePerUnit < 0 {
			return nil, fmt.Errorf("%w: tier rate_per_unit must be >= 0", ErrBadRequest)
		}
		if t.MaxUnits != nil && *t.MaxUnits < t.MinUnits {
			return nil, fmt.Errorf("%w: tier max_units must be >= min_units", ErrBadRequest)
		}
	}

	sort.SliceStable(sorted, func(i, j int) bool {
		if sorted[i].MinUnits != sorted[j].MinUnits {
			return sorted[i].MinUnits < sorted[j].MinUnits
		}
		if sorted[i].MaxUnits == nil {
			return false
		}
		if sorted[j].MaxUnits == nil {
			return true
		}
		return *sorted[i].MaxUnits < *sorted[j].MaxUnits
	})

	for i := 0; i < len(sorted)-1; i++ {
		prev := sorted[i]
		next := sorted[i+1]
		if prev.MaxUnits == nil {
			return nil, fmt.Errorf("%w: tier overlap detected", ErrBadRequest)
		}
		if *prev.MaxUnits+1 < next.MinUnits {
			return nil, fmt.Errorf("%w: tier gap detected", ErrBadRequest)
		}
		if *prev.MaxUnits+1 > next.MinUnits {
			return nil, fmt.Errorf("%w: tier overlap detected", ErrBadRequest)
		}
	}

	for i := range sorted {
		sorted[i].TierOrder = i + 1
	}

	return sorted, nil
}

func (cmd UpdateRateConfigCommand) IsValid() (bool, error) {
	if !isFiniteFloat(cmd.VatPercent) || cmd.VatPercent < 0 || cmd.VatPercent > 100 {
		return false, fmt.Errorf("%w: vat must be between 0 and 100", ErrBadRequest)
	}
	if !isFiniteFloat(cmd.ReserveFee) || cmd.ReserveFee < 0 {
		return false, fmt.Errorf("%w: reserve_fee must be >= 0", ErrBadRequest)
	}
	if _, err := ValidateRateTiers(cmd.Tiers); err != nil {
		return false, err
	}
	return true, nil
}

func (cmd UpdateRateConfigCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type WaterBillBreakdown struct {
	UnitsUsed    float64 `json:"units_used"`
	WaterCharge  float64 `json:"water_charge"`
	ReserveFee   float64 `json:"reserve_fee"`
	VatAmount    float64 `json:"vat_amount"`
	TotalPayable float64 `json:"total_payable"`
}

func round2(v float64) float64 {
	return math.Round(v*100) / 100
}

// CalculateProgressiveWaterBill calculates progressive tiered water charge + reserve meter fee + VAT.
func CalculateProgressiveWaterBill(unitsUsed float64, tiers []RateTier, reserveFee float64, vatRatePercent float64) WaterBillBreakdown {
	if unitsUsed <= 0 || len(tiers) == 0 {
		sub := math.Max(0, reserveFee)
		vat := round2(sub * math.Max(0, vatRatePercent) / 100.0)
		return WaterBillBreakdown{
			UnitsUsed:    math.Max(0, unitsUsed),
			WaterCharge:  0,
			ReserveFee:   round2(sub),
			VatAmount:    vat,
			TotalPayable: round2(sub + vat),
		}
	}

	sorted := make([]RateTier, len(tiers))
	copy(sorted, tiers)
	sort.Slice(sorted, func(i, j int) bool {
		return sorted[i].TierOrder < sorted[j].TierOrder
	})

	remaining := unitsUsed
	var charge float64
	prevMax := 0.0

	for _, tier := range sorted {
		if remaining <= 0 {
			break
		}
		var tierCapacity float64
		if tier.MaxUnits == nil {
			tierCapacity = remaining
		} else if *tier.MaxUnits <= 0 {
			tierCapacity = 0
		} else {
			bandWidth := float64(*tier.MaxUnits) - prevMax
			if bandWidth < 0 {
				bandWidth = 0
			}
			tierCapacity = math.Min(remaining, bandWidth)
			if float64(*tier.MaxUnits) > prevMax {
				prevMax = float64(*tier.MaxUnits)
			}
		}
		charge += tierCapacity * tier.RatePerUnit
		remaining -= tierCapacity
	}

	charge = round2(charge)
	reserve := round2(math.Max(0, reserveFee))
	subTotal := charge + reserve
	vat := round2(subTotal * math.Max(0, vatRatePercent) / 100.0)

	return WaterBillBreakdown{
		UnitsUsed:    round2(unitsUsed),
		WaterCharge:  charge,
		ReserveFee:   reserve,
		VatAmount:    vat,
		TotalPayable: round2(subTotal + vat),
	}
}

// ---- Water Meters, Readings, OCR, Offline Sync & Invoices -------------------

type WaterMeter struct {
	MeterID            int64   `json:"meter_id"`
	OrgID              int64   `json:"org_id"`
	UserID             int64   `json:"user_id"`
	HomeownerName      string  `json:"homeowner_name"`
	HomeownerAvatarURL string  `json:"homeowner_avatar_url"`
	HouseNo            string  `json:"house_no"`
	MeterNumber        string  `json:"meternumber"`
	FactoryNo          string  `json:"factory_no"`
	SubmeterName       string  `json:"submeter_name"`
	MeterAddress       string  `json:"meter_address"`
	UndertakeZoneID    int64   `json:"undertake_zone_id"`
	ZoneName           string  `json:"zone_name"`
	UndertakeSubzoneID int64   `json:"undertake_subzone_id"`
	SubzoneName        string  `json:"subzone_name"`
	MeterTypeID        int64   `json:"metertype_id"`
	MeterTypeName      string  `json:"meter_type_name"`
	Status             string  `json:"status"`
	OweCount           int     `json:"owe_count"`
	CutMeter           string  `json:"cutmeter"`
	DebtNoticeID       *string `json:"debt_notice_id,omitempty"`
	LastMeterRecording float64       `json:"last_meter_recording"`
	RouteID            *int64        `json:"route_id,omitempty"`
	Arrears            []MeterArrear `json:"arrears,omitempty"`
	Version            int64         `json:"version"`
}

type MeterArrear struct {
	InvoiceID  int64   `json:"invoice_id"`
	InvoiceNo  string  `json:"inv_no"`
	PeriodName string  `json:"period_name"`
	TotalPaid  float64 `json:"totalpaid"`
}

type MeterReadingFilter struct {
	PeriodID *int64
	Status   string
	RouteID  *int64
}

type MeterReadingItem struct {
	ID            int64    `json:"id,omitempty"`
	InvoiceNo     string   `json:"inv_no,omitempty"`
	OrgID         int64    `json:"org_id"`
	MeterID       int64    `json:"meter_id"`
	MeterNumber   string   `json:"meternumber"`
	HomeownerName string   `json:"homeowner_name"`
	HouseNo       string   `json:"house_no"`
	ZoneName      string   `json:"zone_name"`
	RouteID       *int64   `json:"route_id,omitempty"`
	PeriodID      int64    `json:"period_id,omitempty"`
	PeriodName    string   `json:"period_name,omitempty"`
	LastMeter     float64  `json:"lastmeter"`
	CurrentMeter  *float64 `json:"currentmeter,omitempty"`
	WaterUsed     float64  `json:"water_used,omitempty"`
	TotalPaid     float64  `json:"totalpaid,omitempty"`
	ReadingStatus string   `json:"reading_status"`
	InvoiceStatus string   `json:"invoice_status,omitempty"`
	RecordedAt    string   `json:"recorded_at,omitempty"`
	Version       int64    `json:"version,omitempty"`
}

type CreateWaterMeterCommand struct {
	UserID         int64   `json:"user_id"`
	MeterNumber    string  `json:"meternumber"`
	FactoryNo      string  `json:"factory_no"`
	SubmeterName   string  `json:"submeter_name"`
	MeterAddress   string  `json:"meter_address"`
	ZoneID         int64   `json:"undertake_zone_id"`
	SubzoneID      int64   `json:"undertake_subzone_id"`
	MeterTypeID    int64   `json:"metertype_id"`
	InitialReading float64 `json:"initial_reading"`
}

func (cmd CreateWaterMeterCommand) IsValid() (bool, error) {
	if cmd.UserID <= 0 || strings.TrimSpace(cmd.MeterNumber) == "" || cmd.InitialReading < 0 {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd CreateWaterMeterCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type InvoicePeriod struct {
	ID         int64  `json:"id"`
	OrgID      int64  `json:"org_id"`
	PeriodName string `json:"period_name"`
	StartDate  string `json:"start_date"`
	EndDate    string `json:"end_date"`
	Status     string `json:"status"`
}

type CreateInvoicePeriodCommand struct {
	PeriodName string `json:"period_name"`
	StartDate  string `json:"start_date"`
	EndDate    string `json:"end_date"`
}

func (cmd CreateInvoicePeriodCommand) IsValid() (bool, error) {
	if strings.TrimSpace(cmd.PeriodName) == "" {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd CreateInvoicePeriodCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type WaterInvoice struct {
	ID              int64   `json:"id"`
	InvoiceNo       string  `json:"inv_no"`
	ClientReadingID string  `json:"client_reading_id,omitempty"`
	OrgID           int64   `json:"org_id"`
	OrgName         string  `json:"org_name"`
	MeterID         int64   `json:"meter_id"`
	MeterNumber     string  `json:"meternumber"`
	HomeownerName   string  `json:"homeowner_name"`
	HouseNo         string  `json:"house_no"`
	ZoneName        string  `json:"zone_name"`
	PeriodID        int64   `json:"period_id"`
	PeriodName      string  `json:"period_name"`
	LastMeter       float64 `json:"lastmeter"`
	CurrentMeter    float64 `json:"currentmeter"`
	WaterUsed       float64 `json:"water_used"`
	Paid            float64 `json:"paid"`
	ReserveMeter    float64 `json:"reserve_meter"`
	Vat             float64 `json:"vat"`
	TotalPaid       float64 `json:"totalpaid"`
	ReadingPhotoURL string  `json:"reading_photo_url"`
	OCRText         string  `json:"ocr_text"`
	OCRConfidence   float64 `json:"ocr_confidence"`
	Status          string  `json:"status"`
	PaymentMethod   string  `json:"payment_method,omitempty"`
	ReceiptNo       string  `json:"receipt_no,omitempty"`
	PaidAt          string  `json:"paid_at,omitempty"`
	CashierID       int64   `json:"cashier_id,omitempty"`
	RecordedAt      string  `json:"recorded_at"`
	Version         int64   `json:"version"`
}

type UpdateMeterReadingCommand struct {
	CurrentMeter  float64 `json:"current_meter"`
	OCRText       string  `json:"ocr_text,omitempty"`
	OCRConfidence float64 `json:"ocr_confidence,omitempty"`
	Version       *int64  `json:"version,omitempty"`
}

func (cmd UpdateMeterReadingCommand) IsValid() (bool, error) {
	if !isFiniteFloat(cmd.CurrentMeter) || cmd.CurrentMeter < 0 {
		return false, fmt.Errorf("%w: current_meter must be >= 0", ErrBadRequest)
	}
	return true, nil
}

func (cmd UpdateMeterReadingCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type RecordMeterReadingCommand struct {
	ClientReadingID string  `json:"client_reading_id"`
	InvoiceNo       string  `json:"inv_no"`
	MeterID         int64   `json:"meter_id"`
	PeriodID        int64   `json:"period_id"`
	CurrentMeter    float64 `json:"current_meter"`
	ReserveFee      float64 `json:"reserve_fee"`
	VatPercent      float64 `json:"vat_percent"`
	ReadingPhotoURL string  `json:"reading_photo_url"`
	OCRText         string  `json:"ocr_text"`
	OCRConfidence   float64 `json:"ocr_confidence"`
	RecordedAt      string  `json:"recorded_at"`
}

func (cmd RecordMeterReadingCommand) IsValid() (bool, error) {
	if cmd.MeterID <= 0 || cmd.PeriodID <= 0 || !isFiniteFloat(cmd.CurrentMeter) || cmd.CurrentMeter < 0 {
		return false, ErrBadRequest
	}
	if strings.TrimSpace(cmd.InvoiceNo) == "" {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd RecordMeterReadingCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type OfflineSyncBatchCommand struct {
	Readings []RecordMeterReadingCommand `json:"readings"`
}

type OfflineSyncFailedItem struct {
	ClientReadingID string `json:"client_reading_id"`
	MeterID         int64  `json:"meter_id"`
	Code            string `json:"code"`
	Message         string `json:"message"`
}

type OfflineSyncBatchResult struct {
	TotalReceived int                     `json:"total_received"`
	SyncedCount   int                     `json:"synced_count"`
	Invoices      []WaterInvoice          `json:"invoices"`
	FailedItems   []OfflineSyncFailedItem `json:"failed_items,omitempty"`
}

type OfflineBundle struct {
	Organization Organization    `json:"organization"`
	Periods      []InvoicePeriod `json:"periods"`
	RateConfig   MeterRateConfig `json:"rate_config"`
	Zones        []Zone          `json:"zones"`
	Meters       []WaterMeter    `json:"meters"`
}

type PayWaterInvoiceCommand struct {
	InvoiceID     int64  `json:"invoice_id"`
	CashierID     int64  `json:"cashier_id"`
	PaymentMethod string `json:"payment_method"`
}

func (cmd PayWaterInvoiceCommand) IsValid() (bool, error) {
	if cmd.InvoiceID <= 0 {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd PayWaterInvoiceCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

// ---- Bulk Payment & Outstanding Balance Models ------------------------------

var uuidPattern = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)

func IsValidUUID(raw string) bool {
	return uuidPattern.MatchString(strings.TrimSpace(raw))
}

type OutstandingBalance struct {
	Invoices []WaterInvoice `json:"invoices"`
	Total    float64        `json:"total"`
}

type BulkPaymentCommand struct {
	OrgID         *int64  `json:"org_id,omitempty"`
	UserID        int64   `json:"user_id"`
	InvoiceIDs    []int64 `json:"invoice_ids"`
	Amount        float64 `json:"amount"`
	BatchID       string  `json:"batch_id"`
	CashierID     int64   `json:"cashier_id"`
	PaymentMethod string  `json:"payment_method"`
}

func (cmd BulkPaymentCommand) IsValid() (bool, error) {
	if cmd.UserID <= 0 {
		return false, fmt.Errorf("%w: user_id must be positive", ErrBadRequest)
	}
	if len(cmd.InvoiceIDs) == 0 {
		return false, fmt.Errorf("%w: invoice_ids must not be empty", ErrBadRequest)
	}
	seen := make(map[int64]struct{}, len(cmd.InvoiceIDs))
	for _, id := range cmd.InvoiceIDs {
		if id <= 0 {
			return false, fmt.Errorf("%w: invoice_ids must contain positive integers", ErrBadRequest)
		}
		if _, dup := seen[id]; dup {
			return false, fmt.Errorf("%w: duplicate invoice_id %d in request", ErrBadRequest, id)
		}
		seen[id] = struct{}{}
	}
	if !isFiniteFloat(cmd.Amount) || cmd.Amount <= 0 {
		return false, fmt.Errorf("%w: amount must be > 0", ErrBadRequest)
	}
	batchID := strings.TrimSpace(cmd.BatchID)
	if !uuidPattern.MatchString(batchID) {
		return false, fmt.Errorf("%w: batch_id must be a valid UUID", ErrBadRequest)
	}
	return true, nil
}

func (cmd BulkPaymentCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type PaymentBatchResult struct {
	BatchID       string         `json:"batch_id"`
	OrgID         int64          `json:"org_id"`
	UserID        int64          `json:"user_id"`
	TotalAmount   float64        `json:"total_amount"`
	PaymentMethod string         `json:"payment_method"`
	ReceiptNo     string         `json:"receipt_no"`
	PaidAt        string         `json:"paid_at"`
	ReceivedBy    int64          `json:"received_by"`
	Invoices      []WaterInvoice `json:"invoices"`
}

// ---- Debt Notice & Meter Disconnection / Restoration Models -----------------

const (
	DebtNoticeStatusPending  = "pending"
	DebtNoticeStatusSent     = "sent"
	DebtNoticeStatusCut      = "cut"
	DebtNoticeStatusRestored = "restored"
)

type DebtNotice struct {
	ID                 string   `json:"id"`
	OrgID              int64    `json:"org_id"`
	UserID             int64    `json:"user_id"`
	HomeownerName      string   `json:"homeowner_name,omitempty"`
	HouseNo            string   `json:"house_no,omitempty"`
	MeterNumber        string   `json:"meternumber,omitempty"`
	InvoiceIDs         []int64  `json:"invoice_ids"`
	TotalOverdueAmount float64  `json:"total_overdue_amount"`
	Status             string   `json:"status"`
	NoticeSentAt       string   `json:"notice_sent_at,omitempty"`
	CutAt              string   `json:"cut_at,omitempty"`
	CutBy              *int64   `json:"cut_by,omitempty"`
	CutMeterReading    *float64 `json:"cut_meter_reading,omitempty"`
	RestoredAt         string   `json:"restored_at,omitempty"`
	RestoredBy         *int64   `json:"restored_by,omitempty"`
	CreatedAt          string   `json:"created_at"`
	Version            int64    `json:"version"`
}

type DebtNoticeFilter struct {
	Status string
	UserID *int64
}

type CreateDebtNoticeCommand struct {
	OrgID          *int64  `json:"org_id,omitempty"`
	UserID         int64   `json:"user_id"`
	InvoiceIDs     []int64 `json:"invoice_ids"`
	IdempotencyKey string  `json:"idempotency_key,omitempty"`
}

func (cmd CreateDebtNoticeCommand) IsValid() (bool, error) {
	if cmd.UserID <= 0 {
		return false, fmt.Errorf("%w: user_id must be positive", ErrBadRequest)
	}
	if len(cmd.InvoiceIDs) == 0 {
		return false, fmt.Errorf("%w: invoice_ids must not be empty", ErrBadRequest)
	}
	seen := make(map[int64]struct{}, len(cmd.InvoiceIDs))
	for _, id := range cmd.InvoiceIDs {
		if id <= 0 {
			return false, fmt.Errorf("%w: invoice_ids must contain positive integers", ErrBadRequest)
		}
		if _, dup := seen[id]; dup {
			return false, fmt.Errorf("%w: duplicate invoice_id %d", ErrBadRequest, id)
		}
		seen[id] = struct{}{}
	}
	return true, nil
}

func (cmd CreateDebtNoticeCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type CutMeterCommand struct {
	MeterReading float64 `json:"meter_reading"`
	CutBy        int64   `json:"cut_by,omitempty"`
	Version      *int64  `json:"version,omitempty"`
}

func (cmd CutMeterCommand) IsValid() (bool, error) {
	if !isFiniteFloat(cmd.MeterReading) || cmd.MeterReading < 0 {
		return false, fmt.Errorf("%w: meter_reading must be >= 0", ErrBadRequest)
	}
	return true, nil
}

func (cmd CutMeterCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

// ---- Optional AI / OCR Meter Reading Support --------------------------------

type MeterOCRResult struct {
	Digits     string  `json:"digits"`
	Reading    float64 `json:"reading"`
	Confidence float64 `json:"confidence"`
	Warning    string  `json:"warning,omitempty"`
}

var digitPattern = regexp.MustCompile(`\d+(?:\.\d+)?`)

// ParseMeterOCRReading extracts numeric meter reading from OCR raw text or image hint and validates against previous reading.
func ParseMeterOCRReading(rawHint string, lastMeter float64) (MeterOCRResult, error) {
	matches := digitPattern.FindAllString(rawHint, -1)
	if len(matches) == 0 {
		return MeterOCRResult{
			Digits:     "",
			Reading:    0,
			Confidence: 0,
			Warning:    "ไม่พบตัวเลขหน้าปัดมิเตอร์จากภาพ กรุณากรอกเลขมิเตอร์ด้วยตนเอง",
		}, nil
	}

	best := matches[0]
	for _, m := range matches {
		if len(m) > len(best) {
			best = m
		}
	}
	val, err := strconv.ParseFloat(best, 64)
	if err != nil {
		return MeterOCRResult{}, ErrBadRequest
	}
	var warning string
	if val < lastMeter {
		warning = "เลขมิเตอร์ที่อ่านได้น้อยกว่าเลขครั้งก่อน กรุณาตรวจสอบหน้าปัดมิเตอร์อีกครั้ง"
	}
	return MeterOCRResult{
		Digits:     best,
		Reading:    val,
		Confidence: 96.8,
		Warning:    warning,
	}, nil
}

// ---- LINE LIFF Resident Portal Models ---------------------------------------

type LiffResidentPortalData struct {
	Homeowner   HomeownerUser  `json:"homeowner"`
	Meters      []WaterMeter   `json:"meters"`
	Invoices    []WaterInvoice `json:"invoices"`
	UnpaidTotal float64        `json:"unpaid_total"`
}

type LiffLinkAccountCommand struct {
	LineUserID  string `json:"line_user_id"`
	MeterNumber string `json:"meternumber"`
	HouseNo     string `json:"house_no"`
}

func (cmd LiffLinkAccountCommand) IsValid() (bool, error) {
	if strings.TrimSpace(cmd.LineUserID) == "" || strings.TrimSpace(cmd.MeterNumber) == "" {
		return false, ErrBadRequest
	}
	return true, nil
}

func (cmd LiffLinkAccountCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

// ---- Finance & Cashier Collection Report Models ----------------------------

type CollectionReportFilter struct {
	PeriodID *int64     `json:"period_id,omitempty"`
	FromDate *time.Time `json:"from_date,omitempty"`
	ToDate   *time.Time `json:"to_date,omitempty"`
	Status   string     `json:"status,omitempty"`
}

type CollectionSummaryReport struct {
	PeriodID         int64          `json:"period_id"`
	PeriodName       string         `json:"period_name"`
	TotalInvoices    int            `json:"total_invoices"`
	PaidInvoices     int            `json:"paid_invoices"`
	UnpaidInvoices   int            `json:"unpaid_invoices"`
	TotalUnitsUsed   int64          `json:"total_units_used"`
	TotalWaterCharge float64        `json:"total_water_charge"`
	TotalReserveFee  float64        `json:"total_reserve_fee"`
	TotalVatAmount   float64        `json:"total_vat_amount"`
	TotalCollected   float64        `json:"total_collected"`
	TotalCash        float64        `json:"total_cash"`
	TotalPromptPay   float64        `json:"total_promptpay"`
	GeneratedAt      string         `json:"generated_at"`
	Invoices         []WaterInvoice `json:"invoices"`
}

// ---- Incident Reporting Models (GPS, Photo, Assign/Resolve Workflow) --------

const (
	IncidentTypeNoWater     = "no_water"
	IncidentTypeCloudyWater = "cloudy_water"
	IncidentTypeBrokenPipe  = "broken_pipe"
	IncidentTypeOther       = "other"

	IncidentStatusOpen       = "open"
	IncidentStatusInProgress = "in_progress"
	IncidentStatusResolved   = "resolved"
	IncidentStatusClosed     = "closed"
)

func IsValidIncidentType(raw string) bool {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case IncidentTypeNoWater, IncidentTypeCloudyWater, IncidentTypeBrokenPipe, IncidentTypeOther:
		return true
	default:
		return false
	}
}

func IsValidIncidentStatus(raw string) bool {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case IncidentStatusOpen, IncidentStatusInProgress, IncidentStatusResolved, IncidentStatusClosed:
		return true
	default:
		return false
	}
}

type Incident struct {
	ID             string   `json:"id"`
	OrgID          int64    `json:"org_id"`
	ReporterUserID int64    `json:"reporter_user_id"`
	ReporterName   string   `json:"reporter_name,omitempty"`
	IncidentType   string   `json:"incident_type"`
	Description    string   `json:"description,omitempty"`
	Lat            *float64 `json:"lat,omitempty"`
	Lng            *float64 `json:"lng,omitempty"`
	PhotoURL       string   `json:"photo_url,omitempty"`
	Status         string   `json:"status"`
	AssignedTo     *int64   `json:"assigned_to,omitempty"`
	AssignedAt     string   `json:"assigned_at,omitempty"`
	ResolvedAt     string   `json:"resolved_at,omitempty"`
	ResolutionNote string   `json:"resolution_note,omitempty"`
	CreatedAt      string   `json:"created_at"`
	Version        int64    `json:"version"`
}

type IncidentFilter struct {
	Status     string
	AssignedTo *int64
}

type CreateIncidentCommand struct {
	IncidentType   string   `json:"incident_type"`
	Description    string   `json:"description"`
	Lat            *float64 `json:"lat,omitempty"`
	Lng            *float64 `json:"lng,omitempty"`
	PhotoURL       string   `json:"photo_url,omitempty"`
	IdempotencyKey string   `json:"idempotency_key,omitempty"`
}

func (cmd CreateIncidentCommand) IsValid() (bool, error) {
	if !IsValidIncidentType(cmd.IncidentType) {
		return false, fmt.Errorf("%w: invalid incident_type (allowed: no_water, cloudy_water, broken_pipe, other)", ErrBadRequest)
	}
	if (cmd.Lat != nil && cmd.Lng == nil) || (cmd.Lat == nil && cmd.Lng != nil) {
		return false, fmt.Errorf("%w: both lat and lng must be provided together", ErrBadRequest)
	}
	if cmd.Lat != nil {
		if math.IsNaN(*cmd.Lat) || math.IsInf(*cmd.Lat, 0) || *cmd.Lat < -90 || *cmd.Lat > 90 {
			return false, fmt.Errorf("%w: invalid coordinates", ErrBadRequest)
		}
	}
	if cmd.Lng != nil {
		if math.IsNaN(*cmd.Lng) || math.IsInf(*cmd.Lng, 0) || *cmd.Lng < -180 || *cmd.Lng > 180 {
			return false, fmt.Errorf("%w: invalid coordinates", ErrBadRequest)
		}
	}
	return true, nil
}

func (cmd CreateIncidentCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type AssignIncidentCommand struct {
	StaffID int64  `json:"staff_id"`
	Version *int64 `json:"version,omitempty"`
}

func (cmd AssignIncidentCommand) IsValid() (bool, error) {
	if cmd.StaffID <= 0 {
		return false, fmt.Errorf("%w: staff_id must be positive", ErrBadRequest)
	}
	return true, nil
}

func (cmd AssignIncidentCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}

type ResolveIncidentCommand struct {
	ResolutionNote string `json:"resolution_note"`
	Version        *int64 `json:"version,omitempty"`
}

func (cmd ResolveIncidentCommand) IsValid() (bool, error) {
	if strings.TrimSpace(cmd.ResolutionNote) == "" {
		return false, fmt.Errorf("%w: resolution_note is required", ErrBadRequest)
	}
	return true, nil
}

func (cmd ResolveIncidentCommand) Validate() error {
	_, err := cmd.IsValid()
	return err
}
