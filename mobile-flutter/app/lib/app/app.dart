import 'package:app/features/auth/auth.dart';
import 'package:app/features/printing/printing.dart';
import 'package:app/features/reading/reading.dart';
import 'package:app/features/route_meters/route_meters.dart';
import 'package:app/features/sync/sync.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const _HomePlaceholderScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(
          onAuthenticated: () => context.go('/'),
        ),
      ),
      GoRoute(
        path: '/route',
        builder: (context, state) => RouteMetersScreen(
          onSelectMeter: (meterId) => context.push('/reading/$meterId'),
        ),
      ),
      GoRoute(
        path: '/reading/:meterId',
        builder: (context, state) {
          final meterId =
              int.tryParse(state.pathParameters['meterId'] ?? '') ?? 0;
          return ReadingScreen(
            meterId: meterId,
            onNextMeter: () {
              final next = ref.read(routeMetersViewModelProvider).nextPendingMeter;
              if (next != null && next.meter.meterId != meterId) {
                context.pushReplacement('/reading/${next.meter.meterId}');
              } else if (context.canPop()) {
                context.pop();
              } else {
                context.go('/route');
              }
            },
            onViewList: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/route');
              }
            },
          );
        },
      ),
      GoRoute(
        path: '/settings/printer',
        builder: (context, state) => const PrinterSettingsScreen(),
      ),
      GoRoute(
        path: '/sync',
        builder: (context, state) => const SyncQueueScreen(),
      ),
    ],
  );
});

class WaterSmartBillApp extends ConsumerWidget {
  const WaterSmartBillApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'Water Smart Bill — Field Reader',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}

class _HomePlaceholderScreen extends StatelessWidget {
  const _HomePlaceholderScreen();

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('จดมิเตอร์น้ำ (Field Reader)'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: AppSpacing.lg),
            child: AppBadge(
              label: 'พร้อมใช้งาน',
              variant: AppBadgeVariant.info,
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Water Smart Bill MVP',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'ระบบจดมิเตอร์ประปาหมู่บ้านแบบ Offline-First พร้อมเชื่อมต่อเครื่องพิมพ์บลูทูธ',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: tokens.mutedForeground,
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
