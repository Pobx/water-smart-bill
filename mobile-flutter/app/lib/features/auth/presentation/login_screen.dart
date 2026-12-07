import 'package:app/features/auth/application/auth_controller.dart';
import 'package:app/features/auth/domain/auth_models.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Native v0/shadcn-inspired Username + Password login screen for Field Reader
/// staff, authenticating through the Go Backend BFF (`POST /api/v1/auth/login`).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.onAuthenticated});

  final VoidCallback? onAuthenticated;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await ref.read(authControllerProvider.notifier).loginWithPassword(
          username: _usernameController.text.trim(),
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;
    final failure =
        authState is AuthUnauthenticated ? authState.lastFailure : null;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (previous is! AuthAuthenticated && next is AuthAuthenticated) {
        widget.onAuthenticated?.call();
      }
    });

    return AppLoadingOverlay(
      isLoading: isLoading,
      message: 'กำลังเข้าสู่ระบบ...',
      child: Scaffold(
        backgroundColor: tokens.background,
        body: Stack(
          children: [
            // v0-style subtle architectural grid background
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _V0GridBackgroundPainter(
                    lineColor: tokens.border.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
            // Soft water-blue ambient radial aura glow
            Positioned(
              top: -120,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    width: 420,
                    height: 420,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          tokens.primary.withValues(alpha: 0.16),
                          tokens.info.withValues(alpha: 0.06),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: tokens.surface,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                                border: Border.all(
                                  color: tokens.primary.withValues(alpha: 0.25),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        tokens.primary.withValues(alpha: 0.12),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.water_drop_rounded,
                                size: 30,
                                color: tokens.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Water Smart Bill',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontFamily: AppTypography.displayFontFamily,
                                fontWeight: FontWeight.w700,
                                color: tokens.foreground,
                              ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'ระบบจดมิเตอร์ประปาหมู่บ้าน (Field Reader)',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: tokens.mutedForeground,
                                  ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'เข้าสู่ระบบเจ้าหน้าที่',
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    const AppBadge(
                                      label: 'อบต. ออนไลน์',
                                      variant: AppBadgeVariant.info,
                                      icon: Icons.verified_user_outlined,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                TextFormField(
                                  key: const Key('login_username_field'),
                                  controller: _usernameController,
                                  enabled: !isLoading,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  decoration: const InputDecoration(
                                    labelText: 'ชื่อผู้ใช้งาน (Username)',
                                    hintText: 'เช่น somchai_staff',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'กรุณากรอกชื่อผู้ใช้งาน';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: AppSpacing.md),
                                TextFormField(
                                  key: const Key('login_password_field'),
                                  controller: _passwordController,
                                  enabled: !isLoading,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    labelText: 'รหัสผ่าน (Password)',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'แสดงรหัสผ่าน'
                                          : 'ซ่อนรหัสผ่าน',
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'กรุณากรอกรหัสผ่าน';
                                    }
                                    return null;
                                  },
                                ),
                                if (failure != null) ...[
                                  const SizedBox(height: AppSpacing.md),
                                  Container(
                                    padding:
                                        const EdgeInsets.all(AppSpacing.md),
                                    decoration: BoxDecoration(
                                      color: tokens.destructive
                                          .withValues(alpha: 0.08),
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                      border: Border.all(
                                        color: tokens.destructive
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const AppBadge(
                                          label: 'ไม่สามารถเข้าสู่ระบบได้',
                                          variant: AppBadgeVariant.destructive,
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          failure.message,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: tokens.foreground,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.xl),
                                AppButton(
                                  key: const Key('login_submit_button'),
                                  label: 'เข้าสู่ระบบ',
                                  icon: Icons.login,
                                  size: AppButtonSize.lg,
                                  fullWidth: true,
                                  isLoading: isLoading,
                                  onPressed: _submit,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        const AppVersionFooter(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _V0GridBackgroundPainter extends CustomPainter {
  const _V0GridBackgroundPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.75;
    const step = 36.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _V0GridBackgroundPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}
