import 'dart:async';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/utils/image_compressor.dart';
import '../domain/warehouse_log.dart';

class WarehouseLogsRepository {
  WarehouseLogsRepository(this._client);

  final SupabaseClient _client;

  Future<List<WarehouseLog>> fetchRecentLogs({int limit = 150}) async {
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
          .order('created_at', ascending: false)
          .limit(limit);

      return rows
          .map<WarehouseLog>((row) => WarehouseLog.fromJson(row))
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Stream<List<WarehouseLog>> watchRecentLogs({int limit = 150}) {
    late StreamController<List<WarehouseLog>> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      try {
        final logs = await fetchRecentLogs(limit: limit);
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
            'warehouse_logs_rt_${DateTime.now().microsecondsSinceEpoch}';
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

  Future<WarehouseLog> createLog({
    required MainCategory mainCategory,
    required SubCategory subCategory,
    required MovementType movementType,
    required String itemId,
    required double quantity,
    required String unit,
    String? workOrderId,
    String? batchNumber,
    String? referenceNo,
    String? fromWarehouse,
    String? toWarehouse,
    String? notes,
    Map<String, dynamic> customData = const {},
    DateTime? createdAt,
    XFile? imageFile,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('يجب تسجيل الدخول لتسجيل الحركات.');
    }

    if (quantity <= 0) {
      throw const AppException('يجب أن تكون الكمية أكبر من صفر.');
    }

    final allowedMovements =
        WarehouseHierarchy.movementTypesFor(mainCategory, subCategory);
    if (!allowedMovements.contains(movementType)) {
      throw const AppException(
        'نوع الحركة غير متوافق مع القسم الرئيسي والفرعي المختارين.',
      );
    }

    final isTransfer = subCategory == SubCategory.transfer;
    final normFrom = fromWarehouse?.trim();
    final normTo = toWarehouse?.trim();
    if (isTransfer) {
      if (normFrom == null || normFrom.isEmpty || normTo == null || normTo.isEmpty) {
        throw const AppException('يرجى تحديد مخزن التحويل منه ومخزن التحويل إليه.');
      }
      if (normFrom == normTo) {
        throw const AppException('لا يمكن أن يكون «محوّل من» و«محوّل إلى» نفس المخزن.');
      }
    }

    final normalizedWorkOrderId =
        WarehouseHierarchy.supportsWorkOrder(mainCategory, subCategory)
            ? workOrderId
            : null;

    try {
      String? uploadedImageUrl;
      if (imageFile != null) {
        final compressedBytes =
            await ImageCompressor.compressToMax80Kb(imageFile);
        final objectPath =
            '${user.id}/${DateTime.now().millisecondsSinceEpoch}.jpg';

        await _client.storage
            .from(AppConstants.storageBucketWarehouseImages)
            .uploadBinary(
              objectPath,
              compressedBytes,
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: false,
              ),
            );

        uploadedImageUrl = _client.storage
            .from(AppConstants.storageBucketWarehouseImages)
            .getPublicUrl(objectPath);
      }

      final inserted = await _client
          .from('warehouse_logs')
          .insert({
            'main_category': mainCategory.label,
            'sub_category': subCategory.label,
            'movement_type': movementType.label,
            'work_order_id': normalizedWorkOrderId,
            'item_id': itemId,
            'quantity': quantity,
            'unit': unit.trim(),
            'batch_number':
                batchNumber?.trim().isEmpty == true ? null : batchNumber?.trim(),
            'reference_no':
                referenceNo?.trim().isEmpty == true ? null : referenceNo?.trim(),
            'from_warehouse': isTransfer ? normFrom : null,
            'to_warehouse': isTransfer ? normTo : null,
            'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
            'custom_data': customData,
            'image_url': uploadedImageUrl,
            'created_by': user.id,
            if (createdAt != null)
              'created_at': createdAt.toUtc().toIso8601String(),
          })
          .select('''
            *,
            items!inner(name, sku_barcode),
            profiles!warehouse_logs_created_by_fkey(full_name, employee_code),
            updated_by_profile:profiles!warehouse_logs_updated_by_fkey(full_name),
            work_orders(order_number, client_name)
          ''')
          .single();

      return WarehouseLog.fromJson(inserted);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WarehouseLog> updateLog({
    required String logId,
    required MainCategory mainCategory,
    required SubCategory subCategory,
    required MovementType movementType,
    required String itemId,
    required double quantity,
    required String unit,
    String? workOrderId,
    String? batchNumber,
    String? referenceNo,
    String? fromWarehouse,
    String? toWarehouse,
    String? notes,
    Map<String, dynamic> customData = const {},
    DateTime? createdAt,
    String? existingImageUrl,
    XFile? newImageFile,
    bool removeImage = false,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('يجب تسجيل الدخول لتعديل الحركات.');
    }

    if (quantity <= 0) {
      throw const AppException('يجب أن تكون الكمية أكبر من صفر.');
    }

    final allowedMovements =
        WarehouseHierarchy.movementTypesFor(mainCategory, subCategory);
    if (!allowedMovements.contains(movementType)) {
      throw const AppException(
        'نوع الحركة غير متوافق مع القسم الرئيسي والفرعي المختارين.',
      );
    }

    final isTransfer = subCategory == SubCategory.transfer;
    final normFrom = fromWarehouse?.trim();
    final normTo = toWarehouse?.trim();
    if (isTransfer) {
      if (normFrom == null || normFrom.isEmpty || normTo == null || normTo.isEmpty) {
        throw const AppException('يرجى تحديد مخزن التحويل منه ومخزن التحويل إليه.');
      }
      if (normFrom == normTo) {
        throw const AppException('لا يمكن أن يكون «محوّل من» و«محوّل إلى» نفس المخزن.');
      }
    }

    final normalizedWorkOrderId =
        WarehouseHierarchy.supportsWorkOrder(mainCategory, subCategory)
            ? workOrderId
            : null;

    try {
      String? finalImageUrl = removeImage ? null : existingImageUrl;
      if (newImageFile != null) {
        final compressedBytes =
            await ImageCompressor.compressToMax80Kb(newImageFile);
        final objectPath =
            '${user.id}/${DateTime.now().millisecondsSinceEpoch}.jpg';

        await _client.storage
            .from(AppConstants.storageBucketWarehouseImages)
            .uploadBinary(
              objectPath,
              compressedBytes,
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: false,
              ),
            );

        finalImageUrl = _client.storage
            .from(AppConstants.storageBucketWarehouseImages)
            .getPublicUrl(objectPath);
      }

      final updated = await _client
          .from('warehouse_logs')
          .update({
            'main_category': mainCategory.label,
            'sub_category': subCategory.label,
            'movement_type': movementType.label,
            'work_order_id': normalizedWorkOrderId,
            'item_id': itemId,
            'quantity': quantity,
            'unit': unit.trim(),
            'batch_number':
                batchNumber?.trim().isEmpty == true ? null : batchNumber?.trim(),
            'reference_no':
                referenceNo?.trim().isEmpty == true ? null : referenceNo?.trim(),
            'from_warehouse': isTransfer ? normFrom : null,
            'to_warehouse': isTransfer ? normTo : null,
            'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
            'custom_data': customData,
            'image_url': finalImageUrl,
            if (createdAt != null)
              'created_at': createdAt.toUtc().toIso8601String(),
          })
          .eq('id', logId)
          .select('''
            *,
            items!inner(name, sku_barcode),
            profiles!warehouse_logs_created_by_fkey(full_name, employee_code),
            updated_by_profile:profiles!warehouse_logs_updated_by_fkey(full_name),
            work_orders(order_number, client_name)
          ''')
          .single();

      return WarehouseLog.fromJson(updated);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> deleteLog(String logId) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('يجب تسجيل الدخول لحذف الحركات.');
    }

    try {
      final deleted = await _client
          .from('warehouse_logs')
          .delete()
          .eq('id', logId)
          .select('id')
          .maybeSingle();

      if (deleted == null) {
        throw const AppException(
          'تعذر حذف الحركة: لا تملك صلاحية الحذف أو أن الحركة غير موجودة.',
        );
      }
    } catch (error) {
      if (error is AppException) rethrow;
      throw SupabaseErrorMapper.map(error);
    }
  }
}
