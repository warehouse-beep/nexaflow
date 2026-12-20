import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/wallet_entry.dart';
import 'utils/wallet_report_pdf_generator.dart';
import 'wallet_providers.dart';
import 'widgets/wallet_report_table_view.dart';

class SharedWalletReportScreen extends ConsumerStatefulWidget {
  const SharedWalletReportScreen({
    super.key,
    required this.token,
  });

  final String token;

  @override
  ConsumerState<SharedWalletReportScreen> createState() =>
      _SharedWalletReportScreenState();
}

class _SharedWalletReportScreenState
    extends ConsumerState<SharedWalletReportScreen> {
  static final NumberFormat _nf = NumberFormat('#,##0.##', 'en');
  bool _printing = false;

  Future<void> _printReport(
    WalletTeamReport report,
    bool isLeaves,
    WalletReportFilters filters,
  ) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final bytes = isLeaves
          ? await WalletReportPdfGenerator.generateLeavesPdf(
              report: report,
              includeDailyDetails: filters.includeDailyDetails,
            )
          : await WalletReportPdfGenerator.generateOvertimeAllowancesPdf(
              report: report,
              includeDailyDetails: filters.includeDailyDetails,
            );
      await Printing.layoutPdf(
        name: isLeaves
            ? 'تقرير_الإجازات_${report.year}_${report.month}.pdf'
            : 'تقرير_الإضافي_والبدلات_${report.year}_${report.month}.pdf',
        onLayout: (_) async => bytes,
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  void _showEmployeeDetails(
    BuildContext context,
    WalletEmployeeReport emp,
    bool showLeavesTab,
    int year,
  ) {
    final entries = showLeavesTab ? emp.yearLeaveEntries : emp.entries;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, sc) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          emp.fullName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'كود: ${emp.employeeCode}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: entries.isEmpty
                    ? EmptyStateView(
                        icon: Icons.event_note_outlined,
                        title: 'لا توجد سجلات',
                        subtitle: showLeavesTab
                            ? 'لا توجد إجازات مسجلة خلال سنة $year.'
                            : 'لا توجد بنود مسجلة في هذه الفترة.',
                      )
                    : ListView.builder(
                        controller: sc,
                        itemCount: entries.length,
                        itemBuilder: (_, i) {
                          final e = entries[i];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    e.entryType.color.withValues(alpha: 0.14),
                                child: Icon(
                                  e.entryType.icon,
                                  color: e.entryType.color,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                '${e.title} — ${_nf.format(e.value)} ${e.unitLabel}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'تاريخ البند: ${AppDateFormatter.formatShortDate(e.entryDate)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'وقت الإدخال الفعلي: ${AppDateFormatter.formatFull(e.createdAt)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  if (e.notes != null && e.notes!.isNotEmpty)
                                    Text(
                                      e.notes!,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                ],
                              ),
                              trailing: Text(
                                e.approvalStatus.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: e.approvalStatus.color,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resultAsync = ref.watch(sharedWalletReportProvider(widget.token));

    return resultAsync.when(
      loading: () => const Scaffold(
        body: AppLoadingView(message: 'جاري التحقق من رابط التقرير...'),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('تقرير مشترك')),
        body: AppErrorView(
          error: err,
          onRetry: () => ref.invalidate(sharedWalletReportProvider(widget.token)),
        ),
      ),
      data: (result) {
        if (result.status != 'ok' || result.report == null) {
          final isExpired = result.status == 'expired';
          final isRevoked = result.status == 'revoked';
          return Scaffold(
            appBar: AppBar(title: const Text('رابط تقرير مشترك')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isExpired
                          ? Icons.timer_off_outlined
                          : Icons.link_off_rounded,
                      size: 64,
                      color: AppTheme.errorColor,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isExpired
                          ? 'انتهت صلاحية هذا الرابط تلقائياً'
                          : (isRevoked
                              ? 'تم إيقاف هذا الرابط من قبل الإدارة'
                              : 'رابط التقرير غير صالح'),
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'تواصل مع مدير النظام للحصول على رابط مشاركة جديد.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final report = result.report!;
        final lockedFilters = result.filters;
        final showOvertime = report.reportType == 'overtime_allowances' ||
            report.reportType == 'both';
        final showLeaves =
            report.reportType == 'leaves' || report.reportType == 'both';
        final tabCount = (showOvertime ? 1 : 0) + (showLeaves ? 1 : 0);
        final monthLabel = DateFormat('MMMM yyyy', 'ar')
            .format(DateTime(report.year, report.month, 1));
        final headerTitle = result.title?.isNotEmpty == true
            ? result.title!
            : 'تقرير المحفظة المجمع ($monthLabel)';

        return DefaultTabController(
          length: tabCount,
          child: Scaffold(
            appBar: AppBar(
              title: Text(headerTitle),
              actions: [
                if (showOvertime)
                  IconButton(
                    tooltip: 'طباعة الإضافي والبدلات PDF',
                    onPressed: _printing
                        ? null
                        : () => _printReport(report, false, lockedFilters),
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                  ),
                if (showLeaves)
                  IconButton(
                    tooltip: 'طباعة الإجازات والأرصدة PDF',
                    onPressed: _printing
                        ? null
                        : () => _printReport(report, true, lockedFilters),
                    icon: const Icon(Icons.print_rounded),
                  ),
              ],
              bottom: tabCount > 1
                  ? const TabBar(
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white70,
                      indicatorColor: Colors.white,
                      tabs: [
                        Tab(text: 'الإضافي والبدلات'),
                        Tab(text: 'الإجازات والأرصدة'),
                      ],
                    )
                  : null,
            ),
            body: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  color: const Color(0xFFFFFBEB),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.timer_outlined,
                        size: 16,
                        color: Color(0xFF92400E),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          result.expiresAt != null
                              ? 'رابط عرض مؤقت للقراءة فقط • يتوقف تلقائياً في: ${AppDateFormatter.formatFull(result.expiresAt!)}'
                              : 'رابط عرض مؤقت للقراءة فقط',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                WalletAppliedFiltersStrip(
                  filters: lockedFilters,
                  lockedLabel: 'نطاق مقفل من الإدارة:',
                ),
                Expanded(
                  child: report.employees.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.people_outline_rounded,
                          title: 'لا توجد بيانات مطابقة',
                          subtitle:
                              'لا توجد سجلات موظفين ضمن النطاق المحدد في هذا الرابط.',
                        )
                      : TabBarView(
                          children: [
                            if (showOvertime)
                              WalletReportTableView(
                                report: report,
                                isLeaves: false,
                                hintText:
                                    'اضغط على اسم أي موظف لعرض تفاصيل الأيام وتاريخ الإدخال الفعلي.',
                                onEmployeeTap: (emp) => _showEmployeeDetails(
                                  context,
                                  emp,
                                  false,
                                  report.year,
                                ),
                              ),
                            if (showLeaves)
                              WalletReportTableView(
                                report: report,
                                isLeaves: true,
                                hintText:
                                    'اضغط على اسم أي موظف لعرض تواريخ الإجازات وتفاصيلها.',
                                onEmployeeTap: (emp) => _showEmployeeDetails(
                                  context,
                                  emp,
                                  true,
                                  report.year,
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
