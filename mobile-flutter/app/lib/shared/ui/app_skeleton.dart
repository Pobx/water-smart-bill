import 'package:app/shared/ui/app_card.dart';
import 'package:app/shared/ui/tokens.dart';
import 'package:flutter/material.dart';

/// Pulsing placeholder block used to compose skeleton loading screens.
class AppSkeletonBox extends StatefulWidget {
  const AppSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = AppRadius.sm,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<AppSkeletonBox> createState() => _AppSkeletonBoxState();
}

class _AppSkeletonBoxState extends State<AppSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.4, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: tokens.border,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}

/// Skeleton list layout displayed while loading list items from API/DB.
class AppListSkeleton extends StatelessWidget {
  const AppListSkeleton({
    super.key,
    this.itemCount = 5,
  });

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const Key('app_list_skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, _) => const AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppSkeletonBox(width: 110, height: 18),
                AppSkeletonBox(width: 72, height: 22, borderRadius: AppRadius.full),
              ],
            ),
            SizedBox(height: AppSpacing.sm),
            AppSkeletonBox(width: 200, height: 15),
            SizedBox(height: AppSpacing.xs),
            AppSkeletonBox(width: 150, height: 13),
          ],
        ),
      ),
    );
  }
}

/// Skeleton form layout displayed while loading a detail/reading screen.
class AppFormSkeleton extends StatelessWidget {
  const AppFormSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('app_form_skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: const [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeletonBox(width: 140, height: 20),
              SizedBox(height: AppSpacing.sm),
              AppSkeletonBox(width: 220, height: 15),
              SizedBox(height: AppSpacing.md),
              AppSkeletonBox(height: 44),
            ],
          ),
        ),
        SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeletonBox(width: 160, height: 16),
              SizedBox(height: AppSpacing.md),
              AppSkeletonBox(height: 68),
            ],
          ),
        ),
        SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeletonBox(width: 120, height: 16),
              SizedBox(height: AppSpacing.sm),
              AppSkeletonBox(height: 20),
              SizedBox(height: AppSpacing.xs),
              AppSkeletonBox(height: 20),
            ],
          ),
        ),
      ],
    );
  }
}
