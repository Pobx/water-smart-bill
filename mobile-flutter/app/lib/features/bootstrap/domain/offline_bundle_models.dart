import 'dart:convert';

/// Organization profile returned inside `GET /api/v1/tabwater/offline-bundle`.
class OrgProfileDto {
  const OrgProfileDto({
    required this.orgId,
    required this.orgCode,
    required this.orgName,
    required this.address,
    required this.phone,
    required this.vatPercent,
    this.liffUrl = '',
    this.meterPrefix = '',
  });

  factory OrgProfileDto.fromJson(Map<String, dynamic> json) {
    return OrgProfileDto(
      orgId: (json['id'] as num?)?.toInt() ?? 0,
      orgCode: (json['org_code'] as String?) ?? '',
      orgName: (json['org_name'] as String?) ?? '',
      address: (json['org_address'] as String?) ?? '',
      phone: (json['org_phone'] as String?) ?? '',
      vatPercent: (json['vat'] as num?)?.toDouble() ?? 0.0,
      liffUrl: (json['liff_url'] as String?) ?? '',
      meterPrefix: (json['meternumbercode'] as String?) ?? '',
    );
  }

  final int orgId;
  final String orgCode;
  final String orgName;
  final String address;
  final String phone;
  final double vatPercent;
  final String liffUrl;
  final String meterPrefix;
}

/// Billing period returned inside `GET /api/v1/tabwater/offline-bundle`.
class PeriodDto {
  const PeriodDto({
    required this.id,
    required this.orgId,
    required this.periodName,
    required this.startDate,
    required this.endDate,
    required this.status,
  });

  factory PeriodDto.fromJson(Map<String, dynamic> json) {
    return PeriodDto(
      id: (json['id'] as num).toInt(),
      orgId: (json['org_id'] as num?)?.toInt() ?? 0,
      periodName: (json['period_name'] as String?) ?? '',
      startDate: (json['start_date'] as String?) ?? '',
      endDate: (json['end_date'] as String?) ?? '',
      status: (json['status'] as String?) ?? '',
    );
  }

  final int id;
  final int orgId;
  final String periodName;
  final String startDate;
  final String endDate;
  final String status;
}

/// Progressive rate tier returned inside `rate_config.tiers`.
class RateTierDto {
  const RateTierDto({
    required this.tierOrder,
    required this.minUnits,
    required this.maxUnits,
    required this.ratePerUnit,
  });

  factory RateTierDto.fromJson(Map<String, dynamic> json) {
    return RateTierDto(
      tierOrder: (json['tier_order'] as num).toInt(),
      minUnits: (json['min_units'] as num).toInt(),
      maxUnits: (json['max_units'] as num?)?.toInt(),
      ratePerUnit: (json['rate_per_unit'] as num).toDouble(),
    );
  }

  final int tierOrder;
  final int minUnits;
  final int? maxUnits;
  final double ratePerUnit;
}

/// Meter rate configuration returned inside `GET /api/v1/tabwater/offline-bundle`.
class RateConfigDto {
  const RateConfigDto({
    required this.id,
    required this.meterTypeId,
    required this.meterTypeName,
    required this.reserveFee,
    required this.vatPercent,
    required this.tiers,
  });

  factory RateConfigDto.fromJson(Map<String, dynamic> json) {
    final rawTiers = (json['tiers'] as List<dynamic>?) ?? const [];
    return RateConfigDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      meterTypeId: (json['meter_type_id'] as num?)?.toInt() ?? 0,
      meterTypeName: (json['meter_type_name'] as String?) ?? '',
      reserveFee: (json['reserve_fee'] as num?)?.toDouble() ?? 0.0,
      vatPercent: (json['vat'] as num?)?.toDouble() ?? 0.0,
      tiers: rawTiers
          .map((e) => RateTierDto.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  final int id;
  final int meterTypeId;
  final String meterTypeName;
  final double reserveFee;
  final double vatPercent;
  final List<RateTierDto> tiers;

  /// Deterministic canonical hash of rate parameters + sorted tiers for
  /// mismatch detection when syncing offline readings.
  String computeVersionHash() {
    final sorted = List<RateTierDto>.from(tiers)
      ..sort((a, b) => a.tierOrder.compareTo(b.tierOrder));
    final canonical = jsonEncode({
      'id': id,
      'meter_type_id': meterTypeId,
      'reserve_fee': reserveFee,
      'vat': vatPercent,
      'tiers': sorted
          .map(
            (t) => {
              'order': t.tierOrder,
              'min': t.minUnits,
              'max': t.maxUnits,
              'rate': t.ratePerUnit,
            },
          )
          .toList(growable: false),
    });
    // FNV-1a 64-bit style deterministic hex digest (pure Dart, no extra dep).
    var hash = 0x811c9dc5;
    for (final unit in utf8.encode(canonical)) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}

/// Zone returned inside `GET /api/v1/tabwater/offline-bundle`.
class ZoneDto {
  const ZoneDto({
    required this.id,
    required this.orgId,
    required this.zoneName,
    required this.mooNo,
    required this.status,
  });

  factory ZoneDto.fromJson(Map<String, dynamic> json) {
    return ZoneDto(
      id: (json['id'] as num).toInt(),
      orgId: (json['org_id'] as num?)?.toInt() ?? 0,
      zoneName: (json['zone_name'] as String?) ?? '',
      mooNo: (json['moo_no'] as num?)?.toInt() ?? 0,
      status: (json['status'] as String?) ?? '',
    );
  }

  final int id;
  final int orgId;
  final String zoneName;
  final int mooNo;
  final String status;
}

/// Water meter returned inside `GET /api/v1/tabwater/offline-bundle`.
class MeterDto {
  const MeterDto({
    required this.meterId,
    required this.orgId,
    required this.homeownerName,
    required this.houseNo,
    required this.meternumber,
    required this.zoneId,
    required this.zoneName,
    required this.subzoneName,
    required this.routeId,
    required this.metertypeId,
    required this.status,
    required this.cutmeter,
    required this.lastMeterRecording,
    required this.homeownerAvatarUrl,
  });

  factory MeterDto.fromJson(Map<String, dynamic> json) {
    return MeterDto(
      meterId: (json['meter_id'] as num).toInt(),
      orgId: (json['org_id'] as num?)?.toInt() ?? 0,
      homeownerName: (json['homeowner_name'] as String?) ?? '',
      houseNo: (json['house_no'] as String?) ?? '',
      meternumber: (json['meternumber'] as String?) ?? '',
      zoneId: (json['undertake_zone_id'] as num?)?.toInt() ?? 0,
      zoneName: (json['zone_name'] as String?) ?? '',
      subzoneName: (json['subzone_name'] as String?) ?? '',
      routeId: (json['route_id'] as num?)?.toInt(),
      metertypeId: (json['metertype_id'] as num?)?.toInt() ?? 0,
      status: (json['status'] as String?) ?? '',
      cutmeter: (json['cutmeter'] as String?) ?? '',
      lastMeterRecording: (json['last_meter_recording'] as num?)?.toDouble() ?? 0.0,
      homeownerAvatarUrl: (json['homeowner_avatar_url'] as String?) ?? '',
    );
  }

  final int meterId;
  final int orgId;
  final String homeownerName;
  final String houseNo;
  final String meternumber;
  final int zoneId;
  final String zoneName;
  final String subzoneName;
  final int? routeId;
  final int metertypeId;
  final String status;
  final String cutmeter;
  final double lastMeterRecording;
  final String homeownerAvatarUrl;

  /// Builds a normalized lowercase search string for fast local SQL LIKE search.
  String buildNormalizedSearchText() {
    return [
      houseNo,
      homeownerName,
      meternumber,
      zoneName,
      subzoneName,
    ].join(' ').trim().toLowerCase();
  }
}

/// Root payload of `GET /api/v1/tabwater/offline-bundle`.
class OfflineBundlePayload {
  const OfflineBundlePayload({
    required this.organization,
    required this.periods,
    required this.rateConfig,
    required this.zones,
    required this.meters,
  });

  factory OfflineBundlePayload.fromJson(Map<String, dynamic> json) {
    final rawOrg = json['organization'] as Map<String, dynamic>? ?? const {};
    final rawPeriods = (json['periods'] as List<dynamic>?) ?? const [];
    final rawRateConfig =
        json['rate_config'] as Map<String, dynamic>? ?? const {};
    final rawZones = (json['zones'] as List<dynamic>?) ?? const [];
    final rawMeters = (json['meters'] as List<dynamic>?) ?? const [];

    return OfflineBundlePayload(
      organization: OrgProfileDto.fromJson(rawOrg),
      periods: rawPeriods
          .map((e) => PeriodDto.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      rateConfig: RateConfigDto.fromJson(rawRateConfig),
      zones: rawZones
          .map((e) => ZoneDto.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      meters: rawMeters
          .map((e) => MeterDto.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  final OrgProfileDto organization;
  final List<PeriodDto> periods;
  final RateConfigDto rateConfig;
  final List<ZoneDto> zones;
  final List<MeterDto> meters;
}

/// Meter reading route returned inside `GET /api/v1/tabwater/meter-routes`.
class MeterRouteDto {
  const MeterRouteDto({
    required this.id,
    required this.orgId,
    required this.name,
    required this.staffId,
  });

  factory MeterRouteDto.fromJson(Map<String, dynamic> json) {
    return MeterRouteDto(
      id: (json['id'] as num).toInt(),
      orgId: (json['org_id'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ?? '',
      staffId: (json['staff_id'] as num?)?.toInt(),
    );
  }

  final int id;
  final int orgId;
  final String name;
  final int? staffId;
}

/// Parses `{ "items": [ ... ] }` from `GET /api/v1/tabwater/meter-routes`.
List<MeterRouteDto> parseMeterRoutesResponse(Map<String, dynamic> json) {
  final rawItems = (json['items'] as List<dynamic>?) ?? const [];
  return rawItems
      .map((e) => MeterRouteDto.fromJson(e as Map<String, dynamic>))
      .toList(growable: false);
}
