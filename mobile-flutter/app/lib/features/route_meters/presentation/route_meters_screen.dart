import 'package:app/core/db/app_database.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/route_meters/application/route_meters_controller.dart';
import 'package:app/features/route_meters/domain/route_meter_item.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Controls whether [RouteMetersScreen] automatically fetches/revalidates the
/// offline bundle on first mount. Enabled in production; overridable in tests.
final autoFetchRouteMetersOnStartProvider = Provider<bool>((ref) => true);

/// Outdoor-friendly shadcn-inspired route meters screen backed strictly by
/// Drift reactive streams.
class RouteMetersScreen extends ConsumerStatefulWidget {
  const RouteMetersScreen({
    super.key,
    this.onSelectMeter,
  });

  final ValueChanged<int>? onSelectMeter;

  @override
  ConsumerState<RouteMetersScreen> createState() => _RouteMetersScreenState();
}

class _RouteMetersScreenState extends ConsumerState<RouteMetersScreen> {
  late final TextEditingController _searchController;
  bool _didTriggerInitialFetch = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(meterSearchQueryProvider),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _maybeTriggerInitialFetch(RouteMetersViewModel vm) {
    if (_didTriggerInitialFetch || vm.isLoading) return;
    if (!ref.read(autoFetchRouteMetersOnStartProvider)) return;
    _didTriggerInitialFetch = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(bootstrapControllerProvider.notifier);
      if (vm.totalCount == 0) {
        // First launch (empty local DB): fetch visibly with Skeleton Loading
        // and fall back to centered Retry on failure.
        notifier.refreshBundle();
      } else {
        // Subsequent launch (cached DB exists): render immediately and silently
        // revalidate via ETag / If-None-Match in the background.
        notifier.silentRefresh();
      }
    });
  }

  Future<void> _handleBootstrapRefresh() async {
    final result =
        await ref.read(bootstrapControllerProvider.notifier).refreshBundle();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (result != null) {
      final text = result.notModified
          ? 'ข้อมูลเป็นปัจจุบันแล้ว (ตรงกับเซิร์ฟเวอร์)'
          : 'โหลดข้อมูลสำเร็จ: ${result.meterCount} มิเตอร์, ${result.routeCount} สายจด';
      messenger.showSnackBar(SnackBar(content: Text(text)));
    } else {
      final state = ref.read(bootstrapControllerProvider);
      final msg = state is BootstrapError
          ? state.message
          : 'ไม่สามารถดาวน์โหลดข้อมูลจากเซิร์ฟเวอร์ได้';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final vm = ref.watch(routeMetersViewModelProvider);
    _maybeTriggerInitialFetch(vm);
    final bootstrapState = ref.watch(bootstrapControllerProvider);
    final isBootstrapping = bootstrapState is BootstrapLoading;
    final showInitialSkeleton =
        vm.isLoading || (isBootstrapping && vm.totalCount == 0);
    final showInitialError =
        bootstrapState is BootstrapError && vm.totalCount == 0;
    final showRefreshOverlay = isBootstrapping && vm.totalCount > 0;

    final activeItems = vm.activeTab == RouteMetersTab.pending
        ? vm.pendingItems
        : vm.recordedItems;

    return AppLoadingOverlay(
      isLoading: showRefreshOverlay,
      message: 'กำลังอัปเดตข้อมูลสายจด...',
      child: Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        title: const Text('สายจดมิเตอร์'),
        actions: [
          IconButton(
            key: const Key('bootstrap_refresh_button'),
            tooltip: 'โหลดข้อมูลสายจดจากเซิร์ฟเวอร์',
            onPressed: isBootstrapping ? null : _handleBootstrapRefresh,
            icon: isBootstrapping
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_download_outlined),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.lg),
            child: _SyncStatusBadge(pendingCount: vm.pendingSyncCount),
          ),
        ],
      ),
      floatingActionButton: vm.nextPendingMeter == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () =>
                  widget.onSelectMeter?.call(vm.nextPendingMeter!.meterId),
              backgroundColor: tokens.primary,
              foregroundColor: tokens.primaryForeground,
              elevation: 2,
              icon: const Icon(Icons.arrow_forward),
              label: const Text(
                'ถัดไป',
                style: TextStyle(
                  fontFamily: AppTypography.bodyFontFamily,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeaderControls(
            vm: vm,
            searchController: _searchController,
            onSelectRoute: (routeId) => ref
                .read(selectedRouteIdProvider.notifier)
                .selectRoute(routeId),
            onSearchChanged: (value) =>
                ref.read(meterSearchQueryProvider.notifier).setQuery(value),
            onClearSearch: () {
              _searchController.clear();
              ref.read(meterSearchQueryProvider.notifier).clear();
            },
            onSelectTab: (tab) =>
                ref.read(routeMetersTabProvider.notifier).selectTab(tab),
          ),
          Expanded(
            child: showInitialSkeleton
                ? const AppListSkeleton()
                : showInitialError
                    ? AppErrorRetryView(
                        message: bootstrapState.message,
                        onRetry: _handleBootstrapRefresh,
                      )
                    : activeItems.isEmpty
                        ? _EmptyMetersState(
                            vm: vm,
                            onRefresh: vm.totalCount == 0
                                ? _handleBootstrapRefresh
                                : null,
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              AppSpacing.sm,
                              AppSpacing.lg,
                              88,
                            ),
                            itemCount: activeItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.md),
                            itemBuilder: (context, index) {
                              final item = activeItems[index];
                              return _MeterItemCard(
                                item: item,
                                onTap: () =>
                                    widget.onSelectMeter?.call(item.meterId),
                              );
                            },
                          ),
          ),
        ],
      ),
      ),
    );
  }
}

class _SyncStatusBadge extends StatelessWidget {
  const _SyncStatusBadge({required this.pendingCount});

  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    if (pendingCount > 0) {
      return AppBadge(
        label: 'รอซิงค์ $pendingCount',
        variant: AppBadgeVariant.warning,
        icon: Icons.cloud_upload_outlined,
      );
    }
    return const AppBadge(
      label: 'ซิงค์ครบแล้ว',
      variant: AppBadgeVariant.success,
      icon: Icons.cloud_done_outlined,
    );
  }
}

class _HeaderControls extends StatelessWidget {
  const _HeaderControls({
    required this.vm,
    required this.searchController,
    required this.onSelectRoute,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSelectTab,
  });

  final RouteMetersViewModel vm;
  final TextEditingController searchController;
  final ValueChanged<int?> onSelectRoute;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<RouteMetersTab> onSelectTab;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final periodLabel = vm.activePeriod != null
        ? 'งวด ${vm.activePeriod!.periodName}'
        : 'ไม่มีงวดที่เปิดใช้งาน';

    return Container(
      color: tokens.surface,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppBadge(
                label: periodLabel,
                variant: vm.activePeriod != null
                    ? AppBadgeVariant.info
                    : AppBadgeVariant.neutral,
                icon: Icons.calendar_today_outlined,
              ),
              const Spacer(),
              Text(
                'จดแล้ว ${vm.recordedCount}/${vm.totalCount}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: tokens.foreground,
                    ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: LinearProgressIndicator(
              value: vm.progressFraction,
              minHeight: 8,
              backgroundColor: tokens.muted,
              valueColor: AlwaysStoppedAnimation<Color>(tokens.primary),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _RouteSelectorBar(
            routes: vm.routes,
            selectedRouteId: vm.selectedRouteId,
            onSelectRoute: onSelectRoute,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'ค้นหา บ้านเลขที่ / ชื่อ / เลขมิเตอร์',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: vm.searchQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'ล้างคำค้น',
                      onPressed: onClearSearch,
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _SegmentedTabs(
            activeTab: vm.activeTab,
            pendingCount: vm.pendingItems.length,
            recordedCount: vm.recordedItems.length,
            onSelectTab: onSelectTab,
          ),
        ],
      ),
    );
  }
}

class _RouteSelectorBar extends StatelessWidget {
  const _RouteSelectorBar({
    required this.routes,
    required this.selectedRouteId,
    required this.onSelectRoute,
  });

  final List<MeterRoute> routes;
  final int? selectedRouteId;
  final ValueChanged<int?> onSelectRoute;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _RouteChip(
            label: 'ทุกเส้นทาง',
            selected: selectedRouteId == null,
            onTap: () => onSelectRoute(null),
          ),
          for (final route in routes) ...[
            const SizedBox(width: AppSpacing.sm),
            _RouteChip(
              label: route.name,
              selected: selectedRouteId == route.id,
              onTap: () => onSelectRoute(route.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _RouteChip extends StatelessWidget {
  const _RouteChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Material(
      color: selected ? tokens.primary : tokens.secondary,
      borderRadius: BorderRadius.circular(AppRadius.full),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.full),
            border: Border.all(
              color: selected ? tokens.primary : tokens.border,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.bodyFontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? tokens.primaryForeground
                  : tokens.secondaryForeground,
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.activeTab,
    required this.pendingCount,
    required this.recordedCount,
    required this.onSelectTab,
  });

  final RouteMetersTab activeTab;
  final int pendingCount;
  final int recordedCount;
  final ValueChanged<RouteMetersTab> onSelectTab;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: tokens.muted,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabSegment(
              label: 'ยังไม่จด ($pendingCount)',
              selected: activeTab == RouteMetersTab.pending,
              onTap: () => onSelectTab(RouteMetersTab.pending),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: _TabSegment(
              label: 'จดแล้ว ($recordedCount)',
              selected: activeTab == RouteMetersTab.recorded,
              onTap: () => onSelectTab(RouteMetersTab.recorded),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabSegment extends StatelessWidget {
  const _TabSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Material(
      color: selected ? tokens.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.sm - 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm - 2),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.sm - 2),
                  border: Border.all(color: tokens.border),
                )
              : null,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.bodyFontFamily,
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? tokens.foreground : tokens.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}

class _MeterItemCard extends StatelessWidget {
  const _MeterItemCard({
    required this.item,
    required this.onTap,
  });

  final RouteMeterItem item;
  final VoidCallback onTap;

  String _formatMeterValue(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final meter = item.meter;
    final reading = item.reading;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'บ้านเลขที่ ${meter.houseNo}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontFamily: AppTypography.displayFontFamily,
                            fontWeight: FontWeight.w700,
                            color: tokens.foreground,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      meter.homeownerName,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: tokens.foreground,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _MeterStatusBadge(item: item),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'เลขมิเตอร์: ${meter.meternumber}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.mutedForeground,
                    ),
              ),
              Text(
                '• ${meter.zoneName}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.mutedForeground,
                    ),
              ),
              if (item.isCutMeter)
                const AppBadge(
                  label: 'ตัดมิเตอร์',
                  variant: AppBadgeVariant.destructive,
                  icon: Icons.block_outlined,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Divider(color: tokens.border, height: 1),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  reading == null
                      ? 'เลขครั้งก่อน: ${_formatMeterValue(meter.lastMeterRecording)}'
                      : 'เลขเดิม ${_formatMeterValue(reading.lastMeter)} → ล่าสุด ${_formatMeterValue(reading.currentMeter)} (${_formatMeterValue(reading.waterUsed)} หน่วย)',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: tokens.foreground,
                      ),
                ),
              ),
              if (reading != null && item.printedCount > 0) ...[
                const SizedBox(width: AppSpacing.sm),
                AppBadge(
                  label: 'พิมพ์แล้ว ${item.printedCount}',
                  variant: AppBadgeVariant.info,
                  icon: Icons.print_outlined,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MeterStatusBadge extends StatelessWidget {
  const _MeterStatusBadge({required this.item});

  final RouteMeterItem item;

  @override
  Widget build(BuildContext context) {
    if (!item.isRecorded) {
      return const AppBadge(
        label: 'ยังไม่จด',
        variant: AppBadgeVariant.warning,
        icon: Icons.schedule,
      );
    }

    return switch (item.syncStatus) {
      'synced' => const AppBadge(
          label: 'ซิงค์แล้ว',
          variant: AppBadgeVariant.success,
          icon: Icons.check_circle_outline,
        ),
      'failed' => const AppBadge(
          label: 'ซิงค์ไม่สำเร็จ',
          variant: AppBadgeVariant.destructive,
          icon: Icons.error_outline,
        ),
      _ => const AppBadge(
          label: 'รอซิงค์',
          variant: AppBadgeVariant.warning,
          icon: Icons.cloud_upload_outlined,
        ),
    };
  }
}

class _EmptyMetersState extends StatelessWidget {
  const _EmptyMetersState({required this.vm, this.onRefresh});

  final RouteMetersViewModel vm;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final hasSearch = vm.searchQuery.trim().isNotEmpty;

    final (IconData icon, String title, String subtitle) = hasSearch
        ? (
            Icons.search_off_outlined,
            'ไม่พบมิเตอร์ตามคำค้น',
            'ลองค้นหาด้วยบ้านเลขที่ ชื่อผู้ใช้น้ำ หรือเลขมิเตอร์อื่น',
          )
        : vm.activeTab == RouteMetersTab.pending && vm.totalCount > 0
            ? (
                Icons.check_circle_outline,
                'จดครบทุกหลังแล้ว',
                'ไม่มีมิเตอร์ค้างจดในเส้นทางที่เลือก',
              )
            : vm.activeTab == RouteMetersTab.recorded
                ? (
                    Icons.receipt_long_outlined,
                    'ยังไม่มีรายการที่จดแล้ว',
                    'เลือกแท็บ "ยังไม่จด" เพื่อเริ่มบันทึกค่ามิเตอร์',
                  )
                : (
                    Icons.water_drop_outlined,
                    'ไม่มีรายการมิเตอร์',
                    'ยังไม่มีข้อมูลสายจดมิเตอร์ในเครื่อง',
                  );

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: tokens.mutedForeground),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.foreground,
                  ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.mutedForeground,
                  ),
            ),
            if (onRefresh != null) ...[
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                key: const Key('empty_download_button'),
                label: 'โหลดข้อมูลจากเซิร์ฟเวอร์',
                icon: Icons.cloud_download_outlined,
                onPressed: onRefresh,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
