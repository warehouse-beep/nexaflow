import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/activity_feed/presentation/activity_feed_screen.dart';
import '../../features/admin_studio/presentation/admin_studio_screen.dart';
import '../../features/arena/presentation/arena_lobby_screen.dart';
import '../../features/auth/presentation/auth_providers.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/engagement/presentation/warehouse_employee_screen.dart';
import '../../features/engagement/presentation/widgets/consolidated_report_tab.dart';
import '../../features/engagement/presentation/widgets/user_engagement_tab.dart';
import '../../features/items/presentation/items_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/shell/presentation/main_shell.dart';
import '../../features/shipping/presentation/shipping_dashboard_screen.dart';
import '../../features/shipping/presentation/work_order_details_screen.dart';
import '../../features/task_wizard/presentation/add_task_wizard_screen.dart';
import '../../features/wallet/presentation/employee_wallet_screen.dart';
import '../../features/wallet/presentation/shared_wallet_report_screen.dart';
import '../../features/wallet/presentation/wallet_reports_screen.dart';
import '../constants/warehouse_categories.dart';
import '../widgets/app_loading_view.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this._ref) {
    _sub = _ref.listen(authControllerProvider, (_, __) {
      notifyListeners();
    });
  }

  final Ref _ref;
  late final ProviderSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/feed',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;

      // السماح بفتح رابط مشاركة التقرير المؤقت بدون تسجيل دخول
      if (location.startsWith('/shared-wallet-report/')) {
        return null;
      }

      final authState = ref.read(authControllerProvider);

      if (authState.isLoading) {
        return location == '/splash' ? null : '/splash';
      }

      final profile = authState.valueOrNull;
      final isAuthenticated = profile != null && profile.isActive;

      if (!isAuthenticated) {
        return location == '/login' ? null : '/login';
      }

      // عزل حسابات «فرد مخزن (محفظة فقط)» في صفحة محفظتهم فقط
      if (profile.isWalletOnly) {
        return location == '/wallet' ? null : '/wallet';
      }

      if (location == '/login' || location == '/splash') {
        return '/feed';
      }

      if (location.startsWith('/reports') && !profile.canAccessReports) {
        return '/feed';
      }

      if (location.startsWith('/studio') && profile.role != UserRole.admin) {
        return '/feed';
      }

      if (location.startsWith('/consolidated-report') &&
          !profile.canAccessConsolidatedReport) {
        return '/feed';
      }

      if (location.startsWith('/team-engagement') &&
          !profile.canAccessTeamEngagement) {
        return '/feed';
      }

      if (location.startsWith('/add-task') && !profile.canAddWarehouseTasks) {
        return '/feed';
      }

      if (location == '/wallet' && !profile.canUseWallet) {
        return '/feed';
      }

      if (location.startsWith('/wallet-reports') &&
          !profile.canAccessWalletReports) {
        return profile.canUseWallet ? '/wallet' : '/feed';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const Scaffold(
          body: AppLoadingView(message: 'جاري التحقق من الجلسة...'),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/shared-wallet-report/:token',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => SharedWalletReportScreen(
          token: state.pathParameters['token'] ?? '',
        ),
      ),
      GoRoute(
        path: '/consolidated-report',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ConsolidatedReportScreen(),
      ),
      GoRoute(
        path: '/team-engagement',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const UserEngagementScreen(),
      ),
      GoRoute(
        path: '/my-analytics',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const WarehouseEmployeeScreen(),
      ),
      GoRoute(
        path: '/wallet',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const EmployeeWalletScreen(),
      ),
      GoRoute(
        path: '/wallet-reports',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const WalletReportsScreen(),
      ),
      GoRoute(
        path: '/arena',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ArenaLobbyScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/feed',
                builder: (context, state) => const ActivityFeedScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/add-task',
                builder: (context, state) => AddTaskWizardScreen(
                  initialMain: state.uri.queryParameters['main'],
                  initialSub: state.uri.queryParameters['sub'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/shipping',
                builder: (context, state) => const ShippingDashboardScreen(),
                routes: [
                  GoRoute(
                    path: 'work-order/:id',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) {
                      final workOrderId = state.pathParameters['id']!;
                      return WorkOrderDetailsScreen(workOrderId: workOrderId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/items',
                builder: (context, state) => const ItemsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/studio',
                builder: (context, state) => const AdminStudioScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
