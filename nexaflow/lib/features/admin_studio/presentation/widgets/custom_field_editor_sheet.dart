import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/errors/supabase_error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/custom_field_definition.dart';
import '../admin_studio_providers.dart';

class CustomFieldEditorSheet extends ConsumerStatefulWidget {
  const CustomFieldEditorSheet({
    super.key,
    this.existing,
    this.initialEntity = FieldTargetEntity.warehouseLog,
    this.initialMainCategory,
    this.initialSubCategory,
    this.initialMovementType,
  });

  final CustomFieldDefinition? existing;
  final FieldTargetEntity initialEntity;
  final MainCategory? initialMainCategory;
  final SubCategory? initialSubCategory;
  final MovementType? initialMovementType;

  static Future<bool?> show(
    BuildContext context, {
    CustomFieldDefinition? existing,
    FieldTargetEntity initialEntity = FieldTargetEntity.warehouseLog,
    MainCategory? initialMainCategory,
    SubCategory? initialSubCategory,
    MovementType? initialMovementType,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CustomFieldEditorSheet(
        existing: existing,
        initialEntity: initialEntity,
        initialMainCategory: initialMainCategory,
        initialSubCategory: initialSubCategory,
        initialMovementType: initialMovementType,
      ),
    );
  }

  @override
  ConsumerState<CustomFieldEditorSheet> createState() =>
      _CustomFieldEditorSheetState();
}

class _CustomFieldEditorSheetState
    extends ConsumerState<CustomFieldEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late FieldTargetEntity _entity;
  late CustomFieldType _type;
  late final TextEditingController _labelController;
  late final TextEditingController _keyController;
  late final TextEditingController _placeholderController;
  late final TextEditingController _sortOrderController;
  final TextEditingController _optionController = TextEditingController();

  late List<String> _options;
  late bool _isRequired;
  late bool _isActive;
  MainCategory? _mainScope;
  SubCategory? _subScope;
  MovementType? _movementScope;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _entity = e?.targetEntity ?? widget.initialEntity;
    _type = e?.fieldType ?? CustomFieldType.text;
    _labelController = TextEditingController(text: e?.label ?? '');
    _keyController = TextEditingController(text: e?.fieldKey ?? '');
    _placeholderController = TextEditingController(text: e?.placeholder ?? '');
    _sortOrderController =
        TextEditingController(text: (e?.sortOrder ?? 0).toString());
    _options = List<String>.from(e?.options ?? const []);
    _isRequired = e?.isRequired ?? false;
    _isActive = e?.isActive ?? true;

    if (e != null) {
      if (e.appliesToMainCategory != null) {
        _mainScope = MainCategory.fromValue(e.appliesToMainCategory!);
      }
      if (e.appliesToSubCategory != null) {
        _subScope = SubCategory.fromValue(e.appliesToSubCategory!);
      }
      if (e.appliesToMovementType != null) {
        _movementScope = MovementType.fromValue(e.appliesToMovementType!);
      }
    } else {
      _mainScope = widget.initialMainCategory;
      _subScope = widget.initialSubCategory;
      _movementScope = widget.initialMovementType;
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _keyController.dispose();
    _placeholderController.dispose();
    _sortOrderController.dispose();
    _optionController.dispose();
    super.dispose();
  }

  String _generateAutoKey() {
    return 'field_${DateTime.now().millisecondsSinceEpoch}';
  }

  List<MovementType> _availableMovementsForScope() {
    if (_mainScope == null) return MovementType.values;
    if (_subScope != null) {
      return WarehouseHierarchy.movementTypesFor(_mainScope!, _subScope!);
    }
    switch (_mainScope!) {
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

  void _addOption() {
    final text = _optionController.text.trim();
    if (text.isEmpty || _options.contains(text)) return;
    setState(() {
      _options.add(text);
      _optionController.clear();
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    if (_type == CustomFieldType.dropdown && _options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أضف خياراً واحداً على الأقل للقائمة المنسدلة.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(adminStudioRepositoryProvider);
      final keyText = _keyController.text.trim().isEmpty
          ? _generateAutoKey()
          : _keyController.text.trim();
      final sortOrder = int.tryParse(_sortOrderController.text.trim()) ?? 0;

      final availableSubs = _mainScope != null
          ? WarehouseHierarchy.subCategoriesFor(_mainScope!)
          : const <SubCategory>[];
      final availableMovs = _availableMovementsForScope();

      final mainLabel = _entity == FieldTargetEntity.warehouseLog
          ? _mainScope?.label
          : null;
      final subLabel = _entity == FieldTargetEntity.warehouseLog &&
              availableSubs.contains(_subScope)
          ? _subScope?.label
          : null;
      final movLabel = _entity == FieldTargetEntity.warehouseLog &&
              availableMovs.contains(_movementScope)
          ? _movementScope?.label
          : null;

      if (widget.existing == null) {
        await repo.createCustomField(
          targetEntity: _entity,
          fieldKey: keyText,
          label: _labelController.text,
          fieldType: _type,
          options: _type == CustomFieldType.dropdown ? _options : const [],
          isRequired: _isRequired,
          isActive: _isActive,
          appliesToMainCategory: mainLabel,
          appliesToSubCategory: subLabel,
          appliesToMovementType: movLabel,
          placeholder: _placeholderController.text,
          sortOrder: sortOrder,
        );
      } else {
        await repo.updateCustomField(
          id: widget.existing!.id,
          targetEntity: _entity,
          fieldKey: keyText,
          label: _labelController.text,
          fieldType: _type,
          options: _type == CustomFieldType.dropdown ? _options : const [],
          isRequired: _isRequired,
          isActive: _isActive,
          appliesToMainCategory: mainLabel,
          appliesToSubCategory: subLabel,
          appliesToMovementType: movLabel,
          placeholder: _placeholderController.text,
          sortOrder: sortOrder,
        );
      }

      ref.invalidate(customFieldsStreamProvider);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;
    final availableSubs = _mainScope != null
        ? WarehouseHierarchy.subCategoriesFor(_mainScope!)
        : const <SubCategory>[];
    final availableMovements = _availableMovementsForScope();
    final safeSubScope =
        availableSubs.contains(_subScope) ? _subScope : null;
    final safeMovementScope =
        availableMovements.contains(_movementScope) ? _movementScope : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'تعديل حقل مخصص' : 'إضافة حقل مخصص جديد',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<FieldTargetEntity>(
                initialValue: _entity,
                decoration: const InputDecoration(
                  labelText: 'أين يظهر الحقل؟',
                ),
                items: FieldTargetEntity.values
                    .map(
                      (e) => DropdownMenuItem(
                        value: e,
                        child: Text(e.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: isEdit
                    ? null
                    : (val) {
                        if (val != null) setState(() => _entity = val);
                      },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'اسم الحقل الظاهر للموظفين (بالعربية)',
                  hintText: 'مثال: اسم السائق / درجة الحرارة / رقم اللوحة',
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'أدخل اسم الحقل'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<CustomFieldType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'نوع الحقل'),
                items: CustomFieldType.values
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(t.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (val) {
                  if (val != null) setState(() => _type = val);
                },
              ),
              if (_type == CustomFieldType.dropdown) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _optionController,
                        onSubmitted: (_) => _addOption(),
                        decoration: const InputDecoration(
                          labelText: 'أضف خياراً للقائمة',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        onPressed: _addOption,
                        child: const Text('إضافة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _options.map((opt) {
                    return Chip(
                      label: Text(opt),
                      onDeleted: () {
                        setState(() => _options.remove(opt));
                      },
                    );
                  }).toList(growable: false),
                ),
              ],
              if (_entity == FieldTargetEntity.warehouseLog) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<MainCategory?>(
                  key: ValueKey('main_${_mainScope?.name ?? 'all'}'),
                  initialValue: _mainScope,
                  decoration: const InputDecoration(
                    labelText: 'تخصيص لقسم رئيسي (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<MainCategory?>(
                      value: null,
                      child: Text('يظهر في جميع الأقسام'),
                    ),
                    ...MainCategory.values.map(
                      (m) => DropdownMenuItem<MainCategory?>(
                        value: m,
                        child: Text(m.label),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _mainScope = val;
                      _subScope = null;
                      if (!_availableMovementsForScope()
                          .contains(_movementScope)) {
                        _movementScope = null;
                      }
                    });
                  },
                ),
                if (availableSubs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<SubCategory?>(
                    key: ValueKey(
                      'sub_${_mainScope?.name}_${safeSubScope?.name ?? 'all'}',
                    ),
                    initialValue: safeSubScope,
                    decoration: const InputDecoration(
                      labelText: 'تخصيص لقسم فرعي (اختياري)',
                    ),
                    items: [
                      const DropdownMenuItem<SubCategory?>(
                        value: null,
                        child: Text('كل الأقسام الفرعية'),
                      ),
                      ...availableSubs.map(
                        (s) => DropdownMenuItem<SubCategory?>(
                          value: s,
                          child: Text(s.label),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _subScope = val),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<MovementType?>(
                  key: ValueKey(
                    'mov_${_mainScope?.name}_${safeMovementScope?.name ?? 'all'}',
                  ),
                  initialValue: safeMovementScope,
                  decoration: const InputDecoration(
                    labelText: 'تخصيص لنوع الحركة (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<MovementType?>(
                      value: null,
                      child: Text('كل أنواع الحركات (صرف / استلام / عام)'),
                    ),
                    ...availableMovements.map(
                      (m) => DropdownMenuItem<MovementType?>(
                        value: m,
                        child: Text(m.label),
                      ),
                    ),
                  ],
                  onChanged: (val) => setState(() => _movementScope = val),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _placeholderController,
                      decoration: const InputDecoration(
                        labelText: 'نص توضيحي (اختياري)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _sortOrderController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'الترتيب',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _keyController,
                enabled: !isEdit,
                decoration: const InputDecoration(
                  labelText: 'المعرف البرمجي للحقل (يُترك فارغاً للتوليد التلقائي)',
                  hintText: 'مثال: driver_name',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('حقل إجباري'),
                value: _isRequired,
                onChanged: (v) => setState(() => _isRequired = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('مفعل (يظهر في النماذج)'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _isSaving ? null : _submit,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(_isSaving ? 'جاري الحفظ...' : 'حفظ الحقل'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
