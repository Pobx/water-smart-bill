import 'dart:async';

import 'package:app/core/db/app_database.dart';
import 'package:app/features/sync/application/sync_controller.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

enum SyncQueueFilter { pending, failed, diff }

/// Shadcn-inspired Sync Queue screen for inspecting pending, failed, and
/// server-diff readings and triggering manual sync or individual retries.
class SyncQueueScreen extends ConsumerStatefulWidget {
  const SyncQueueScreen({super.key});

  @override
  ConsumerState<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends ConsumerState<SyncQueueScreen> {
  SyncQueueFilter _selectedFilter = SyncQueueFilter.pending;
  Timer? _cooldownTimer;
  DateTime? _trackedCooldownUntil;
  int _cooldownSecondsLeft = 0;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _syncCooldownTimer(DateTime? cooldownUntil, DateTime now) {
    if (cooldownUntil == _trackedCooldownUntil) {
      return;
    }
    _trackedCooldownUntil = cooldownUntil;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;

    if (cooldownUntil == null) {
      _cooldownSecondsLeft = 0;
      return;
    }

    final diff = cooldownUntil.difference(now);
    final initialSeconds =
        diff <= Duration.zero ? 0 : diff.inSeconds + 1;
    _cooldownSecondsLeft = initialSeconds;

    if (_cooldownSecondsLeft > 0) {
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          _cooldownTimer = null;
          return;
        }
        setState(() {
          _cooldownSecondsLeft =
              _cooldownSecondsLeft > 1 ? _cooldownSecondsLeft - 1 : 0;
          if (_cooldownSecondsLeft == 0) {
            timer.cancel();
            _cooldownTimer = null;
          }
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final syncState = ref.watch(syncControllerProvider);
    final now = ref.read(syncClockProvider)();
    _syncCooldownTimer(syncState.cooldownUntil, now);
    final cooldownRemaining = _cooldownSecondsLeft;
    final isInCooldown = cooldownRemaining > 0;
    final readingsAsync = ref.watch(syncQueueReadingsProvider);
    final meterMap = ref.watch(syncQueueMeterMapProvider).asData?.value ??
        const <int, Meter>{};
    final lastSyncAt = ref.watch(lastSyncAtProvider).asData?.value;

    final allItems = readingsAsync.asData?.value ?? const <Reading>[];
    final pendingItems = allItems
        .where((r) => r.syncStatus == 'pending' || r.syncStatus == 'syncing')
        .toList();
    final failedItems =
        allItems.where((r) => r.syncStatus == 'failed').toList();
    final diffItems =
        allItems.where((r) => r.syncStatus == 'synced_with_diff').toList();

    final visibleItems = switch (_selectedFilter) {
      SyncQueueFilter.pending => pendingItems,
      SyncQueueFilter.failed => failedItems,
      SyncQueueFilter.diff => diffItems,
    };

    return AppLoadingOverlay(
      isLoading: syncState.isSyncing,
      message: 'กำลังซิงก์ข้อมูลกับเซิร์ฟเวอร์...',
      child: Scaffold(
      appBar: AppBar(
        title: const Text('คิวซิงค์ข้อมูล'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.sync,
                        size: 20,
                        color: tokens.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _formatLastSyncAt(lastSyncAt),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: tokens.mutedForeground,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  if (syncState.errorMessage != null &&
                      syncState.errorMessage!.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      syncState.errorMessage!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.destructive,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                  if (syncState.nextBackoff != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'รอซิงค์ใหม่อัตโนมัติใน ${syncState.nextBackoff!.inSeconds} วินาที',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.warning,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: isInCooldown
                        ? 'รอซิงค์อีกครั้ง ($cooldownRemaining วิ)'
                        : 'ซิงค์ตอนนี้',
                    icon: Icons.cloud_upload_outlined,
                    isLoading: syncState.isSyncing,
                    fullWidth: true,
                    onPressed: (pendingItems.isEmpty && failedItems.isEmpty) ||
                            isInCooldown ||
                            syncState.isSyncing
                        ? null
                        : () {
                            ref
                                .read(syncControllerProvider.notifier)
                                .syncNow();
                          },
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChipButton(
                    label: 'รอซิงค์ (${pendingItems.length})',
                    selected: _selectedFilter == SyncQueueFilter.pending,
                    onTap: () => setState(
                      () => _selectedFilter = SyncQueueFilter.pending,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _FilterChipButton(
                    label: 'ส่งไม่สำเร็จ (${failedItems.length})',
                    selected: _selectedFilter == SyncQueueFilter.failed,
                    onTap: () => setState(
                      () => _selectedFilter = SyncQueueFilter.failed,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _FilterChipButton(
                    label: 'ยอดต่าง (${diffItems.length})',
                    selected: _selectedFilter == SyncQueueFilter.diff,
                    onTap: () => setState(
                      () => _selectedFilter = SyncQueueFilter.diff,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: readingsAsync.when(
              loading: () => const AppListSkeleton(itemCount: 4),
              error: (err, _) => AppErrorRetryView(
                message: 'ไม่สามารถโหลดรายการคิวซิงค์ได้',
                onRetry: () => ref.invalidate(syncQueueReadingsProvider),
              ),
              data: (_) {
                if (visibleItems.isEmpty) {
                  return _EmptyQueueState(tokens: tokens);
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  itemCount: visibleItems.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final reading = visibleItems[index];
                    final meter = meterMap[reading.meterId];
                    return _SyncReadingCard(
                      reading: reading,
                      meter: meter,
                      isSyncing: syncState.isSyncing,
                      onRetry: () {
                        ref
                            .read(syncControllerProvider.notifier)
                            .retryFailedReading(reading.clientReadingId);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }

  String _formatLastSyncAt(DateTime? lastSyncAt) {
    if (lastSyncAt == null) {
      return 'ซิงค์ล่าสุด: ยังไม่เคยซิงค์';
    }
    final local = lastSyncAt.toLocal();
    final formatted = DateFormat('dd/MM/yyyy HH:mm').format(local);
    return 'ซิงค์ล่าสุด: $formatted';
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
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
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: tokens.primary.withValues(alpha: 0.14),
      backgroundColor: tokens.surface,
      side: BorderSide(
        color: selected ? tokens.primary : tokens.border,
      ),
      labelStyle: TextStyle(
        fontFamily: AppTypography.bodyFontFamily,
        fontWeight: FontWeight.w600,
        color: selected ? tokens.primary : tokens.foreground,
      ),
    );
  }
}

class _EmptyQueueState extends StatelessWidget {
  const _EmptyQueueState({required this.tokens});

  final AppColorTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_done_outlined,
              size: 48,
              color: tokens.mutedForeground,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'ไม่มีรายการรอซิงค์',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: tokens.foreground,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'ข้อมูลการจดมิเตอร์ทั้งหมดอัปเดตเรียบร้อยแล้ว',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.mutedForeground,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncReadingCard extends StatelessWidget {
  const _SyncReadingCard({
    required this.reading,
    required this.meter,
    required this.isSyncing,
    required this.onRetry,
  });

  final Reading reading;
  final Meter? meter;
  final bool isSyncing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final title = reading.invNo.isNotEmpty
        ? reading.invNo
        : 'มิเตอร์ #${reading.meterId}';

    final (String badgeLabel, AppBadgeVariant badgeVariant) =
        switch (reading.syncStatus) {
      'syncing' => ('กำลังซิงค์', AppBadgeVariant.info),
      'failed' => ('ส่งไม่สำเร็จ', AppBadgeVariant.destructive),
      'synced_with_diff' => ('ยอดต่าง', AppBadgeVariant.warning),
      _ => ('รอซิงค์', AppBadgeVariant.warning),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppBadge(label: badgeLabel, variant: badgeVariant),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            meter != null
                ? 'เลขมิเตอร์ ${meter!.meternumber} • บ้านเลขที่ ${meter!.houseNo}'
                : 'รหัสมิเตอร์ #${reading.meterId} • งวด #${reading.periodId}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.mutedForeground,
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'เลขมิเตอร์: ${reading.currentMeter.toStringAsFixed(0)} หน่วย',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              Text(
                '฿${reading.totalPaid.toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          if (reading.syncStatus == 'synced_with_diff') ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: tokens.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                'ยอดคำนวณในเครื่อง -> เซิร์ฟเวอร์: '
                '${reading.totalPaid.toStringAsFixed(2)} -> '
                '${(reading.serverTotal ?? 0.0).toStringAsFixed(2)} บาท',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.foreground,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
          if (reading.syncStatus == 'failed') ...[
            if (reading.lastError != null && reading.lastError!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                reading.lastError!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.destructive,
                    ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            AppButton(
              label: 'ลองใหม่',
              icon: Icons.refresh,
              variant: AppButtonVariant.outline,
              isLoading: isSyncing,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
