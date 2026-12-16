import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/constants/warehouse_categories.dart';
import '../data/warehouse_logs_repository.dart';
import '../domain/log_filter.dart';
import '../domain/warehouse_log.dart';

final warehouseLogsRepositoryProvider =
    Provider<WarehouseLogsRepository>((ref) {
  return WarehouseLogsRepository(SupabaseConfig.client);
});

final activityFeedStreamProvider = StreamProvider<List<WarehouseLog>>((ref) {
  final repo = ref.watch(warehouseLogsRepositoryProvider);
  return repo.watchRecentLogs();
});

final logFilterProvider = StateProvider<LogFilter>((ref) {
  return const LogFilter();
});

final filteredLogsProvider = Provider<AsyncValue<List<WarehouseLog>>>((ref) {
  final logsAsync = ref.watch(activityFeedStreamProvider);
  final filter = ref.watch(logFilterProvider);

  return logsAsync.whenData((logs) {
    final query = filter.searchQuery.trim().toLowerCase();

    return logs.where((log) {
      if (filter.mainCategory != null &&
          log.mainCategory != filter.mainCategory) {
        return false;
      }
      if (filter.subCategory != null && log.subCategory != filter.subCategory) {
        return false;
      }
      if (filter.movementType != null &&
          log.movementType != filter.movementType) {
        return false;
      }
      if (query.isNotEmpty) {
        final matchesItem = log.itemName.toLowerCase().contains(query);
        final matchesSku = log.itemSku.toLowerCase().contains(query);
        final matchesBatch =
            (log.batchNumber ?? '').toLowerCase().contains(query);
        final matchesRef =
            (log.referenceNo ?? '').toLowerCase().contains(query);
        final matchesEmployee =
            log.createdByName.toLowerCase().contains(query);
        final matchesOrder =
            (log.workOrderNumber ?? '').toLowerCase().contains(query);

        if (!matchesItem &&
            !matchesSku &&
            !matchesBatch &&
            !matchesRef &&
            !matchesEmployee &&
            !matchesOrder) {
          return false;
        }
      }
      return true;
    }).toList(growable: false);
  });
});

final exportLogsProvider = Provider<AsyncValue<List<WarehouseLog>>>((ref) {
  final logsAsync = ref.watch(activityFeedStreamProvider);
  return logsAsync.whenData((logs) {
    return logs
        .where((l) =>
            l.mainCategory == MainCategory.shipping &&
            l.subCategory == SubCategory.exporting)
        .toList(growable: false);
  });
});
