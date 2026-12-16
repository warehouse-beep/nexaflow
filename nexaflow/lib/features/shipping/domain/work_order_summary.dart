import '../../../core/constants/warehouse_categories.dart';

class WorkOrderSummary {
  const WorkOrderSummary({
    required this.id,
    required this.orderNumber,
    required this.clientName,
    required this.targetItemId,
    required this.itemName,
    required this.itemSku,
    required this.targetQuantity,
    required this.unit,
    required this.status,
    this.notes,
    this.customData = const {},
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    required this.updatedAt,
    required this.totalIssued,
    required this.totalReceived,
    required this.totalExported,
    required this.remainingQty,
    required this.progressPercentage,
  });

  final String id;
  final String orderNumber;
  final String clientName;
  final String targetItemId;
  final String itemName;
  final String itemSku;
  final double targetQuantity;
  final String unit;
  final WorkOrderStatus status;
  final String? notes;
  final Map<String, dynamic> customData;
  final String createdBy;
  final String createdByName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double totalIssued;
  final double totalReceived;
  final double totalExported;
  final double remainingQty;
  final double progressPercentage;

  double get progressFraction => (progressPercentage / 100).clamp(0.0, 1.0);

  factory WorkOrderSummary.fromJson(Map<String, dynamic> json) {
    final rawCustom = json['custom_data'];
    return WorkOrderSummary(
      id: json['id'] as String,
      orderNumber: json['order_number'] as String,
      clientName: json['client_name'] as String,
      targetItemId: json['target_item_id'] as String,
      itemName: json['item_name'] as String,
      itemSku: json['item_sku'] as String,
      targetQuantity: (json['target_quantity'] as num).toDouble(),
      unit: json['unit'] as String,
      status: WorkOrderStatus.fromDb(json['status'] as String),
      notes: json['notes'] as String?,
      customData: rawCustom is Map
          ? Map<String, dynamic>.from(rawCustom)
          : const {},
      createdBy: json['created_by'] as String,
      createdByName: json['created_by_name'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      totalIssued: (json['total_issued'] as num).toDouble(),
      totalReceived: (json['total_received'] as num).toDouble(),
      totalExported: (json['total_exported'] as num).toDouble(),
      remainingQty: (json['remaining_qty'] as num).toDouble(),
      progressPercentage: (json['progress_percentage'] as num).toDouble(),
    );
  }
}
