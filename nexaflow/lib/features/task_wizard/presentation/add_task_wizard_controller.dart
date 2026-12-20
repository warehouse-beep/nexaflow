import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/app_exception.dart';
import '../../activity_feed/domain/warehouse_log.dart';
import '../../activity_feed/presentation/activity_feed_providers.dart';
import '../../items/domain/warehouse_item.dart';
import '../../shipping/presentation/shipping_providers.dart';

class AddTaskWizardState {
  const AddTaskWizardState({
    this.currentStep = 0,
    this.mainCategory,
    this.subCategory,
    this.movementType,
    this.selectedItem,
    this.workOrderId,
    this.fromWarehouse,
    this.toWarehouse,
    this.imageFile,
    this.isSubmitting = false,
  });

  final int currentStep;
  final MainCategory? mainCategory;
  final SubCategory? subCategory;
  final MovementType? movementType;
  final WarehouseItem? selectedItem;
  final String? workOrderId;
  final String? fromWarehouse;
  final String? toWarehouse;
  final XFile? imageFile;
  final bool isSubmitting;

  bool get isTransfer => subCategory == SubCategory.transfer;

  bool get supportsWorkOrder =>
      mainCategory != null &&
      subCategory != null &&
      WarehouseHierarchy.supportsWorkOrder(mainCategory!, subCategory!);

  AddTaskWizardState copyWith({
    int? currentStep,
    MainCategory? mainCategory,
    bool clearMainCategory = false,
    SubCategory? subCategory,
    bool clearSubCategory = false,
    MovementType? movementType,
    bool clearMovementType = false,
    WarehouseItem? selectedItem,
    bool clearSelectedItem = false,
    String? workOrderId,
    bool clearWorkOrderId = false,
    String? fromWarehouse,
    bool clearFromWarehouse = false,
    String? toWarehouse,
    bool clearToWarehouse = false,
    XFile? imageFile,
    bool clearImageFile = false,
    bool? isSubmitting,
  }) {
    return AddTaskWizardState(
      currentStep: currentStep ?? this.currentStep,
      mainCategory:
          clearMainCategory ? null : (mainCategory ?? this.mainCategory),
      subCategory: clearSubCategory ? null : (subCategory ?? this.subCategory),
      movementType:
          clearMovementType ? null : (movementType ?? this.movementType),
      selectedItem:
          clearSelectedItem ? null : (selectedItem ?? this.selectedItem),
      workOrderId: clearWorkOrderId ? null : (workOrderId ?? this.workOrderId),
      fromWarehouse:
          clearFromWarehouse ? null : (fromWarehouse ?? this.fromWarehouse),
      toWarehouse:
          clearToWarehouse ? null : (toWarehouse ?? this.toWarehouse),
      imageFile: clearImageFile ? null : (imageFile ?? this.imageFile),
      isSubmitting: isSubmitting ?? this.isSubmitting,
    );
  }
}

final addTaskWizardProvider = StateNotifierProvider.autoDispose<
    AddTaskWizardController, AddTaskWizardState>((ref) {
  return AddTaskWizardController(ref);
});

class AddTaskWizardController extends StateNotifier<AddTaskWizardState> {
  AddTaskWizardController(this._ref) : super(const AddTaskWizardState());

  final Ref _ref;

  void applyFromLog({
    required WarehouseLog log,
    required WarehouseItem item,
  }) {
    state = AddTaskWizardState(
      currentStep: 2,
      mainCategory: log.mainCategory,
      subCategory: log.subCategory,
      movementType: log.movementType,
      selectedItem: item,
      workOrderId: WarehouseHierarchy.supportsWorkOrder(
        log.mainCategory,
        log.subCategory,
      )
          ? log.workOrderId
          : null,
      fromWarehouse:
          log.subCategory == SubCategory.transfer ? log.fromWarehouse : null,
      toWarehouse:
          log.subCategory == SubCategory.transfer ? log.toWarehouse : null,
    );
  }

  void applyPreset({String? mainLabel, String? subLabel}) {
    if (mainLabel == null || mainLabel.isEmpty) return;
    try {
      final main = MainCategory.fromValue(mainLabel);
      SubCategory? sub;
      MovementType? mov;
      int step = 1;

      if (subLabel != null && subLabel.isNotEmpty) {
        final candidate = SubCategory.fromValue(subLabel);
        if (WarehouseHierarchy.subCategoriesFor(main).contains(candidate)) {
          sub = candidate;
          final allowedMovs = WarehouseHierarchy.movementTypesFor(main, sub);
          if (allowedMovs.length == 1) {
            mov = allowedMovs.first;
            step = 2;
          }
        }
      }

      state = AddTaskWizardState(
        currentStep: step,
        mainCategory: main,
        subCategory: sub,
        movementType: mov,
      );
    } catch (_) {
      // تجاهل أي بارامترات غير صالحة في الرابط
    }
  }

  void selectMainCategory(MainCategory main) {
    final subs = WarehouseHierarchy.subCategoriesFor(main);
    final autoSub = subs.length == 1 ? subs.first : null;
    final autoMov = autoSub != null
        ? WarehouseHierarchy.movementTypesFor(main, autoSub)
        : const <MovementType>[];

    state = state.copyWith(
      mainCategory: main,
      subCategory: autoSub,
      clearSubCategory: autoSub == null,
      movementType: autoMov.length == 1 ? autoMov.first : null,
      clearMovementType: autoMov.length != 1,
      clearWorkOrderId: true,
      clearFromWarehouse: true,
      clearToWarehouse: true,
      currentStep: autoSub != null && autoMov.length == 1 ? 2 : 1,
    );
  }

  void selectSubCategory(SubCategory sub) {
    final main = state.mainCategory;
    if (main == null) return;
    final movs = WarehouseHierarchy.movementTypesFor(main, sub);

    state = state.copyWith(
      subCategory: sub,
      movementType: movs.length == 1 ? movs.first : null,
      clearMovementType: movs.length != 1,
      clearWorkOrderId: true,
      clearFromWarehouse: sub != SubCategory.transfer,
      clearToWarehouse: sub != SubCategory.transfer,
      currentStep: movs.length == 1 ? 2 : 1,
    );
  }

  void selectMovementType(MovementType type) {
    state = state.copyWith(
      movementType: type,
      currentStep: 2,
    );
  }

  void goToStep(int step) {
    state = state.copyWith(currentStep: step.clamp(0, 2));
  }

  void selectItem(WarehouseItem item) {
    state = state.copyWith(selectedItem: item);
  }

  void selectWorkOrder(String? workOrderId) {
    state = state.copyWith(
      workOrderId: workOrderId,
      clearWorkOrderId: workOrderId == null,
    );
  }

  void selectFromWarehouse(String? warehouse) {
    state = state.copyWith(
      fromWarehouse: warehouse,
      clearFromWarehouse: warehouse == null,
    );
  }

  void selectToWarehouse(String? warehouse) {
    state = state.copyWith(
      toWarehouse: warehouse,
      clearToWarehouse: warehouse == null,
    );
  }

  void setImageFile(XFile? file) {
    state = state.copyWith(
      imageFile: file,
      clearImageFile: file == null,
    );
  }

  Future<void> submit({
    required double quantity,
    required String unit,
    String? batchNumber,
    String? referenceNo,
    String? notes,
    Map<String, dynamic> customData = const {},
    DateTime? createdAt,
  }) async {
    final main = state.mainCategory;
    final sub = state.subCategory;
    final mov = state.movementType;
    final item = state.selectedItem;

    if (main == null || sub == null || mov == null) {
      throw const AppException('يرجى استكمال اختيار القسم ونوع الحركة.');
    }
    if (item == null) {
      throw const AppException('يرجى اختيار الصنف أو مسح الباركود.');
    }
    if (sub == SubCategory.transfer) {
      if (state.fromWarehouse == null ||
          state.fromWarehouse!.trim().isEmpty ||
          state.toWarehouse == null ||
          state.toWarehouse!.trim().isEmpty) {
        throw const AppException('يرجى اختيار المخزن المُحوَّل منه والمخزن المُحوَّل إليه.');
      }
      if (state.fromWarehouse == state.toWarehouse) {
        throw const AppException('لا يمكن التحويل إلى نفس المخزن.');
      }
    }
    if (quantity <= 0) {
      throw const AppException('يرجى إدخال كمية صحيحة أكبر من صفر.');
    }

    state = state.copyWith(isSubmitting: true);
    try {
      await _ref.read(warehouseLogsRepositoryProvider).createLog(
            mainCategory: main,
            subCategory: sub,
            movementType: mov,
            itemId: item.id,
            quantity: quantity,
            unit: unit,
            workOrderId: state.workOrderId,
            batchNumber: batchNumber,
            referenceNo: referenceNo,
            fromWarehouse: state.fromWarehouse,
            toWarehouse: state.toWarehouse,
            notes: notes,
            customData: customData,
            createdAt: createdAt,
            imageFile: state.imageFile,
          );

      _ref.invalidate(activityFeedStreamProvider);
      _ref.invalidate(workOrdersSummaryStreamProvider);

      state = const AddTaskWizardState();
    } finally {
      if (mounted) {
        state = state.copyWith(isSubmitting: false);
      }
    }
  }
}
