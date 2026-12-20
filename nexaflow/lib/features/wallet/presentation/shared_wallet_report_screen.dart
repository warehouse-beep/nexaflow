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

  Future<void> _printReport(WalletTeamReport report, bool isLeaves) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final bytes = isLeaves
          ? await WalletReportPdfGenerator.generateLeavesPdf(report: report)
          : await WalletReportPdfGenerator.generateOvertimeAllowancesPdf(
              report: report,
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
                            : 'لا توجد بنود مسجلة في هذا الشهر.',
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
                    onPressed:
                        _printing ? null : () => _printReport(report, false),
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                  ),
                if (showLeaves)
                  IconButton(
                    tooltip: 'طباعة الإجازات والأرصدة PDF',
                    onPressed:
                        _printing ? null : () => _printReport(report, true),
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
                Expanded(
                  child: TabBarView(
                    children: [
                      if (showOvertime)
                        _buildList(
                          context,
                          report,
                          isLeaves: false,
                        ),
                      if (showLeaves)
                        _buildList(
                          context,
                          report,
                          isLeaves: true,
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

  Widget _buildList(
    BuildContext context,
    WalletTeamReport report, {
    required bool isLeaves,
  }) {
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: report.employees.length + 1,
      itemBuilder: (_, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: isLeaves
                      ? [
                          Text(
                            'إجازات الشهر: ${_nf.format(report.totalMonthLeaves)} يوم',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'مسحوب السنة: ${_nf.format(report.totalYearLeavesUsed)} يوم',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'المتبقي الكلي: ${_nf.format(report.totalYearLeavesRemaining)} يوم',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.successColor,
                            ),
                          ),
                        ]
                      : [
                          Text(
                            'إجمالي الإضافي: ${_nf.format(report.totalOvertime)} ساعة',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                          Text(
                            'إجمالي البدلات: ${_nf.format(report.totalAllowances)} ج.م',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.successColor,
                            ),
                          ),
                          Text(
                            'الصافي الكلي: ${_nf.format(report.totalNetCash)} ج.م',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ],
                ),
              ),
            ),
          );
        }

        final emp = report.employees[index - 1];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () =>
                _showEmployeeDetails(context, emp, isLeaves, report.year),
            title: Text(
              '${emp.fullName} (${emp.employeeCode})',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              isLeaves
                  ? 'الرصيد: ${_nf.format(emp.annualLeaveBalance)} • الشهر: ${_nf.format(emp.monthLeaves)} • المسحوب بالسنة: ${_nf.format(emp.yearLeavesUsed)} • المتبقي: ${_nf.format(emp.yearLeavesRemaining)} يوم'
                  : 'إضافي: ${_nf.format(emp.monthOvertime)} س • بدلات: ${_nf.format(emp.monthAllowances)} ج • مكافآت: ${_nf.format(emp.monthBonuses)} ج • خصم: ${_nf.format(emp.monthDeductions)} ج',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_left_rounded),
          ),
        );
      },
    );
  }
}
