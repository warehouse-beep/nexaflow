import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../activity_feed/domain/warehouse_log.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_summary.dart';

final workOrdersRepositoryProvider = Provider<WorkOrdersRepository>((ref) {
  return WorkOrdersRepository(SupabaseConfig.client);
});

final workOrdersSummaryStreamProvider =
    StreamProvider<List<WorkOrderSummary>>((ref) {
  final repo = ref.watch(workOrdersRepositoryProvider);
  return repo.watchWorkOrdersSummary();
});

final openWorkOrdersProvider =
    FutureProvider.family<List<WorkOrderSummary>, bool>((ref, forExport) async {
  final repo = ref.watch(workOrdersRepositoryProvider);
  return repo.fetchOpenWorkOrders(forExport: forExport);
});

final workOrderDetailStreamProvider =
    StreamProvider.family<WorkOrderSummary, String>((ref, workOrderId) {
  final repo = ref.watch(workOrdersRepositoryProvider);
  return repo.watchWorkOrderById(workOrderId);
});

final workOrderTimelineStreamProvider =
    StreamProvider.family<List<WarehouseLog>, String>((ref, workOrderId) {
  final repo = ref.watch(workOrdersRepositoryProvider);
  return repo.watchWorkOrderTimeline(workOrderId);
});
