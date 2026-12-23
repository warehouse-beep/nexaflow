import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../activity_feed/presentation/activity_feed_providers.dart';
import '../../items/presentation/items_providers.dart';
import '../../items/presentation/widgets/add_item_sheet.dart';
import '../../items/presentation/widgets/edit_item_dialog.dart';
import '../../shipping/presentation/shipping_providers.dart';
import '../../shipping/presentation/widgets/create_work_order_sheet.dart';
import '../../engagement/presentation/widgets/consolidated_report_tab.dart';
import '../../engagement/presentation/widgets/user_engagement_tab.dart';
import '../domain/admin_user_record.dart';
import '../domain/custom_field_definition.dart';
import '../domain/studio_settings.dart';
import 'admin_studio_providers.dart';
import 'widgets/custom_field_editor_sheet.dart';
import 'widgets/user_account_editor_sheet.dart';

class AdminStudioScreen extends ConsumerStatefulWidget {
  const AdminStudioScreen({super.key});

  @override
  ConsumerState<AdminStudioScreen> createState() => _AdminStudioScreenState();
}

class _AdminStudioScreenState extends ConsumerState<AdminStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('استديو الإدارة والتحكم'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: const [
            Tab(icon: Icon(Icons.tune_rounded), text: 'الحقول والوحدات'),
            Tab(icon: Icon(Icons.analytics_outlined), text: 'تفاعل الفريق'),
            Tab(icon: Icon(Icons.summarize_outlined), text: 'التقرير المجمع'),
            Tab(icon: Icon(Icons.group_add_rounded), text: 'الحسابات'),
            Tab(icon: Icon(Icons.dashboard_customize_rounded), text: 'البيانات'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _FieldsStudioTab(),
          UserEngagementTab(),
          ConsolidatedReportTab(),
          _UsersManagementTab(),
          _DataControlTab(),
        ],
      ),
    );
  }
}

class _FieldsStudioTab extends ConsumerStatefulWidget {
  const _FieldsStudioTab();

  @override
  ConsumerState<_FieldsStudioTab> createState() => _FieldsStudioTabState();
}

class _FieldsStudioTabState extends ConsumerState<_FieldsStudioTab> {
  FieldTargetEntity _selectedEntity = FieldTargetEntity.warehouseLog;
  MainCategory? _departmentFilter;
  SubCategory? _subDepartmentFilter;
  MovementType? _movementFilter;
  final TextEditingController _newUnitController = TextEditingController();
  final TextEditingController _newWarehouseController = TextEditingController();

  @override
  void dispose() {
    _newUnitController.dispose();
    _newWarehouseController.dispose();
    super.dispose();
  }

  Future<void> _editBuiltInField(
    String fieldTitle,
    BuiltInFieldConfig current,
    ValueChanged<BuiltInFieldConfig> onSave,
  ) async {
    final labelCtrl = TextEditingController(text: current.label);
    bool visible = current.visible;
    bool required = current.required;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('تعديل: $fieldTitle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'مسمى الحقل'),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار الحقل للموظفين'),
                value: visible,
                onChanged: (v) => setDialogState(() => visible = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('حقل إجباري'),
                value: required,
                onChanged: visible
                    ? (v) => setDialogState(() => required = v)
                    : null,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 44)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && labelCtrl.text.trim().isNotEmpty) {
      onSave(
        BuiltInFieldConfig(
          label: labelCtrl.text.trim(),
          visible: visible,
          required: visible ? required : false,
        ),
      );
    }
    labelCtrl.dispose();
  }

  Future<void> _saveBuiltInConfig(BuiltInFieldsConfig updated) async {
    try {
      await ref
          .read(adminStudioRepositoryProvider)
          .saveBuiltInFieldsConfig(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث إعدادات الحقل بنجاح'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _saveUnits(List<String> units) async {
    try {
      await ref.read(adminStudioRepositoryProvider).saveMeasurementUnits(units);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث وحدات القياس بنجاح'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _saveWarehouses(List<String> warehouses) async {
    try {
      await ref
          .read(adminStudioRepositoryProvider)
          .saveWarehousesList(warehouses);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث قائمة المخازن بنجاح'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  List<MovementType> _movementsForFilter() {
    if (_departmentFilter == null) return const [];
    if (_subDepartmentFilter != null) {
      return WarehouseHierarchy.movementTypesFor(
        _departmentFilter!,
        _subDepartmentFilter!,
      );
    }
    switch (_departmentFilter!) {
      case MainCategory.other:
        return const [MovementType.general, MovementType.transfer];
      case MainCategory.shipping:
        return const [MovementType.general];
      case MainCategory.production:
        return const [
          MovementType.issue,
          MovementType.receive,
          MovementType.transfer,
        ];
    }
  }

  String _addFieldButtonLabel() {
    if (_selectedEntity != FieldTargetEntity.warehouseLog ||
        _departmentFilter == null) {
      return 'إضافة حقل';
    }
    final targetName =
        _subDepartmentFilter?.label ?? _departmentFilter!.label;
    return 'إضافة حقل لـ $targetName';
  }

  String _formatFieldSubtitle(CustomFieldDefinition field) {
    final parts = <String>[
      field.fieldType.label,
      field.isRequired ? 'إجباري' : 'اختياري',
    ];

    if (field.targetEntity == FieldTargetEntity.warehouseLog) {
      if (field.appliesToMainCategory == null) {
        parts.add('كل الأقسام');
      } else {
        final scope = StringBuffer(field.appliesToMainCategory!);
        if (field.appliesToSubCategory != null) {
          scope.write(' > ${field.appliesToSubCategory}');
        }
        parts.add(scope.toString());
      }
      if (field.appliesToMovementType != null) {
        parts.add('حركة: ${field.appliesToMovementType}');
      }
    }

    if (!field.isActive) {
      parts.add('(مخفي)');
    }

    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final fieldsAsync = ref.watch(customFieldsStreamProvider);
    final configAsync = ref.watch(studioConfigStreamProvider);
    final studioConfig = configAsync.valueOrNull ?? StudioConfig.defaults;
    final subDepartments = _departmentFilter != null
        ? WarehouseHierarchy.subCategoriesFor(_departmentFilter!)
        : const <SubCategory>[];
    final availableMovements = _movementsForFilter();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        // 1. الحقول المخصصة
        Row(
          children: [
            Expanded(
              child: Text(
                'الحقول المخصصة الإضافية',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 44),
              ),
              onPressed: () async {
                final ok = await CustomFieldEditorSheet.show(
                  context,
                  initialEntity: _selectedEntity,
                  initialMainCategory:
                      _selectedEntity == FieldTargetEntity.warehouseLog
                          ? _departmentFilter
                          : null,
                  initialSubCategory:
                      _selectedEntity == FieldTargetEntity.warehouseLog
                          ? _subDepartmentFilter
                          : null,
                  initialMovementType:
                      _selectedEntity == FieldTargetEntity.warehouseLog
                          ? _movementFilter
                          : null,
                );
                if (ok == true && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم حفظ الحقل المخصص وتفعيله لحظياً'),
                      backgroundColor: AppTheme.successColor,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(_addFieldButtonLabel()),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: FieldTargetEntity.values.map((entity) {
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  label: Text(entity.label),
                  selected: _selectedEntity == entity,
                  onSelected: (_) => setState(() {
                    _selectedEntity = entity;
                    if (entity != FieldTargetEntity.warehouseLog) {
                      _departmentFilter = null;
                      _subDepartmentFilter = null;
                      _movementFilter = null;
                    }
                  }),
                ),
              );
            }).toList(growable: false),
          ),
        ),
        if (_selectedEntity == FieldTargetEntity.warehouseLog) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: const Text('كل الأقسام'),
                    selected: _departmentFilter == null,
                    onSelected: (_) => setState(() {
                      _departmentFilter = null;
                      _subDepartmentFilter = null;
                      _movementFilter = null;
                    }),
                  ),
                ),
                ...MainCategory.values.map((dept) {
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text('قسم ${dept.label}'),
                      selected: _departmentFilter == dept,
                      onSelected: (_) => setState(() {
                        _departmentFilter = dept;
                        _subDepartmentFilter = null;
                        _movementFilter = null;
                      }),
                    ),
                  );
                }),
              ],
            ),
          ),
          if (subDepartments.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FilterChip(
                      label: const Text('كل الأقسام الفرعية'),
                      selected: _subDepartmentFilter == null,
                      onSelected: (_) => setState(() {
                        _subDepartmentFilter = null;
                        _movementFilter = null;
                      }),
                    ),
                  ),
                  ...subDepartments.map((sub) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilterChip(
                        label: Text(sub.label),
                        selected: _subDepartmentFilter == sub,
                        onSelected: (_) => setState(() {
                          _subDepartmentFilter =
                              _subDepartmentFilter == sub ? null : sub;
                          if (!_movementsForFilter().contains(_movementFilter)) {
                            _movementFilter = null;
                          }
                        }),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          if (availableMovements.length > 1) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FilterChip(
                      label: const Text('كل الحركات'),
                      selected: _movementFilter == null,
                      onSelected: (_) => setState(() => _movementFilter = null),
                    ),
                  ),
                  ...availableMovements.map((mov) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilterChip(
                        label: Text(mov.label),
                        selected: _movementFilter == mov,
                        onSelected: (_) => setState(() {
                          _movementFilter =
                              _movementFilter == mov ? null : mov;
                        }),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
        const SizedBox(height: 10),
        fieldsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => AppErrorView(
            error: err,
            onRetry: () => ref.invalidate(customFieldsStreamProvider),
          ),
          data: (fields) {
            final filtered = fields.where((f) {
              if (f.targetEntity != _selectedEntity) return false;
              if (_selectedEntity == FieldTargetEntity.warehouseLog &&
                  _departmentFilter != null) {
                if (f.appliesToMainCategory != _departmentFilter!.label) {
                  return false;
                }
                if (_subDepartmentFilter != null &&
                    f.appliesToSubCategory != null &&
                    f.appliesToSubCategory != _subDepartmentFilter!.label) {
                  return false;
                }
                if (_movementFilter != null &&
                    f.appliesToMovementType != null &&
                    f.appliesToMovementType != _movementFilter!.label) {
                  return false;
                }
              }
              return true;
            }).toList(growable: false);

            if (filtered.isEmpty) {
              final scopeText = _selectedEntity == FieldTargetEntity.warehouseLog &&
                      _departmentFilter != null
                  ? (_subDepartmentFilter?.label ?? _departmentFilter!.label)
                  : _selectedEntity.label;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'لا توجد حقول مخصصة مضافة لـ "$scopeText" بعد.\nاضغط على "${_addFieldButtonLabel()}" بالأعلى لإضافة حقل يظهر للموظفين.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            return Column(
              children: filtered.map((field) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      title: Text(
                        field.label,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: Text(_formatFieldSubtitle(field)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'تعديل',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => CustomFieldEditorSheet.show(
                              context,
                              existing: field,
                            ),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: AppTheme.errorColor,
                            ),
                            onPressed: () async {
                              try {
                                await ref
                                    .read(adminStudioRepositoryProvider)
                                    .deleteCustomField(field.id);
                                ref.invalidate(customFieldsStreamProvider);
                              } catch (err) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      SupabaseErrorMapper.map(err).message,
                                    ),
                                    backgroundColor: AppTheme.errorColor,
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            );
          },
        ),

        const SizedBox(height: 24),
        Text(
          'تعديل الحقول الأساسية لنموذج المهام',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              _BuiltInFieldTile(
                title: 'حقل التشغيلة',
                config: studioConfig.builtInFields.batchNumber,
                onEdit: () => _editBuiltInField(
                  'حقل التشغيلة',
                  studioConfig.builtInFields.batchNumber,
                  (updated) => _saveBuiltInConfig(
                    studioConfig.builtInFields.copyWith(batchNumber: updated),
                  ),
                ),
              ),
              const Divider(height: 1),
              _BuiltInFieldTile(
                title: 'حقل المرجع / البوليصة',
                config: studioConfig.builtInFields.referenceNo,
                onEdit: () => _editBuiltInField(
                  'حقل المرجع / البوليصة',
                  studioConfig.builtInFields.referenceNo,
                  (updated) => _saveBuiltInConfig(
                    studioConfig.builtInFields.copyWith(referenceNo: updated),
                  ),
                ),
              ),
              const Divider(height: 1),
              _BuiltInFieldTile(
                title: 'حقل الملاحظات',
                config: studioConfig.builtInFields.notes,
                onEdit: () => _editBuiltInField(
                  'حقل الملاحظات',
                  studioConfig.builtInFields.notes,
                  (updated) => _saveBuiltInConfig(
                    studioConfig.builtInFields.copyWith(notes: updated),
                  ),
                ),
              ),
              const Divider(height: 1),
              _BuiltInFieldTile(
                title: 'إرفاق صورة',
                config: studioConfig.builtInFields.imageAttachment,
                onEdit: () => _editBuiltInField(
                  'إرفاق صورة',
                  studioConfig.builtInFields.imageAttachment,
                  (updated) => _saveBuiltInConfig(
                    studioConfig.builtInFields
                        .copyWith(imageAttachment: updated),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),
        Text(
          'وحدات القياس المعتمدة',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newUnitController,
                        decoration: const InputDecoration(
                          labelText: 'أضف وحدة جديدة (مثال: برميل / شوال)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(84, 52),
                        ),
                        onPressed: () {
                          final val = _newUnitController.text.trim();
                          if (val.isEmpty || studioConfig.units.contains(val)) {
                            return;
                          }
                          final updated = [...studioConfig.units, val];
                          _newUnitController.clear();
                          _saveUnits(updated);
                        },
                        child: const Text('إضافة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: studioConfig.units.map((u) {
                    return Chip(
                      label: Text(u),
                      onDeleted: studioConfig.units.length <= 1
                          ? null
                          : () {
                              final updated = studioConfig.units
                                  .where((item) => item != u)
                                  .toList(growable: false);
                              _saveUnits(updated);
                            },
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 24),
        Text(
          'المخازن المعتمدة (للتحويلات)',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newWarehouseController,
                        decoration: const InputDecoration(
                          labelText: 'أضف مخزن جديد (مثال: مخزن التصدير / الثلاجة 3)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(84, 52),
                        ),
                        onPressed: () {
                          final val = _newWarehouseController.text.trim();
                          if (val.isEmpty ||
                              studioConfig.warehouses.contains(val)) {
                            return;
                          }
                          final updated = [...studioConfig.warehouses, val];
                          _newWarehouseController.clear();
                          _saveWarehouses(updated);
                        },
                        child: const Text('إضافة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: studioConfig.warehouses.map((w) {
                    return Chip(
                      avatar: const Icon(Icons.warehouse_outlined, size: 18),
                      label: Text(w),
                      onDeleted: studioConfig.warehouses.length <= 2
                          ? null
                          : () {
                              final updated = studioConfig.warehouses
                                  .where((item) => item != w)
                                  .toList(growable: false);
                              _saveWarehouses(updated);
                            },
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        _AnnouncementBannerCard(current: studioConfig.announcementBanner),
      ],
    );
  }
}

class _AnnouncementBannerCard extends ConsumerStatefulWidget {
  const _AnnouncementBannerCard({required this.current});

  final AnnouncementBannerConfig current;

  @override
  ConsumerState<_AnnouncementBannerCard> createState() =>
      _AnnouncementBannerCardState();
}

class _AnnouncementBannerCardState
    extends ConsumerState<_AnnouncementBannerCard> {
  static const List<String> _emojis = ['📢', '🎉', '🎂', '🏆', '❤️', '☀️', '🔥'];

  late bool _enabled;
  late String _emoji;
  late final TextEditingController _messageController;
  bool _saving = false;
  bool _hydrated = false;

  @override
  void initState() {
    super.initState();
    _enabled = widget.current.enabled;
    _emoji = widget.current.emoji;
    _messageController = TextEditingController(text: widget.current.message);
  }

  @override
  void didUpdateWidget(covariant _AnnouncementBannerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hydrated &&
        (oldWidget.current.message != widget.current.message ||
            oldWidget.current.enabled != widget.current.enabled ||
            oldWidget.current.emoji != widget.current.emoji)) {
      _hydrated = true;
      _enabled = widget.current.enabled;
      _emoji = widget.current.emoji;
      _messageController.text = widget.current.message;
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(adminStudioRepositoryProvider).saveAnnouncementBanner(
            AnnouncementBannerConfig(
              enabled: _enabled,
              message: _messageController.text.trim(),
              emoji: _emoji,
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث رسالة الفريق وتفعيلها لحظياً للجميع'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'رسالة / تهنئة الفريق (الشاشة الرئيسية)',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'إظهار الشريط أعلى السجل العام',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('للتهنئة، شكر نجم اليوم، أو رسالة للشيفت'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: _emojis.map((e) {
                    final selected = _emoji == e;
                    return ChoiceChip(
                      label: Text(e, style: const TextStyle(fontSize: 18)),
                      selected: selected,
                      onSelected: (_) => setState(() => _emoji = e),
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _messageController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'نص الرسالة',
                    hintText: 'مثال: كل الشكر لفريق الشيفت الصباحي على المجهود الرائع اليوم!',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.campaign_rounded),
                  label: Text(_saving ? 'جاري النشر...' : 'حفظ ونشر الرسالة'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BuiltInFieldTile extends StatelessWidget {
  const _BuiltInFieldTile({
    required this.title,
    required this.config,
    required this.onEdit,
  });

  final String title;
  final BuiltInFieldConfig config;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(config.label),
      subtitle: Text(
        '$title • ${config.visible ? 'ظاهر' : 'مخفي'} • ${config.required ? 'إجباري' : 'اختياري'}',
      ),
      trailing: IconButton(
        onPressed: onEdit,
        icon: const Icon(Icons.edit_outlined),
      ),
    );
  }
}

class _UsersManagementTab extends ConsumerStatefulWidget {
  const _UsersManagementTab();

  @override
  ConsumerState<_UsersManagementTab> createState() =>
      _UsersManagementTabState();
}

class _UsersManagementTabState extends ConsumerState<_UsersManagementTab> {
  String _query = '';

  Future<void> _showResetPasswordDialog(AdminUserRecord user) async {
    final passCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تغيير كلمة مرور: ${user.fullName}'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'كلمة المرور الجديدة (6 أحرف على الأقل)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تحديث'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(adminStudioRepositoryProvider).resetUserPassword(
              userId: user.id,
              newPassword: passCtrl.text,
            );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تغيير كلمة المرور بنجاح'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(SupabaseErrorMapper.map(error).message),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
    passCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(adminUsersProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'ابحث بالاسم أو الكود أو البريد...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 52),
                  ),
                  onPressed: () async {
                    final created = await UserAccountEditorSheet.show(context);
                    if (created == true && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم إنشاء حساب الموظف بنجاح'),
                          backgroundColor: AppTheme.successColor,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.person_add_rounded),
                  label: const Text('حساب جديد'),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: usersAsync.when(
            loading: () =>
                const AppLoadingView(message: 'جاري تحميل حسابات الفريق...'),
            error: (err, _) => AppErrorView(
              error: err,
              onRetry: () => ref.invalidate(adminUsersProvider),
            ),
            data: (users) {
              final q = _query.trim().toLowerCase();
              final filtered = users.where((u) {
                if (q.isEmpty) return true;
                return u.fullName.toLowerCase().contains(q) ||
                    u.employeeCode.toLowerCase().contains(q) ||
                    u.email.toLowerCase().contains(q);
              }).toList(growable: false);

              if (filtered.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.group_off_rounded,
                  title: 'لا توجد حسابات مطابقة',
                );
              }

              return RefreshIndicator(
                onRefresh: () async => ref.invalidate(adminUsersProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final user = filtered[index];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: user.isActive
                              ? AppTheme.primaryColor.withValues(alpha: 0.12)
                              : AppTheme.errorColor.withValues(alpha: 0.12),
                          child: Icon(
                            Icons.person_rounded,
                            color: user.isActive
                                ? AppTheme.primaryColor
                                : AppTheme.errorColor,
                          ),
                        ),
                        title: Text(
                          '${user.fullName} (${user.employeeCode})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          '${user.email}\n'
                          '${user.role.label} • ${user.isActive ? 'نشط' : 'موقوف'} • '
                          '${user.role == UserRole.admin || (user.canViewReports && user.hasAllReportsAccess) ? 'الأرصدة: كل الشيتات' : (user.canViewReports ? 'الأرصدة: ${user.allowedReportScopes.length} محدد' : 'بدون أرصدة')}\n'
                          'التقرير المجمع: ${(user.role == UserRole.admin || user.canViewConsolidatedReport) ? 'مفعل' : 'غير مفعل'} • '
                          'تفاعل الفريق: ${(user.role == UserRole.admin || user.canViewTeamEngagement) ? 'مفعل' : 'غير مفعل'} • '
                          'تعديل الحركات: ${user.role == UserRole.admin ? 'الكل' : user.editLogsScope.label} • '
                          'حذف الحركات: ${user.role == UserRole.admin ? 'الكل' : user.deleteLogsScope.label}\n'
                          'تقارير المحفظة: ${(user.role == UserRole.admin || user.canViewWalletReports) ? 'مفعل' : 'غير مفعل'} • '
                          '${user.role == UserRole.viewer ? 'خارج منظومة المحفظة' : 'رصيد الإجازات: ${user.annualLeaveBalance.toStringAsFixed(user.annualLeaveBalance % 1 == 0 ? 0 : 1)} يوم'}',
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            if (action == 'edit') {
                              await UserAccountEditorSheet.show(
                                context,
                                existing: user,
                              );
                            } else if (action == 'password') {
                              await _showResetPasswordDialog(user);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('تعديل البيانات والصلاحية'),
                            ),
                            PopupMenuItem(
                              value: 'password',
                              child: Text('تغيير كلمة المرور'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DataControlTab extends ConsumerStatefulWidget {
  const _DataControlTab();

  @override
  ConsumerState<_DataControlTab> createState() => _DataControlTabState();
}

class _DataControlTabState extends ConsumerState<_DataControlTab> {
  final TextEditingController _itemSearchController = TextEditingController();
  String _itemQuery = '';

  @override
  void dispose() {
    _itemSearchController.dispose();
    super.dispose();
  }

  Future<void> _scanItemToSearch() async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: 'ابحث عن صنف بالباركود',
    );
    if (code != null && mounted) {
      final clean = code.trim();
      _itemSearchController.text = clean;
      setState(() => _itemQuery = clean);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(allItemsProvider).valueOrNull ?? const [];
    final q = _itemQuery.trim().toLowerCase();
    final filteredItems = q.isEmpty
        ? items
        : items
            .where(
              (it) =>
                  it.name.toLowerCase().contains(q) ||
                  it.skuBarcode.toLowerCase().contains(q),
            )
            .toList(growable: false);
    final orders =
        ref.watch(workOrdersSummaryStreamProvider).valueOrNull ?? const [];
    final logs =
        ref.watch(activityFeedStreamProvider).valueOrNull ?? const [];
    final users = ref.watch(adminUsersProvider).valueOrNull ?? const [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        Text(
          'ملخص النظام الحي',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.1,
          children: [
            _KpiCard(
              title: 'الأصناف المسجلة',
              value: items.length.toString(),
              icon: Icons.inventory_2_rounded,
              color: AppTheme.primaryColor,
            ),
            _KpiCard(
              title: 'أوامر الشغل',
              value: orders.length.toString(),
              icon: Icons.assignment_rounded,
              color: const Color(0xFF2563EB),
            ),
            _KpiCard(
              title: 'آخر الحركات',
              value: logs.length.toString(),
              icon: Icons.receipt_long_rounded,
              color: const Color(0xFF15803D),
            ),
            _KpiCard(
              title: 'حسابات الفريق',
              value: users.length.toString(),
              icon: Icons.group_rounded,
              color: const Color(0xFF7C3AED),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => AddItemSheet.show(context),
                icon: const Icon(Icons.add_box_outlined),
                label: const Text('إضافة صنف'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => CreateWorkOrderSheet.show(context),
                icon: const Icon(Icons.playlist_add_rounded),
                label: const Text('أمر شغل جديد'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          q.isEmpty
              ? 'إدارة الأصناف (${items.length})'
              : 'إدارة الأصناف (عرض ${filteredItems.length} من ${items.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _itemSearchController,
                onChanged: (val) => setState(() => _itemQuery = val),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم الصنف أو الباركود للتعديل...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _itemQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _itemSearchController.clear();
                            setState(() => _itemQuery = '');
                          },
                          icon: const Icon(Icons.clear_rounded),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: _scanItemToSearch,
                child: const Icon(Icons.qr_code_scanner_rounded),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا توجد أصناف مسجلة بعد.'),
            ),
          )
        else if (filteredItems.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا توجد أصناف مطابقة للبحث.'),
            ),
          )
        else
          ...filteredItems.map((item) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  title: Text(item.name),
                  subtitle: Text('${item.skuBarcode} • ${item.defaultUnit}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تعديل',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () =>
                            EditItemDialog.show(context, item: item),
                      ),
                      IconButton(
                        tooltip: 'حذف',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppTheme.errorColor,
                        ),
                        onPressed: () async {
                          try {
                            await ref
                                .read(adminStudioRepositoryProvider)
                                .deleteItem(item.id);
                            ref.invalidate(itemsListProvider);
                            ref.invalidate(allItemsProvider);
                          } catch (err) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  SupabaseErrorMapper.map(err).message,
                                ),
                                backgroundColor: AppTheme.errorColor,
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        Text(
          'أوامر الشغل (${orders.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        ...orders.map((order) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text('#${order.orderNumber} - ${order.clientName}'),
                subtitle: Text('${order.itemName} • ${order.status.label}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/shipping/work-order/${order.id}'),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
