import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../activity_feed/domain/warehouse_log.dart';
import '../domain/work_order_summary.dart';

class WorkOrdersRepository {
  WorkOrdersRepository(this._client);

  final SupabaseClient _client;

  Future<List<WorkOrderSummary>> fetchWorkOrdersSummary({
    WorkOrderStatus? statusFilter,
  }) async {
    try {
      var query = _client.from('work_orders_summary').select();

      if (statusFilter != null) {
        query = query.eq('status', statusFilter.dbValue);
      }

      final rows = await query.order('created_at', ascending: false);
      return rows
          .map<WorkOrderSummary>((row) => WorkOrderSummary.fromJson(row))
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<List<WorkOrderSummary>> fetchOpenWorkOrders({
    required bool forExport,
  }) async {
    try {
      final allowedStatuses = forExport
          ? [
              WorkOrderStatus.pending.dbValue,
              WorkOrderStatus.inProgress.dbValue,
              WorkOrderStatus.readyForExport.dbValue,
            ]
          : [
              WorkOrderStatus.pending.dbValue,
              WorkOrderStatus.inProgress.dbValue,
            ];

      final rows = await _client
          .from('work_orders_summary')
          .select()
          .inFilter('status', allowedStatuses)
          .order('created_at', ascending: false);

      return rows
          .map<WorkOrderSummary>((row) => WorkOrderSummary.fromJson(row))
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WorkOrderSummary> fetchWorkOrderById(String workOrderId) async {
    try {
      final row = await _client
          .from('work_orders_summary')
          .select()
          .eq('id', workOrderId)
          .single();

      return WorkOrderSummary.fromJson(row);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Stream<List<WorkOrderSummary>> watchWorkOrdersSummary() {
    late StreamController<List<WorkOrderSummary>> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      try {
        final items = await fetchWorkOrdersSummary();
        if (!controller.isClosed) {
          controller.add(items);
        }
      } catch (error) {
        if (!controller.isClosed) {
          controller.addError(SupabaseErrorMapper.map(error));
        }
      }
    }

    controller = StreamController<List<WorkOrderSummary>>(
      onListen: () {
        reload();
        final channelName =
            'work_orders_summary_rt_${DateTime.now().microsecondsSinceEpoch}';
        channel = _client
            .channel(channelName)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'work_orders',
              callback: (_) => reload(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'warehouse_logs',
              callback: (_) => reload(),
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel != null) {
          await _client.removeChannel(channel!);
        }
        await controller.close();
      },
    );

    return controller.stream;
  }

  Stream<WorkOrderSummary> watchWorkOrderById(String workOrderId) {
    late StreamController<WorkOrderSummary> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      try {
        final order = await fetchWorkOrderById(workOrderId);
        if (!controller.isClosed) {
          controller.add(order);
        }
      } catch (error) {
        if (!controller.isClosed) {
          controller.addError(SupabaseErrorMapper.map(error));
        }
      }
    }

    controller = StreamController<WorkOrderSummary>(
      onListen: () {
        reload();
        final channelName =
            'wo_detail_${workOrderId}_${DateTime.now().microsecondsSinceEpoch}';
        channel = _client
            .channel(channelName)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'work_orders',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id',
                value: workOrderId,
              ),
              callback: (_) => reload(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'warehouse_logs',
              callback: (_) => reload(),
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel != null) {
          await _client.removeChannel(channel!);
        }
        await controller.close();
      },
    );

    return controller.stream;
  }

  Future<List<WarehouseLog>> fetchWorkOrderTimeline(String workOrderId) async {
    try {
      final rows = await _client
          .from('warehouse_logs')
          .select('''
            *,
            items!inner(name, sku_barcode),
            profiles!warehouse_logs_created_by_fkey(full_name, employee_code),
            updated_by_profile:profiles!warehouse_logs_updated_by_fkey(full_name),
            work_orders(order_number, client_name)
          ''')
          .eq('work_order_id', workOrderId)
          .order('created_at', ascending: false);

      return rows
          .map<WarehouseLog>((row) => WarehouseLog.fromJson(row))
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Stream<List<WarehouseLog>> watchWorkOrderTimeline(String workOrderId) {
    late StreamController<List<WarehouseLog>> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      try {
        final logs = await fetchWorkOrderTimeline(workOrderId);
        if (!controller.isClosed) {
          controller.add(logs);
        }
      } catch (error) {
        if (!controller.isClosed) {
          controller.addError(SupabaseErrorMapper.map(error));
        }
      }
    }

    controller = StreamController<List<WarehouseLog>>(
      onListen: () {
        reload();
        final channelName =
            'wo_timeline_${workOrderId}_${DateTime.now().microsecondsSinceEpoch}';
        channel = _client
            .channel(channelName)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'warehouse_logs',
              callback: (_) => reload(),
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel != null) {
          await _client.removeChannel(channel!);
        }
        await controller.close();
      },
    );

    return controller.stream;
  }

  Future<WorkOrderSummary> createWorkOrder({
    required String orderNumber,
    required String clientName,
    required String targetItemId,
    required double targetQuantity,
    required String unit,
    String? notes,
    Map<String, dynamic> customData = const {},
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('يجب تسجيل الدخول أولاً.');
    }
    if (targetQuantity <= 0) {
      throw const AppException('يجب أن تكون الكمية المطلوبة أكبر من صفر.');
    }

    try {
      final inserted = await _client
          .from('work_orders')
          .insert({
            'order_number': orderNumber.trim(),
            'client_name': clientName.trim(),
            'target_item_id': targetItemId,
            'target_quantity': targetQuantity,
            'unit': unit.trim(),
            'status': WorkOrderStatus.pending.dbValue,
            'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
            'custom_data': customData,
            'created_by': user.id,
          })
          .select('id')
          .single();

      return fetchWorkOrderById(inserted['id'] as String);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> updateWorkOrderStatus({
    required String workOrderId,
    required WorkOrderStatus status,
  }) async {
    try {
      await _client
          .from('work_orders')
          .update({'status': status.dbValue})
          .eq('id', workOrderId);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }
}
