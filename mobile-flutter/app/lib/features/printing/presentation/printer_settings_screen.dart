import 'package:app/core/db/database_provider.dart';
import 'package:app/features/auth/auth.dart';
import 'package:app/features/printing/application/printer_settings_controller.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thermal_printing/thermal_printing.dart';

/// Printer pairing, paper/Thai mode configuration, and capability test screen.
class PrinterSettingsScreen extends ConsumerWidget {
  const PrinterSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(printerSettingsControllerProvider);
    final controller = ref.read(printerSettingsControllerProvider.notifier);
    final tokens = AppColorTokens.of(context);

    final (String connLabel, AppBadgeVariant connVariant) =
        switch (state.connectionState) {
      PrinterConnectionState.ready => ('เชื่อมต่อแล้ว', AppBadgeVariant.success),
      PrinterConnectionState.connecting => (
          'กำลังเชื่อมต่อ',
          AppBadgeVariant.warning,
        ),
      PrinterConnectionState.error => ('ผิดพลาด', AppBadgeVariant.destructive),
      PrinterConnectionState.disconnected => (
          'ยังไม่เชื่อมต่อ',
          AppBadgeVariant.neutral,
        ),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('ตั้งค่าเครื่องพิมพ์'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: Center(
              child: AppBadge(label: connLabel, variant: connVariant),
            ),
          ),
          IconButton(
            key: const Key('settings_logout_button'),
            tooltip: 'ออกจากระบบ',
            icon: Icon(Icons.logout, color: tokens.destructive),
            onPressed: () async {
              final db = ref.read(appDatabaseProvider);
              try {
                await ref.read(authControllerProvider.notifier).logout(
                      hasPendingSync: db.hasPendingSyncReadings,
                    );
                if (context.mounted) {
                  context.go('/login');
                }
              } on PendingSyncLogoutBlockedFailure catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          // Active printer card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.print_outlined, color: tokens.primary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        state.activeProfile?.name ?? 'ยังไม่ได้เลือกเครื่องพิมพ์',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (state.activeProfile != null)
                      AppBadge(
                        label: state.activeProfile!.transport.name.toUpperCase(),
                        variant: AppBadgeVariant.info,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  state.activeProfile != null
                      ? 'รหัสอุปกรณ์: ${state.activeProfile!.deviceId}'
                      : 'กด "สแกนใหม่" เพื่อค้นหาเครื่องพิมพ์บลูทูธ SPP หรือ BLE',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.mutedForeground,
                      ),
                ),
                if (state.statusMessage != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppBadge(
                    label: state.statusMessage!,
                    variant: AppBadgeVariant.success,
                  ),
                ],
                if (state.errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppBadge(
                    label: state.errorMessage!,
                    variant: AppBadgeVariant.destructive,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Paper width & Thai mode configuration
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ขนาดกระดาษ',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _SelectableChipButton(
                        label: '58mm',
                        selected: state.paperWidth == PaperWidthMm.mm58,
                        onTap: () =>
                            controller.setPaperWidth(PaperWidthMm.mm58),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _SelectableChipButton(
                        label: '80mm',
                        selected: state.paperWidth == PaperWidthMm.mm80,
                        onTap: () =>
                            controller.setPaperWidth(PaperWidthMm.mm80),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'โหมดพิมพ์ภาษาไทย',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _SelectableChipButton(
                        label: 'อัตโนมัติ',
                        selected: state.rendererMode == RendererMode.auto,
                        onTap: () =>
                            controller.setRendererMode(RendererMode.auto),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _SelectableChipButton(
                        label: 'ข้อความ',
                        selected: state.rendererMode == RendererMode.text,
                        onTap: () =>
                            controller.setRendererMode(RendererMode.text),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _SelectableChipButton(
                        label: 'ภาพ',
                        selected: state.rendererMode == RendererMode.raster,
                        onTap: () =>
                            controller.setRendererMode(RendererMode.raster),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'ทดสอบพิมพ์',
                  icon: Icons.receipt_long_outlined,
                  fullWidth: true,
                  size: AppButtonSize.lg,
                  isLoading: state.isTesting,
                  onPressed: controller.runCapabilityTest,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Discovered Bluetooth devices
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'เครื่องพิมพ์ที่พบ',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              AppButton(
                label: 'สแกนใหม่',
                icon: Icons.bluetooth_searching,
                variant: AppButtonVariant.outline,
                isLoading: state.isScanning,
                onPressed: controller.scanDevices,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (state.discoveredDevices.isEmpty)
            AppCard(
              child: Text(
                'ยังไม่มีรายการอุปกรณ์ กด "สแกนใหม่" เพื่อค้นหาเครื่องพิมพ์ใกล้เคียง',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.mutedForeground,
                    ),
              ),
            )
          else
            ...state.discoveredDevices.map((device) {
              final isSelected = state.activeProfile?.deviceId == device.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  onTap: () => controller.selectDevice(device),
                  backgroundColor: isSelected
                      ? tokens.primary.withValues(alpha: 0.08)
                      : null,
                  child: Row(
                    children: [
                      Icon(
                        device.transport == TransportKind.ble
                            ? Icons.bluetooth
                            : Icons.print,
                        color: isSelected
                            ? tokens.primary
                            : tokens.mutedForeground,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              device.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              device.address,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: tokens.mutedForeground),
                            ),
                          ],
                        ),
                      ),
                      AppBadge(
                        label: device.transport.name.toUpperCase(),
                        variant: isSelected
                            ? AppBadgeVariant.success
                            : AppBadgeVariant.neutral,
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _SelectableChipButton extends StatelessWidget {
  const _SelectableChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: label,
      variant: selected ? AppButtonVariant.primary : AppButtonVariant.outline,
      fullWidth: true,
      onPressed: onTap,
    );
  }
}
