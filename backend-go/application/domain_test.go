package application_test

import (
	"strings"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/application"
)

func intPtr(v int) *int { return &v }

func TestCalculateProgressiveWaterBill(t *testing.T) {
	tiers := []application.RateTier{
		{TierOrder: 1, MinUnits: 1, MaxUnits: intPtr(10), RatePerUnit: 5.0},
		{TierOrder: 2, MinUnits: 11, MaxUnits: intPtr(20), RatePerUnit: 7.0},
		{TierOrder: 3, MinUnits: 21, MaxUnits: intPtr(50), RatePerUnit: 10.0},
		{TierOrder: 4, MinUnits: 51, MaxUnits: nil, RatePerUnit: 12.0},
	}

	bill := application.CalculateProgressiveWaterBill(15, tiers, 10, 7)
	if bill.WaterCharge != 85.0 {
		t.Fatalf("expected water charge 85.00, got %.2f", bill.WaterCharge)
	}
	if bill.TotalPayable != 101.65 {
		t.Fatalf("expected total payable 101.65, got %.2f", bill.TotalPayable)
	}
}

func TestResolveAvatarURLAndDefaultSVG(t *testing.T) {
	fallback := application.ResolveAvatarURL("", "สมหมาย", "ใจดี")
	if !strings.HasPrefix(fallback, "/api/v1/avatars/default?name=") {
		t.Fatalf("expected default avatar fallback URL, got %s", fallback)
	}
	svg := application.GenerateDefaultAvatarSVG("สมหมาย ใจดี")
	if !strings.Contains(svg, "<svg") {
		t.Fatalf("expected valid SVG output, got %s", svg)
	}
}

func TestDomainEntityIsValid(t *testing.T) {
	validHomeowner := application.CreateHomeownerCommand{FirstName: "สมหมาย", HouseNo: "101/1"}
	if ok, err := validHomeowner.IsValid(); !ok || err != nil {
		t.Fatalf("expected valid homeowner command, got ok=%v err=%v", ok, err)
	}
	invalidHomeowner := application.CreateHomeownerCommand{FirstName: "", HouseNo: ""}
	if ok, err := invalidHomeowner.IsValid(); ok || err == nil {
		t.Fatalf("expected invalid homeowner command to fail IsValid()")
	}
}

func TestSaveRateConfigCommandValidation(t *testing.T) {
	// VatPercent > 100 must fail
	cmdHighVat := application.SaveRateConfigCommand{
		ReserveFee: 10,
		VatPercent: 101,
		Tiers:      []application.RateTier{{TierOrder: 1, MinUnits: 1, MaxUnits: nil, RatePerUnit: 5}},
	}
	if ok, err := cmdHighVat.IsValid(); ok || err == nil {
		t.Fatalf("expected VatPercent > 100 to fail validation")
	}

	// Overlapping/gap tiers must fail via ValidateRateTiers
	cmdGap := application.SaveRateConfigCommand{
		ReserveFee: 10,
		VatPercent: 7,
		Tiers: []application.RateTier{
			{TierOrder: 1, MinUnits: 1, MaxUnits: intPtr(10), RatePerUnit: 5},
			{TierOrder: 2, MinUnits: 15, MaxUnits: nil, RatePerUnit: 7},
		},
	}
	if ok, err := cmdGap.IsValid(); ok || err == nil {
		t.Fatalf("expected tier gap to fail SaveRateConfigCommand.IsValid()")
	}
}

func TestCalculateProgressiveWaterBill_ZeroMaxUnitsNotUnbounded(t *testing.T) {
	tiers := []application.RateTier{
		{TierOrder: 1, MinUnits: 0, MaxUnits: intPtr(0), RatePerUnit: 100.0},
		{TierOrder: 2, MinUnits: 1, MaxUnits: intPtr(10), RatePerUnit: 5.0},
		{TierOrder: 3, MinUnits: 11, MaxUnits: nil, RatePerUnit: 7.0},
	}
	bill := application.CalculateProgressiveWaterBill(15, tiers, 10, 0)
	// Tier 1 (0..0) has 0 capacity; Tier 2 (1..10) = 10*5 = 50; Tier 3 (11+) = 5*7 = 35 -> 85.0
	if bill.WaterCharge != 85.0 {
		t.Fatalf("expected water charge 85.00 when tier 1 has MaxUnits=0, got %.2f", bill.WaterCharge)
	}
}

func TestParseMeterOCRReading_NoDigitsDoesNotFabricate(t *testing.T) {
	res, err := application.ParseMeterOCRReading("blurry photo no numbers", 120)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if res.Reading != 0 || res.Digits != "" {
		t.Fatalf("expected empty reading when no digits found, got digits=%q reading=%.2f", res.Digits, res.Reading)
	}
	if res.Confidence != 0 {
		t.Fatalf("expected 0 confidence when no digits found, got %.2f", res.Confidence)
	}
	if res.Warning == "" {
		t.Fatalf("expected warning when no digits found")
	}
}
