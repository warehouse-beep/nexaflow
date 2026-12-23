import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/errors/supabase_error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../admin_studio/domain/custom_field_definition.dart';
import '../../../admin_studio/domain/studio_settings.dart';
import '../../../admin_studio/presentation/admin_studio_providers.dart';
import '../../../admin_studio/presentation/widgets/dynamic_fields_form_section.dart';
import '../../../auth/presentation/auth_providers.dart';
import '../../../items/domain/warehouse_item.dart';
import '../../../items/presentation/items_providers.dart';
import '../../../shipping/presentation/shipping_providers.dart';
import '../../domain/warehouse_log.dart';
import '../activity_feed_providers.dart';

class EditWarehouseLogSheet extends ConsumerStatefulWidget {
  const EditWarehouseLogSheet({
    super.key,
    required this.log,
  });

  final WarehouseLog log;

  static Future<bool?> show(
    BuildContext context, {
    required WarehouseLog log,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => EditWarehouseLogSheet(log: log),
    );
  }

  @override
  ConsumerState<EditWarehouseLogSheet> createState() =>
      _EditWarehouseLogSheetState();
}

class _EditWarehouseLogSheetState extends ConsumerState<EditWarehouseLogSheet> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late MainCategory _mainCategory;
  late SubCategory _subCategory;
  late MovementType _movementType;

  late String _itemId;
  late String _itemName;
  late String _itemSku;
  String? _workOrderId;
  String? _fromWarehouse;
  String? _toWarehouse;

  late final TextEditingController _qtyController;
  late final TextEditingController _unitController;
  late final TextEditingController _batchController;
  late final TextEditingController _refController;
  late final TextEditingController _notesController;
  late final Map<String, dynamic> _customData;

  XFile? _newImageFile;
  Uint8List? _newImageBytes;
  bool _removeExistingImage = false;
  bool _isSaving = false;
  bool _isDeleting = false;
  late DateTime _createdAt;

  @override
  void initState() {
    super.initState();
    final l = widget.log;
    _createdAt = l.createdAt.toLocal();
    _mainCategory = l.mainCategory;
    _subCategory = l.subCategory;
    _movementType = l.movementType;
    _itemId = l.itemId;
    _itemName = l.itemName;
    _itemSku = l.itemSku;
    _workOrderId = l.workOrderId;
    _fromWarehouse = l.fromWarehouse;
    _toWarehouse = l.toWarehouse;

    final qtyStr = l.quantity == l.quantity.truncateToDouble()
        ? l.quantity.toInt().toString()
        : l.quantity.toString();
    _qtyController = TextEditingController(text: qtyStr);
    _unitController = TextEditingController(text: l.unit);
    _batchController = TextEditingController(text: l.batchNumber ?? '');
    _refController = TextEditingController(text: l.referenceNo ?? '');
    _notesController = TextEditingController(text: l.notes ?? '');
    _customData = Map<String, dynamic>.from(l.customData);
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _unitController.dispose();
    _batchController.dispose();
    _refController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onMainCategoryChanged(MainCategory cat) {
    final subs = WarehouseHierarchy.subCategoriesFor(cat);
    final nextSub = subs.contains(_subCategory) ? _subCategory : subs.first;
    final movs = WarehouseHierarchy.movementTypesFor(cat, nextSub);
    final nextMov = movs.contains(_movementType) ? _movementType : movs.first;

    setState(() {
      _mainCategory = cat;
      _subCategory = nextSub;
      _movementType = nextMov;
      if (!WarehouseHierarchy.supportsWorkOrder(cat, nextSub)) {
        _workOrderId = null;
      }
      if (nextSub != SubCategory.transfer) {
        _fromWarehouse = null;
        _toWarehouse = null;
      }
    });
  }

  void _onSubCategoryChanged(SubCategory sub) {
    final movs = WarehouseHierarchy.movementTypesFor(_mainCategory, sub);
    final nextMov = movs.contains(_movementType) ? _movementType : movs.first;

    setState(() {
      _subCategory = sub;
      _movementType = nextMov;
      if (!WarehouseHierarchy.supportsWorkOrder(_mainCategory, sub)) {
        _workOrderId = null;
      }
      if (sub != SubCategory.transfer) {
        _fromWarehouse = null;
        _toWarehouse = null;
      }
    });
  }

  Future<void> _scanItemBarcode() async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: 'مسح باركود الصنف',
    );
    if (code == null || !mounted) return;

    try {
      final item = await ref.read(itemsRepositoryProvider).findByBarcode(code);
      if (!mounted) return;

      if (item == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('لم يتم العثور على صنف بالباركود: $code'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
        return;
      }

      setState(() {
        _itemId = item.id;
        _itemName = item.name;
        _itemSku = item.skuBarcode;
        _unitController.text = item.defaultUnit;
      });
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

  Future<void> _openItemPicker() async {
    final items = await ref.read(allItemsProvider.future);
    if (!mounted) return;

    String query = '';
    final chosen = await showModalBottomSheet<WarehouseItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? items
              : items
                  .where(
                    (it) =>
                        it.name.toLowerCase().contains(q) ||
                        it.skuBarcode.toLowerCase().contains(q),
                  )
                  .toList(growable: false);

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SizedBox(
              height: 440,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'اختر الصنف',
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    autofocus: true,
                    onChanged: (v) => setModalState(() => query = v),
                    decoration: const InputDecoration(
                      hintText: 'ابحث باسم الصنف أو الباركود...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('لا توجد أصناف مطابقة.'))
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              final it = filtered[idx];
                              return ListTile(
                                title: Text(it.name),
                                subtitle: Text('SKU: ${it.skuBarcode}'),
                                trailing: Text(it.defaultUnit),
                                onTap: () => Navigator.of(ctx).pop(it),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (chosen != null && mounted) {
      setState(() {
        _itemId = chosen.id;
        _itemName = chosen.name;
        _itemSku = chosen.skuBarcode;
        _unitController.text = chosen.defaultUnit;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _createdAt,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _createdAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _createdAt.hour,
        _createdAt.minute,
        _createdAt.second,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_createdAt),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _createdAt = DateTime(
        _createdAt.year,
        _createdAt.month,
        _createdAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _newImageFile = file;
        _newImageBytes = bytes;
        _removeExistingImage = false;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر اختيار الصورة: $error'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _save(StudioConfig studioConfig) async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    final qty = double.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كمية صحيحة أكبر من صفر.')),
      );
      return;
    }

    final hasImageNow = _newImageFile != null ||
        (!_removeExistingImage &&
            widget.log.imageUrl != null &&
            widget.log.imageUrl!.isNotEmpty);

    if (studioConfig.builtInFields.imageAttachment.visible &&
        studioConfig.builtInFields.imageAttachment.required &&
        !hasImageNow) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('إرفاق صورة مطلوب حسب إعدادات الإدارة.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final cleanedCustomData = Map<String, dynamic>.from(_customData)
        ..removeWhere((_, v) => v == null || v.toString().trim().isEmpty);

      await ref.read(warehouseLogsRepositoryProvider).updateLog(
            logId: widget.log.id,
            mainCategory: _mainCategory,
            subCategory: _subCategory,
            movementType: _movementType,
            itemId: _itemId,
            quantity: qty,
            unit: _unitController.text,
            workOrderId: _workOrderId,
            batchNumber: _batchController.text,
            referenceNo: _refController.text,
            fromWarehouse: _fromWarehouse,
            toWarehouse: _toWarehouse,
            notes: _notesController.text,
            customData: cleanedCustomData,
            createdAt: _createdAt,
            existingImageUrl: widget.log.imageUrl,
            newImageFile: _newImageFile,
            removeImage: _removeExistingImage,
          );

      ref.invalidate(activityFeedStreamProvider);
      ref.invalidate(workOrdersSummaryStreamProvider);
      if (widget.log.workOrderId != null) {
        ref.invalidate(
          workOrderDetailStreamProvider(widget.log.workOrderId!),
        );
        ref.invalidate(
          workOrderTimelineStreamProvider(widget.log.workOrderId!),
        );
      }
      if (_workOrderId != null && _workOrderId != widget.log.workOrderId) {
        ref.invalidate(workOrderDetailStreamProvider(_workOrderId!));
        ref.invalidate(workOrderTimelineStreamProvider(_workOrderId!));
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ تعديل الحركة بنجاح'),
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
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmAndDelete() async {
    if (_isSaving || _isDeleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حذف الحركة'),
        content: Text(
          'هل أنت متأكد من حذف حركة «${widget.log.itemName}» نهائياً؟\n'
          'لا يمكن التراجع عن هذا الإجراء بعد التنفيذ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);
    try {
      await ref.read(warehouseLogsRepositoryProvider).deleteLog(widget.log.id);
      ref.invalidate(activityFeedStreamProvider);
      ref.invalidate(workOrdersSummaryStreamProvider);
      if (widget.log.workOrderId != null) {
        ref.invalidate(
          workOrderDetailStreamProvider(widget.log.workOrderId!),
        );
        ref.invalidate(
          workOrderTimelineStreamProvider(widget.log.workOrderId!),
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الحركة بنجاح'),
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
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentUserProfileProvider);
    final canDelete =
        profile != null && profile.canDeleteLog(widget.log.createdBy);
    final studioConfig =
        ref.watch(studioConfigStreamProvider).valueOrNull ??
            StudioConfig.defaults;
    final builtIn = studioConfig.builtInFields;
    final subs = WarehouseHierarchy.subCategoriesFor(_mainCategory);
    final movs = WarehouseHierarchy.movementTypesFor(
      _mainCategory,
      _subCategory,
    );
    final supportsWo = WarehouseHierarchy.supportsWorkOrder(
      _mainCategory,
      _subCategory,
    );
    final isShipping = _mainCategory == MainCategory.shipping;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        18 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.edit_note_rounded, color: AppTheme.primaryColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تعديل الحركة المسجلة',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                'المُسجِّل الأصلي: ${widget.log.createdByName}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 10),

              // تاريخ ووقت الحركة
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'تاريخ ووقت الحركة',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppDateFormatter.formatFull(_createdAt),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickDate,
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: const Text('تعديل التاريخ'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickTime,
                              icon: const Icon(Icons.access_time_rounded),
                              label: const Text('تعديل الوقت'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // القسم الرئيسي والفرعي ونوع الحركة
              DropdownButtonFormField<MainCategory>(
                initialValue: _mainCategory,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'القسم الرئيسي',
                  prefixIcon: Icon(Icons.account_tree_outlined),
                ),
                items: MainCategory.values
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (c) {
                  if (c != null) _onMainCategoryChanged(c);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<SubCategory>(
                      initialValue:
                          subs.contains(_subCategory) ? _subCategory : subs.first,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'القسم الفرعي'),
                      items: subs
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.label),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (s) {
                        if (s != null) _onSubCategoryChanged(s);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<MovementType>(
                      initialValue:
                          movs.contains(_movementType) ? _movementType : movs.first,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'نوع الحركة'),
                      items: movs
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.label),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (m) {
                        if (m != null) setState(() => _movementType = m);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // الصنف
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '$_itemName ($_itemSku)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openItemPicker,
                              icon: const Icon(Icons.list_alt_rounded),
                              label: const Text('تغيير الصنف'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _scanItemBarcode,
                              icon: const Icon(Icons.qr_code_scanner_rounded),
                              label: const Text('مسح الباركود'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_subCategory == SubCategory.transfer) ...[
                Builder(
                  builder: (context) {
                    final warehouseOptions = <String>{
                      ...studioConfig.warehouses,
                      if (_fromWarehouse != null && _fromWarehouse!.isNotEmpty)
                        _fromWarehouse!,
                      if (_toWarehouse != null && _toWarehouse!.isNotEmpty)
                        _toWarehouse!,
                    }.toList(growable: false);

                    return Column(
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: _fromWarehouse,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'محوّل من *',
                            prefixIcon: Icon(Icons.outbox_rounded),
                          ),
                          items: warehouseOptions
                              .map(
                                (w) => DropdownMenuItem(
                                  value: w,
                                  child: Text(w),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) => setState(() => _fromWarehouse = v),
                          validator: (v) {
                            if (_subCategory == SubCategory.transfer &&
                                (v == null || v.trim().isEmpty)) {
                              return 'اختر المخزن المحوّل منه';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _toWarehouse,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'محوّل إلى *',
                            prefixIcon: Icon(Icons.move_to_inbox_rounded),
                          ),
                          items: warehouseOptions
                              .map(
                                (w) => DropdownMenuItem(
                                  value: w,
                                  child: Text(w),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) => setState(() => _toWarehouse = v),
                          validator: (v) {
                            if (_subCategory == SubCategory.transfer) {
                              if (v == null || v.trim().isEmpty) {
                                return 'اختر المخزن المحوّل إليه';
                              }
                              if (v == _fromWarehouse) {
                                return 'يجب أن يختلف عن «محوّل من»';
                              }
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                    );
                  },
                ),
              ],

              // الكمية والوحدة
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _qtyController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _subCategory == SubCategory.transfer
                            ? 'كمية التحويل'
                            : 'الكمية',
                        prefixIcon: const Icon(Icons.numbers_rounded),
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
                      decoration: const InputDecoration(labelText: 'الوحدة'),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'مطلوب' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: studioConfig.units
                    .map(
                      (u) => ActionChip(
                        label: Text(u),
                        onPressed: () => _unitController.text = u,
                      ),
                    )
                    .toList(growable: false),
              ),

              if (supportsWo) ...[
                const SizedBox(height: 12),
                Consumer(
                  builder: (context, ref, _) {
                    final ordersAsync =
                        ref.watch(openWorkOrdersProvider(isShipping));
                    return ordersAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (err, _) => Text(
                        SupabaseErrorMapper.map(err).message,
                        style: const TextStyle(color: AppTheme.errorColor),
                      ),
                      data: (orders) {
                        final items = <DropdownMenuItem<String?>>[
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              isShipping
                                  ? 'تصدير عام (بدون أمر شغل)'
                                  : 'مخزون عام (بدون أمر شغل)',
                            ),
                          ),
                          ...orders.map(
                            (o) => DropdownMenuItem<String?>(
                              value: o.id,
                              child: Text(
                                '#${o.orderNumber} - ${o.clientName} (${o.itemName})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ];

                        if (_workOrderId != null &&
                            !orders.any((o) => o.id == _workOrderId)) {
                          items.add(
                            DropdownMenuItem<String?>(
                              value: _workOrderId,
                              child: Text(
                                '#${widget.log.workOrderNumber ?? _workOrderId} - ${widget.log.workOrderClientName ?? 'أمر شغل مرتبط'}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          );
                        }

                        return DropdownButtonFormField<String?>(
                          initialValue: _workOrderId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'ربط بأمر شغل',
                            prefixIcon: Icon(Icons.assignment_outlined),
                          ),
                          items: items,
                          onChanged: (v) => setState(() => _workOrderId = v),
                        );
                      },
                    );
                  },
                ),
              ],

              if (builtIn.batchNumber.visible ||
                  _batchController.text.isNotEmpty) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _batchController,
                  decoration: InputDecoration(
                    labelText: builtIn.batchNumber.required
                        ? '${builtIn.batchNumber.label} *'
                        : '${builtIn.batchNumber.label} (اختياري)',
                    prefixIcon: const Icon(Icons.confirmation_number_outlined),
                  ),
                  validator: (v) {
                    if (builtIn.batchNumber.visible &&
                        builtIn.batchNumber.required &&
                        (v == null || v.trim().isEmpty)) {
                      return 'هذا الحقل مطلوب';
                    }
                    return null;
                  },
                ),
              ],

              if (builtIn.referenceNo.visible ||
                  _refController.text.isNotEmpty) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _refController,
                  decoration: InputDecoration(
                    labelText: builtIn.referenceNo.required
                        ? '${builtIn.referenceNo.label} *'
                        : '${builtIn.referenceNo.label} (اختياري)',
                    prefixIcon: const Icon(Icons.receipt_outlined),
                  ),
                  validator: (v) {
                    if (builtIn.referenceNo.visible &&
                        builtIn.referenceNo.required &&
                        (v == null || v.trim().isEmpty)) {
                      return 'هذا الحقل مطلوب';
                    }
                    return null;
                  },
                ),
              ],

              if (builtIn.notes.visible ||
                  _notesController.text.isNotEmpty) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: builtIn.notes.required
                        ? '${builtIn.notes.label} *'
                        : '${builtIn.notes.label} (اختياري)',
                    prefixIcon: const Icon(Icons.notes_rounded),
                  ),
                  validator: (v) {
                    if (builtIn.notes.visible &&
                        builtIn.notes.required &&
                        (v == null || v.trim().isEmpty)) {
                      return 'هذا الحقل مطلوب';
                    }
                    return null;
                  },
                ),
              ],

              DynamicFieldsFormSection(
                targetEntity: FieldTargetEntity.warehouseLog,
                mainCategory: _mainCategory,
                subCategory: _subCategory,
                movementType: _movementType,
                values: _customData,
                onChanged: (key, val) => setState(() => _customData[key] = val),
              ),

              if (builtIn.imageAttachment.visible) ...[
                const SizedBox(height: 12),
                if (!kIsWeb &&
                    (defaultTargetPlatform == TargetPlatform.windows ||
                        defaultTargetPlatform == TargetPlatform.linux))
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('تغيير الصورة من الجهاز'),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('تغيير بالكاميرا'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('من المعرض'),
                        ),
                      ),
                    ],
                  ),
              ],

              if (_newImageBytes != null) ...[
                const SizedBox(height: 10),
                Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _newImageBytes!,
                        height: 130,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    IconButton.filled(
                      onPressed: () => setState(() {
                        _newImageFile = null;
                        _newImageBytes = null;
                      }),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ] else if (!_removeExistingImage &&
                  widget.log.imageUrl != null &&
                  widget.log.imageUrl!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        widget.log.imageUrl!,
                        height: 130,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'إزالة الصورة',
                      onPressed: () =>
                          setState(() => _removeExistingImage = true),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: (_isSaving || _isDeleting)
                    ? null
                    : () => _save(studioConfig),
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(_isSaving ? 'جاري حفظ التعديل...' : 'حفظ التعديلات'),
              ),
              if (canDelete) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.errorColor,
                    side: const BorderSide(color: AppTheme.errorColor),
                  ),
                  onPressed: (_isSaving || _isDeleting)
                      ? null
                      : _confirmAndDelete,
                  icon: _isDeleting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.errorColor,
                          ),
                        )
                      : const Icon(Icons.delete_outline_rounded),
                  label: Text(
                    _isDeleting ? 'جاري حذف الحركة...' : 'حذف هذه الحركة نهائياً',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
