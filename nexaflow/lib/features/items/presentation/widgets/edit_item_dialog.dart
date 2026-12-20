import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/supabase_error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../activity_feed/presentation/activity_feed_providers.dart';
import '../../../admin_studio/domain/studio_settings.dart';
import '../../../admin_studio/presentation/admin_studio_providers.dart';
import '../../../shipping/presentation/shipping_providers.dart';
import '../../domain/warehouse_item.dart';
import '../items_providers.dart';

class EditItemDialog extends ConsumerStatefulWidget {
  const EditItemDialog({super.key, required this.item});

  final WarehouseItem item;

  static Future<WarehouseItem?> show(
    BuildContext context, {
    required WarehouseItem item,
  }) {
    return showDialog<WarehouseItem>(
      context: context,
      builder: (_) => EditItemDialog(item: item),
    );
  }

  @override
  ConsumerState<EditItemDialog> createState() => _EditItemDialogState();
}

class _EditItemDialogState extends ConsumerState<EditItemDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _skuController;
  late final TextEditingController _nameController;
  late final TextEditingController _unitController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _skuController = TextEditingController(text: widget.item.skuBarcode);
    _nameController = TextEditingController(text: widget.item.name);
    _unitController = TextEditingController(text: widget.item.defaultUnit);
  }

  @override
  void dispose() {
    _skuController.dispose();
    _nameController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: 'مسح باركود الصنف',
    );
    if (code != null && mounted) {
      _skuController.text = code;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      final updated = await ref.read(itemsRepositoryProvider).updateItem(
            id: widget.item.id,
            skuBarcode: _skuController.text,
            name: _nameController.text,
            defaultUnit: _unitController.text,
          );

      ref.invalidate(itemsListProvider);
      ref.invalidate(allItemsProvider);
      ref.invalidate(activityFeedStreamProvider);
      ref.invalidate(workOrdersSummaryStreamProvider);

      if (!mounted) return;
      Navigator.of(context).pop(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث الصنف: ${updated.name}'),
          backgroundColor: AppTheme.successColor,
        ),
      );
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
    final units = ref.watch(studioConfigStreamProvider).valueOrNull?.units ??
        StudioConfig.defaults.units;

    return AlertDialog(
      title: const Text('تعديل بيانات الصنف'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _skuController,
                decoration: InputDecoration(
                  labelText: 'الباركود / SKU',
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'اسم الصنف',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
                validator: (v) => v == null || v.trim().length < 2
                    ? 'أدخل اسم الصنف (حرفين على الأقل)'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _unitController,
                decoration: const InputDecoration(
                  labelText: 'الوحدة الافتراضية',
                  prefixIcon: Icon(Icons.straighten_rounded),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل الوحدة' : null,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: units
                    .map(
                      (unit) => ActionChip(
                        label: Text(unit),
                        onPressed: () => _unitController.text = unit,
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(minimumSize: const Size(100, 44)),
          onPressed: _isSaving ? null : _save,
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.save_rounded, size: 18),
          label: Text(_isSaving ? 'جاري الحفظ...' : 'حفظ'),
        ),
      ],
    );
  }
}
