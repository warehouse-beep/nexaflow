import 'package:flutter/material.dart';

enum MainCategory {
  other('الغير'),
  shipping('الشحن'),
  production('بستانا');

  const MainCategory(this.label);
  final String label;

  static MainCategory fromValue(String value) {
    if (value == 'الإنتاج') return MainCategory.production;
    return MainCategory.values.firstWhere(
      (e) => e.label == value,
      orElse: () => throw FormatException('قسم رئيسي غير معروف: $value'),
    );
  }
}

enum SubCategory {
  loading('تحميلات'),
  externalManufacturing('تصنيع'),
  exporting('التصدير'),
  manufacturing('التصنيع'),
  packaging('التعبئة'),
  freezeDrying('التجفيد'),
  transfer('التحويل'),
  purchases('المشتريات'),
  sales('المبيعات');

  const SubCategory(this.label);
  final String label;

  static SubCategory fromValue(String value) {
    return SubCategory.values.firstWhere(
      (e) => e.label == value,
      orElse: () => throw FormatException('قسم فرعي غير معروف: $value'),
    );
  }
}

enum MovementType {
  issue('صرف'),
  receive('استلام'),
  transfer('تحويل'),
  general('عام');

  const MovementType(this.label);
  final String label;

  static MovementType fromValue(String value) {
    return MovementType.values.firstWhere(
      (e) => e.label == value,
      orElse: () => throw FormatException('نوع حركة غير معروف: $value'),
    );
  }
}

enum WorkOrderStatus {
  pending('pending', 'قيد الانتظار', Color(0xFF64748B)),
  inProgress('in_progress', 'جاري التنفيذ', Color(0xFFD97706)),
  readyForExport('ready_for_export', 'جاهز للتصدير', Color(0xFF2563EB)),
  exported('exported', 'تم التصدير', Color(0xFF16A34A));

  const WorkOrderStatus(this.dbValue, this.label, this.color);
  final String dbValue;
  final String label;
  final Color color;

  bool get isOpenForPackaging =>
      this == WorkOrderStatus.pending || this == WorkOrderStatus.inProgress;

  bool get isOpenForExport =>
      this == WorkOrderStatus.pending ||
      this == WorkOrderStatus.inProgress ||
      this == WorkOrderStatus.readyForExport;

  static WorkOrderStatus fromDb(String value) {
    return WorkOrderStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => WorkOrderStatus.pending,
    );
  }
}

enum UserRole {
  admin('admin', 'مدير النظام'),
  supervisor('supervisor', 'مشرف المخازن'),
  shipping('shipping', 'مسؤول الشحن'),
  worker('worker', 'موظف مخزن'),
  walletOnly('wallet_only', 'فرد مخزن (محفظة فقط)'),
  viewer('viewer', 'مشاهد (قراءة فقط وخارج المحفظة)');

  const UserRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  bool get canManageWorkOrdersAndItems =>
      this == UserRole.admin ||
      this == UserRole.supervisor ||
      this == UserRole.shipping;

  bool get isWalletOnly => this == UserRole.walletOnly;
  bool get isViewer => this == UserRole.viewer;

  static UserRole fromDb(String value) {
    return UserRole.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => UserRole.worker,
    );
  }
}

enum LogEditScope {
  none('none', 'غير مسموح'),
  own('own', 'إدخالاته فقط'),
  all('all', 'إدخالاته وإدخالات الغير');

  const LogEditScope(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static LogEditScope fromDb(String? value) {
    return LogEditScope.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => LogEditScope.none,
    );
  }
}

abstract final class WarehouseHierarchy {
  static List<SubCategory> subCategoriesFor(MainCategory main) {
    switch (main) {
      case MainCategory.other:
        return const [
          SubCategory.loading,
          SubCategory.externalManufacturing,
          SubCategory.transfer,
        ];
      case MainCategory.shipping:
        return const [
          SubCategory.exporting,
        ];
      case MainCategory.production:
        return const [
          SubCategory.manufacturing,
          SubCategory.packaging,
          SubCategory.freezeDrying,
          SubCategory.transfer,
          SubCategory.purchases,
          SubCategory.sales,
        ];
    }
  }

  static List<MovementType> movementTypesFor(
    MainCategory main,
    SubCategory sub,
  ) {
    if (!subCategoriesFor(main).contains(sub)) {
      return const [];
    }
    if (sub == SubCategory.transfer) {
      return const [MovementType.transfer];
    }
    switch (main) {
      case MainCategory.other:
      case MainCategory.shipping:
        return const [MovementType.general];
      case MainCategory.production:
        return const [MovementType.issue, MovementType.receive];
    }
  }

  static bool supportsWorkOrder(MainCategory main, SubCategory sub) {
    return (main == MainCategory.production && sub == SubCategory.packaging) ||
        (main == MainCategory.shipping && sub == SubCategory.exporting);
  }

  static Color badgeColorFor({
    required MainCategory mainCategory,
    required MovementType movementType,
  }) {
    if (mainCategory == MainCategory.shipping) {
      return const Color(0xFF1D4ED8);
    }
    if (mainCategory == MainCategory.other) {
      return const Color(0xFF6D28D9);
    }
    switch (movementType) {
      case MovementType.receive:
        return const Color(0xFF15803D);
      case MovementType.issue:
        return const Color(0xFFEA580C);
      case MovementType.transfer:
        return const Color(0xFF0284C7);
      case MovementType.general:
        return const Color(0xFF475569);
    }
  }
}
