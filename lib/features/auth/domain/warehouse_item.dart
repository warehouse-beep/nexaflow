class WarehouseItem {
  const WarehouseItem({
    required this.id,
    required this.skuBarcode,
    required this.name,
    required this.defaultUnit,
    this.createdBy,
    required this.createdAt,
  });

  final String id;
  final String skuBarcode;
  final String name;
  final String defaultUnit;
  final String? createdBy;
  final DateTime createdAt;

  factory WarehouseItem.fromJson(Map<String, dynamic> json) {
    return WarehouseItem(
      id: json['id'] as String,
      skuBarcode: json['sku_barcode'] as String,
      name: json['name'] as String,
      defaultUnit: json['default_unit'] as String,
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sku_barcode': skuBarcode,
      'name': name,
      'default_unit': defaultUnit,
      'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
