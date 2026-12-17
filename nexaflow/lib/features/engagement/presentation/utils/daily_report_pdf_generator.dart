import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../activity_feed/domain/warehouse_log.dart';
import '../../../shipping/domain/work_order_summary.dart';

class PdfSubCategoryRow {
  PdfSubCategoryRow({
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

abstract final class DailyReportPdfGenerator {
  static Future<Uint8List> generate({
    required DateTime reportDate,
    required List<WarehouseLog> dayLogs,
    required List<WorkOrderSummary> openOrders,
    required bool includeWorkOrders,
    required bool includeEngagement,
  }) async {
    final regularData =
        await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Amiri-Bold.ttf');
    final regularFont = pw.Font.ttf(regularData);
    final boldFont = pw.Font.ttf(boldData);

    pw.MemoryImage? logoImage;
    try {
      final logoData = await rootBundle.load('assets/images/logo.jpg');
      logoImage = pw.MemoryImage(logoData.buffer.asUint8List());
    } catch (_) {
      logoImage = null;
    }

    final numFormat = NumberFormat('#,##0.##', 'en');
    final totalQty = dayLogs.fold<double>(0, (s, l) => s + l.quantity);
    final activeStaffCount = dayLogs.map((l) => l.createdBy).toSet().length;

    final doc = pw.Document(
      title: 'التقرير اليومي المجمع للمخازن - ${AppDateFormatter.formatShortDate(reportDate)}',
      author: AppConstants.appName,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(22, 22, 22, 28),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(
          base: regularFont,
          bold: boldFont,
        ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(
                color: PdfColor.fromHex('#CBD5E1'),
                width: 0.7,
              ),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'صفحة ${context.pageNumber} من ${context.pagesCount}',
                style: pw.TextStyle(
                  fontSize: 9,
                  color: PdfColor.fromHex('#64748B'),
                ),
              ),
              pw.Text(
                '${AppConstants.appName} • ${AppDateFormatter.formatFull(DateTime.now())}',
                style: pw.TextStyle(
                  fontSize: 9,
                  color: PdfColor.fromHex('#64748B'),
                ),
              ),
            ],
          ),
        ),
        build: (context) => <pw.Widget>[
          _buildHeader(
            logoImage: logoImage,
            reportDate: reportDate,
            logsCount: dayLogs.length,
            totalQtyText: numFormat.format(totalQty),
            staffCount: activeStaffCount,
          ),
          pw.SizedBox(height: 14),
          for (final dept in const [
            MainCategory.production,
            MainCategory.shipping,
            MainCategory.other,
          ]) ...[
            ..._buildMainDepartmentSection(
              department: dept,
              deptLogs: dayLogs
                  .where((l) => l.mainCategory == dept)
                  .toList(growable: false),
              numFormat: numFormat,
            ),
            pw.SizedBox(height: 14),
          ],
          if (includeWorkOrders && openOrders.isNotEmpty) ...[
            ..._buildWorkOrdersSection(
              openOrders: openOrders,
              numFormat: numFormat,
            ),
            pw.SizedBox(height: 14),
          ],
          if (includeEngagement && dayLogs.isNotEmpty)
            ..._buildEngagementSection(
              dayLogs: dayLogs,
              numFormat: numFormat,
            ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildHeader({
    required pw.MemoryImage? logoImage,
    required DateTime reportDate,
    required int logsCount,
    required String totalQtyText,
    required int staffCount,
  }) {
    final primary = PdfColor.fromHex('#0F2942');
    final border = PdfColor.fromHex('#CBD5E1');

    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#F8FAFC'),
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: border, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'التقرير اليومي المجمع للمخازن',
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: primary,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'تاريخ التقرير: ${AppDateFormatter.formatShortDate(reportDate)}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        color: PdfColor.fromHex('#334155'),
                      ),
                    ),
                  ],
                ),
              ),
              if (logoImage != null)
                pw.Container(
                  width: 52,
                  height: 52,
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: border, width: 0.8),
                  ),
                  child: pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.Image(logoImage, fit: pw.BoxFit.cover),
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              pw.Expanded(
                child: _buildStatBox(
                  label: 'الموظفون المشاركون',
                  value: '$staffCount موظف',
                  bgHex: '#EFF6FF',
                  textHex: '#1D4ED8',
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _buildStatBox(
                  label: 'إجمالي الكميات',
                  value: totalQtyText,
                  bgHex: '#ECFDF5',
                  textHex: '#15803D',
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _buildStatBox(
                  label: 'إجمالي حركات اليوم',
                  value: '$logsCount حركة',
                  bgHex: '#F1F5F9',
                  textHex: '#0F2942',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildStatBox({
    required String label,
    required String value,
    required String bgHex,
    required String textHex,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex(bgHex),
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0'), width: 0.7),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex(textHex),
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9,
              color: PdfColor.fromHex('#475569'),
            ),
          ),
        ],
      ),
    );
  }

  static List<pw.Widget> _buildMainDepartmentSection({
    required MainCategory department,
    required List<WarehouseLog> deptLogs,
    required NumberFormat numFormat,
  }) {
    final String accentHex;
    final String tintHex;
    switch (department) {
      case MainCategory.production:
        accentHex = '#15803D';
        tintHex = '#DCFCE7';
      case MainCategory.shipping:
        accentHex = '#1D4ED8';
        tintHex = '#DBEAFE';
      case MainCategory.other:
        accentHex = '#6D28D9';
        tintHex = '#EDE9FE';
    }

    final accent = PdfColor.fromHex(accentHex);
    final tint = PdfColor.fromHex(tintHex);
    final border = PdfColor.fromHex('#CBD5E1');

    final orderedSubs = <SubCategory>[
      ...WarehouseHierarchy.subCategoriesFor(department),
      for (final log in deptLogs)
        if (!WarehouseHierarchy.subCategoriesFor(department)
            .contains(log.subCategory))
          log.subCategory,
    ];
    final uniqueSubs = <SubCategory>[];
    for (final s in orderedSubs) {
      if (!uniqueSubs.contains(s)) uniqueSubs.add(s);
    }

    final emptySubLabels = <String>[];
    final widgets = <pw.Widget>[
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: pw.BoxDecoration(
          color: accent,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'القسم الرئيسي: ${department.label}',
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
            pw.Text(
              '${deptLogs.length} حركة',
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
          ],
        ),
      ),
    ];

    if (deptLogs.isEmpty) {
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#F8FAFC'),
            border: pw.Border.all(color: border, width: 0.7),
            borderRadius: const pw.BorderRadius.vertical(
              bottom: pw.Radius.circular(6),
            ),
          ),
          child: pw.Text(
            'لا توجد حركات مسجلة في قسم ${department.label} خلال هذا التاريخ.',
            style: pw.TextStyle(
              fontSize: 10,
              color: PdfColor.fromHex('#64748B'),
            ),
          ),
        ),
      );
      return widgets;
    }

    for (final sub in uniqueSubs) {
      final subLogs = deptLogs
          .where((l) => l.subCategory == sub)
          .toList(growable: false);
      if (subLogs.isEmpty) {
        emptySubLabels.add(sub.label);
        continue;
      }

      final grouped = _groupLogsByItem(subLogs);
      final subTotalQty = subLogs.fold<double>(0, (s, l) => s + l.quantity);

      widgets.add(pw.SizedBox(height: 8));
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#F8FAFC'),
            border: pw.Border(
              top: pw.BorderSide(color: border, width: 0.7),
              left: pw.BorderSide(color: border, width: 0.7),
              right: pw.BorderSide(color: accent, width: 3),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'القسم الفرعي: ${sub.label}',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#0F172A'),
                ),
              ),
              pw.Text(
                '${subLogs.length} حركة • الإجمالي: ${numFormat.format(subTotalQty)}',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      );
      widgets.add(
        _buildSubCategoryTable(
          rows: grouped,
          headerBg: tint,
          accentColor: accent,
          borderColor: border,
          numFormat: numFormat,
        ),
      );
    }

    if (emptySubLabels.isNotEmpty) {
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Text(
            'أقسام فرعية بدون حركات اليوم: ${emptySubLabels.join(' • ')}',
            style: pw.TextStyle(
              fontSize: 9,
              color: PdfColor.fromHex('#64748B'),
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  static List<PdfSubCategoryRow> _groupLogsByItem(List<WarehouseLog> logs) {
    final map = <String, PdfSubCategoryRow>{};
    for (final l in logs) {
      final transferRoute = (l.fromWarehouse != null && l.toWarehouse != null)
          ? ' (من ${l.fromWarehouse} إلى ${l.toWarehouse})'
          : '';
      final itemDisplay = '${l.itemName}$transferRoute';
      final key = '${l.movementType.label}|$itemDisplay|${l.unit}';
      final cur = map[key];
      if (cur != null) {
        cur.totalQty += l.quantity;
        cur.count += 1;
      } else {
        map[key] = PdfSubCategoryRow(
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

  static pw.Widget _buildSubCategoryTable({
    required List<PdfSubCategoryRow> rows,
    required PdfColor headerBg,
    required PdfColor accentColor,
    required PdfColor borderColor,
    required NumberFormat numFormat,
  }) {
    // في pdf.Table العمود 0 هو أقصى اليسار والعمود الأخير هو أقصى اليمين،
    // لذلك نرتب الأعمدة بصرياً من اليسار لليمين لتُقرأ بالعربية من اليمين لليسار:
    // [# | الحركة | الصنف | الكمية | الوحدة | عدد الحركات]
    return pw.Table(
      border: pw.TableBorder.all(color: borderColor, width: 0.7),
      columnWidths: const {
        0: pw.FixedColumnWidth(54),
        1: pw.FixedColumnWidth(56),
        2: pw.FixedColumnWidth(68),
        3: pw.FlexColumnWidth(2.6),
        4: pw.FixedColumnWidth(56),
        5: pw.FixedColumnWidth(26),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(color: headerBg),
          children: [
            _headerCell('العدد'),
            _headerCell('الوحدة'),
            _headerCell('الكمية'),
            _headerCell('الصنف'),
            _headerCell('الحركة'),
            _headerCell('#'),
          ],
        ),
        for (var i = 0; i < rows.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? PdfColor.fromHex('#F8FAFC') : PdfColors.white,
            ),
            children: [
              _dataCell('${rows[i].count}', align: pw.TextAlign.center),
              _dataCell(rows[i].unit, align: pw.TextAlign.center),
              _dataCell(
                numFormat.format(rows[i].totalQty),
                align: pw.TextAlign.center,
                bold: true,
                color: accentColor,
              ),
              _dataCell(rows[i].itemName, bold: true),
              _dataCell(rows[i].movementType, align: pw.TextAlign.center),
              _dataCell('${i + 1}', align: pw.TextAlign.center),
            ],
          ),
      ],
    );
  }

  static List<pw.Widget> _buildWorkOrdersSection({
    required List<WorkOrderSummary> openOrders,
    required NumberFormat numFormat,
  }) {
    final primary = PdfColor.fromHex('#0F2942');
    final border = PdfColor.fromHex('#CBD5E1');
    final subset = openOrders.take(25).toList(growable: false);

    return [
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: pw.BoxDecoration(
          color: primary,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Text(
          'أوامر الشغل النشطة (${openOrders.length})',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
          ),
        ),
      ),
      pw.SizedBox(height: 6),
      pw.Table(
        border: pw.TableBorder.all(color: border, width: 0.7),
        columnWidths: const {
          0: pw.FixedColumnWidth(58),
          1: pw.FixedColumnWidth(72),
          2: pw.FlexColumnWidth(2),
          3: pw.FlexColumnWidth(1.6),
          4: pw.FixedColumnWidth(62),
        },
        children: [
          pw.TableRow(
            repeat: true,
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#E2E8F0'),
            ),
            children: [
              _headerCell('الإنجاز'),
              _headerCell('المستهدف'),
              _headerCell('الصنف'),
              _headerCell('العميل'),
              _headerCell('رقم الأمر'),
            ],
          ),
          for (var i = 0; i < subset.length; i++)
            pw.TableRow(
              decoration: pw.BoxDecoration(
                color: i.isOdd ? PdfColor.fromHex('#F8FAFC') : PdfColors.white,
              ),
              children: [
                _dataCell(
                  '${subset[i].progressPercentage.round()}%',
                  align: pw.TextAlign.center,
                  bold: true,
                  color: primary,
                ),
                _dataCell(
                  '${numFormat.format(subset[i].targetQuantity)} ${subset[i].unit}',
                  align: pw.TextAlign.center,
                ),
                _dataCell(subset[i].itemName, bold: true),
                _dataCell(subset[i].clientName),
                _dataCell(
                  '#${subset[i].orderNumber}',
                  align: pw.TextAlign.center,
                  bold: true,
                ),
              ],
            ),
        ],
      ),
    ];
  }

  static List<pw.Widget> _buildEngagementSection({
    required List<WarehouseLog> dayLogs,
    required NumberFormat numFormat,
  }) {
    final byUser = <String, ({int count, double qty})>{};
    for (final l in dayLogs) {
      final prev = byUser[l.createdByName];
      byUser[l.createdByName] = (
        count: (prev?.count ?? 0) + 1,
        qty: (prev?.qty ?? 0) + l.quantity,
      );
    }
    final sorted = byUser.entries.toList()
      ..sort((a, b) => b.value.count.compareTo(a.value.count));
    final subset = sorted.take(25).toList(growable: false);

    final accent = PdfColor.fromHex('#0F766E');
    final border = PdfColor.fromHex('#CBD5E1');

    return [
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: pw.BoxDecoration(
          color: accent,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Text(
          'ملخص نشاط الموظفين اليوم (${byUser.length} موظفين)',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
          ),
        ),
      ),
      pw.SizedBox(height: 6),
      pw.Table(
        border: pw.TableBorder.all(color: border, width: 0.7),
        columnWidths: const {
          0: pw.FixedColumnWidth(90),
          1: pw.FixedColumnWidth(72),
          2: pw.FlexColumnWidth(2.4),
          3: pw.FixedColumnWidth(28),
        },
        children: [
          pw.TableRow(
            repeat: true,
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#CCFBF1'),
            ),
            children: [
              _headerCell('إجمالي الكميات'),
              _headerCell('عدد الحركات'),
              _headerCell('اسم الموظف'),
              _headerCell('#'),
            ],
          ),
          for (var i = 0; i < subset.length; i++)
            pw.TableRow(
              decoration: pw.BoxDecoration(
                color: i.isOdd ? PdfColor.fromHex('#F8FAFC') : PdfColors.white,
              ),
              children: [
                _dataCell(
                  numFormat.format(subset[i].value.qty),
                  align: pw.TextAlign.center,
                ),
                _dataCell(
                  '${subset[i].value.count}',
                  align: pw.TextAlign.center,
                  bold: true,
                  color: accent,
                ),
                _dataCell(subset[i].key, bold: true),
                _dataCell('${i + 1}', align: pw.TextAlign.center),
              ],
            ),
        ],
      ),
    ];
  }

  static pw.Widget _headerCell(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: pw.Text(
        text,
        textDirection: pw.TextDirection.rtl,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: 9.5,
          fontWeight: pw.FontWeight.bold,
          color: PdfColor.fromHex('#0F172A'),
        ),
      ),
    );
  }

  static pw.Widget _dataCell(
    String text, {
    pw.TextAlign align = pw.TextAlign.right,
    bool bold = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textDirection: pw.TextDirection.rtl,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 9.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? PdfColor.fromHex('#1E293B'),
        ),
      ),
    );
  }
}
