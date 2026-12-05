import 'package:app/features/auth/auth.dart';
import 'package:app/features/bootstrap/bootstrap.dart';
import 'package:app/features/printing/printing.dart';
import 'package:app/features/reading/reading.dart';
import 'package:app/features/route_meters/route_meters.dart';
import 'package:app/features/sync/sync.dart';
import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Enforces Login-First + 6-digit PIN gate on startup.
/// Enabled in `main.dart` for all real app launches; defaults to `false` so
/// isolated GoRouter screen tests can mount `/route` directly without platform
/// secure-storage channels.
final requireAuthOnStartProvider = Provider<bool>((ref) => false);

final appRouterProvider = Provider<GoRouter>((ref) {
  final requireAuth = ref.watch(requireAuthOnStartProvider);
  final initial = requireAuth ? '/login' : '/route';

  return GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => initial,
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(
          onAuthenticated: () async {
            // Register this device as the sole active session on the backend
            // (revoking any previous device's JWT immediately).
            try {
              await ref
                  .read(apiDioProvider)
                  .post<dynamic>('/api/v1/auth/sessions/register');
            } catch (_) {
              // Best-effort if offline/unreachable; next API call will enforce.
            }
            final pinStatus =
                await ref.read(pinControllerProvider.notifier).checkStatus();
            if (!context.mounted) return;
            if (pinStatus == PinStatus.notSet) {
              context.go('/pin/setup');
            } else {
              context.go('/route');
            }
          },
        ),
      ),
      GoRoute(
        path: '/pin/setup',
        builder: (context, state) => PinSetupScreen(
          onCompleted: () => context.go('/route'),
        ),
      ),
      GoRoute(
        path: '/pin/unlock',
        builder: (context, state) => PinLockScreen(
          onUnlocked: () async {
            // Verify single-device session on unlock (non-blocking if offline).
            try {
              await ref
                  .read(apiDioProvider)
                  .get<dynamic>('/api/v1/auth/sessions/verify');
            } catch (_) {
              // If 401 SESSION_REVOKED_OTHER_DEVICE, AuthInterceptor already
              // called forceLogout() and the auth listener redirects to /login.
            }
            if (!context.mounted) return;
            if (ref.read(authControllerProvider) is AuthAuthenticated) {
              context.go('/route');
            }
          },
          onForceRelogin: (message) async {
            await ref
                .read(authControllerProvider.notifier)
                .forceLogout(reason: message);
            if (context.mounted) {
              context.go('/login');
            }
          },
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

class WaterSmartBillApp extends ConsumerStatefulWidget {
  const WaterSmartBillApp({super.key});

  @override
  ConsumerState<WaterSmartBillApp> createState() => _WaterSmartBillAppState();
}

class _WaterSmartBillAppState extends ConsumerState<WaterSmartBillApp>
    with WidgetsBindingObserver {
  bool _startupChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreAndRoute();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _restoreAndRoute() async {
    if (_startupChecked || !mounted) return;
    _startupChecked = true;
    if (!ref.read(requireAuthOnStartProvider)) return;

    await ref.read(authControllerProvider.notifier).restoreSession();
    if (!mounted) return;
    final authState = ref.read(authControllerProvider);
    final router = ref.read(appRouterProvider);

    if (authState is AuthAuthenticated) {
      final pinStatus =
          await ref.read(pinControllerProvider.notifier).checkStatus();
      if (!mounted) return;
      if (pinStatus == PinStatus.locked) {
        router.go('/pin/unlock');
      } else if (pinStatus == PinStatus.notSet) {
        router.go('/pin/setup');
      } else {
        router.go('/route');
      }
    } else {
      router.go('/login');
    }
  }

  Future<void> _verifySessionOnResume() async {
    try {
      await ref
          .read(apiDioProvider)
          .get<dynamic>('/api/v1/auth/sessions/verify');
    } catch (_) {
      // Offline errors ignored; 401 SESSION_REVOKED_OTHER_DEVICE is handled
      // by AuthInterceptor -> forceLogout().
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ref.read(requireAuthOnStartProvider) &&
        ref.read(authControllerProvider) is AuthAuthenticated) {
      // Approach 2 single-device enforcement: verify active session on resume.
      _verifySessionOnResume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final requireAuth = ref.watch(requireAuthOnStartProvider);

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (requireAuth &&
          previous is AuthAuthenticated &&
          next is AuthUnauthenticated) {
        router.go('/login');
      }
    });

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
