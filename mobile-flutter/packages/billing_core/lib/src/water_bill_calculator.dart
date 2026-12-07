import 'dart:math' as math;

/// One progressive tariff band matching backend `application.RateTier`.
class RateTier {
  const RateTier({
    required this.tierOrder,
    required this.minUnits,
    this.maxUnits,
    required this.ratePerUnit,
    this.comment = '',
  });

  final int tierOrder;
  final int minUnits;
  final int? maxUnits;
  final double ratePerUnit;
  final String comment;
}

/// Breakdown returned by [calculateProgressiveWaterBill], matching backend
/// `application.WaterBillBreakdown` and frontend `WaterBillBreakdown`.
class WaterBillBreakdown {
  const WaterBillBreakdown({
    required this.unitsUsed,
    required this.waterCharge,
    required this.reserveFee,
    required this.vatAmount,
    required this.totalPayable,
  });

  final double unitsUsed;
  final double waterCharge;
  final double reserveFee;
  final double vatAmount;
  final double totalPayable;

  Map<String, dynamic> toJson() => {
        'units_used': unitsUsed,
        'water_charge': waterCharge,
        'reserve_fee': reserveFee,
        'vat_amount': vatAmount,
        'total_payable': totalPayable,
      };
}

double _round2(double value) => (value * 100).round() / 100.0;

/// Calculates progressive water charges using the exact same algorithm as
/// `backend-go/application/water_bill.go` (`CalculateProgressiveWaterBill`)
/// and `frontend-react/src/features/billing/utils/waterBillCalculator.ts`.
WaterBillBreakdown calculateProgressiveWaterBill({
  required double unitsUsed,
  required List<RateTier> tiers,
  required double reserveFee,
  required double vatPercent,
}) {
  final safeVatPercent = math.max(0.0, vatPercent);

  if (unitsUsed <= 0 || tiers.isEmpty) {
    final sub = math.max(0.0, reserveFee);
    final vat = _round2((sub * safeVatPercent) / 100.0);
    return WaterBillBreakdown(
      unitsUsed: math.max(0.0, unitsUsed),
      waterCharge: 0.0,
      reserveFee: _round2(sub),
      vatAmount: vat,
      totalPayable: _round2(sub + vat),
    );
  }

  final sorted = List<RateTier>.from(tiers)
    ..sort((a, b) => a.tierOrder.compareTo(b.tierOrder));

  var remaining = unitsUsed;
  var charge = 0.0;
  var prevMax = 0;

  for (final tier in sorted) {
    if (remaining <= 0) break;
    final double tierCapacity;
    final maxUnits = tier.maxUnits;
    if (maxUnits == null) {
      tierCapacity = remaining;
    } else if (maxUnits <= 0) {
      tierCapacity = 0.0;
    } else {
      final bandWidth = math.max(0, maxUnits - prevMax).toDouble();
      tierCapacity = math.min(remaining, bandWidth);
      if (maxUnits > prevMax) {
        prevMax = maxUnits;
      }
    }
    charge += tierCapacity * tier.ratePerUnit;
    remaining -= tierCapacity;
  }

  final roundedCharge = _round2(charge);
  final safeReserve = _round2(math.max(0.0, reserveFee));
  final subTotal = roundedCharge + safeReserve;
  final vat = _round2((subTotal * safeVatPercent) / 100.0);

  return WaterBillBreakdown(
    unitsUsed: _round2(unitsUsed),
    waterCharge: roundedCharge,
    reserveFee: safeReserve,
    vatAmount: vat,
    totalPayable: _round2(subTotal + vat),
  );
}
