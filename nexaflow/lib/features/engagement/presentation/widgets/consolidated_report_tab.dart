import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/app_error_view.dart';
import '../../../../core/widgets/app_loading_view.dart';
import '../../../activity_feed/domain/warehouse_log.dart';
import '../../../activity_feed/presentation/activity_feed_providers.dart';
import '../../../shipping/domain/work_order_summary.dart';
import '../../../shipping/presentation/shipping_providers.dart';
import '../utils/daily_report_pdf_generator.dart';
import '../whatsapp_share_helper.dart';

class ConsolidatedReportScreen extends StatelessWidget {
  const ConsolidatedReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('التقرير المجمع للأقسام والواتساب'),
      ),
      body: const ConsolidatedReportTab(),
    );
  }
}

class ConsolidatedReportTab extends ConsumerStatefulWidget {
  const ConsolidatedReportTab({super.key});

  @override
  ConsumerState<ConsolidatedReportTab> createState() =>
      _ConsolidatedReportTabState();
}

class _ConsolidatedReportTabState extends ConsumerState<ConsolidatedReportTab> {
  DateTime _selectedDate = DateTime.now();
  bool _includeWorkOrders = true;
  bool _includeEngagement = true;
  bool _isExportingPdf = false;

  final NumberFormat _numFormat = NumberFormat('#,##0.##', 'en');

  String _dateIso(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _exportPdfToWhatsApp({
    required List<WarehouseLog> dayLogs,
    required List<WorkOrderSummary> openOrders,
  }) async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      final bytes = await DailyReportPdfGenerator.generate(
        reportDate: _selectedDate,
        dayLogs: dayLogs,
        openOrders: openOrders,
        includeWorkOrders: _includeWorkOrders,
        includeEngagement: _includeEngagement,
      );
      if (!mounted) return;
      final fileName = 'warehouse-daily-report-${_dateIso(_selectedDate)}.pdf';
      await WhatsAppShareHelper.sharePdfBytes(
        context,
        bytes: bytes,
        filename: fileName,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر إنشاء ملف PDF للتقرير حالياً.'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExportingPdf = false);
      }
    }
  }

  List<_DepartmentGroupRow> _groupLogsForDepartment(
    List<WarehouseLog> logs,
    MainCategory dept,
  ) {
    final map = <String, _DepartmentGroupRow>{};
    for (final l in logs.where((e) => e.mainCategory == dept)) {
      final route = (l.fromWarehouse != null && l.toWarehouse != null)
          ? ' (من ${l.fromWarehouse} إلى ${l.toWarehouse})'
          : '';
      final itemDisplay = '${l.itemName}$route';
      final key =
          '${l.subCategory.label}|${l.movementType.label}|$itemDisplay|${l.unit}';
      final cur = map[key];
      if (cur != null) {
        cur.totalQty += l.quantity;
        cur.count += 1;
      } else {
        map[key] = _DepartmentGroupRow(
          subCategory: l.subCategory.label,
          movementType: l.movementType.label,
          itemName: itemDisplay,
          unit: l.unit,
          totalQty: l.quantity,
          count: 1,
        );
      }
    }
    return map.values.toList(growable: false);
  }

  String _buildConsolidatedMessage({
    required List<WarehouseLog> dayLogs,
    required List<WorkOrderSummary> openOrders,
  }) {
    final buf = StringBuffer();
    buf.writeln('📊 *التقرير اليومي المجمع للمخازن*');
    buf.writeln('📅 التاريخ: *${AppDateFormatter.formatShortDate(_selectedDate)}*');
    buf.writeln('📦 إجمالي الحركات: *${dayLogs.length}*');
    buf.writeln('━━━━━━━━━━━━━━━━━━');

    for (final dept in [
      MainCategory.production,
      MainCategory.shipping,
      MainCategory.other,
    ]) {
      final deptLogs =
          dayLogs.where((l) => l.mainCategory == dept).toList(growable: false);
      final grouped = _groupLogsForDepartment(dayLogs, dept);

      buf.writeln('\n🔹 *قسم ${dept.label}* (${deptLogs.length} حركة)');
      if (grouped.isEmpty) {
        buf.writeln('• لا توجد حركات مسجلة في هذا القسم.');
      } else {
        final table = WhatsAppShareHelper.formatMonospaceTable(
          const ['الفرعي', 'الحركة', 'الصنف', 'الكمية', 'العدد'],
          grouped
              .map((g) => [
                    g.subCategory,
                    g.movementType,
                    g.itemName,
                    '${_numFormat.format(g.totalQty)} ${g.unit}',
                    '${g.count}',
                  ])
              .toList(growable: false),
        );
        buf.writeln(table);
      }
    }

    if (_includeWorkOrders && openOrders.isNotEmpty) {
      buf.writeln('\n━━━━━━━━━━━━━━━━━━');
      buf.writeln('🚚 *أوامر الشغل النشطة (${openOrders.length})*');
      final woTable = WhatsAppShareHelper.formatMonospaceTable(
        const ['الأمر', 'العميل', 'الصنف', 'الإنجاز'],
        openOrders
            .take(10)
            .map((o) => [
                  '#${o.orderNumber}',
                  o.clientName,
                  o.itemName,
                  '${o.progressPercentage.round()}%',
                ])
            .toList(growable: false),
        maxColWidth: 14,
      );
      buf.writeln(woTable);
    }

    if (_includeEngagement && dayLogs.isNotEmpty) {
      final byUser = <String, int>{};
      for (final l in dayLogs) {
        byUser[l.createdByName] = (byUser[l.createdByName] ?? 0) + 1;
      }
      final sorted = byUser.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      buf.writeln('\n━━━━━━━━━━━━━━━━━━');
      buf.writeln('👥 *ملخص تفاعل اليوم (${byUser.length} موظفين)*');
      final engTable = WhatsAppShareHelper.formatMonospaceTable(
        const ['الموظف', 'الحركات'],
        sorted
            .take(10)
            .map((e) => [e.key, '${e.value}'])
            .toList(growable: false),
      );
      buf.writeln(engTable);
    }

    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(activityFeedStreamProvider);
    final ordersAsync = ref.watch(workOrdersSummaryStreamProvider);

    return logsAsync.when(
      loading: () => const AppLoadingView(
        message: 'جاري تجهيز التقرير المجمع للأقسام...',
      ),
      error: (err, _) => AppErrorView(
        error: err,
        onRetry: () => ref.invalidate(activityFeedStreamProvider),
      ),
      data: (allLogs) {
        final targetIso = _dateIso(_selectedDate);
        final dayLogs = allLogs.where((l) {
          final local = l.createdAt.toLocal();
          return _dateIso(local) == targetIso;
        }).toList(growable: false);

        final openOrders = (ordersAsync.valueOrNull ?? const <WorkOrderSummary>[])
            .where((o) => o.status != WorkOrderStatus.exported)
            .toList(growable: false);

        final activeStaffCount = dayLogs.map((l) => l.createdBy).toSet().length;
        final totalQty = dayLogs.fold<double>(0, (s, l) => s + l.quantity);
        final reportMessage = _buildConsolidatedMessage(
          dayLogs: dayLogs,
          openOrders: openOrders,
        );

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'التقرير اليومي المجمع (جداول الأقسام في صفحة واحدة)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                'تاريخ التقرير: ${AppDateFormatter.formatShortDate(_selectedDate)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: const Text('تغيير التاريخ'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilterChip(
                          label: const Text('تضمين أوامر الشغل في التقرير'),
                          selected: _includeWorkOrders,
                          onSelected: (v) =>
                              setState(() => _includeWorkOrders = v),
                        ),
                        FilterChip(
                          label: const Text('تضمين ملخص تفاعل الموظفين'),
                          selected: _includeEngagement,
                          onSelected: (v) =>
                              setState(() => _includeEngagement = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                            ),
                            onPressed: _isExportingPdf
                                ? null
                                : () => _exportPdfToWhatsApp(
                                      dayLogs: dayLogs,
                                      openOrders: openOrders,
                                    ),
                            icon: _isExportingPdf
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.picture_as_pdf_rounded),
                            label: Text(
                              _isExportingPdf
                                  ? 'جاري تجهيز PDF...'
                                  : 'تصدير PDF للواتساب',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                WhatsAppShareHelper.previewAndSavePdf(
                              context,
                              filename:
                                  'warehouse-daily-report-${_dateIso(_selectedDate)}.pdf',
                              buildPdf: () => DailyReportPdfGenerator.generate(
                                reportDate: _selectedDate,
                                dayLogs: dayLogs,
                                openOrders: openOrders,
                                includeWorkOrders: _includeWorkOrders,
                                includeEngagement: _includeEngagement,
                              ),
                            ),
                            icon: const Icon(Icons.visibility_outlined),
                            label: const Text('معاينة / حفظ'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => WhatsAppShareHelper.shareText(
                              context,
                              reportMessage,
                            ),
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('مشاركة كنص للواتساب'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: reportMessage),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ النص للحافظة'),
                                backgroundColor: AppTheme.successColor,
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded),
                          label: const Text('نسخ النص'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniStatCard(
                    title: 'حركات اليوم',
                    value: '${dayLogs.length}',
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStatCard(
                    title: 'إجمالي الكمية',
                    value: _numFormat.format(totalQty),
                    color: const Color(0xFF15803D),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniStatCard(
                    title: 'المشاركون',
                    value: '$activeStaffCount موظف',
                    color: const Color(0xFF2563EB),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final dept in [
              MainCategory.production,
              MainCategory.shipping,
              MainCategory.other,
            ]) ...[
              _DepartmentReportTableCard(
                department: dept,
                deptLogs: dayLogs
                    .where((l) => l.mainCategory == dept)
                    .toList(growable: false),
                numFormat: _numFormat,
              ),
              const SizedBox(height: 10),
            ],
            if (_includeWorkOrders && openOrders.isNotEmpty) ...[
              _WorkOrdersTableCard(openOrders: openOrders),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }
}

class _DepartmentGroupRow {
  _DepartmentGroupRow({
    required this.subCategory,
    required this.movementType,
    required this.itemName,
    required this.unit,
    required this.totalQty,
    required this.count,
  });

  final String subCategory;
  final String movementType;
  final String itemName;
  final String unit;
  double totalQty;
  int count;
}

class _DepartmentReportTableCard extends StatelessWidget {
  const _DepartmentReportTableCard({
    required this.department,
    required this.deptLogs,
    required this.numFormat,
  });

  final MainCategory department;
  final List<WarehouseLog> deptLogs;
  final NumberFormat numFormat;

  List<_SubRowAggregate> _groupSubLogs(List<WarehouseLog> logs) {
    final map = <String, _SubRowAggregate>{};
    for (final l in logs) {
      final route = (l.fromWarehouse != null && l.toWarehouse != null)
          ? ' (من ${l.fromWarehouse} إلى ${l.toWarehouse})'
          : '';
      final itemDisplay = '${l.itemName}$route';
      final key = '${l.movementType.label}|$itemDisplay|${l.unit}';
      final cur = map[key];
      if (cur != null) {
        cur.totalQty += l.quantity;
        cur.count += 1;
      } else {
        map[key] = _SubRowAggregate(
          movementType: l.movementType.label,
          itemName: itemDisplay,
          unit: l.unit,
          totalQty: l.quantity,
          count: 1,
        );
      }
    }
    return map.values.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final color = department == MainCategory.production
        ? const Color(0xFF15803D)
        : (department == MainCategory.shipping
            ? const Color(0xFF1D4ED8)
            : const Color(0xFF6D28D9));

    final subs = <SubCategory>[
      ...WarehouseHierarchy.subCategoriesFor(department),
      for (final l in deptLogs)
        if (!WarehouseHierarchy.subCategoriesFor(department)
            .contains(l.subCategory))
          l.subCategory,
    ];
    final uniqueSubs = <SubCategory>[];
    for (final s in subs) {
      if (!uniqueSubs.contains(s)) uniqueSubs.add(s);
    }

    final activeSubWidgets = <Widget>[];
    final emptySubs = <String>[];

    for (final sub in uniqueSubs) {
      final subLogs =
          deptLogs.where((l) => l.subCategory == sub).toList(growable: false);
      if (subLogs.isEmpty) {
        emptySubs.add(sub.label);
        continue;
      }
      final groupedRows = _groupSubLogs(subLogs);
      final subTotalQty = subLogs.fold<double>(0, (s, l) => s + l.quantity);

      activeSubWidgets.add(
        Container(
          margin: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.borderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.06),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(9)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'القسم الفرعي: ${sub.label}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    Text(
                      '${subLogs.length} حركة • إجمالي ${numFormat.format(subTotalQty)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isDesktop = constraints.maxWidth >= 700;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: DataTable(
                        headingRowHeight: isDesktop ? 48 : 40,
                        dataRowMinHeight: isDesktop ? 46 : 40,
                        dataRowMaxHeight: isDesktop ? 60 : 52,
                        columnSpacing: isDesktop ? 32 : 18,
                        horizontalMargin: isDesktop ? 20 : 14,
                        headingRowColor: WidgetStatePropertyAll(
                          color.withValues(alpha: 0.09),
                        ),
                        columns: const [
                          DataColumn(
                            label: Text(
                              'الحركة',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'الصنف',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            numeric: true,
                            label: Text(
                              'الكمية',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'الوحدة',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            numeric: true,
                            label: Text(
                              'العدد',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                        rows: groupedRows.map((r) {
                          return DataRow(
                            cells: [
                              DataCell(Text(r.movementType)),
                              DataCell(
                                Text(
                                  r.itemName,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              DataCell(
                                Text(
                                  numFormat.format(r.totalQty),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                              ),
                              DataCell(Text(r.unit)),
                              DataCell(Text('${r.count}')),
                            ],
                          );
                        }).toList(growable: false),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'القسم الرئيسي: ${department.label}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(color: color),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${deptLogs.length} حركة',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            if (deptLogs.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10, bottom: 4),
                child: Text(
                  'لا توجد حركات مسجلة في هذا القسم خلال التاريخ المحدد.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
              )
            else ...[
              ...activeSubWidgets,
              if (emptySubs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'أقسام فرعية بدون حركات اليوم: ${emptySubs.join(' • ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SubRowAggregate {
  _SubRowAggregate({
    required this.movementType,
    required this.itemName,
    required this.unit,
    required this.totalQty,
    required this.count,
  });

  final String movementType;
  final String itemName;
  final String unit;
  double totalQty;
  int count;
}

class _WorkOrdersTableCard extends StatelessWidget {
  const _WorkOrdersTableCard({required this.openOrders});

  final List<WorkOrderSummary> openOrders;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'جدول أوامر الشغل النشطة (${openOrders.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final isDesktop = constraints.maxWidth >= 700;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowHeight: isDesktop ? 48 : 40,
                      dataRowMinHeight: isDesktop ? 46 : 40,
                      dataRowMaxHeight: isDesktop ? 60 : 52,
                      columnSpacing: isDesktop ? 32 : 18,
                      horizontalMargin: isDesktop ? 20 : 14,
                      headingRowColor: WidgetStatePropertyAll(
                        AppTheme.primaryColor.withValues(alpha: 0.08),
                      ),
                      border: TableBorder.all(
                        color: AppTheme.borderColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      columns: const [
                        DataColumn(
                          label: Text(
                            'رقم الأمر',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            'العميل',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            'الصنف',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        DataColumn(
                          numeric: true,
                          label: Text(
                            'نسبة الإنجاز',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                      rows: openOrders.take(10).map((o) {
                        return DataRow(
                          cells: [
                            DataCell(
                              Text(
                                '#${o.orderNumber}',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DataCell(Text(o.clientName)),
                            DataCell(Text(o.itemName)),
                            DataCell(
                              Text(
                                '${o.progressPercentage.round()}%',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: o.status.color,
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(growable: false),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  const _MiniStatCard({
    required this.title,
    required this.value,
    required this.color,
  });

  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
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
    );
  }
}
