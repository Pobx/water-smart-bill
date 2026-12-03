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
  });
}
