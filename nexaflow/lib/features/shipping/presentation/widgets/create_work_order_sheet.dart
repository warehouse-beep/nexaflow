import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/supabase_error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../admin_studio/domain/custom_field_definition.dart';
import '../../../admin_studio/domain/studio_settings.dart';
import '../../../admin_studio/presentation/admin_studio_providers.dart';
import '../../../admin_studio/presentation/widgets/dynamic_fields_form_section.dart';
import '../../../items/domain/warehouse_item.dart';
import '../../../items/presentation/items_providers.dart';
import '../../domain/work_order_summary.dart';
import '../shipping_providers.dart';

class CreateWorkOrderSheet extends ConsumerStatefulWidget {
  const CreateWorkOrderSheet({super.key});

  static Future<WorkOrderSummary?> show(BuildContext context) {
    return showModalBottomSheet<WorkOrderSummary>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const CreateWorkOrderSheet(),
    );
  }

  @override
  ConsumerState<CreateWorkOrderSheet> createState() =>
      _CreateWorkOrderSheetState();
}

class _CreateWorkOrderSheetState extends ConsumerState<CreateWorkOrderSheet> {
  final _formKey = GlobalKey<FormState>();
  final _orderNumberController = TextEditingController();
  final _clientController = TextEditingController();
  final _qtyController = TextEditingController();
  late final TextEditingController _unitController;
  final _notesController = TextEditingController();
  final Map<String, dynamic> _customData = {};

  WarehouseItem? _selectedItem;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final units =
        ref.read(studioConfigStreamProvider).valueOrNull?.units ??
            StudioConfig.defaults.units;
    _unitController = TextEditingController(text: units.first);
  }

  @override
  void dispose() {
    _orderNumberController.dispose();
    _clientController.dispose();
    _qtyController.dispose();
    _unitController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() ||
        _selectedItem == null ||
        _isSaving) {
      if (_selectedItem == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى اختيار الصنف المستهدف.')),
        );
      }
      return;
    }

    final qty = double.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كمية صحيحة أكبر من صفر.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final cleanedCustomData = Map<String, dynamic>.from(_customData)
        ..removeWhere((_, v) => v == null || v.toString().trim().isEmpty);

      final created =
          await ref.read(workOrdersRepositoryProvider).createWorkOrder(
                orderNumber: _orderNumberController.text,
                clientName: _clientController.text,
                targetItemId: _selectedItem!.id,
                targetQuantity: qty,
                unit: _unitController.text,
                notes: _notesController.text,
                customData: cleanedCustomData,
              );

      ref.invalidate(workOrdersSummaryStreamProvider);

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
    final itemsAsync = ref.watch(allItemsProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
                      'إنشاء أمر شغل جديد',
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
                controller: _orderNumberController,
                decoration: const InputDecoration(
                  labelText: 'رقم أمر الشغل',
                  hintText: 'مثال: WO-2026-001',
                  prefixIcon: Icon(Icons.tag_rounded),
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'أدخل رقم أمر الشغل'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _clientController,
                decoration: const InputDecoration(
                  labelText: 'اسم العميل / الوجهة',
                  prefixIcon: Icon(Icons.business_rounded),
                ),
                validator: (v) => v == null || v.trim().length < 2
                    ? 'أدخل اسم العميل أو الوجهة'
                    : null,
              ),
              const SizedBox(height: 12),
              itemsAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (err, _) => Text(
                  SupabaseErrorMapper.map(err).message,
                  style: const TextStyle(color: AppTheme.errorColor),
                ),
                data: (items) {
                  return DropdownButtonFormField<WarehouseItem>(
                    initialValue: _selectedItem,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الصنف المستهدف',
                      prefixIcon: Icon(Icons.inventory_2_outlined),
                    ),
                    items: items
                        .map(
                          (item) => DropdownMenuItem<WarehouseItem>(
                            value: item,
                            child: Text('${item.name} (${item.skuBarcode})'),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (item) {
                      setState(() {
                        _selectedItem = item;
                        if (item != null) {
                          _unitController.text = item.defaultUnit;
                        }
                      });
                    },
                    validator: (val) => val == null ? 'اختر الصنف' : null,
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _qtyController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'الكمية المطلوبة',
                        prefixIcon: Icon(Icons.numbers_rounded),
                      ),
                      validator: (v) {
                        final parsed = double.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed <= 0) {
                          return 'أدخل كمية صحيحة';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _unitController,
                      decoration: const InputDecoration(
                        labelText: 'الوحدة',
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'أدخل الوحدة' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              DynamicFieldsFormSection(
                targetEntity: FieldTargetEntity.workOrder,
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
                    : const Icon(Icons.check_circle_outline_rounded),
                label: Text(_isSaving ? 'جاري الإنشاء...' : 'إنشاء أمر الشغل'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
