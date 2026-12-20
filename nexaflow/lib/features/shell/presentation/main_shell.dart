import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../engagement/presentation/engagement_providers.dart';
import '../../updates/presentation/widgets/app_update_widgets.dart';

class _NavTabItem {
  const _NavTabItem({
    required this.branchIndex,
    required this.screenKey,
    required this.destination,
  });

  final int branchIndex;
  final String screenKey;
  final NavigationDestination destination;
}

class MainShell extends ConsumerWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentUserProfileProvider);
    final isAdmin = profile?.role == UserRole.admin;
    final canViewReports = profile?.canAccessReports ?? false;
    final canAddTasks = profile?.canAddWarehouseTasks ?? true;
    final compactLabels =
        MediaQuery.sizeOf(context).width < 460 && isAdmin && canViewReports;

    final tabs = <_NavTabItem>[
      _NavTabItem(
        branchIndex: 0,
        screenKey: 'feed',
        destination: NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          selectedIcon: const Icon(Icons.receipt_long_rounded),
          label: compactLabels ? 'السجل' : 'السجل العام',
        ),
      ),
      if (canAddTasks)
        _NavTabItem(
          branchIndex: 1,
          screenKey: 'add_task',
          destination: NavigationDestination(
            icon: const Icon(Icons.add_circle_outline_rounded),
            selectedIcon: const Icon(Icons.add_circle_rounded),
            label: compactLabels ? 'مهمة' : 'تسجيل مهمة',
          ),
        ),
      _NavTabItem(
        branchIndex: 2,
        screenKey: 'shipping',
        destination: NavigationDestination(
          icon: const Icon(Icons.local_shipping_outlined),
          selectedIcon: const Icon(Icons.local_shipping_rounded),
          label: compactLabels ? 'الشحن' : 'الشحن والأوامر',
        ),
      ),
      _NavTabItem(
        branchIndex: 3,
        screenKey: 'items',
        destination: NavigationDestination(
          icon: const Icon(Icons.inventory_2_outlined),
          selectedIcon: const Icon(Icons.inventory_2_rounded),
          label: compactLabels ? 'الأصناف' : 'الأصناف وحسابي',
        ),
      ),
      if (canViewReports)
        _NavTabItem(
          branchIndex: 4,
          screenKey: 'reports',
          destination: NavigationDestination(
            icon: const Icon(Icons.assessment_outlined),
            selectedIcon: const Icon(Icons.assessment_rounded),
            label: compactLabels ? 'الأرصدة' : 'الأرصدة والتقارير',
          ),
        ),
      if (isAdmin)
        const _NavTabItem(
          branchIndex: 5,
          screenKey: 'studio',
          destination: NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'الاستديو',
          ),
        ),
    ];

    final foundIndex = tabs.indexWhere(
      (t) => t.branchIndex == navigationShell.currentIndex,
    );
    final selectedIdx = foundIndex >= 0 ? foundIndex : 0;

    return AppUpdateListener(
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIdx,
          onDestinationSelected: (visibleIndex) {
            final target = tabs[visibleIndex];
            ref.read(activityTrackerProvider).trackScreenView(target.screenKey);
            navigationShell.goBranch(
              target.branchIndex,
              initialLocation: target.branchIndex == navigationShell.currentIndex,
            );
          },
          destinations: tabs.map((t) => t.destination).toList(growable: false),
        ),
      ),
    );
  }
}
