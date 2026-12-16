import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../activity_feed/presentation/activity_feed_providers.dart';
import '../../activity_feed/presentation/widgets/edit_warehouse_log_sheet.dart';
import '../../activity_feed/presentation/widgets/warehouse_log_card.dart';
import '../../auth/presentation/auth_providers.dart';
import 'shipping_providers.dart';
import 'widgets/create_work_order_sheet.dart';
import 'widgets/work_order_card.dart';

class ShippingDashboardScreen extends ConsumerStatefulWidget {
  const ShippingDashboardScreen({super.key});

  @override
  ConsumerState<ShippingDashboardScreen> createState() =>
      _ShippingDashboardScreenState();
}

class _ShippingDashboardScreenState
    extends ConsumerState<ShippingDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  WorkOrderStatus? _statusFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentUserProfileProvider);
    final canManageOrders = profile?.canManageWorkOrdersAndItems ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الشحن وأوامر الشغل'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: const [
            Tab(
              icon: Icon(Icons.assignment_turned_in_outlined),
              text: 'متابعة أوامر الشغل',
            ),
            Tab(
              icon: Icon(Icons.local_shipping_outlined),
              text: 'التصدير',
            ),
          ],
        ),
      ),
      floatingActionButton: _tabController.index == 0
          ? (canManageOrders
              ? FloatingActionButton.extended(
                  onPressed: () async {
                    final created = await CreateWorkOrderSheet.show(context);
                    if (created != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content:
                              Text('تم إنشاء أمر الشغل #${created.orderNumber}'),
                          backgroundColor: AppTheme.successColor,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('أمر شغل جديد'),
                )
              : null)
          : FloatingActionButton.extended(
              onPressed: () {
                context.go('/add-task?main=الشحن&sub=التصدير');
              },
              icon: const Icon(Icons.local_shipping_rounded),
              label: const Text('تسجيل تصدير'),
            ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _WorkOrdersTab(
            statusFilter: _statusFilter,
            onStatusChanged: (status) {
              setState(() => _statusFilter = status);
            },
          ),
          const _ExportLogsTab(),
        ],
      ),
    );
  }
}

class _WorkOrdersTab extends ConsumerWidget {
  const _WorkOrdersTab({
    required this.statusFilter,
    required this.onStatusChanged,
  });

  final WorkOrderStatus? statusFilter;
  final ValueChanged<WorkOrderStatus?> onStatusChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(workOrdersSummaryStreamProvider);

    return Column(
      children: [
        Container(
          color: Colors.white,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('الكل'),
                  selected: statusFilter == null,
                  onSelected: (_) => onStatusChanged(null),
                ),
                const SizedBox(width: 8),
                ...WorkOrderStatus.values.map((status) {
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(status.label),
                      selected: statusFilter == status,
                      onSelected: (_) => onStatusChanged(status),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ordersAsync.when(
            loading: () =>
                const AppLoadingView(message: 'جاري تحميل أوامر الشغل...'),
            error: (err, _) => AppErrorView(
              error: err,
              onRetry: () => ref.invalidate(workOrdersSummaryStreamProvider),
            ),
            data: (orders) {
              final filtered = statusFilter == null
                  ? orders
                  : orders
                      .where((o) => o.status == statusFilter)
                      .toList(growable: false);

              if (filtered.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.assignment_outlined,
                  title: 'لا توجد أوامر شغل',
                  subtitle:
                      'ستظهر هنا أوامر الشغل وإحصائيات التعبئة والتصدير لحظياً.',
                );
              }

              return RefreshIndicator(
                onRefresh: () async =>
                    ref.invalidate(workOrdersSummaryStreamProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final order = filtered[index];
                    return WorkOrderCard(
                      order: order,
                      onTap: () =>
                          context.push('/shipping/work-order/${order.id}'),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ExportLogsTab extends ConsumerWidget {
  const _ExportLogsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exportLogsAsync = ref.watch(exportLogsProvider);
    final profile = ref.watch(currentUserProfileProvider);

    return exportLogsAsync.when(
      loading: () => const AppLoadingView(message: 'جاري تحميل حركات التصدير...'),
      error: (err, _) => AppErrorView(
        error: err,
        onRetry: () => ref.invalidate(activityFeedStreamProvider),
      ),
      data: (logs) {
        if (logs.isEmpty) {
          return const EmptyStateView(
            icon: Icons.local_shipping_outlined,
            title: 'لا توجد حركات تصدير مسجلة',
            subtitle: 'اضغط على زر "تسجيل تصدير" بالأسفل لإضافة حركة تصدير جديدة.',
          );
        }

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(activityFeedStreamProvider),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final log = logs[index];
              final canEdit =
                  profile != null && profile.canEditLog(log.createdBy);
              return WarehouseLogCard(
                log: log,
                onWorkOrderTap: log.workOrderId == null
                    ? null
                    : () =>
                        context.push('/shipping/work-order/${log.workOrderId}'),
                onEdit: canEdit
                    ? () => EditWarehouseLogSheet.show(context, log: log)
                    : null,
              );
            },
          ),
        );
      },
    );
  }
}
