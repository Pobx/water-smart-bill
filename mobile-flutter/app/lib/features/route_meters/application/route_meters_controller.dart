import 'package:app/core/db/app_database.dart';
import 'package:app/core/db/database_provider.dart';
import 'package:app/features/route_meters/domain/route_meter_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum RouteMetersTab { pending, recorded }

class SelectedRouteIdNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void selectRoute(int? routeId) {
    state = routeId;
  }
}

final selectedRouteIdProvider =
    NotifierProvider<SelectedRouteIdNotifier, int?>(
  SelectedRouteIdNotifier.new,
);

class MeterSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) {
    state = query;
  }

  void clear() {
    state = '';
  }
}

final meterSearchQueryProvider =
    NotifierProvider<MeterSearchQueryNotifier, String>(
  MeterSearchQueryNotifier.new,
);

class RouteMetersTabNotifier extends Notifier<RouteMetersTab> {
  @override
  RouteMetersTab build() => RouteMetersTab.pending;

  void selectTab(RouteMetersTab tab) {
    state = tab;
  }
}

final routeMetersTabProvider =
    NotifierProvider<RouteMetersTabNotifier, RouteMetersTab>(
  RouteMetersTabNotifier.new,
);

final activePeriodProvider = StreamProvider<Period?>((ref) {
  return ref.watch(appDatabaseProvider).watchActivePeriod();
});

final routesListProvider = StreamProvider<List<MeterRoute>>((ref) {
  return ref.watch(appDatabaseProvider).watchRoutes();
});

final pendingSyncCountProvider = StreamProvider<int>((ref) {
  return ref.watch(appDatabaseProvider).watchPendingSyncCount();
});

final routeMetersStreamProvider = StreamProvider<List<Meter>>((ref) {
  final routeId = ref.watch(selectedRouteIdProvider);
  return ref.watch(appDatabaseProvider).watchMeters(routeId: routeId);
});

final filteredMetersStreamProvider = StreamProvider<List<Meter>>((ref) {
  final routeId = ref.watch(selectedRouteIdProvider);
  final query = ref.watch(meterSearchQueryProvider);
  return ref.watch(appDatabaseProvider).watchMeters(
        routeId: routeId,
        query: query,
      );
});

final readingsForActivePeriodProvider = StreamProvider<List<Reading>>((ref) {
  final period = ref.watch(activePeriodProvider).asData?.value;
  if (period == null) {
    return Stream.value(const <Reading>[]);
  }
  return ref.watch(appDatabaseProvider).watchReadingsForPeriod(period.id);
});

@immutable
class RouteMetersViewModel {
  const RouteMetersViewModel({
    required this.activePeriod,
    required this.routes,
    required this.selectedRouteId,
    required this.searchQuery,
    required this.activeTab,
    required this.pendingSyncCount,
    required this.pendingItems,
    required this.recordedItems,
    required this.totalCount,
    required this.recordedCount,
    required this.nextPendingMeter,
    required this.isLoading,
  });

  final Period? activePeriod;
  final List<MeterRoute> routes;
  final int? selectedRouteId;
  final String searchQuery;
  final RouteMetersTab activeTab;
  final int pendingSyncCount;
  final List<RouteMeterItem> pendingItems;
  final List<RouteMeterItem> recordedItems;
  final int totalCount;
  final int recordedCount;
  final RouteMeterItem? nextPendingMeter;
  final bool isLoading;

  double get progressFraction =>
      totalCount <= 0 ? 0.0 : (recordedCount / totalCount).clamp(0.0, 1.0);
}

final routeMetersViewModelProvider = Provider<RouteMetersViewModel>((ref) {
  final activePeriodAsync = ref.watch(activePeriodProvider);
  final routesAsync = ref.watch(routesListProvider);
  final pendingSyncAsync = ref.watch(pendingSyncCountProvider);
  final routeMetersAsync = ref.watch(routeMetersStreamProvider);
  final filteredMetersAsync = ref.watch(filteredMetersStreamProvider);
  final readingsAsync = ref.watch(readingsForActivePeriodProvider);

  final selectedRouteId = ref.watch(selectedRouteIdProvider);
  final searchQuery = ref.watch(meterSearchQueryProvider);
  final activeTab = ref.watch(routeMetersTabProvider);

  final activePeriod = activePeriodAsync.asData?.value;
  final routes = routesAsync.asData?.value ?? const <MeterRoute>[];
  final pendingSyncCount = pendingSyncAsync.asData?.value ?? 0;
  final routeMeters = routeMetersAsync.asData?.value ?? const <Meter>[];
  final filteredMeters =
      filteredMetersAsync.asData?.value ?? const <Meter>[];
  final readings = readingsAsync.asData?.value ?? const <Reading>[];

  final readingByMeterId = <int, Reading>{
    for (final r in readings) r.meterId: r,
  };

  final pendingItems = <RouteMeterItem>[];
  final recordedItems = <RouteMeterItem>[];
  for (final meter in filteredMeters) {
    final item = RouteMeterItem(
      meter: meter,
      reading: readingByMeterId[meter.meterId],
    );
    if (item.isRecorded) {
      recordedItems.add(item);
    } else {
      pendingItems.add(item);
    }
  }

  final totalCount = routeMeters.length;
  var recordedCount = 0;
  for (final meter in routeMeters) {
    if (readingByMeterId.containsKey(meter.meterId)) {
      recordedCount++;
    }
  }

  final isLoading = (filteredMetersAsync.isLoading &&
          !filteredMetersAsync.hasValue) ||
      (routeMetersAsync.isLoading && !routeMetersAsync.hasValue);

  return RouteMetersViewModel(
    activePeriod: activePeriod,
    routes: routes,
    selectedRouteId: selectedRouteId,
    searchQuery: searchQuery,
    activeTab: activeTab,
    pendingSyncCount: pendingSyncCount,
    pendingItems: pendingItems,
    recordedItems: recordedItems,
    totalCount: totalCount,
    recordedCount: recordedCount,
    nextPendingMeter: pendingItems.isEmpty ? null : pendingItems.first,
    isLoading: isLoading,
  );
});
