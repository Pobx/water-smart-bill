import 'dart:convert';
import 'dart:io';

import 'package:billing_core/billing_core.dart';
import 'package:test/test.dart';

List<RateTier> _defaultTiers() => const [
      RateTier(tierOrder: 1, minUnits: 1, maxUnits: 10, ratePerUnit: 5.0),
      RateTier(tierOrder: 2, minUnits: 11, maxUnits: 20, ratePerUnit: 7.0),
      RateTier(tierOrder: 3, minUnits: 21, maxUnits: 50, ratePerUnit: 10.0),
      RateTier(tierOrder: 4, minUnits: 51, maxUnits: null, ratePerUnit: 12.0),
    ];

void main() {
  group('calculateProgressiveWaterBill — shared Golden Master parity', () {
    test('matches backend-go progressive_water_bill.golden.json 100%', () {
      final goldenFile = File(
        '../../../backend-go/application/testdata/progressive_water_bill.golden.json',
      );
      expect(
        goldenFile.existsSync(),
        isTrue,
        reason: 'Canonical golden file must exist at ${goldenFile.path}',
      );

      final expectedList =
          (jsonDecode(goldenFile.readAsStringSync()) as List<dynamic>)
              .cast<Map<String, dynamic>>();
      final consumptions = [0.0, 5.0, 15.0, 35.0, 75.0];
      expect(expectedList.length, consumptions.length);

      for (var i = 0; i < consumptions.length; i++) {
        final actual = calculateProgressiveWaterBill(
          unitsUsed: consumptions[i],
          tiers: _defaultTiers(),
          reserveFee: 10.0,
          vatPercent: 7.0,
        );
        final expected = expectedList[i];
        expect(actual.unitsUsed, (expected['units_used'] as num).toDouble());
        expect(actual.waterCharge, (expected['water_charge'] as num).toDouble());
        expect(actual.reserveFee, (expected['reserve_fee'] as num).toDouble());
        expect(actual.vatAmount, (expected['vat_amount'] as num).toDouble());
        expect(
          actual.totalPayable,
          (expected['total_payable'] as num).toDouble(),
        );
      }
    });

    test('handles unsorted tiers identically to sorted tiers', () {
      final reversed = _defaultTiers().reversed.toList();
      final result = calculateProgressiveWaterBill(
        unitsUsed: 35,
        tiers: reversed,
        reserveFee: 10,
        vatPercent: 7,
      );
      expect(result.waterCharge, 270.0);
      expect(result.vatAmount, 19.6);
      expect(result.totalPayable, 299.6);
    });

    test('clamps negative units and negative reserve fee safely', () {
      final result = calculateProgressiveWaterBill(
        unitsUsed: -12,
        tiers: _defaultTiers(),
        reserveFee: -5,
        vatPercent: 7,
      );
      expect(result.unitsUsed, 0.0);
      expect(result.waterCharge, 0.0);
      expect(result.reserveFee, 0.0);
      expect(result.vatAmount, 0.0);
      expect(result.totalPayable, 0.0);
    });

    test('supports custom VAT rate (0%) configured by Admin', () {
      final result = calculateProgressiveWaterBill(
        unitsUsed: 15,
        tiers: _defaultTiers(),
        reserveFee: 10,
        vatPercent: 0,
      );
      expect(result.waterCharge, 85.0);
      expect(result.vatAmount, 0.0);
      expect(result.totalPayable, 95.0);
    });

    test('treats maxUnits <= 0 as capacity 0 (matches Go backend)', () {
      final tiers = const [
        RateTier(tierOrder: 1, minUnits: 0, maxUnits: 0, ratePerUnit: 5.0),
        RateTier(tierOrder: 2, minUnits: 1, maxUnits: -3, ratePerUnit: 6.0),
        RateTier(tierOrder: 3, minUnits: 1, maxUnits: 10, ratePerUnit: 10.0),
      ];
      final result = calculateProgressiveWaterBill(
        unitsUsed: 5,
        tiers: tiers,
        reserveFee: 0,
        vatPercent: 0,
      );
      expect(result.waterCharge, 50.0);
      expect(result.totalPayable, 50.0);
    });

    test('does not lower prevMax when a subsequent tier has smaller maxUnits', () {
      final tiers = const [
        RateTier(tierOrder: 1, minUnits: 1, maxUnits: 20, ratePerUnit: 5.0),
        RateTier(tierOrder: 2, minUnits: 1, maxUnits: 10, ratePerUnit: 7.0),
        RateTier(tierOrder: 3, minUnits: 21, maxUnits: 30, ratePerUnit: 10.0),
        RateTier(tierOrder: 4, minUnits: 31, maxUnits: null, ratePerUnit: 20.0),
      ];
      // Tier 1: 20 units @ 5 = 100 (prevMax=20)
      // Tier 2: maxUnits=10 < prevMax=20 => bandWidth=0, prevMax stays 20!
      // Tier 3: maxUnits=30 - 20 = 10 units @ 10 = 100 (remaining=10)
      // Tier 4: 10 units @ 20 = 200 -> total 400 (buggy prevMax=10 gives 20@10 = 300)
      final result = calculateProgressiveWaterBill(
        unitsUsed: 40,
        tiers: tiers,
        reserveFee: 0,
        vatPercent: 0,
      );
      expect(result.waterCharge, 400.0);
    });

    test('zero-usage path matches Go unrounded reserveFee before VAT', () {
      // reserveFee = 10.004, vatPercent = 7:
      // Go: sub = 10.004, vat = round2(10.004 * 0.07) = round2(0.70028) = 0.70
      // reserveFee = 10.00, totalPayable = round2(10.004 + 0.70) = 10.70
      // Test boundary where unrounded sub + vat differs from rounded sub + vat:
      // reserveFee = 10.004, vatPercent = 150 -> vat = round2(15.006) = 15.01
      // Go: totalPayable = round2(10.004 + 15.01) = round2(25.014) = 25.01
      // With sub = 10.0049, vatPercent = 50 -> vat = round2(5.00245) = 5.00
      // With sub = 10.004, vatPercent = 25 -> sub*0.25 = 2.501 -> vat = 2.50
      // Better boundary: reserveFee = 0.0049, vatPercent = 1000 ->
      // unrounded sub*10 = 0.049 -> vat = 0.05; rounded safeReserve=0.00 -> vat = 0.00!
      final result = calculateProgressiveWaterBill(
        unitsUsed: 0,
        tiers: _defaultTiers(),
        reserveFee: 0.0049,
        vatPercent: 1000,
      );
      expect(result.reserveFee, 0.0);
      expect(result.vatAmount, 0.05);
      expect(result.totalPayable, 0.05);
    });
  });
}
