import '../../../core/constants/warehouse_categories.dart';

enum FieldTargetEntity {
  warehouseLog('warehouse_log', 'حركات الأقسام'),
  workOrder('work_order', 'أوامر الشغل'),
  item('item', 'دليل الأصناف');

  const FieldTargetEntity(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static FieldTargetEntity fromDb(String value) {
    return FieldTargetEntity.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => FieldTargetEntity.warehouseLog,
    );
  }
}

enum CustomFieldType {
  text('text', 'نص'),
  number('number', 'رقم'),
  dropdown('dropdown', 'قائمة منسدلة'),
  boolean('boolean', 'نعم / لا'),
  date('date', 'تاريخ');

  const CustomFieldType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static CustomFieldType fromDb(String value) {
    return CustomFieldType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => CustomFieldType.text,
    );
  }
}

class CustomFieldDefinition {
  const CustomFieldDefinition({
    required this.id,
    required this.targetEntity,
    required this.fieldKey,
    required this.label,
    required this.fieldType,
    required this.options,
    required this.isRequired,
    required this.isActive,
    this.appliesToMainCategory,
    this.appliesToSubCategory,
    this.appliesToMovementType,
    this.placeholder,
    required this.sortOrder,
  });

  final String id;
  final FieldTargetEntity targetEntity;
  final String fieldKey;
  final String label;
  final CustomFieldType fieldType;
  final List<String> options;
  final bool isRequired;
  final bool isActive;
  final String? appliesToMainCategory;
  final String? appliesToSubCategory;
  final String? appliesToMovementType;
  final String? placeholder;
  final int sortOrder;

  bool matchesContext({
    MainCategory? mainCategory,
    SubCategory? subCategory,
    MovementType? movementType,
  }) {
    if (!isActive) return false;
    if (targetEntity != FieldTargetEntity.warehouseLog) return true;
    if (appliesToMainCategory != null &&
        appliesToMainCategory != mainCategory?.label) {
      return false;
    }
    if (appliesToSubCategory != null &&
        appliesToSubCategory != subCategory?.label) {
      return false;
    }
    if (appliesToMovementType != null &&
        appliesToMovementType != movementType?.label) {
      return false;
    }
    return true;
  }

  factory CustomFieldDefinition.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final parsedOptions = rawOptions is List
        ? rawOptions.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    return CustomFieldDefinition(
      id: json['id'] as String,
      targetEntity: FieldTargetEntity.fromDb(json['target_entity'] as String),
      fieldKey: json['field_key'] as String,
      label: json['label'] as String,
      fieldType: CustomFieldType.fromDb(json['field_type'] as String),
      options: parsedOptions,
      isRequired: json['is_required'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      appliesToMainCategory: json['applies_to_main_category'] as String?,
      appliesToSubCategory: json['applies_to_sub_category'] as String?,
      appliesToMovementType: json['applies_to_movement_type'] as String?,
      placeholder: json['placeholder'] as String?,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}
