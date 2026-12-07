import 'dart:async';
import 'dart:io';

import 'package:app/features/reading/data/meter_photo_processor.dart';
import 'package:app/features/reading/data/mlkit_ocr_service.dart';
import 'package:app/features/reading/domain/ocr_parser.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Output returned by [MeterCameraScreen] after running ephemeral on-device OCR.
/// Photos are unconditionally deleted immediately after OCR (never stored).
@immutable
class MeterCameraCaptureResult {
  const MeterCameraCaptureResult({
    this.ocrResult,
  });

  final OcrParseResult? ocrResult;
}

/// Processes [rawPhotoPath] into a temporary JPEG, runs [ocrService], and
/// unconditionally deletes both the raw capture and processed temp file in
/// `finally` regardless of whether OCR succeeded or failed.
Future<OcrParseResult?> runEphemeralOcrAndDelete({
  required String rawPhotoPath,
  required String tempProcessedPath,
  required double lastMeter,
  required MeterOcrService ocrService,
}) async {
  try {
    final processedFile = await MeterPhotoProcessor.processFileToJpeg(
      rawPhotoPath,
      tempProcessedPath,
    );
    try {
      return await ocrService.recognizeFromFile(
        processedFile.path,
        lastMeter: lastMeter,
      );
    } catch (_) {
      return null;
    }
  } finally {
    await _safeDeleteFile(tempProcessedPath);
    if (rawPhotoPath != tempProcessedPath) {
      await _safeDeleteFile(rawPhotoPath);
    }
  }
}

Future<void> _safeDeleteFile(String path) async {
  if (path.trim().isEmpty) return;
  try {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  } catch (_) {
    // Best-effort cleanup; never crash UI if OS already evicted temp file.
  }
}

/// Signature for loading available hardware cameras (injectable for tests).
typedef CameraListLoader = Future<List<CameraDescription>> Function();

/// Full-screen camera capture screen with a water-meter ROI guide frame,
/// torch/flash toggle, EXIF-stripped JPEG compression, and on-device ML Kit OCR.
///
/// Falls back cleanly to a deterministic manual-entry prompt when the device
/// has no camera or camera initialization fails.
class MeterCameraScreen extends ConsumerStatefulWidget {
  const MeterCameraScreen({
    super.key,
    required this.lastMeter,
    this.cameraLoader,
    this.ocrService,
  });

  final double lastMeter;
  final CameraListLoader? cameraLoader;
  final MeterOcrService? ocrService;

  @override
  ConsumerState<MeterCameraScreen> createState() => _MeterCameraScreenState();
}

class _MeterCameraScreenState extends ConsumerState<MeterCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _flashEnabled = false;
  String? _unavailableReason;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final controller = _cameraController;
      _cameraController = null;
      _flashEnabled = false;
      if (controller != null) {
        unawaited(controller.dispose());
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_cameraController == null && !_isInitializing && mounted) {
        setState(() {
          _isInitializing = true;
          _unavailableReason = null;
        });
        unawaited(_initCamera());
      }
    }
  }

  Future<void> _initCamera() async {
    CameraController? controller;
    try {
      final loader = widget.cameraLoader ?? availableCameras;
      final cameras = await loader();
      if (!mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _unavailableReason = 'ไม่พบกล้องบนอุปกรณ์นี้';
        });
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      final previous = _cameraController;
      setState(() {
        _cameraController = controller;
        _isInitializing = false;
      });
      if (previous != null && !identical(previous, controller)) {
        unawaited(previous.dispose());
      }
    } catch (_) {
      if (controller != null) {
        try {
          await controller.dispose();
        } catch (_) {
          // Ignore disposal errors from a partially initialized controller.
        }
      }
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _unavailableReason = 'ไม่สามารถเปิดกล้องได้ กรุณาตรวจสอบสิทธิ์การใช้งานกล้อง';
      });
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    final nextEnabled = !_flashEnabled;
    try {
      await controller.setFlashMode(
        nextEnabled ? FlashMode.torch : FlashMode.off,
      );
      if (!mounted) return;
      setState(() {
        _flashEnabled = nextEnabled;
      });
    } catch (_) {
      // Some devices/emulators do not expose torch mode; fail gracefully.
    }
  }

  Future<void> _captureAndRecognize() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
    });

    String? rawPhotoPath;
    try {
      final rawPicture = await controller.takePicture();
      rawPhotoPath = rawPicture.path;
      final tempDir = await getTemporaryDirectory();
      if (!mounted) return;

      final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;
      final tempDestPath = p.join(
        tempDir.path,
        'ephemeral_ocr_$timestamp.jpg',
      );

      final MeterOcrService service =
          widget.ocrService ?? ref.read(meterOcrServiceProvider);
      final ocrResult = await runEphemeralOcrAndDelete(
        rawPhotoPath: rawPhotoPath,
        tempProcessedPath: tempDestPath,
        lastMeter: widget.lastMeter,
        ocrService: service,
      );

      if (!mounted) return;
      Navigator.of(context).pop(
        MeterCameraCaptureResult(ocrResult: ocrResult),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ถ่ายรูปไม่สำเร็จ: $e'),
        ),
      );
    } finally {
      if (rawPhotoPath != null) {
        await _safeDeleteFile(rawPhotoPath);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;
    final hasCamera = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Camera preview or deterministic fallback
            if (_isInitializing)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            else if (hasCamera)
              Center(child: CameraPreview(controller))
            else
              _CameraFallbackView(
                reason: _unavailableReason ?? 'ไม่พบกล้องบนอุปกรณ์นี้',
                onManualEntry: () => Navigator.of(context).maybePop(),
              ),

            // 2. ROI Guide Frame Overlay (always visible as visual anchor)
            if (!_isInitializing)
              const IgnorePointer(
                child: _RoiGuideOverlay(
                  instructionText: 'วางหน้าปัดมิเตอร์ให้อยู่ในกรอบ',
                ),
              ),

            // 3. Top Controls (Back + Flash Toggle)
            Positioned(
              top: AppSpacing.md,
              left: AppSpacing.md,
              right: AppSpacing.md,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _OverlayIconButton(
                    icon: Icons.close,
                    tooltip: 'ปิดกล้อง',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  if (hasCamera)
                    _OverlayIconButton(
                      key: const ValueKey('camera_flash_toggle'),
                      icon: _flashEnabled ? Icons.flash_on : Icons.flash_off,
                      tooltip: _flashEnabled ? 'ปิดไฟฉาย' : 'เปิดไฟฉาย',
                      onPressed: _toggleFlash,
                    ),
                ],
              ),
            ),

            // 4. Bottom Capture Controls (only when camera active)
            if (hasCamera)
              Positioned(
                left: AppSpacing.xl,
                right: AppSpacing.xl,
                bottom: AppSpacing.xl,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'ระบบจะช่วยอ่านตัวเลขให้อัตโนมัติ (สามารถแก้ไขได้เสมอ)',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.white70,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Center(
                      child: SizedBox(
                        width: 76,
                        height: 76,
                        child: FloatingActionButton(
                          key: const ValueKey('camera_capture_button'),
                          heroTag: 'meter_camera_capture_fab',
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black87,
                          onPressed: _isCapturing ? null : _captureAndRecognize,
                          child: _isCapturing
                              ? const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                  ),
                                )
                              : const Icon(Icons.camera_alt, size: 32),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CameraFallbackView extends StatelessWidget {
  const _CameraFallbackView({
    required this.reason,
    required this.onManualEntry,
  });

  final String reason;
  final VoidCallback onManualEntry;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('camera_fallback_view'),
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.no_photography_outlined,
            size: 48,
            color: Colors.white70,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            reason,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'คุณยังสามารถกรอกเลขมิเตอร์ด้วยแป้นตัวเลขได้ตามปกติ',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'กลับไปกรอกเลขด้วยมือ',
            icon: Icons.dialpad,
            size: AppButtonSize.lg,
            fullWidth: true,
            onPressed: onManualEntry,
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }
}

class _RoiGuideOverlay extends StatelessWidget {
  const _RoiGuideOverlay({required this.instructionText});

  final String instructionText;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(AppRadius.full),
          ),
          child: Text(
            instructionText,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Container(
          key: const ValueKey('camera_roi_frame'),
          width: 280,
          height: 112,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: const Color(0xFF38BDF8),
              width: 3,
            ),
            color: Colors.transparent,
          ),
        ),
        const SizedBox(height: 120),
      ],
    );
  }
}

class _OverlayIconButton extends StatelessWidget {
  const _OverlayIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, color: Colors.white),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
