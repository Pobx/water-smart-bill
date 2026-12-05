import 'package:app/features/auth/application/auth_controller.dart';
import 'package:app/features/auth/domain/auth_models.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Clean shadcn-inspired Keycloak PKCE login screen for Field Reader staff.
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key, this.onAuthenticated});

  final VoidCallback? onAuthenticated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppColorTokens.of(context);
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;
    final failure = authState is AuthUnauthenticated ? authState.lastFailure : null;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthAuthenticated) {
        onAuthenticated?.call();
      }
    });

    return AppLoadingOverlay(
      isLoading: isLoading,
      message: 'กำลังเข้าสู่ระบบ...',
      child: Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: tokens.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: tokens.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Icon(
                          Icons.water_drop_outlined,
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
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontFamily: AppTypography.displayFontFamily,
                          fontWeight: FontWeight.w700,
                          color: tokens.foreground,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'ระบบจดมิเตอร์ประปาหมู่บ้าน (Field Reader)',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: tokens.mutedForeground,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'เข้าสู่ระบบเจ้าหน้าที่',
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            const AppBadge(
                              label: 'Keycloak PKCE',
                              variant: AppBadgeVariant.info,
                              icon: Icons.verified_user_outlined,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'ยืนยันตัวตนด้วยบัญชีองค์กรเพื่อดาวน์โหลดสายจดมิเตอร์และซิงค์ข้อมูลแบบ Offline-First',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: tokens.mutedForeground,
                                  ),
                        ),
                        if (failure != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: tokens.destructive.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              border: Border.all(
                                color:
                                    tokens.destructive.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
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
                                      ?.copyWith(color: tokens.foreground),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.xl),
                        AppButton(
                          label: 'เข้าสู่ระบบด้วย Keycloak',
                          icon: Icons.login,
                          size: AppButtonSize.lg,
                          fullWidth: true,
                          isLoading: isLoading,
                          onPressed: () {
                            ref.read(authControllerProvider.notifier).login();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
