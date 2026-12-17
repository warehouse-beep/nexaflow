import '../../../core/constants/warehouse_categories.dart';

class WarehouseLog {
  const WarehouseLog({
    required this.id,
    required this.mainCategory,
    required this.subCategory,
    required this.movementType,
    this.workOrderId,
    this.workOrderNumber,
    this.workOrderClientName,
    required this.itemId,
    required this.itemName,
    required this.itemSku,
    required this.quantity,
    required this.unit,
    this.batchNumber,
    this.referenceNo,
    this.fromWarehouse,
    this.toWarehouse,
    this.notes,
    this.customData = const {},
    this.imageUrl,
    required this.createdBy,
    required this.createdByName,
    required this.createdByCode,
    required this.createdAt,
    this.updatedAt,
    this.updatedByName,
  });

  final String id;
  final MainCategory mainCategory;
  final SubCategory subCategory;
  final MovementType movementType;
  final String? workOrderId;
  final String? workOrderNumber;
  final String? workOrderClientName;
  final String itemId;
  final String itemName;
  final String itemSku;
  final double quantity;
  final String unit;
  final String? batchNumber;
  final String? referenceNo;
  final String? fromWarehouse;
  final String? toWarehouse;
  final String? notes;
  final Map<String, dynamic> customData;
  final String? imageUrl;
  final String createdBy;
  final String createdByName;
  final String createdByCode;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? updatedByName;

  String get fullPathLabel =>
      '${mainCategory.label} > ${subCategory.label} > ${movementType.label}';

  factory WarehouseLog.fromJson(Map<String, dynamic> json) {
    final itemMap = json['items'] as Map<String, dynamic>?;
    final profileMap = json['profiles'] as Map<String, dynamic>?;
    final updatedByMap = json['updated_by_profile'] as Map<String, dynamic>?;
    final workOrderMap = json['work_orders'] as Map<String, dynamic>?;
    final rawCustom = json['custom_data'];

    return WarehouseLog(
      id: json['id'] as String,
      mainCategory: MainCategory.fromValue(json['main_category'] as String),
      subCategory: SubCategory.fromValue(json['sub_category'] as String),
      movementType: MovementType.fromValue(json['movement_type'] as String),
      workOrderId: json['work_order_id'] as String?,
      workOrderNumber: workOrderMap?['order_number'] as String?,
      workOrderClientName: workOrderMap?['client_name'] as String?,
      itemId: json['item_id'] as String,
      itemName: itemMap?['name'] as String? ?? 'صنف غير معروف',
      itemSku: itemMap?['sku_barcode'] as String? ?? '-',
      quantity: (json['quantity'] as num).toDouble(),
      unit: json['unit'] as String,
      batchNumber: json['batch_number'] as String?,
      referenceNo: json['reference_no'] as String?,
      fromWarehouse: json['from_warehouse'] as String?,
      toWarehouse: json['to_warehouse'] as String?,
      notes: json['notes'] as String?,
      customData: rawCustom is Map
          ? Map<String, dynamic>.from(rawCustom)
          : const {},
      imageUrl: json['image_url'] as String?,
      createdBy: json['created_by'] as String,
      createdByName: profileMap?['full_name'] as String? ?? 'موظف',
      createdByCode: profileMap?['employee_code'] as String? ?? '-',
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
      updatedByName: updatedByMap?['full_name'] as String?,
    );
  }
}
