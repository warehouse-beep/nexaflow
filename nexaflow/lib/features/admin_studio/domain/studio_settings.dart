import '../../../core/constants/app_constants.dart';

class BuiltInFieldConfig {
  const BuiltInFieldConfig({
    required this.label,
    required this.visible,
    required this.required,
  });

  final String label;
  final bool visible;
  final bool required;

  BuiltInFieldConfig copyWith({
    String? label,
    bool? visible,
    bool? required,
  }) {
    return BuiltInFieldConfig(
      label: label ?? this.label,
      visible: visible ?? this.visible,
      required: required ?? this.required,
    );
  }

  factory BuiltInFieldConfig.fromJson(
    Map<String, dynamic>? json, {
    required String fallbackLabel,
  }) {
    if (json == null) {
      return BuiltInFieldConfig(
        label: fallbackLabel,
        visible: true,
        required: false,
      );
    }
    return BuiltInFieldConfig(
      label: (json['label'] as String?)?.trim().isNotEmpty == true
          ? json['label'] as String
          : fallbackLabel,
      visible: json['visible'] as bool? ?? true,
      required: json['required'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'visible': visible,
        'required': required,
      };
}

class BuiltInFieldsConfig {
  const BuiltInFieldsConfig({
    required this.batchNumber,
    required this.referenceNo,
    required this.notes,
    required this.imageAttachment,
  });

  final BuiltInFieldConfig batchNumber;
  final BuiltInFieldConfig referenceNo;
  final BuiltInFieldConfig notes;
  final BuiltInFieldConfig imageAttachment;

  static const BuiltInFieldsConfig defaults = BuiltInFieldsConfig(
    batchNumber: BuiltInFieldConfig(
      label: 'رقم التشغيلة / الباتش',
      visible: true,
      required: false,
    ),
    referenceNo: BuiltInFieldConfig(
      label: 'رقم المرجع / البوليصة / الإذن',
      visible: true,
      required: false,
    ),
    notes: BuiltInFieldConfig(
      label: 'ملاحظات إضافية',
      visible: true,
      required: false,
    ),
    imageAttachment: BuiltInFieldConfig(
      label: 'إرفاق صورة',
      visible: true,
      required: false,
    ),
  );

  BuiltInFieldsConfig copyWith({
    BuiltInFieldConfig? batchNumber,
    BuiltInFieldConfig? referenceNo,
    BuiltInFieldConfig? notes,
    BuiltInFieldConfig? imageAttachment,
  }) {
    return BuiltInFieldsConfig(
      batchNumber: batchNumber ?? this.batchNumber,
      referenceNo: referenceNo ?? this.referenceNo,
      notes: notes ?? this.notes,
      imageAttachment: imageAttachment ?? this.imageAttachment,
    );
  }

  factory BuiltInFieldsConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return defaults;
    return BuiltInFieldsConfig(
      batchNumber: BuiltInFieldConfig.fromJson(
        json['batch_number'] as Map<String, dynamic>?,
        fallbackLabel: defaults.batchNumber.label,
      ),
      referenceNo: BuiltInFieldConfig.fromJson(
        json['reference_no'] as Map<String, dynamic>?,
        fallbackLabel: defaults.referenceNo.label,
      ),
      notes: BuiltInFieldConfig.fromJson(
        json['notes'] as Map<String, dynamic>?,
        fallbackLabel: defaults.notes.label,
      ),
      imageAttachment: BuiltInFieldConfig.fromJson(
        json['image_attachment'] as Map<String, dynamic>?,
        fallbackLabel: defaults.imageAttachment.label,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'batch_number': batchNumber.toJson(),
        'reference_no': referenceNo.toJson(),
        'notes': notes.toJson(),
        'image_attachment': imageAttachment.toJson(),
      };
}

class AnnouncementBannerConfig {
  const AnnouncementBannerConfig({
    this.enabled = false,
    this.message = '',
    this.emoji = '📢',
  });

  final bool enabled;
  final String message;
  final String emoji;

  static const AnnouncementBannerConfig empty = AnnouncementBannerConfig();

  bool get isVisible => enabled && message.trim().isNotEmpty;

  factory AnnouncementBannerConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    return AnnouncementBannerConfig(
      enabled: json['enabled'] as bool? ?? false,
      message: (json['message'] as String? ?? '').trim(),
      emoji: (json['emoji'] as String? ?? '📢').trim().isEmpty
          ? '📢'
          : (json['emoji'] as String).trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'message': message.trim(),
        'emoji': emoji,
      };
}

class StudioConfig {
  const StudioConfig({
    required this.builtInFields,
    required this.units,
    this.warehouses = AppConstants.defaultWarehouses,
    this.announcementBanner = AnnouncementBannerConfig.empty,
  });

  final BuiltInFieldsConfig builtInFields;
  final List<String> units;
  final List<String> warehouses;
  final AnnouncementBannerConfig announcementBanner;

  static const StudioConfig defaults = StudioConfig(
    builtInFields: BuiltInFieldsConfig.defaults,
    units: AppConstants.commonUnits,
    warehouses: AppConstants.defaultWarehouses,
    announcementBanner: AnnouncementBannerConfig.empty,
  );
}
