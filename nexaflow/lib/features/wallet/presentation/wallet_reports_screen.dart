import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/wallet_entry.dart';
import 'utils/wallet_report_pdf_generator.dart';
import 'wallet_providers.dart';

class WalletReportsScreen extends ConsumerStatefulWidget {
  const WalletReportsScreen({super.key});

  @override
  ConsumerState<WalletReportsScreen> createState() =>
      _WalletReportsScreenState();
}

class _WalletReportsScreenState extends ConsumerState<WalletReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  static final NumberFormat _nf = NumberFormat('#,##0.##', 'en');
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _shiftMonth(int delta) {
    final cur = ref.read(walletReportMonthProvider);
    ref.read(walletReportMonthProvider.notifier).state =
        DateTime(cur.year, cur.month + delta, 1);
  }

  Future<void> _printActiveReport(WalletTeamReport report) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final isLeaves = _tabController.index == 1;
      final bytes = isLeaves
          ? await WalletReportPdfGenerator.generateLeavesPdf(report: report)
          : await WalletReportPdfGenerator.generateOvertimeAllowancesPdf(
              report: report,
            );
      final fileName = isLeaves
          ? 'تقرير_الإجازات_${report.year}_${report.month}.pdf'
          : 'تقرير_الإضافي_والبدلات_${report.year}_${report.month}.pdf';
      await Printing.layoutPdf(
        name: fileName,
        onLayout: (_) async => bytes,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  String _buildShareUrl(String token) {
    if (kIsWeb) {
      final origin = Uri.base.origin;
      final path = Uri.base.path;
      final normalizedPath =
          path.endsWith('/') ? path : '$path/';
      return '$origin$normalizedPath#/shared-wallet-report/$token';
    }
    return 'https://warehouse-beep.github.io/nexaflow/#/shared-wallet-report/$token';
  }

  Future<void> _openShareManager(WalletTeamReport report) async {
    await _ShareLinksSheet.show(
      context,
      report: report,
      buildUrl: _buildShareUrl,
    );
  }

  Future<void> _openEmployeeDrillDown(
    WalletEmployeeReport emp,
    int year,
    int month,
    bool isLeavesTab,
  ) async {
    await _EmployeeWalletDrillDownSheet.show(
      context,
      employee: emp,
      year: year,
      month: month,
      initialShowYearLeaves: isLeavesTab,
      onChanged: () {
        ref.invalidate(walletTeamReportProvider);
        ref.invalidate(myLeaveBalanceProvider);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(walletReportMonthProvider);
    final statusFilter = ref.watch(walletReportStatusFilterProvider);
    final reportAsync = ref.watch(walletTeamReportProvider);
    final monthLabel = DateFormat('MMMM yyyy', 'ar').format(month);

    return Scaffold(
      appBar: AppBar(
        title: const Text('تقارير المحفظة وأرصدة الإجازات'),
        actions: [
          if (reportAsync.valueOrNull != null) ...[
            IconButton(
              tooltip: 'روابط المشاركة المؤقتة',
              onPressed: () => _openShareManager(reportAsync.valueOrNull!),
              icon: const Icon(Icons.share_rounded),
            ),
            IconButton(
              tooltip: 'طباعة / تصدير PDF',
              onPressed: _printing
                  ? null
                  : () => _printActiveReport(reportAsync.valueOrNull!),
              icon: _printing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded),
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(
              icon: Icon(Icons.more_time_rounded, size: 18),
              text: 'الإضافي والبدلات',
            ),
            Tab(
              icon: Icon(Icons.beach_access_rounded, size: 18),
              text: 'الإجازات والأرصدة',
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            color: Theme.of(context).cardColor,
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton.outlined(
                      tooltip: 'الشهر السابق',
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          monthLabel,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: 'الشهر التالي',
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChipButton(
                        label: 'الكل (الفعّال)',
                        selected: statusFilter == 'all_active',
                        onTap: () => ref
                            .read(walletReportStatusFilterProvider.notifier)
                            .state = 'all_active',
                      ),
                      const SizedBox(width: 6),
                      _FilterChipButton(
                        label: 'المعتمد فقط',
                        selected: statusFilter == 'approved',
                        onTap: () => ref
                            .read(walletReportStatusFilterProvider.notifier)
                            .state = 'approved',
                      ),
                      const SizedBox(width: 6),
                      _FilterChipButton(
                        label: 'قيد المراجعة',
                        selected: statusFilter == 'pending',
                        onTap: () => ref
                            .read(walletReportStatusFilterProvider.notifier)
                            .state = 'pending',
                      ),
                      const SizedBox(width: 6),
                      _FilterChipButton(
                        label: 'شامل المرفوض',
                        selected: statusFilter == 'all',
                        onTap: () => ref
                            .read(walletReportStatusFilterProvider.notifier)
                            .state = 'all',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: reportAsync.when(
              loading: () => const AppLoadingView(
                message: 'جاري تجميع بيانات المحفظة والأرصدة...',
              ),
              error: (err, _) => AppErrorView(
                error: err,
                onRetry: () => ref.invalidate(walletTeamReportProvider),
              ),
              data: (report) {
                if (report.employees.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.people_outline_rounded,
                    title: 'لا يوجد موظفون نشطون',
                    subtitle: 'أضف حسابات الموظفين من لوحة الإدارة أولاً.',
                  );
                }

                return TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Overtime & Allowances
                    RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(walletTeamReportProvider),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
                        children: [
                          Row(
                            children: [
                              _ReportKpiCard(
                                label: 'إجمالي الإضافي',
                                value: '${_nf.format(report.totalOvertime)} س',
                                color: const Color(0xFF0284C7),
                              ),
                              const SizedBox(width: 8),
                              _ReportKpiCard(
                                label: 'البدلات',
                                value: '${_nf.format(report.totalAllowances)} ج',
                                color: const Color(0xFF15803D),
                              ),
                              const SizedBox(width: 8),
                              _ReportKpiCard(
                                label: 'الصافي',
                                value: '${_nf.format(report.totalNetCash)} ج',
                                color: const Color(0xFFD97706),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'اضغط على اسم أي موظف لعرض الأيام والتفاصيل وتاريخ الإدخال والاعتماد.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final emp in report.employees)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                child: ListTile(
                                  onTap: () => _openEmployeeDrillDown(
                                    emp,
                                    report.year,
                                    report.month,
                                    false,
                                  ),
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF0284C7)
                                        .withValues(alpha: 0.12),
                                    child: Text(
                                      emp.fullName.isNotEmpty
                                          ? emp.fullName.characters.first
                                          : '?',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0284C7),
                                      ),
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          emp.fullName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      if (emp.pendingCount > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFD97706)
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '${emp.pendingCount} بانتظار المراجعة',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFFD97706),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Wrap(
                                      spacing: 10,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                          'كود: ${emp.employeeCode}',
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        Text(
                                          'إضافي: ${_nf.format(emp.monthOvertime)} س',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0284C7),
                                          ),
                                        ),
                                        Text(
                                          'بدلات: ${_nf.format(emp.monthAllowances)} ج',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF15803D),
                                          ),
                                        ),
                                        if (emp.monthBonuses > 0)
                                          Text(
                                            'مكافآت: ${_nf.format(emp.monthBonuses)} ج',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFFD97706),
                                            ),
                                          ),
                                        if (emp.monthDeductions > 0)
                                          Text(
                                            'خصم: ${_nf.format(emp.monthDeductions)} ج',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: AppTheme.errorColor,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_left_rounded,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Tab 2: Leaves & Balances
                    RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(walletTeamReportProvider),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
                        children: [
                          Row(
                            children: [
                              _ReportKpiCard(
                                label: 'إجازات الشهر',
                                value:
                                    '${_nf.format(report.totalMonthLeaves)} ي',
                                color: const Color(0xFF7C3AED),
                              ),
                              const SizedBox(width: 8),
                              _ReportKpiCard(
                                label: 'المسحوب (${report.year})',
                                value:
                                    '${_nf.format(report.totalYearLeavesUsed)} ي',
                                color: const Color(0xFFEA580C),
                              ),
                              const SizedBox(width: 8),
                              _ReportKpiCard(
                                label: 'المتبقي الكلي',
                                value:
                                    '${_nf.format(report.totalYearLeavesRemaining)} ي',
                                color: const Color(0xFF15803D),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'اضغط على أي موظف لعرض تواريخ الإجازات، اعتمادها، أو تعديل/إضافة أيام إلى رصيده.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final emp in report.employees)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                child: ListTile(
                                  onTap: () => _openEmployeeDrillDown(
                                    emp,
                                    report.year,
                                    report.month,
                                    true,
                                  ),
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF7C3AED)
                                        .withValues(alpha: 0.12),
                                    child: const Icon(
                                      Icons.beach_access_rounded,
                                      color: Color(0xFF7C3AED),
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    emp.fullName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Wrap(
                                      spacing: 10,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                          'الرصيد: ${_nf.format(emp.annualLeaveBalance)} يوم',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        Text(
                                          'الشهر: ${_nf.format(emp.monthLeaves)} يوم',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF7C3AED),
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          'السنة: ${_nf.format(emp.yearLeavesUsed)} يوم',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFFEA580C),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (emp.yearLeavesRemaining < 0
                                              ? AppTheme.errorColor
                                              : AppTheme.successColor)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'باقي ${_nf.format(emp.yearLeavesRemaining)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                        color: emp.yearLeavesRemaining < 0
                                            ? AppTheme.errorColor
                                            : AppTheme.successColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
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

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _ReportKpiCard extends StatelessWidget {
  const _ReportKpiCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmployeeWalletDrillDownSheet extends ConsumerStatefulWidget {
  const _EmployeeWalletDrillDownSheet({
    required this.employee,
    required this.year,
    required this.month,
    required this.initialShowYearLeaves,
    required this.onChanged,
  });

  final WalletEmployeeReport employee;
  final int year;
  final int month;
  final bool initialShowYearLeaves;
  final VoidCallback onChanged;

  static Future<void> show(
    BuildContext context, {
    required WalletEmployeeReport employee,
    required int year,
    required int month,
    required bool initialShowYearLeaves,
    required VoidCallback onChanged,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _EmployeeWalletDrillDownSheet(
        employee: employee,
        year: year,
        month: month,
        initialShowYearLeaves: initialShowYearLeaves,
        onChanged: onChanged,
      ),
    );
  }

  @override
  ConsumerState<_EmployeeWalletDrillDownSheet> createState() =>
      _EmployeeWalletDrillDownSheetState();
}

class _EmployeeWalletDrillDownSheetState
    extends ConsumerState<_EmployeeWalletDrillDownSheet> {
  static final NumberFormat _nf = NumberFormat('#,##0.##', 'en');
  late bool _showYearLeaves;
  late double _balance;
  late List<WalletEntry> _entries;
  late List<WalletEntry> _yearLeaves;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _showYearLeaves = widget.initialShowYearLeaves;
    _balance = widget.employee.annualLeaveBalance;
    _entries = List<WalletEntry>.from(widget.employee.entries);
    _yearLeaves = List<WalletEntry>.from(widget.employee.yearLeaveEntries);
  }

  Future<void> _adjustLeaveBalance({double? delta, double? exact}) async {
    setState(() => _busy = true);
    try {
      final updated = await ref
          .read(walletRepositoryProvider)
          .updateEmployeeLeaveBalance(
            userId: widget.employee.userId,
            newBalance: exact,
            delta: delta,
          );
      setState(() => _balance = updated);
      widget.onChanged();
      FeedbackService.onSuccess();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث رصيد الإجازات إلى ${_nf.format(updated)} يوم'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _promptBalanceDialog({required bool isAddMode}) async {
    final controller = TextEditingController(
      text: isAddMode ? '' : _nf.format(_balance).replaceAll(',', ''),
    );
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isAddMode ? 'إضافة أيام إلى الرصيد' : 'تعديل الرصيد السنوي',
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: isAddMode ? 'عدد الأيام المضافة' : 'الرصيد الجديد (يوم)',
            hintText: isAddMode ? 'مثال: 5 أو 7' : 'مثال: 21 أو 30',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(90, 42)),
            onPressed: () {
              final n = double.tryParse(controller.text.trim());
              if (n == null || (!isAddMode && n < 0) || (isAddMode && n <= 0)) {
                return;
              }
              Navigator.of(ctx).pop(n);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    if (isAddMode) {
      await _adjustLeaveBalance(delta: result);
    } else {
      await _adjustLeaveBalance(exact: result);
    }
  }

  Future<void> _reviewEntry(
    WalletEntry entry,
    WalletApprovalStatus newStatus,
  ) async {
    String? note;
    if (newStatus == WalletApprovalStatus.rejected) {
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('رفض البند'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'سبب الرفض (اختياري)',
              hintText: 'سيظهر للموظف في محفظته',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.errorColor,
                minimumSize: const Size(90, 42),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      );
      note = ctrl.text.trim();
      ctrl.dispose();
      if (confirmed != true) return;
    }

    setState(() => _busy = true);
    try {
      await ref.read(walletRepositoryProvider).reviewWalletEntry(
            entryId: entry.id,
            status: newStatus,
            reviewNote: note,
          );
      WalletEntry patch(WalletEntry e) {
        if (e.id != entry.id) return e;
        return WalletEntry(
          id: e.id,
          userId: e.userId,
          entryType: e.entryType,
          title: e.title,
          value: e.value,
          unitLabel: e.unitLabel,
          entryDate: e.entryDate,
          notes: e.notes,
          createdAt: e.createdAt,
          approvalStatus: newStatus,
          reviewNote: note?.isEmpty == true ? null : note,
          reviewedAt: newStatus == WalletApprovalStatus.pending
              ? null
              : DateTime.now(),
        );
      }

      setState(() {
        _entries = _entries.map(patch).toList(growable: false);
        _yearLeaves = _yearLeaves.map(patch).toList(growable: false);
      });
      widget.onChanged();
      FeedbackService.onSuccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _showYearLeaves ? _yearLeaves : _entries;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Padding(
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
                        widget.employee.fullName,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'كود: ${widget.employee.employeeCode} • الرصيد السنوي: ${_nf.format(_balance)} يوم',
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
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        _busy ? null : () => _promptBalanceDialog(isAddMode: true),
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                    label: const Text('إضافة أيام للرصيد'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _promptBalanceDialog(isAddMode: false),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('تعديل الرصيد الكلي'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ChoiceChip(
                  label: Text('بنود الشهر (${_entries.length})'),
                  selected: !_showYearLeaves,
                  onSelected: (_) => setState(() => _showYearLeaves = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('إجازات ${widget.year} (${_yearLeaves.length})'),
                  selected: _showYearLeaves,
                  onSelected: (_) => setState(() => _showYearLeaves = true),
                ),
              ],
            ),
            const Divider(height: 18),
            Expanded(
              child: displayed.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.event_note_outlined,
                      title: 'لا توجد سجلات',
                      subtitle: 'لم يقم هذا الموظف بتسجيل أي بنود في هذه الفترة.',
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: displayed.length,
                      itemBuilder: (_, index) {
                        final e = displayed[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      e.entryType.icon,
                                      size: 18,
                                      color: e.entryType.color,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${e.title} (${_nf.format(e.value)} ${e.unitLabel})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: e.approvalStatus.color
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        e.approvalStatus.label,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: e.approvalStatus.color,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'تاريخ البند (المدخل من الموظف): ${AppDateFormatter.formatShortDate(e.entryDate)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'وقت التسجيل الفعلي: ${AppDateFormatter.formatFull(e.createdAt)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                if (e.notes != null && e.notes!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'ملاحظة الموظف: ${e.notes!}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                if (e.reviewNote != null &&
                                    e.reviewNote!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'ملاحظة المراجعة: ${e.reviewNote!}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: e.approvalStatus.color,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (e.approvalStatus !=
                                        WalletApprovalStatus.approved)
                                      FilledButton.tonalIcon(
                                        style: FilledButton.styleFrom(
                                          foregroundColor: AppTheme.successColor,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => _reviewEntry(
                                                  e,
                                                  WalletApprovalStatus.approved,
                                                ),
                                        icon: const Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('اعتماد'),
                                      ),
                                    if (e.approvalStatus !=
                                        WalletApprovalStatus.rejected)
                                      FilledButton.tonalIcon(
                                        style: FilledButton.styleFrom(
                                          foregroundColor: AppTheme.errorColor,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => _reviewEntry(
                                                  e,
                                                  WalletApprovalStatus.rejected,
                                                ),
                                        icon: const Icon(
                                          Icons.cancel_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('رفض'),
                                      ),
                                    if (e.approvalStatus !=
                                        WalletApprovalStatus.pending)
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _reviewEntry(
                                                  e,
                                                  WalletApprovalStatus.pending,
                                                ),
                                        child: const Text('إعادة للمراجعة'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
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

class _ShareLinksSheet extends ConsumerStatefulWidget {
  const _ShareLinksSheet({
    required this.report,
    required this.buildUrl,
  });

  final WalletTeamReport report;
  final String Function(String token) buildUrl;

  static Future<void> show(
    BuildContext context, {
    required WalletTeamReport report,
    required String Function(String token) buildUrl,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ShareLinksSheet(report: report, buildUrl: buildUrl),
    );
  }

  @override
  ConsumerState<_ShareLinksSheet> createState() => _ShareLinksSheetState();
}

class _ShareLinksSheetState extends ConsumerState<_ShareLinksSheet> {
  final _titleController = TextEditingController();
  String _reportType = 'both';
  int _durationHours = 24;
  bool _creating = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _createLink() async {
    setState(() => _creating = true);
    try {
      final share = await ref.read(walletRepositoryProvider).createShareLink(
            reportType: _reportType,
            year: widget.report.year,
            month: widget.report.month,
            durationHours: _durationHours,
            statusFilter: widget.report.statusFilter,
            title: _titleController.text,
          );
      final url = widget.buildUrl(share.token);
      await Clipboard.setData(ClipboardData(text: url));
      ref.invalidate(walletReportSharesProvider);
      FeedbackService.onSuccess();
      if (!mounted) return;
      _titleController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إنشاء رابط المشاركة المؤقت ونسخه تلقائياً!'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _revoke(WalletReportShare share) async {
    try {
      await ref.read(walletRepositoryProvider).revokeShareLink(share.id);
      ref.invalidate(walletReportSharesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إيقاف الرابط فوراً')),
      );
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

  @override
  Widget build(BuildContext context) {
    final sharesAsync = ref.watch(walletReportSharesProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (_, scrollController) => ListView(
          controller: scrollController,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'روابط المشاركة المؤقتة للتقرير',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Text(
              'أنشئ رابطاً مؤقتاً يُغلق تلقائياً بعد انتهاء الوقت المحدد، ويمكنك إلغاؤه فوراً في أي لحظة.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'عنوان التقرير (اختياري)',
                hintText: 'مثال: كشف إضافي وبدلات شهر ديسمبر للـ HR',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _reportType,
              decoration: const InputDecoration(labelText: 'محتوى الرابط'),
              items: const [
                DropdownMenuItem(
                  value: 'both',
                  child: Text('التقرير الشامل (الإضافي والبدلات + الإجازات)'),
                ),
                DropdownMenuItem(
                  value: 'overtime_allowances',
                  child: Text('الإضافي والبدلات فقط'),
                ),
                DropdownMenuItem(
                  value: 'leaves',
                  child: Text('الإجازات والأرصدة فقط'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _reportType = v);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _durationHours,
              decoration: const InputDecoration(
                labelText: 'مدة صلاحية الرابط (يتوقف بعدها تلقائياً)',
              ),
              items: const [
                DropdownMenuItem(value: 1, child: Text('ساعة واحدة')),
                DropdownMenuItem(value: 6, child: Text('6 ساعات')),
                DropdownMenuItem(value: 24, child: Text('24 ساعة (يوم واحد)')),
                DropdownMenuItem(value: 72, child: Text('3 أيام')),
                DropdownMenuItem(value: 168, child: Text('7 أيام (أسبوع)')),
                DropdownMenuItem(value: 720, child: Text('30 يوماً')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _durationHours = v);
              },
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _creating ? null : _createLink,
              icon: _creating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.link_rounded),
              label: Text(
                _creating ? 'جاري الإنشاء...' : 'إنشاء ونسخ الرابط المؤقت',
              ),
            ),
            const Divider(height: 24),
            const Text(
              'الروابط السابقة والحالية',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 8),
            sharesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Text(SupabaseErrorMapper.map(err).message),
              data: (shares) {
                if (shares.isEmpty) {
                  return const Text(
                    'لم يتم إنشاء أي روابط مشاركة بعد.',
                    style: TextStyle(color: Color(0xFF64748B)),
                  );
                }
                return Column(
                  children: shares.map((s) {
                    final active = s.isActive;
                    final url = widget.buildUrl(s.token);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          active
                              ? Icons.link_rounded
                              : Icons.link_off_rounded,
                          color: active
                              ? AppTheme.successColor
                              : const Color(0xFF94A3B8),
                        ),
                        title: Text(
                          s.title?.isNotEmpty == true
                              ? s.title!
                              : '${s.reportTypeLabel} (${s.reportMonth}/${s.reportYear})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          '${s.reportTypeLabel}\n'
                          '${s.revokedAt != null ? 'مُلغى يدوياً' : (active ? 'ينتهي: ${AppDateFormatter.formatFull(s.expiresAt)}' : 'منتهي الصلاحية')}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        isThreeLine: true,
                        trailing: active
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'نسخ الرابط',
                                    onPressed: () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: url),
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text('تم نسخ الرابط'),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.copy_rounded),
                                  ),
                                  IconButton(
                                    tooltip: 'إيقاف الرابط فوراً',
                                    onPressed: () => _revoke(s),
                                    icon: const Icon(
                                      Icons.block_rounded,
                                      color: AppTheme.errorColor,
                                    ),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  }).toList(growable: false),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
