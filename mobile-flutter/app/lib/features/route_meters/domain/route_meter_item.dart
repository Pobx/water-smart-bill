import 'package:app/core/db/app_database.dart';
import 'package:flutter/foundation.dart';

/// Immutable domain pairing of a [Meter] row with its optional [Reading] row
/// for the active billing period.
@immutable
class RouteMeterItem {
  const RouteMeterItem({
    required this.meter,
    this.reading,
  });

  final Meter meter;
  final Reading? reading;

  int get meterId => meter.meterId;

  bool get isRecorded => reading != null;

  String? get syncStatus => reading?.syncStatus;

  int get printedCount => reading?.printedCount ?? 0;

  double get effectiveLastMeter =>
      reading?.currentMeter ?? meter.lastMeterRecording;

  bool get isCutMeter =>
      meter.cutmeter == '1' || meter.cutmeter.toLowerCase() == 'true';

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is RouteMeterItem &&
            other.meter == meter &&
            other.reading == reading);
  }

  @override
  int get hashCode => Object.hash(meter, reading);
}
