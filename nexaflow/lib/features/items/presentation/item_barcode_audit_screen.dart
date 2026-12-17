import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/utils/date_formatter.dart';
import '../../activity_feed/domain/warehouse_log.dart';
import '../../activity_feed/presentation/activity_feed_providers.dart';
import 'items_providers.dart';

class ItemBarcodeAuditScreen extends ConsumerStatefulWidget {
  const ItemBarcodeAuditScreen({super.key, this.initialBarcode});

  final String? initialBarcode;

  @override
  ConsumerState<ItemBarcodeAuditScreen> createState() =>
      _ItemBarcodeAuditScreenState();
}

class _ItemBarcodeAuditScreenState
    extends ConsumerState<ItemBarcodeAuditScreen> {
  late final TextEditingController _barcodeController;
  String _currentBarcode = '';
  final NumberFormat _numFormat = NumberFormat('#,##0.##', 'en');

  @override
  void initState() {
    super.initState();
    _currentBarcode = widget.initialBarcode?.trim() ?? '';
    _barcodeController = TextEditingController(text: _currentBarcode);
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: 'فحص صنف بالباركود أو SKU',
    );
    if (code != null && mounted) {
      final clean = code.trim();
      _barcodeController.text = clean;
      setState(() => _currentBarcode = clean);
    }
  }

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(activityFeedStreamProvider);
    final itemsAsync = ref.watch(allItemsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('فحص الصنف والحركات بالباركود'),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _barcodeController,
                        onSubmitted: (val) {
                          setState(() => _currentBarcode = val.trim());
                        },
                        decoration: InputDecoration(
                          hintText: 'أدخل أو امسح الباركود / SKU...',
                          prefixIcon: const Icon(Icons.qr_code_rounded),
                          suffixIcon: _currentBarcode.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _barcodeController.clear();
                                    setState(() => _currentBarcode = '');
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
                      child: ElevatedButton.icon(
                        onPressed: _scanBarcode,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('امسح'),
                      ),
                    ),
                  ],
                ),
                if (_currentBarcode.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'البحث النشط عن: "$_currentBarcode"',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: logsAsync.when(
              loading: () => const AppLoadingView(
                message: 'جاري جلب سجل الحركات والأصناف...',
              ),
              error: (err, _) => AppErrorView(
                error: err,
                onRetry: () => ref.invalidate(activityFeedStreamProvider),
              ),
              data: (allLogs) {
                if (_currentBarcode.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.qr_code_rounded,
                    title: 'قم بمسح أو إدخال باركود الصنف',
                    subtitle:
                        'استخدم كاميرا الهاتف أو جهاز الباركود للبحث عن الصنف وعرض كافة حركاته وكروته الإجمالية.',
                  );
                }

                final query = _currentBarcode.toLowerCase();

                final matchedItems = itemsAsync.valueOrNull?.where((it) {
                      return it.skuBarcode.toLowerCase().contains(query) ||
                          it.name.toLowerCase().contains(query);
                    }).toList(growable: false) ??
                    [];

                final matchedLogs = allLogs.where((l) {
                      return l.itemSku.toLowerCase().contains(query) ||
                          l.itemName.toLowerCase().contains(query);
                    }).toList(growable: false)
                  ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

                if (matchedItems.isEmpty && matchedLogs.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'لم يتم العثور على نتائج للباركود "$_currentBarcode"',
                    subtitle:
                        'تأكد من صحة الباركود أو تأكد من تسجيل حركات لهذا الصنف مسبقاً.',
                  );
                }

                final subCategoryMap = <SubCategory, List<WarehouseLog>>{};
                for (final log in matchedLogs) {
                  subCategoryMap.putIfAbsent(log.subCategory, () => []).add(log);
                }

                double totalReceive = 0;
                double totalIssue = 0;
                double totalTransfer = 0;
                double totalGeneral = 0;
                for (final log in matchedLogs) {
                  switch (log.movementType) {
                    case MovementType.receive:
                      totalReceive += log.quantity;
                    case MovementType.issue:
                      totalIssue += log.quantity;
                    case MovementType.transfer:
                      totalTransfer += log.quantity;
                    case MovementType.general:
                      totalGeneral += log.quantity;
                  }
                }
                final netBalance = totalReceive - totalIssue;

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (matchedItems.isNotEmpty) ...[
                      const Text(
                        'الأصناف المطابقة في الدليل:',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final item in matchedItems)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.inventory_2_rounded,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'SKU: ${item.skuBarcode} • الوحدة الافتراضية: ${item.defaultUnit}',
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
                        ),
                      const SizedBox(height: 12),
                    ],

                    const Text(
                      'الكروت الإجمالية للصنف:',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryCard(
                            title: 'إجمالي الاستلام',
                            value: _numFormat.format(totalReceive),
                            color: const Color(0xFF15803D),
                            icon: Icons.download_rounded,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryCard(
                            title: 'إجمالي الصرف',
                            value: _numFormat.format(totalIssue),
                            color: const Color(0xFFEA580C),
                            icon: Icons.upload_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryCard(
                            title: 'الكمية المحولة',
                            value: _numFormat.format(totalTransfer),
                            color: const Color(0xFF0284C7),
                            icon: Icons.swap_horiz_rounded,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryCard(
                            title: 'صافي الرصيد الدفتري',
                            value: _numFormat.format(netBalance),
                            color: AppTheme.primaryColor,
                            icon: Icons.account_balance_wallet_rounded,
                          ),
                        ),
                      ],
                    ),
                    if (totalGeneral > 0) ...[
                      const SizedBox(height: 8),
                      _SummaryCard(
                        title: 'إجمالي الحركات العامة (شحن / تصنيع خارجي / تحميلات)',
                        value: _numFormat.format(totalGeneral),
                        color: const Color(0xFF6D28D9),
                        icon: Icons.local_shipping_outlined,
                      ),
                    ],
                    const SizedBox(height: 16),

                    Text(
                      'الحركات مقسمة حسب الأقسام الفرعية (${matchedLogs.length} حركة إجمالية):',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (matchedLogs.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'لا توجد حركات مسجلة لهذا الصنف حتى الآن.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                        ),
                      ),

                    for (final entry in subCategoryMap.entries)
                      _SubCategoryAuditCard(
                        subCategory: entry.key,
                        logs: entry.value,
                        numFormat: _numFormat,
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String title;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 11,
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

class _SubCategoryAuditCard extends StatelessWidget {
  const _SubCategoryAuditCard({
    required this.subCategory,
    required this.logs,
    required this.numFormat,
  });

  final SubCategory subCategory;
  final List<WarehouseLog> logs;
  final NumberFormat numFormat;

  @override
  Widget build(BuildContext context) {
    final subTotalQty = logs.fold<double>(0, (s, l) => s + l.quantity);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Row(
          children: [
            Expanded(
              child: Text(
                'القسم الفرعي: ${subCategory.label}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${logs.length} حركة • الإجمالي: ${numFormat.format(subTotalQty)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          ],
        ),
        children: [
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, idx) {
              final log = logs[idx];
              final badgeColor = WarehouseHierarchy.badgeColorFor(
                mainCategory: log.mainCategory,
                movementType: log.movementType,
              );
              final notes = log.notes;

              return ListTile(
                dense: true,
                title: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${log.mainCategory.label} • ${log.movementType.label}',
                        style: TextStyle(
                          color: badgeColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        log.itemName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${numFormat.format(log.quantity)} ${log.unit}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: badgeColor,
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (log.fromWarehouse != null && log.toWarehouse != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            'محوّل من: ${log.fromWarehouse}  ←  إلى: ${log.toWarehouse}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0369A1),
                            ),
                          ),
                        ),
                      Text(
                        'بواسطة: ${log.createdByName} (${AppDateFormatter.formatFull(log.createdAt)})',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (notes != null && notes.isNotEmpty)
                        Text(
                          'ملاحظة: $notes',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF475569),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
