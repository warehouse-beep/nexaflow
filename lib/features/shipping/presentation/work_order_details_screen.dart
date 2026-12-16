import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../activity_feed/domain/warehouse_log.dart';
import '../../activity_feed/presentation/widgets/edit_warehouse_log_sheet.dart';
import '../../admin_studio/domain/custom_field_definition.dart';
import '../../admin_studio/presentation/widgets/custom_data_badges.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/work_order_summary.dart';
import 'shipping_providers.dart';

class WorkOrderDetailsScreen extends ConsumerStatefulWidget {
  const WorkOrderDetailsScreen({
    super.key,
    required this.workOrderId,
  });

  final String workOrderId;

  @override
  ConsumerState<WorkOrderDetailsScreen> createState() =>
      _WorkOrderDetailsScreenState();
}

class _WorkOrderDetailsScreenState
    extends ConsumerState<WorkOrderDetailsScreen> {
  bool _isUpdatingStatus = false;

  Future<void> _updateStatus(WorkOrderStatus newStatus) async {
    if (_isUpdatingStatus) return;
    setState(() => _isUpdatingStatus = true);

    try {
      await ref.read(workOrdersRepositoryProvider).updateWorkOrderStatus(
            workOrderId: widget.workOrderId,
            status: newStatus,
          );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث الحالة إلى: ${newStatus.label}'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final mapped = SupabaseErrorMapper.map(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(mapped.message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingStatus = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync =
        ref.watch(workOrderDetailStreamProvider(widget.workOrderId));
    final timelineAsync =
        ref.watch(workOrderTimelineStreamProvider(widget.workOrderId));
    final profile = ref.watch(currentUserProfileProvider);
    final canManageOrders = profile?.canManageWorkOrdersAndItems ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل أمر الشغل'),
      ),
      body: orderAsync.when(
        loading: () =>
            const AppLoadingView(message: 'جاري تحميل تفاصيل أمر الشغل...'),
        error: (err, _) => AppErrorView(
          error: err,
          onRetry: () {
            ref.invalidate(workOrderDetailStreamProvider(widget.workOrderId));
            ref.invalidate(workOrderTimelineStreamProvider(widget.workOrderId));
          },
        ),
        data: (order) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _OrderSummaryHeader(order: order),
              const SizedBox(height: 14),
              if (canManageOrders)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تحديث حالة أمر الشغل',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: WorkOrderStatus.values.map((status) {
                            final isCurrent = order.status == status;
                            return ChoiceChip(
                              label: Text(status.label),
                              selected: isCurrent,
                              selectedColor: status.color.withValues(alpha: 0.2),
                              onSelected: _isUpdatingStatus || isCurrent
                                  ? null
                                  : (_) => _updateStatus(status),
                            );
                          }).toList(growable: false),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              Text(
                'السجل الزمني للحركات المرتبطة',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              timelineAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => AppErrorView(
                  error: err,
                  onRetry: () => ref.invalidate(
                    workOrderTimelineStreamProvider(widget.workOrderId),
                  ),
                ),
                data: (logs) {
                  if (logs.isEmpty) {
                    return const EmptyStateView(
                      icon: Icons.timeline_rounded,
                      title: 'لا توجد حركات مرتبطة حتى الآن',
                      subtitle:
                          'ستظهر هنا كل حركات الصرف والاستلام من التعبئة وحركات التصدير المرتبطة بهذا الأمر.',
                    );
                  }

                  return Column(
                    children: logs
                        .map(
                          (log) => _TimelineEntryTile(
                            log: log,
                            onEdit: profile != null &&
                                    profile.canEditLog(log.createdBy)
                                ? () => EditWarehouseLogSheet.show(
                                      context,
                                      log: log,
                                    )
                                : null,
                          ),
                        )
                        .toList(growable: false),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OrderSummaryHeader extends StatelessWidget {
  const _OrderSummaryHeader({required this.order});

  final WorkOrderSummary order;

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'أمر شغل #${order.orderNumber}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: order.status.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    order.status.label,
                    style: TextStyle(
                      color: order.status.color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('العميل / الوجهة: ${order.clientName}'),
            Text('الصنف: ${order.itemName} (${order.itemSku})'),
            Text('أنشئ بواسطة: ${order.createdByName}'),
            Text('تاريخ الإنشاء: ${AppDateFormatter.formatFull(order.createdAt)}'),
            if (order.notes != null && order.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('ملاحظات: ${order.notes}'),
            ],
            if (order.customData.isNotEmpty)
              CustomDataBadges(
                targetEntity: FieldTargetEntity.workOrder,
                customData: order.customData,
              ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('نسبة الإنجاز (المستلم / المطلوب)'),
                Text(
                  '${order.progressPercentage.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: order.status.color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: order.progressFraction,
                minHeight: 12,
                backgroundColor: const Color(0xFFE2E8F0),
                color: order.status.color,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _StatChip(
                  label: 'المطلوب',
                  value: '${_fmt(order.targetQuantity)} ${order.unit}',
                  color: AppTheme.primaryColor,
                ),
                _StatChip(
                  label: 'المنصرف للتعبئة',
                  value: '${_fmt(order.totalIssued)} ${order.unit}',
                  color: const Color(0xFFEA580C),
                ),
                _StatChip(
                  label: 'المستلم من التعبئة',
                  value: '${_fmt(order.totalReceived)} ${order.unit}',
                  color: const Color(0xFF15803D),
                ),
                _StatChip(
                  label: 'المتبقي',
                  value: '${_fmt(order.remainingQty)} ${order.unit}',
                  color: const Color(0xFFDC2626),
                ),
                _StatChip(
                  label: 'المُصدّر',
                  value: '${_fmt(order.totalExported)} ${order.unit}',
                  color: const Color(0xFF1D4ED8),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineEntryTile extends StatelessWidget {
  const _TimelineEntryTile({
    required this.log,
    this.onEdit,
  });

  final WarehouseLog log;
  final VoidCallback? onEdit;

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final color = WarehouseHierarchy.badgeColorFor(
      mainCategory: log.mainCategory,
      movementType: log.movementType,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            log.fullPathLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                        Text(
                          '${_fmt(log.quantity)} ${log.unit}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: color,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('الموظف: ${log.createdByName}'),
                    Text(
                      AppDateFormatter.formatFull(log.createdAt),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    if (log.updatedAt != null)
                      Text(
                        'معدلة${log.updatedByName != null ? ' بواسطة ${log.updatedByName}' : ''}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF0369A1),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (log.batchNumber != null)
                      Text('التشغيلة: ${log.batchNumber}'),
                    if (log.referenceNo != null)
                      Text('المرجع/البوليصة: ${log.referenceNo}'),
                    if (log.notes != null && log.notes!.isNotEmpty)
                      Text('ملاحظات: ${log.notes}'),
                    if (onEdit != null) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: onEdit,
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          label: const Text('تعديل الحركة'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
