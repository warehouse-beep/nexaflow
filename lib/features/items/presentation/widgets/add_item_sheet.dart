import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/supabase_error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../admin_studio/domain/custom_field_definition.dart';
import '../../../admin_studio/domain/studio_settings.dart';
import '../../../admin_studio/presentation/admin_studio_providers.dart';
import '../../../admin_studio/presentation/widgets/dynamic_fields_form_section.dart';
import '../../domain/warehouse_item.dart';
import '../items_providers.dart';

class AddItemSheet extends ConsumerStatefulWidget {
  const AddItemSheet({super.key, this.initialBarcode});

  final String? initialBarcode;

  static Future<WarehouseItem?> show(
    BuildContext context, {
    String? initialBarcode,
  }) {
    return showModalBottomSheet<WarehouseItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AddItemSheet(initialBarcode: initialBarcode),
    );
  }

  @override
  ConsumerState<AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends ConsumerState<AddItemSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _barcodeController;
  final _nameController = TextEditingController();
  late final TextEditingController _unitController;
  final Map<String, dynamic> _customData = {};
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _barcodeController =
        TextEditingController(text: widget.initialBarcode ?? '');
    final units =
        ref.read(studioConfigStreamProvider).valueOrNull?.units ??
            StudioConfig.defaults.units;
    _unitController = TextEditingController(text: units.first);
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _nameController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: 'مسح باركود الصنف الجديد',
    );
    if (code != null && mounted) {
      _barcodeController.text = code;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      final cleanedCustomData = Map<String, dynamic>.from(_customData)
        ..removeWhere((_, v) => v == null || v.toString().trim().isEmpty);

      final created = await ref.read(itemsRepositoryProvider).createItem(
            skuBarcode: _barcodeController.text,
            name: _nameController.text,
            defaultUnit: _unitController.text,
            customData: cleanedCustomData,
          );

      ref.invalidate(itemsListProvider);
      ref.invalidate(allItemsProvider);

      if (!mounted) return;
      Navigator.of(context).pop(created);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      final mapped = SupabaseErrorMapper.map(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(mapped.message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final units =
        ref.watch(studioConfigStreamProvider).valueOrNull?.units ??
            StudioConfig.defaults.units;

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
                      'إضافة صنف جديد للدليل',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _barcodeController,
                decoration: InputDecoration(
                  labelText: 'الباركود / كود الصنف (SKU)',
                  prefixIcon: const Icon(Icons.qr_code_2_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'مسح بالكاميرا',
                    onPressed: _scanBarcode,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'أدخل الباركود أو الكود'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'اسم الصنف',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
                validator: (v) => v == null || v.trim().length < 2
                    ? 'أدخل اسم الصنف (حرفين على الأقل)'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _unitController,
                decoration: const InputDecoration(
                  labelText: 'الوحدة الافتراضية',
                  prefixIcon: Icon(Icons.straighten_rounded),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل الوحدة' : null,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: units.map((unit) {
                  return ActionChip(
                    label: Text(unit),
                    onPressed: () {
                      _unitController.text = unit;
                    },
                  );
                }).toList(growable: false),
              ),
              DynamicFieldsFormSection(
                targetEntity: FieldTargetEntity.item,
                values: _customData,
                onChanged: (key, val) => setState(() => _customData[key] = val),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _isSaving ? null : _submit,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(_isSaving ? 'جاري الحفظ...' : 'حفظ الصنف'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
