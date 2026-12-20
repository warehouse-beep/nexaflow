import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../core/widgets/celebration_overlay.dart';
import '../../activity_feed/presentation/activity_feed_providers.dart';
import '../../admin_studio/domain/custom_field_definition.dart';
import '../../admin_studio/domain/studio_settings.dart';
import '../../admin_studio/presentation/admin_studio_providers.dart';
import '../../admin_studio/presentation/widgets/dynamic_fields_form_section.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../items/domain/warehouse_item.dart';
import '../../items/presentation/items_providers.dart';
import '../../shipping/presentation/shipping_providers.dart';
import 'add_task_wizard_controller.dart';

class AddTaskWizardScreen extends ConsumerStatefulWidget {
  const AddTaskWizardScreen({
    super.key,
    this.initialMain,
    this.initialSub,
  });

  final String? initialMain;
  final String? initialSub;

  @override
  ConsumerState<AddTaskWizardScreen> createState() =>
      _AddTaskWizardScreenState();
}

class _AddTaskWizardScreenState extends ConsumerState<AddTaskWizardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _unitController = TextEditingController();
  final _batchController = TextEditingController();
  final _refController = TextEditingController();
  final _notesController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final Map<String, dynamic> _customData = {};

  Uint8List? _imagePreviewBytes;
  DateTime? _selectedDateTime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialMain != null) {
        ref.read(addTaskWizardProvider.notifier).applyPreset(
              mainLabel: widget.initialMain,
              subLabel: widget.initialSub,
            );
      }
    });
  }

  @override
  void didUpdateWidget(covariant AddTaskWizardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMain != oldWidget.initialMain ||
        widget.initialSub != oldWidget.initialSub) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (widget.initialMain != null) {
          ref.read(addTaskWizardProvider.notifier).applyPreset(
                mainLabel: widget.initialMain,
                subLabel: widget.initialSub,
              );
        }
      });
    }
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

      ref.read(addTaskWizardProvider.notifier).selectItem(item);
      _unitController.text = item.defaultUnit;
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

    final chosen = await showModalBottomSheet<WarehouseItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ItemPickerModal(items: items),
    );

    if (chosen != null && mounted) {
      ref.read(addTaskWizardProvider.notifier).selectItem(chosen);
      _unitController.text = chosen.defaultUnit;
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source);
      if (file == null || !mounted) return;
      final preview = await file.readAsBytes();
      if (!mounted) return;

      ref.read(addTaskWizardProvider.notifier).setImageFile(file);
      setState(() => _imagePreviewBytes = preview);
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

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final base = _selectedDateTime ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDateTime = DateTime(
        picked.year,
        picked.month,
        picked.day,
        base.hour,
        base.minute,
        base.second,
      );
    });
  }

  Future<void> _pickTime() async {
    final base = _selectedDateTime ?? DateTime.now();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDateTime = DateTime(
        base.year,
        base.month,
        base.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _submitForm(StudioConfig studioConfig) async {
    if (!_formKey.currentState!.validate()) return;
    final state = ref.read(addTaskWizardProvider);
    if (state.isSubmitting) return;

    if (studioConfig.builtInFields.imageAttachment.visible &&
        studioConfig.builtInFields.imageAttachment.required &&
        state.imageFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('إرفاق صورة مطلوب حسب إعدادات الإدارة.')),
      );
      return;
    }

    final qty = double.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كمية صحيحة أكبر من صفر.')),
      );
      return;
    }

    try {
      final cleanedCustomData = Map<String, dynamic>.from(_customData)
        ..removeWhere((_, v) => v == null || v.toString().trim().isEmpty);

      await ref.read(addTaskWizardProvider.notifier).submit(
            quantity: qty,
            unit: _unitController.text,
            batchNumber: studioConfig.builtInFields.batchNumber.visible
                ? _batchController.text
                : null,
            referenceNo: studioConfig.builtInFields.referenceNo.visible
                ? _refController.text
                : null,
            notes: studioConfig.builtInFields.notes.visible
                ? _notesController.text
                : null,
            customData: cleanedCustomData,
            createdAt: _selectedDateTime,
          );

      if (!mounted) return;
      final profile = ref.read(currentUserProfileProvider);
      final logsNow = ref.read(activityFeedStreamProvider).valueOrNull ?? const [];
      final today = DateTime.now();
      final myTodayCount = profile == null
          ? 1
          : logsNow.where((l) {
              final d = l.createdAt.toLocal();
              return l.createdBy == profile.id &&
                  d.year == today.year &&
                  d.month == today.month &&
                  d.day == today.day;
            }).length +
              1;
      final firstName =
          FeedbackService.firstNameOf(profile?.fullName ?? 'بطل');

      FeedbackService.onSuccess();
      if (profile != null) {
        LocalNotificationService.rescheduleCheckInReminder(profile.fullName);
      }

      _qtyController.clear();
      _unitController.clear();
      _batchController.clear();
      _refController.clear();
      _notesController.clear();
      _customData.clear();
      setState(() {
        _imagePreviewBytes = null;
        _selectedDateTime = null;
      });

      final isMilestone = myTodayCount == 1 ||
          myTodayCount == 5 ||
          myTodayCount == 10 ||
          myTodayCount == 20;
      if (isMilestone) {
        FeedbackService.onCelebration();
        CelebrationOverlay.show(
          context,
          message: myTodayCount == 10
              ? 'ألف مبروك يا $firstName! كمّلت هدف اليوم (10 حركات) 🏆'
              : 'عاش يا $firstName! دي الحركة رقم $myTodayCount النهاردة 🔥',
        );
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FeedbackService.motivationalMessage(
              firstName: firstName,
              todayLogs: myTodayCount,
            ),
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
      context.go('/feed');
    } catch (error) {
      if (!mounted) return;
      final mapped = SupabaseErrorMapper.map(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(mapped.message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _repeatLastLog() async {
    final profile = ref.read(currentUserProfileProvider);
    final logs = ref.read(activityFeedStreamProvider).valueOrNull ?? const [];
    if (logs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد حركات سابقة لتكرارها بعد.')),
      );
      return;
    }

    final latest = logs.firstWhere(
      (l) => profile != null && l.createdBy == profile.id,
      orElse: () => logs.first,
    );

    final item = WarehouseItem(
      id: latest.itemId,
      skuBarcode: latest.itemSku,
      name: latest.itemName,
      defaultUnit: latest.unit,
      createdAt: latest.createdAt,
    );

    ref.read(addTaskWizardProvider.notifier).applyFromLog(
          log: latest,
          item: item,
        );
    _unitController.text = latest.unit;
    _batchController.text = latest.batchNumber ?? '';
    _refController.text = latest.referenceNo ?? '';
    FeedbackService.onSuccess();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم تحميل بيانات آخر حركة (${latest.itemName}) — أدخل الكمية فقط!'),
        backgroundColor: AppTheme.secondaryColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addTaskWizardProvider);
    final controller = ref.read(addTaskWizardProvider.notifier);
    final studioConfig =
        ref.watch(studioConfigStreamProvider).valueOrNull ??
            StudioConfig.defaults;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تسجيل مهمة / حركة جديدة'),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _repeatLastLog,
            icon: const Icon(Icons.replay_rounded, size: 18),
            label: const Text('كرر الأخيرة'),
          ),
        ],
      ),
      body: Stepper(
        currentStep: state.currentStep,
        onStepTapped: (step) {
          if (step == 0) {
            controller.goToStep(0);
          } else if (step == 1 && state.mainCategory != null) {
            controller.goToStep(1);
          } else if (step == 2 &&
              state.mainCategory != null &&
              state.subCategory != null &&
              state.movementType != null) {
            controller.goToStep(2);
          }
        },
        controlsBuilder: (_, __) => const SizedBox.shrink(),
        steps: [
          Step(
            title: Text(
              state.mainCategory == null
                  ? '1. اختر القسم الرئيسي'
                  : '1. القسم الرئيسي: ${state.mainCategory!.label}',
            ),
            isActive: state.currentStep >= 0,
            state: state.mainCategory != null
                ? StepState.complete
                : StepState.indexed,
            content: _StepOneMainCategory(
              selected: state.mainCategory,
              onSelect: controller.selectMainCategory,
            ),
          ),
          Step(
            title: Text(
              state.subCategory == null
                  ? '2. القسم الفرعي ونوع الحركة'
                  : '2. ${state.subCategory!.label} (${state.movementType?.label ?? "-"})',
            ),
            isActive: state.currentStep >= 1,
            state: state.subCategory != null && state.movementType != null
                ? StepState.complete
                : StepState.indexed,
            content: _StepTwoSubAndMovement(
              mainCategory: state.mainCategory,
              selectedSub: state.subCategory,
              selectedMovement: state.movementType,
              onSelectSub: controller.selectSubCategory,
              onSelectMovement: controller.selectMovementType,
            ),
          ),
          Step(
            title: const Text('3. تفاصيل الصنف والكمية'),
            isActive: state.currentStep >= 2,
            content: _buildStepThreeDetails(state, controller, studioConfig),
          ),
        ],
      ),
    );
  }

  Widget _buildStepThreeDetails(
    AddTaskWizardState state,
    AddTaskWizardController controller,
    StudioConfig studioConfig,
  ) {
    final isShipping = state.mainCategory == MainCategory.shipping;
    final builtIn = studioConfig.builtInFields;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    state.selectedItem == null
                        ? 'لم يتم اختيار صنف بعد'
                        : '${state.selectedItem!.name} (${state.selectedItem!.skuBarcode})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _openItemPicker,
                          icon: const Icon(Icons.list_alt_rounded),
                          label: const Text('اختر من القائمة'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'تاريخ ووقت الحركة',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                      if (_selectedDateTime != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () =>
                              setState(() => _selectedDateTime = null),
                          icon: const Icon(Icons.restore_rounded, size: 16),
                          label: const Text('الوقت الحالي'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedDateTime == null
                        ? 'الوقت الحالي (تلقائي عند الحفظ)'
                        : AppDateFormatter.formatFull(_selectedDateTime!),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: _selectedDateTime == null
                              ? const Color(0xFF64748B)
                              : AppTheme.primaryColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: const Text('اختيار التاريخ'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickTime,
                          icon: const Icon(Icons.access_time_rounded),
                          label: const Text('اختيار الوقت'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (state.isTransfer) ...[
            Card(
              color: const Color(0xFFF0F9FF),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.swap_horiz_rounded,
                          color: Color(0xFF0284C7),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'تفاصيل التحويل بين المخازن',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: Color(0xFF0369A1),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: studioConfig.warehouses.contains(state.fromWarehouse)
                          ? state.fromWarehouse
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'محوّل من *',
                        prefixIcon: Icon(Icons.outbox_rounded),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      items: studioConfig.warehouses
                          .map(
                            (w) => DropdownMenuItem(
                              value: w,
                              child: Text(w),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: controller.selectFromWarehouse,
                      validator: (v) {
                        if (state.isTransfer &&
                            (v == null || v.trim().isEmpty)) {
                          return 'اختر المخزن المحوّل منه';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: studioConfig.warehouses.contains(state.toWarehouse)
                          ? state.toWarehouse
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'محوّل إلى *',
                        prefixIcon: Icon(Icons.move_to_inbox_rounded),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      items: studioConfig.warehouses
                          .map(
                            (w) => DropdownMenuItem(
                              value: w,
                              child: Text(w),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: controller.selectToWarehouse,
                      validator: (v) {
                        if (state.isTransfer) {
                          if (v == null || v.trim().isEmpty) {
                            return 'اختر المخزن المحوّل إليه';
                          }
                          if (v == state.fromWarehouse) {
                            return 'يجب اختيار مخزن مختلف عن «محوّل من»';
                          }
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _qtyController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: state.isTransfer ? 'كمية التحويل' : 'الكمية',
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
          const SizedBox(height: 8),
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
          if (state.supportsWorkOrder) ...[
            const SizedBox(height: 14),
            _WorkOrderSelector(
              forExport: isShipping,
              selectedWorkOrderId: state.workOrderId,
              onChanged: controller.selectWorkOrder,
            ),
          ],
          if (builtIn.batchNumber.visible) ...[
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
                if (builtIn.batchNumber.required &&
                    (v == null || v.trim().isEmpty)) {
                  return 'هذا الحقل مطلوب';
                }
                return null;
              },
            ),
          ],
          if (builtIn.referenceNo.visible) ...[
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
                if (builtIn.referenceNo.required &&
                    (v == null || v.trim().isEmpty)) {
                  return 'هذا الحقل مطلوب';
                }
                return null;
              },
            ),
          ],
          if (builtIn.notes.visible) ...[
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
                if (builtIn.notes.required &&
                    (v == null || v.trim().isEmpty)) {
                  return 'هذا الحقل مطلوب';
                }
                return null;
              },
            ),
          ],
          DynamicFieldsFormSection(
            targetEntity: FieldTargetEntity.warehouseLog,
            mainCategory: state.mainCategory,
            subCategory: state.subCategory,
            movementType: state.movementType,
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
                  label: Text(
                    builtIn.imageAttachment.required
                        ? 'اختيار صورة من الجهاز *'
                        : 'اختيار صورة من الجهاز',
                  ),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: Text(
                        builtIn.imageAttachment.required
                            ? 'التقاط صورة *'
                            : 'التقاط صورة',
                      ),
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
          if (_imagePreviewBytes != null) ...[
            const SizedBox(height: 10),
            Stack(
              alignment: Alignment.topLeft,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    _imagePreviewBytes!,
                    height: 140,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                IconButton.filled(
                  onPressed: () {
                    controller.setImageFile(null);
                    setState(() => _imagePreviewBytes = null);
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed:
                state.isSubmitting ? null : () => _submitForm(studioConfig),
            icon: state.isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_rounded),
            label: Text(
              state.isSubmitting
                  ? 'جاري الحفظ والرفع...'
                  : 'تأكيد وتسجيل الحركة',
            ),
          ),
        ],
      ),
    );
  }
}

class _StepOneMainCategory extends StatelessWidget {
  const _StepOneMainCategory({
    required this.selected,
    required this.onSelect,
  });

  final MainCategory? selected;
  final ValueChanged<MainCategory> onSelect;

  IconData _iconFor(MainCategory c) {
    switch (c) {
      case MainCategory.other:
        return Icons.category_rounded;
      case MainCategory.shipping:
        return Icons.local_shipping_rounded;
      case MainCategory.production:
        return Icons.warehouse_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: MainCategory.values.map((cat) {
        final isSelected = selected == cat;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SizedBox(
            height: 60,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor:
                    isSelected ? AppTheme.primaryColor : Colors.white,
                foregroundColor:
                    isSelected ? Colors.white : AppTheme.primaryColor,
              ),
              onPressed: () => onSelect(cat),
              icon: Icon(_iconFor(cat), size: 26),
              label: Text(
                cat.label,
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }
}

class _StepTwoSubAndMovement extends StatelessWidget {
  const _StepTwoSubAndMovement({
    required this.mainCategory,
    required this.selectedSub,
    required this.selectedMovement,
    required this.onSelectSub,
    required this.onSelectMovement,
  });

  final MainCategory? mainCategory;
  final SubCategory? selectedSub;
  final MovementType? selectedMovement;
  final ValueChanged<SubCategory> onSelectSub;
  final ValueChanged<MovementType> onSelectMovement;

  @override
  Widget build(BuildContext context) {
    if (mainCategory == null) {
      return const Text('يرجى اختيار القسم الرئيسي أولاً.');
    }

    final subs = WarehouseHierarchy.subCategoriesFor(mainCategory!);
    final movs = selectedSub != null
        ? WarehouseHierarchy.movementTypesFor(mainCategory!, selectedSub!)
        : const <MovementType>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'اختر القسم الفرعي:',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: subs.map((sub) {
            final isSelected = selectedSub == sub;
            return ChoiceChip(
              label: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  sub.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : AppTheme.primaryColor,
                  ),
                ),
              ),
              selected: isSelected,
              selectedColor: AppTheme.primaryColor,
              onSelected: (_) => onSelectSub(sub),
            );
          }).toList(growable: false),
        ),
        if (movs.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'نوع الحركة:',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: movs.map((mov) {
              final isSelected = selectedMovement == mov;
              final color = WarehouseHierarchy.badgeColorFor(
                mainCategory: mainCategory!,
                movementType: mov,
              );
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isSelected ? color : Colors.white,
                        foregroundColor: isSelected ? Colors.white : color,
                        side: BorderSide(color: color, width: 1.5),
                      ),
                      onPressed: () => onSelectMovement(mov),
                      child: Text(mov.label),
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ],
      ],
    );
  }
}

class _WorkOrderSelector extends ConsumerWidget {
  const _WorkOrderSelector({
    required this.forExport,
    required this.selectedWorkOrderId,
    required this.onChanged,
  });

  final bool forExport;
  final String? selectedWorkOrderId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(openWorkOrdersProvider(forExport));

    return ordersAsync.when(
      loading: () => const LinearProgressIndicator(),
      error: (err, _) => Text(
        SupabaseErrorMapper.map(err).message,
        style: const TextStyle(color: AppTheme.errorColor),
      ),
      data: (orders) {
        final validSelected = orders.any((o) => o.id == selectedWorkOrderId)
            ? selectedWorkOrderId
            : null;

        return DropdownButtonFormField<String?>(
          initialValue: validSelected,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'ربط بأمر شغل',
            prefixIcon: Icon(Icons.assignment_outlined),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                forExport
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
          ],
          onChanged: onChanged,
        );
      },
    );
  }
}

class _ItemPickerModal extends StatefulWidget {
  const _ItemPickerModal({required this.items});

  final List<WarehouseItem> items;

  @override
  State<_ItemPickerModal> createState() => _ItemPickerModalState();
}

class _ItemPickerModalState extends State<_ItemPickerModal> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.items.where((item) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      return item.name.toLowerCase().contains(q) ||
          item.skuBarcode.toLowerCase().contains(q);
    }).toList(growable: false);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: 460,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'اختر الصنف',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              onChanged: (val) => setState(() => _query = val),
              decoration: const InputDecoration(
                hintText: 'ابحث باسم الصنف أو الباركود...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('لا توجد أصناف مطابقة.'))
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return ListTile(
                          title: Text(item.name),
                          subtitle: Text('SKU: ${item.skuBarcode}'),
                          trailing: Text(item.defaultUnit),
                          onTap: () => Navigator.of(context).pop(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
