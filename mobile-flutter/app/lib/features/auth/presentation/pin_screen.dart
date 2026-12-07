import 'dart:async';

import 'package:app/features/auth/application/pin_controller.dart';
import 'package:app/features/auth/data/pin_storage_service.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 2-step 6-digit PIN creation screen shown immediately after Keycloak login.
class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({
    super.key,
    required this.onCompleted,
  });

  final VoidCallback onCompleted;

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  String _firstPin = '';
  String _input = '';
  String? _error;
  bool _saving = false;

  bool get _isConfirmStep => _firstPin.length == PinStorageService.pinLength;

  Future<void> _onDigit(String digit) async {
    if (_saving || _input.length >= PinStorageService.pinLength) return;
    setState(() {
      _error = null;
      _input += digit;
    });
    if (_input.length == PinStorageService.pinLength) {
      if (!_isConfirmStep) {
        setState(() {
          _firstPin = _input;
          _input = '';
        });
      } else if (_input != _firstPin) {
        setState(() {
          _error = 'รหัส PIN ไม่ตรงกัน กรุณากรอกใหม่อีกครั้ง';
          _firstPin = '';
          _input = '';
        });
      } else {
        setState(() => _saving = true);
        try {
          await ref.read(pinControllerProvider.notifier).setupPin(_input);
          if (mounted) widget.onCompleted();
        } on PinStorageException catch (e) {
          if (mounted) {
            setState(() {
              _firstPin = '';
              _input = '';
              _error = e.message;
            });
          }
        } catch (_) {
          if (mounted) {
            setState(() {
              _firstPin = '';
              _input = '';
              _error = 'ไม่สามารถบันทึกรหัส PIN ได้ กรุณาลองใหม่อีกครั้ง';
            });
          }
        } finally {
          if (mounted) setState(() => _saving = false);
        }
      }
    }
  }

  void _onBackspace() {
    if (_saving || _input.isEmpty) return;
    setState(() {
      _input = _input.substring(0, _input.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppLoadingOverlay(
      isLoading: _saving,
      message: 'กำลังบันทึกรหัส PIN...',
      child: _PinScaffold(
        title: _isConfirmStep ? 'ยืนยันรหัส PIN 6 หลัก' : 'ตั้งรหัส PIN 6 หลัก',
        subtitle: _isConfirmStep
            ? 'กรอกรหัส PIN เดิมอีกครั้งเพื่อยืนยัน'
            : 'ใช้สำหรับปลดล็อกแอปอย่างรวดเร็วในภาคสนาม (ทำงานได้แม้ไม่มีเน็ต)',
        enteredLength: _input.length,
        errorText: _error,
        onDigit: _onDigit,
        onBackspace: _onBackspace,
      ),
    );
  }
}

/// 6-digit PIN unlock screen shown on cold launch / resume when authenticated.
class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({
    super.key,
    required this.onUnlocked,
    required this.onForceRelogin,
  });

  final FutureOr<void> Function() onUnlocked;
  final FutureOr<void> Function(String) onForceRelogin;

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  String _input = '';
  String? _error;
  bool _verifying = false;

  Future<void> _onDigit(String digit) async {
    if (_verifying || _input.length >= PinStorageService.pinLength) return;
    setState(() {
      _error = null;
      _input += digit;
    });
    if (_input.length == PinStorageService.pinLength) {
      setState(() => _verifying = true);
      try {
        final result = await ref
            .read(pinControllerProvider.notifier)
            .unlockWithPin(_input);
        if (!mounted) return;
        if (result.verified) {
          await widget.onUnlocked();
        } else if (result.lockedOut) {
          await widget.onForceRelogin(
            'กรอกรหัส PIN ผิดเกิน 5 ครั้ง กรุณาเข้าสู่ระบบใหม่อีกครั้ง',
          );
        } else {
          setState(() {
            _input = '';
            _error =
                'รหัส PIN ไม่ถูกต้อง (เหลือโอกาสอีก ${result.remainingAttempts} ครั้ง)';
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _input = '';
            _error = 'เกิดข้อผิดพลาดในการตรวจสอบรหัส PIN กรุณาลองใหม่อีกครั้ง';
          });
        }
      } finally {
        if (mounted) setState(() => _verifying = false);
      }
    }
  }

  void _onBackspace() {
    if (_verifying || _input.isEmpty) return;
    setState(() {
      _input = _input.substring(0, _input.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppLoadingOverlay(
      isLoading: _verifying,
      message: 'กำลังตรวจสอบรหัส PIN...',
      child: _PinScaffold(
        title: 'ใส่รหัส PIN 6 หลัก',
        subtitle: 'ปลดล็อกเพื่อเข้าใช้งานระบบจดมิเตอร์น้ำ',
        enteredLength: _input.length,
        errorText: _error,
        onDigit: _onDigit,
        onBackspace: _onBackspace,
        footer: TextButton(
          key: const Key('forgot_pin_button'),
          onPressed: _verifying
              ? null
              : () => widget.onForceRelogin(
                    'กรุณาเข้าสู่ระบบด้วยบัญชี Keycloak เพื่อตั้งรหัส PIN ใหม่',
                  ),
          child: const Text('ลืมรหัส PIN / เข้าสู่ระบบใหม่'),
        ),
      ),
    );
  }
}

class _PinScaffold extends StatelessWidget {
  const _PinScaffold({
    required this.title,
    required this.subtitle,
    required this.enteredLength,
    required this.errorText,
    required this.onDigit,
    required this.onBackspace,
    this.footer,
  });

  final String title;
  final String subtitle;
  final int enteredLength;
  final String? errorText;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: tokens.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      Icons.lock_outline,
                      size: 28,
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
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
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(PinStorageService.pinLength, (i) {
                      final filled = i < enteredLength;
                      return Container(
                        key: Key('pin_dot_$i'),
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: filled ? tokens.primary : Colors.transparent,
                          border: Border.all(
                            color: filled ? tokens.primary : tokens.border,
                            width: 2,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 24),
                    child: errorText == null
                        ? const SizedBox.shrink()
                        : Text(
                            errorText!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: tokens.destructive,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _PinPad(onDigit: onDigit, onBackspace: onBackspace),
                  if (footer != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    footer!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({required this.onDigit, required this.onBackspace});

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', '⌫'],
    ];
    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: row.map((label) {
              if (label.isEmpty) {
                return const SizedBox(width: 72, height: 56);
              }
              if (label == '⌫') {
                return SizedBox(
                  width: 72,
                  height: 56,
                  child: IconButton(
                    key: const Key('pin_key_backspace'),
                    onPressed: onBackspace,
                    icon: const Icon(Icons.backspace_outlined),
                  ),
                );
              }
              return SizedBox(
                width: 72,
                height: 56,
                child: OutlinedButton(
                  key: Key('pin_key_$label'),
                  onPressed: () => onDigit(label),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}
