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
    initialLocation: '/route',
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => '/route',
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(
          onAuthenticated: () => context.go('/route'),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AppBottomNavShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/route',
                builder: (context, state) => RouteMetersScreen(
                  onSelectMeter: (meterId) => context.push('/reading/$meterId'),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sync',
                builder: (context, state) => const SyncQueueScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings/printer',
                builder: (context, state) => const PrinterSettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reading/:meterId',
        builder: (context, state) {
          final meterId =
              int.tryParse(state.pathParameters['meterId'] ?? '') ?? 0;
          return ReadingScreen(
            meterId: meterId,
            onNextMeter: () {
              final next =
                  ref.read(routeMetersViewModelProvider).nextPendingMeter;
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

class _AppBottomNavShell extends ConsumerWidget {
  const _AppBottomNavShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(syncQueueReadingsProvider);
    final pendingCount = queueAsync.maybeWhen(
      data: (items) => items
          .where(
            (r) =>
                r.syncStatus == 'pending' ||
                r.syncStatus == 'syncing' ||
                r.syncStatus == 'failed',
          )
          .length,
      orElse: () => 0,
    );

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        key: const ValueKey('app_bottom_nav'),
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.water_drop_outlined),
            selectedIcon: Icon(Icons.water_drop),
            label: 'จดมิเตอร์',
          ),
          NavigationDestination(
            icon: Badge.count(
              count: pendingCount,
              isLabelVisible: pendingCount > 0,
              child: const Icon(Icons.sync_outlined),
            ),
            selectedIcon: Badge.count(
              count: pendingCount,
              isLabelVisible: pendingCount > 0,
              child: const Icon(Icons.sync),
            ),
            label: 'คิว/ซิงค์',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'ตั้งค่า',
          ),
        ],
      ),
    );
  }
}
