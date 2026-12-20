import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/wallet_entry.dart';

class WalletAppliedFiltersStrip extends StatelessWidget {
  const WalletAppliedFiltersStrip({
    super.key,
    required this.filters,
    this.employeeNames,
    this.onClearAll,
    this.lockedLabel,
  });

  final WalletReportFilters filters;
  final Map<String, String>? employeeNames;
  final VoidCallback? onClearAll;
  final String? lockedLabel;

  @override
  Widget build(BuildContext context) {
    final labels = filters.summaryLabels(employeeNames: employeeNames);
    if (labels.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF17253B) : const Color(0xFFF0F9FF),
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF284266) : const Color(0xFFBAE6FD),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            lockedLabel != null
                ? Icons.lock_outline_rounded
                : Icons.filter_alt_rounded,
            size: 16,
            color: const Color(0xFF0284C7),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (lockedLabel != null)
                  Text(
                    lockedLabel!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                for (final lbl in labels)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFBAE6FD),
                      ),
                    ),
                    child: Text(
                      lbl,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onClearAll != null)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 28),
              ),
              onPressed: onClearAll,
              child: const Text(
                'مسح الكل',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
        ],
      ),
    );
  }
}

class WalletReportTableView extends StatelessWidget {
  const WalletReportTableView({
    super.key,
    required this.report,
    required this.isLeaves,
    required this.onEmployeeTap,
    this.onRefresh,
    this.sortBy,
    this.onSortChanged,
    this.hintText,
  });

  final WalletTeamReport report;
  final bool isLeaves;
  final void Function(WalletEmployeeReport emp) onEmployeeTap;
  final Future<void> Function()? onRefresh;
  final String? sortBy;
  final void Function(String sortBy)? onSortChanged;
  final String? hintText;

  static final NumberFormat _nf = NumberFormat('#,##0.##', 'en');

  Color _remainingColor(double remaining) {
    if (remaining < 0) return AppTheme.errorColor;
    if (remaining <= 5) return const Color(0xFFD97706);
    return AppTheme.successColor;
  }

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final useTable = constraints.maxWidth >= 740;
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
          children: [
            _buildKpiStrip(context),
            if (hintText != null) ...[
              const SizedBox(height: 8),
              Text(
                hintText!,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (useTable)
              _buildDesktopTable(context)
            else
              _buildMobileCards(context),
            const SizedBox(height: 10),
            _buildTotalsFooter(context),
          ],
        );
      },
    );

    if (onRefresh == null) return content;
    return RefreshIndicator(onRefresh: onRefresh!, child: content);
  }

  Widget _buildKpiStrip(BuildContext context) {
    final cards = isLeaves
        ? [
            _KpiTile(
              label: 'عدد الموظفين',
              value: '${report.employees.length}',
              color: const Color(0xFF334155),
              icon: Icons.groups_outlined,
            ),
            _KpiTile(
              label: 'إجازات الفترة',
              value: '${_nf.format(report.totalMonthLeaves)} يوم',
              color: const Color(0xFF7C3AED),
              icon: Icons.beach_access_rounded,
            ),
            _KpiTile(
              label: 'المسحوب (${report.year})',
              value: '${_nf.format(report.totalYearLeavesUsed)} يوم',
              color: const Color(0xFFEA580C),
              icon: Icons.event_busy_outlined,
            ),
            _KpiTile(
              label: 'المتبقي الكلي',
              value: '${_nf.format(report.totalYearLeavesRemaining)} يوم',
              color: AppTheme.successColor,
              icon: Icons.verified_outlined,
            ),
          ]
        : [
            _KpiTile(
              label: 'عدد الموظفين',
              value: '${report.employees.length}',
              color: const Color(0xFF334155),
              icon: Icons.groups_outlined,
            ),
            _KpiTile(
              label: 'إجمالي الإضافي',
              value: '${_nf.format(report.totalOvertime)} ساعة',
              color: const Color(0xFF0284C7),
              icon: Icons.more_time_rounded,
            ),
            _KpiTile(
              label: 'إجمالي البدلات',
              value: '${_nf.format(report.totalAllowances)} ج.م',
              color: AppTheme.successColor,
              icon: Icons.account_balance_wallet_outlined,
            ),
            _KpiTile(
              label: 'الصافي الكلي',
              value: '${_nf.format(report.totalNetCash)} ج.م',
              color: const Color(0xFFB45309),
              icon: Icons.payments_outlined,
            ),
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600) {
          return Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i != cards.length - 1) const SizedBox(width: 8),
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 8),
                Expanded(child: cards[1]),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: 8),
                Expanded(child: cards[3]),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildDesktopTable(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerBg = isDark
        ? const Color(0xFF1E293B)
        : (isLeaves ? const Color(0xFFF3E8FF) : const Color(0xFFEFF6FF));
    final altBg =
        isDark ? const Color(0xFF0F172A).withValues(alpha: 0.45) : const Color(0xFFF8FAFC);

    Widget sortHeader(String label, String? key) {
      final isActive = key != null && sortBy == key;
      if (key == null || onSortChanged == null) {
        return Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
        );
      }
      return InkWell(
        onTap: () => onSortChanged!(key),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: isActive ? const Color(0xFF0284C7) : null,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              isActive
                  ? Icons.arrow_downward_rounded
                  : Icons.unfold_more_rounded,
              size: 14,
              color: isActive
                  ? const Color(0xFF0284C7)
                  : const Color(0xFF94A3B8),
            ),
          ],
        ),
      );
    }

    final columns = isLeaves
        ? <DataColumn>[
            DataColumn(label: sortHeader('م', null)),
            DataColumn(label: sortHeader('اسم الموظف', 'name_asc')),
            const DataColumn(label: Text('الكود', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
            const DataColumn(label: Text('الرصيد السنوي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
            DataColumn(label: sortHeader('إجازات الفترة', 'leaves_month_desc')),
            const DataColumn(label: Text('المسحوب بالسنة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
            DataColumn(label: sortHeader('المتبقي', 'leaves_remaining_asc')),
            const DataColumn(label: Text('الحالة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
          ]
        : <DataColumn>[
            DataColumn(label: sortHeader('م', null)),
            DataColumn(label: sortHeader('اسم الموظف', 'name_asc')),
            const DataColumn(label: Text('الكود', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
            DataColumn(label: sortHeader('الإضافي (س)', 'overtime_desc')),
            DataColumn(label: sortHeader('البدلات (ج)', 'allowances_desc')),
            const DataColumn(label: Text('المكافآت (ج)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
            const DataColumn(label: Text('الخصم (ج)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
            DataColumn(label: sortHeader('الصافي (ج)', 'net_desc')),
            const DataColumn(label: Text('المراجعة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
          ];

    final rows = <DataRow>[];
    for (var i = 0; i < report.employees.length; i++) {
      final emp = report.employees[i];
      rows.add(
        DataRow(
          color: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) {
              return const Color(0xFF0284C7).withValues(alpha: 0.08);
            }
            return i.isOdd ? altBg : null;
          }),
          onSelectChanged: (_) => onEmployeeTap(emp),
          cells: isLeaves
              ? [
                  DataCell(Text('${i + 1}')),
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          emp.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          WalletReportFilters.roleLabel(emp.role),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  DataCell(Text(emp.employeeCode)),
                  DataCell(Text('${_nf.format(emp.annualLeaveBalance)} يوم')),
                  DataCell(
                    Text(
                      '${_nf.format(emp.monthLeaves)} يوم',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF7C3AED),
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      '${_nf.format(emp.yearLeavesUsed)} يوم',
                      style: const TextStyle(color: Color(0xFFEA580C)),
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _remainingColor(emp.yearLeavesRemaining)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_nf.format(emp.yearLeavesRemaining)} يوم',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _remainingColor(emp.yearLeavesRemaining),
                        ),
                      ),
                    ),
                  ),
                  DataCell(_statusBadge(emp)),
                ]
              : [
                  DataCell(Text('${i + 1}')),
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          emp.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          WalletReportFilters.roleLabel(emp.role),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  DataCell(Text(emp.employeeCode)),
                  DataCell(
                    Text(
                      _nf.format(emp.monthOvertime),
                      style: TextStyle(
                        fontWeight: emp.monthOvertime > 0
                            ? FontWeight.w800
                            : FontWeight.w400,
                        color: emp.monthOvertime > 0
                            ? const Color(0xFF0284C7)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      _nf.format(emp.monthAllowances),
                      style: TextStyle(
                        fontWeight: emp.monthAllowances > 0
                            ? FontWeight.w800
                            : FontWeight.w400,
                        color: emp.monthAllowances > 0
                            ? AppTheme.successColor
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      _nf.format(emp.monthBonuses),
                      style: TextStyle(
                        fontWeight: emp.monthBonuses > 0
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: emp.monthBonuses > 0
                            ? const Color(0xFFD97706)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      _nf.format(emp.monthDeductions),
                      style: TextStyle(
                        fontWeight: emp.monthDeductions > 0
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: emp.monthDeductions > 0
                            ? AppTheme.errorColor
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      _nf.format(emp.netCash),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: emp.netCash < 0
                            ? AppTheme.errorColor
                            : (emp.netCash > 0 ? const Color(0xFFB45309) : const Color(0xFF94A3B8)),
                      ),
                    ),
                  ),
                  DataCell(_statusBadge(emp)),
                ],
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 1000;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: math.max(740.0, constraints.maxWidth),
              ),
              child: DataTable(
                showCheckboxColumn: false,
                headingRowColor: WidgetStatePropertyAll(headerBg),
                headingRowHeight: isDesktop ? 52 : 46,
                dataRowMinHeight: isDesktop ? 58 : 54,
                dataRowMaxHeight: isDesktop ? 68 : 60,
                columnSpacing: isDesktop ? 30 : 22,
                horizontalMargin: isDesktop ? 22 : 16,
                columns: columns,
                rows: rows,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _statusBadge(WalletEmployeeReport emp) {
    if (emp.pendingCount > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFD97706).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '${emp.pendingCount} معلق',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Color(0xFFB45309),
          ),
        ),
      );
    }
    if (emp.monthEntriesCount > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppTheme.successColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'مراجع',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppTheme.successColor,
          ),
        ),
      );
    }
    return const Text(
      '—',
      style: TextStyle(color: Color(0xFF94A3B8)),
    );
  }

  Widget _buildMobileCards(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        for (final emp in report.employees)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onEmployeeTap(emp),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: (isLeaves
                                  ? const Color(0xFF7C3AED)
                                  : const Color(0xFF0284C7))
                              .withValues(alpha: 0.12),
                          child: Text(
                            emp.fullName.isNotEmpty
                                ? emp.fullName.characters.first
                                : '?',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isLeaves
                                  ? const Color(0xFF7C3AED)
                                  : const Color(0xFF0284C7),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                emp.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              Text(
                                'كود: ${emp.employeeCode} • ${WalletReportFilters.roleLabel(emp.role)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _statusBadge(emp),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_left_rounded,
                          size: 20,
                          color: Color(0xFF94A3B8),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A).withValues(alpha: 0.55)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: isLeaves
                            ? [
                                _MiniStat(
                                  label: 'الرصيد',
                                  value: _nf.format(emp.annualLeaveBalance),
                                  color: const Color(0xFF475569),
                                ),
                                _MiniStat(
                                  label: 'الفترة',
                                  value: _nf.format(emp.monthLeaves),
                                  color: const Color(0xFF7C3AED),
                                ),
                                _MiniStat(
                                  label: 'السنة',
                                  value: _nf.format(emp.yearLeavesUsed),
                                  color: const Color(0xFFEA580C),
                                ),
                                _MiniStat(
                                  label: 'المتبقي',
                                  value: _nf.format(emp.yearLeavesRemaining),
                                  color:
                                      _remainingColor(emp.yearLeavesRemaining),
                                  bold: true,
                                ),
                              ]
                            : [
                                _MiniStat(
                                  label: 'الإضافي (س)',
                                  value: _nf.format(emp.monthOvertime),
                                  color: const Color(0xFF0284C7),
                                ),
                                _MiniStat(
                                  label: 'البدلات',
                                  value: _nf.format(emp.monthAllowances),
                                  color: AppTheme.successColor,
                                ),
                                _MiniStat(
                                  label: 'مكافأة/خصم',
                                  value: emp.monthDeductions > 0
                                      ? '${_nf.format(emp.monthBonuses)}/-${_nf.format(emp.monthDeductions)}'
                                      : _nf.format(emp.monthBonuses),
                                  color: emp.monthDeductions > 0
                                      ? AppTheme.errorColor
                                      : const Color(0xFFD97706),
                                ),
                                _MiniStat(
                                  label: 'الصافي',
                                  value: _nf.format(emp.netCash),
                                  color: emp.netCash < 0
                                      ? AppTheme.errorColor
                                      : const Color(0xFFB45309),
                                  bold: true,
                                ),
                              ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTotalsFooter(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B)
            : (isLeaves ? const Color(0xFFEDE9FE) : const Color(0xFFDBEAFE)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isLeaves
              ? const Color(0xFF7C3AED).withValues(alpha: 0.25)
              : const Color(0xFF0284C7).withValues(alpha: 0.25),
        ),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        children: isLeaves
            ? [
                Text(
                  'الإجمالي العام (${report.employees.length} موظف)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  'الفترة: ${_nf.format(report.totalMonthLeaves)} يوم',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF7C3AED),
                  ),
                ),
                Text(
                  'مسحوب السنة: ${_nf.format(report.totalYearLeavesUsed)} يوم',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFEA580C),
                  ),
                ),
                Text(
                  'المتبقي: ${_nf.format(report.totalYearLeavesRemaining)} يوم',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.successColor,
                  ),
                ),
              ]
            : [
                Text(
                  'الإجمالي العام (${report.employees.length} موظف)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  'إضافي: ${_nf.format(report.totalOvertime)} س',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0284C7),
                  ),
                ),
                Text(
                  'بدلات: ${_nf.format(report.totalAllowances)} ج',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.successColor,
                  ),
                ),
                Text(
                  'مكافآت: ${_nf.format(report.totalBonuses)} ج',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD97706),
                  ),
                ),
                Text(
                  'خصم: ${_nf.format(report.totalDeductions)} ج',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.errorColor,
                  ),
                ),
                Text(
                  'الصافي: ${_nf.format(report.totalNetCash)} ج.م',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFB45309),
                  ),
                ),
              ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: color,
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
