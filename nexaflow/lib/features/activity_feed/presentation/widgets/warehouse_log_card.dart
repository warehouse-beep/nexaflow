import 'package:flutter/material.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../admin_studio/domain/custom_field_definition.dart';
import '../../../admin_studio/presentation/widgets/custom_data_badges.dart';
import '../../domain/warehouse_log.dart';

class WarehouseLogCard extends StatelessWidget {
  const WarehouseLogCard({
    super.key,
    required this.log,
    this.onWorkOrderTap,
    this.onEdit,
    this.onDelete,
  });

  final WarehouseLog log;
  final VoidCallback? onWorkOrderTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  String _formatQty(double qty) {
    return qty == qty.truncateToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
  }

  void _showImageDialog(BuildContext context, String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: const Text('صورة مرفقة بالحركة'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('تعذر تحميل الصورة.'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = WarehouseHierarchy.badgeColorFor(
      mainCategory: log.mainCategory,
      movementType: log.movementType,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: accentColor, width: 5),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          log.fullPathLabel,
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (log.workOrderNumber != null)
                        InkWell(
                          onTap: onWorkOrderTap,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'أمر شغل: ${log.workOrderNumber}',
                              style: const TextStyle(
                                color: Color(0xFF0369A1),
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppDateFormatter.formatRelative(log.createdAt),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        log.itemName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'باركود: ${log.itemSku}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: const Color(0xFF64748B),
                            ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${_formatQty(log.quantity)} ${log.unit}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            if (log.fromWarehouse != null && log.toWarehouse != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.swap_horiz_rounded,
                      size: 16,
                      color: Color(0xFF0284C7),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'محوّل من: ${log.fromWarehouse}  ←  إلى: ${log.toWarehouse}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0369A1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (log.batchNumber != null ||
                log.referenceNo != null ||
                (log.notes != null && log.notes!.isNotEmpty)) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (log.batchNumber != null)
                    Text(
                      'التشغيلة: ${log.batchNumber}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (log.referenceNo != null)
                    Text(
                      'المرجع/البوليصة: ${log.referenceNo}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              if (log.notes != null && log.notes!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'ملاحظات: ${log.notes}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF475569),
                      ),
                ),
              ],
            ],
            if (log.customData.isNotEmpty)
              CustomDataBadges(
                targetEntity: FieldTargetEntity.warehouseLog,
                customData: log.customData,
              ),
            const Divider(height: 18),
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${log.createdByName} • ${AppDateFormatter.formatFull(log.createdAt)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: const Color(0xFF64748B),
                            ),
                      ),
                      if (log.updatedAt != null)
                        Text(
                          'معدلة${log.updatedByName != null ? ' بواسطة ${log.updatedByName}' : ''} • ${AppDateFormatter.formatRelative(log.updatedAt!)}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF0369A1),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                    ],
                  ),
                ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('تعديل'),
                  ),
                if (onDelete != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                    ),
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('حذف'),
                  ),
                if (log.imageUrl != null)
                  TextButton.icon(
                    onPressed: () => _showImageDialog(context, log.imageUrl!),
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: const Text('صورة'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
