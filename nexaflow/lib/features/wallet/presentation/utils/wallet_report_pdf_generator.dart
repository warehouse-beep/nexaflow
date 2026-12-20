import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/wallet_entry.dart';

abstract final class WalletReportPdfGenerator {
  static final NumberFormat _nf = NumberFormat('#,##0.##', 'en');

  static String statusFilterLabel(String filter) {
    switch (filter) {
      case 'approved':
        return 'المعتمد فقط';
      case 'pending':
        return 'قيد المراجعة فقط';
      case 'all':
        return 'شامل المرفوض';
      default:
        return 'الكل (باستثناء المرفوض)';
    }
  }

  static Future<Uint8List> generateOvertimeAllowancesPdf({
    required WalletTeamReport report,
    bool? includeDailyDetails,
    Map<String, String>? employeeNames,
  }) async {
    return _buildPdf(
      report: report,
      isLeavesReport: false,
      title: 'تقرير الإضافي والبدلات المجمع للموظفين',
      includeDailyDetails:
          includeDailyDetails ?? report.filters.includeDailyDetails,
      employeeNames: employeeNames,
    );
  }

  static Future<Uint8List> generateLeavesPdf({
    required WalletTeamReport report,
    bool? includeDailyDetails,
    Map<String, String>? employeeNames,
  }) async {
    return _buildPdf(
      report: report,
      isLeavesReport: true,
      title: 'تقرير الإجازات والأرصدة السنوية للموظفين',
      includeDailyDetails:
          includeDailyDetails ?? report.filters.includeDailyDetails,
      employeeNames: employeeNames,
    );
  }

  static Future<Uint8List> _buildPdf({
    required WalletTeamReport report,
    required bool isLeavesReport,
    required String title,
    required bool includeDailyDetails,
    Map<String, String>? employeeNames,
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

    final monthDate = DateTime(report.year, report.month, 1);
    final monthLabel = DateFormat('MMMM yyyy', 'ar').format(monthDate);
    final statusLabel = statusFilterLabel(report.statusFilter);
    final filterTags = report.filters
        .copyWith(includeDailyDetails: includeDailyDetails)
        .summaryLabels(employeeNames: employeeNames);

    final doc = pw.Document(
      title: '$title - $monthLabel',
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
        build: (context) => [
          // Header Banner
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: isLeavesReport
                  ? PdfColor.fromHex('#4C1D95')
                  : PdfColor.fromHex('#0F2A4A'),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              children: [
                if (logoImage != null) ...[
                  pw.ClipRRect(
                    horizontalRadius: 6,
                    verticalRadius: 6,
                    child: pw.Image(logoImage, width: 42, height: 42),
                  ),
                  pw.SizedBox(width: 12),
                ],
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        title,
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        'الشهر: $monthLabel • الحالة: $statusLabel • عدد الموظفين: ${report.employees.length}',
                        style: pw.TextStyle(
                          color: PdfColor.fromHex('#E2E8F0'),
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Active filters banner
          if (filterTags.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F0F9FF'),
                border: pw.Border.all(
                  color: PdfColor.fromHex('#BAE6FD'),
                  width: 0.7,
                ),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Text(
                'الفلاتر المطبقة: ${filterTags.join(' • ')}',
                style: pw.TextStyle(
                  fontSize: 9.2,
                  color: PdfColor.fromHex('#0369A1'),
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ],
          pw.SizedBox(height: 12),
          // Summary Strip
          pw.Row(
            children: isLeavesReport
                ? [
                    _summaryBox(
                      'إجازات الفترة',
                      '${_nf.format(report.totalMonthLeaves)} يوم',
                      '#7C3AED',
                    ),
                    pw.SizedBox(width: 8),
                    _summaryBox(
                      'إجمالي المسحوب (${report.year})',
                      '${_nf.format(report.totalYearLeavesUsed)} يوم',
                      '#EA580C',
                    ),
                    pw.SizedBox(width: 8),
                    _summaryBox(
                      'إجمالي المتبقي',
                      '${_nf.format(report.totalYearLeavesRemaining)} يوم',
                      '#15803D',
                    ),
                  ]
                : [
                    _summaryBox(
                      'إجمالي الإضافي',
                      '${_nf.format(report.totalOvertime)} ساعة',
                      '#0284C7',
                    ),
                    pw.SizedBox(width: 8),
                    _summaryBox(
                      'إجمالي البدلات',
                      '${_nf.format(report.totalAllowances)} ج.م',
                      '#15803D',
                    ),
                    pw.SizedBox(width: 8),
                    _summaryBox(
                      'الصافي الكلي',
                      '${_nf.format(report.totalNetCash)} ج.م',
                      '#B45309',
                    ),
                  ],
          ),
          pw.SizedBox(height: 14),
          // Main summary table
          isLeavesReport
              ? _buildLeavesTable(report)
              : _buildOvertimeAllowancesTable(report),
          // Optional daily details breakdown per employee
          if (includeDailyDetails) ...[
            pw.SizedBox(height: 18),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F1F5F9'),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Text(
                isLeavesReport
                    ? 'تفصيل أيام الإجازات المسجلة حسب الموظف'
                    : 'تفصيل الحركات اليومية المسجلة حسب الموظف',
                style: pw.TextStyle(
                  fontSize: 11.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#0F172A'),
                ),
              ),
            ),
            pw.SizedBox(height: 8),
            ..._buildEmployeeDailyDetails(report, isLeavesReport),
          ],
          pw.SizedBox(height: 22),
          // Signature Row
          pw.Row(
            children: [
              _signatureBox('إعداد'),
              pw.SizedBox(width: 14),
              _signatureBox('مراجعة'),
              pw.SizedBox(width: 14),
              _signatureBox('اعتماد الإدارة'),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _signatureBox(String title) {
    return pw.Expanded(
      child: pw.Column(
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#475569'),
            ),
          ),
          pw.SizedBox(height: 20),
          pw.Container(
            height: 0.7,
            color: PdfColor.fromHex('#94A3B8'),
          ),
        ],
      ),
    );
  }

  static List<pw.Widget> _buildEmployeeDailyDetails(
    WalletTeamReport report,
    bool isLeavesReport,
  ) {
    final widgets = <pw.Widget>[];
    for (final emp in report.employees) {
      final list = isLeavesReport
          ? emp.yearLeaveEntries
          : emp.entries
              .where((e) => e.entryType != WalletEntryType.leave)
              .toList(growable: false);
      if (list.isEmpty) continue;

      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6, bottom: 3),
          child: pw.Text(
            '${emp.fullName} (كود: ${emp.employeeCode}) — ${list.length} حركة',
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#1E293B'),
            ),
          ),
        ),
      );

      final rows = <pw.TableRow>[
        pw.TableRow(
          decoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
          children: [
            _cell('الحالة', bold: true, fontSize: 8.5),
            _cell('وقت التسجيل', bold: true, fontSize: 8.5),
            _cell('القيمة', bold: true, fontSize: 8.5),
            _cell('البيان', bold: true, fontSize: 8.5),
            _cell('النوع', bold: true, fontSize: 8.5),
            _cell('التاريخ', bold: true, fontSize: 8.5),
          ],
        ),
      ];

      for (var i = 0; i < list.length; i++) {
        final e = list[i];
        rows.add(
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? PdfColor.fromHex('#F8FAFC') : PdfColors.white,
            ),
            children: [
              _cell(
                e.approvalStatus.label,
                fontSize: 8.2,
                colorHex: e.approvalStatus == WalletApprovalStatus.approved
                    ? '#15803D'
                    : (e.approvalStatus == WalletApprovalStatus.rejected
                        ? '#DC2626'
                        : '#B45309'),
              ),
              _cell(AppDateFormatter.formatFull(e.createdAt), fontSize: 8),
              _cell('${_nf.format(e.value)} ${e.unitLabel}', fontSize: 8.5, bold: true),
              _cell(e.title, align: pw.TextAlign.right, fontSize: 8.5),
              _cell(e.entryType.label, fontSize: 8.5),
              _cell(AppDateFormatter.formatShortDate(e.entryDate), fontSize: 8.5),
            ],
          ),
        );
      }

      widgets.add(
        pw.Table(
          border: pw.TableBorder.all(
            color: PdfColor.fromHex('#CBD5E1'),
            width: 0.5,
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(1.0),
            1: pw.FlexColumnWidth(1.8),
            2: pw.FlexColumnWidth(1.1),
            3: pw.FlexColumnWidth(2.0),
            4: pw.FlexColumnWidth(1.0),
            5: pw.FlexColumnWidth(1.2),
          },
          children: rows,
        ),
      );
      widgets.add(pw.SizedBox(height: 6));
    }

    if (widgets.isEmpty) {
      widgets.add(
        pw.Text(
          'لا توجد حركات تفصيلية ضمن الفلاتر المختارة.',
          style: pw.TextStyle(
            fontSize: 9.5,
            color: PdfColor.fromHex('#64748B'),
          ),
        ),
      );
    }
    return widgets;
  }

  static pw.Widget _summaryBox(String label, String value, String hexColor) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1'), width: 0.7),
          borderRadius: pw.BorderRadius.circular(8),
          color: PdfColor.fromHex('#F8FAFC'),
        ),
        child: pw.Column(
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 9.5,
                color: PdfColor.fromHex('#475569'),
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex(hexColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildOvertimeAllowancesTable(WalletTeamReport report) {
    final headers = [
      'الصافي',
      'الخصم',
      'المكافأة',
      'البدلات',
      'الإضافي (ساعة)',
      'الكود',
      'اسم الموظف',
      'م',
    ];

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#E2E8F0')),
        children: headers
            .map(
              (h) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 7,
                ),
                child: pw.Text(
                  h,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            )
            .toList(growable: false),
      ),
    ];

    for (var i = 0; i < report.employees.length; i++) {
      final e = report.employees[i];
      final bg = i.isOdd ? PdfColor.fromHex('#F8FAFC') : PdfColors.white;
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: bg),
          children: [
            _cell(
              _nf.format(e.netCash),
              bold: true,
              colorHex: e.netCash < 0 ? '#DC2626' : '#B45309',
            ),
            _cell(_nf.format(e.monthDeductions)),
            _cell(_nf.format(e.monthBonuses)),
            _cell(_nf.format(e.monthAllowances)),
            _cell(_nf.format(e.monthOvertime)),
            _cell(e.employeeCode),
            _cell(e.fullName, align: pw.TextAlign.right),
            _cell('${i + 1}'),
          ],
        ),
      );
    }

    rows.add(
      pw.TableRow(
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#DBEAFE')),
        children: [
          _cell(_nf.format(report.totalNetCash), bold: true),
          _cell(_nf.format(report.totalDeductions), bold: true),
          _cell(_nf.format(report.totalBonuses), bold: true),
          _cell(_nf.format(report.totalAllowances), bold: true),
          _cell(_nf.format(report.totalOvertime), bold: true),
          _cell('—', bold: true),
          _cell('الإجمالي العام', align: pw.TextAlign.right, bold: true),
          _cell(''),
        ],
      ),
    );

    return pw.Table(
      border: pw.TableBorder.all(
        color: PdfColor.fromHex('#CBD5E1'),
        width: 0.6,
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.2),
        1: pw.FlexColumnWidth(1.0),
        2: pw.FlexColumnWidth(1.0),
        3: pw.FlexColumnWidth(1.1),
        4: pw.FlexColumnWidth(1.2),
        5: pw.FlexColumnWidth(1.0),
        6: pw.FlexColumnWidth(2.4),
        7: pw.FlexColumnWidth(0.55),
      },
      children: rows,
    );
  }

  static pw.Widget _buildLeavesTable(WalletTeamReport report) {
    final headers = [
      'المتبقي',
      'المسحوب بالسنة',
      'إجازات الفترة',
      'الرصيد السنوي',
      'الكود',
      'اسم الموظف',
      'م',
    ];

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#EDE9FE')),
        children: headers
            .map(
              (h) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 7,
                ),
                child: pw.Text(
                  h,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            )
            .toList(growable: false),
      ),
    ];

    for (var i = 0; i < report.employees.length; i++) {
      final e = report.employees[i];
      final bg = i.isOdd ? PdfColor.fromHex('#F8FAFC') : PdfColors.white;
      final remainingHex = e.yearLeavesRemaining < 0
          ? '#DC2626'
          : (e.yearLeavesRemaining <= 5 ? '#B45309' : '#15803D');
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: bg),
          children: [
            _cell(
              _nf.format(e.yearLeavesRemaining),
              bold: true,
              colorHex: remainingHex,
            ),
            _cell(_nf.format(e.yearLeavesUsed)),
            _cell(_nf.format(e.monthLeaves)),
            _cell(_nf.format(e.annualLeaveBalance)),
            _cell(e.employeeCode),
            _cell(e.fullName, align: pw.TextAlign.right),
            _cell('${i + 1}'),
          ],
        ),
      );
    }

    rows.add(
      pw.TableRow(
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#DDD6FE')),
        children: [
          _cell(_nf.format(report.totalYearLeavesRemaining), bold: true),
          _cell(_nf.format(report.totalYearLeavesUsed), bold: true),
          _cell(_nf.format(report.totalMonthLeaves), bold: true),
          _cell('—', bold: true),
          _cell('—', bold: true),
          _cell('الإجمالي العام', align: pw.TextAlign.right, bold: true),
          _cell(''),
        ],
      ),
    );

    return pw.Table(
      border: pw.TableBorder.all(
        color: PdfColor.fromHex('#CBD5E1'),
        width: 0.6,
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.2),
        1: pw.FlexColumnWidth(1.3),
        2: pw.FlexColumnWidth(1.3),
        3: pw.FlexColumnWidth(1.2),
        4: pw.FlexColumnWidth(1.1),
        5: pw.FlexColumnWidth(2.6),
        6: pw.FlexColumnWidth(0.55),
      },
      children: rows,
    );
  }

  static pw.Widget _cell(
    String text, {
    pw.TextAlign align = pw.TextAlign.center,
    bool bold = false,
    double fontSize = 9.5,
    String? colorHex,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: colorHex != null ? PdfColor.fromHex(colorHex) : null,
        ),
      ),
    );
  }
}
