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
import 'widgets/wallet_report_table_view.dart';

class WalletReportsScreen extends ConsumerStatefulWidget {
  const WalletReportsScreen({super.key});

  @override
  ConsumerState<WalletReportsScreen> createState() =>
      _WalletReportsScreenState();
}

class _WalletReportsScreenState extends ConsumerState<WalletReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchController = TextEditingController();
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _shiftMonth(int delta) {
    final cur = ref.read(walletReportMonthProvider);
    ref.read(walletReportMonthProvider.notifier).state =
        DateTime(cur.year, cur.month + delta, 1);
  }

  Map<String, String> _employeeNameMap() {
    final list = ref.read(walletReportAllEmployeesProvider).valueOrNull;
    if (list == null) return const {};
    return {for (final e in list) e.userId: e.fullName};
  }

  Future<void> _printActiveReport(WalletTeamReport report) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final isLeaves = _tabController.index == 1;
      final filters = ref.read(walletReportFiltersProvider);
      final empNames = _employeeNameMap();
      final bytes = isLeaves
          ? await WalletReportPdfGenerator.generateLeavesPdf(
              report: report,
              includeDailyDetails: filters.includeDailyDetails,
              employeeNames: empNames,
            )
          : await WalletReportPdfGenerator.generateOvertimeAllowancesPdf(
              report: report,
              includeDailyDetails: filters.includeDailyDetails,
              employeeNames: empNames,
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
      final normalizedPath = path.endsWith('/') ? path : '$path/';
      return '$origin$normalizedPath#/shared-wallet-report/$token';
    }
    return 'https://warehouse-beep.github.io/nexaflow/#/shared-wallet-report/$token';
  }

  Future<void> _openShareManager(WalletTeamReport report) async {
    final filters = ref.read(walletReportFiltersProvider);
    await _ShareLinksSheet.show(
      context,
      report: report,
      activeFilters: filters,
      employeeNames: _employeeNameMap(),
      buildUrl: _buildShareUrl,
    );
  }

  Future<void> _openFiltersSheet() async {
    final current = ref.read(walletReportFiltersProvider);
    final month = ref.read(walletReportMonthProvider);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final updated = await _AdvancedFiltersSheet.show(
      context,
      initial: current,
      daysInMonth: daysInMonth,
    );
    if (updated != null) {
      ref.read(walletReportFiltersProvider.notifier).state = updated;
    }
  }

  void _clearAllFilters() {
    _searchController.clear();
    ref.read(walletReportFiltersProvider.notifier).state =
        const WalletReportFilters();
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
    final filters = ref.watch(walletReportFiltersProvider);
    final reportAsync = ref.watch(walletTeamReportProvider);
    final allEmployeesAsync = ref.watch(walletReportAllEmployeesProvider);
    final empNames = {
      for (final e in (allEmployeesAsync.valueOrNull ?? const <WalletFilterEmployee>[]))
        e.userId: e.fullName,
    };
    final monthLabel = DateFormat('MMMM yyyy', 'ar').format(month);

    return Scaffold(
      appBar: AppBar(
        title: const Text('تقارير المحفظة وأرصدة الإجازات'),
        actions: [
          if (reportAsync.valueOrNull != null) ...[
            IconButton(
              tooltip: 'إنشاء رابط مشاركة مؤقت بالبيانات المفلترة',
              onPressed: () => _openShareManager(reportAsync.valueOrNull!),
              icon: const Icon(Icons.share_rounded),
            ),
            IconButton(
              tooltip: 'طباعة / تصدير PDF بالبيانات المفلترة',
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
          // Top controls bar
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            color: Theme.of(context).cardColor,
            child: Column(
              children: [
                // Month switcher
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
                // Search + Advanced Filter button
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'بحث باسم الموظف أو الكود...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'مسح البحث',
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref
                                        .read(walletReportFiltersProvider.notifier)
                                        .state = filters.copyWith(search: '');
                                  },
                                )
                              : null,
                        ),
                        onSubmitted: (val) {
                          ref.read(walletReportFiltersProvider.notifier).state =
                              filters.copyWith(search: val.trim());
                        },
                        onChanged: (val) {
                          setState(() {});
                          ref.read(walletReportFiltersProvider.notifier).state =
                              filters.copyWith(search: val.trim());
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _openFiltersSheet,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: Text(
                        filters.activeBadgeCount > 0
                            ? 'فلاتر (${filters.activeBadgeCount})'
                            : 'فلاتر',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Quick status chips + "only with entries" shortcut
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
                      const SizedBox(width: 8),
                      FilterChip(
                        avatar: const Icon(Icons.visibility_outlined, size: 15),
                        label: const Text(
                          'أصحاب الحركة فقط',
                          style: TextStyle(fontSize: 12),
                        ),
                        selected: filters.onlyWithEntries,
                        onSelected: (v) {
                          ref.read(walletReportFiltersProvider.notifier).state =
                              filters.copyWith(onlyWithEntries: v);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Active filters banner
          WalletAppliedFiltersStrip(
            filters: filters,
            employeeNames: empNames,
            onClearAll: filters.hasActiveFilters ? _clearAllFilters : null,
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
                  return EmptyStateView(
                    icon: filters.hasActiveFilters
                        ? Icons.filter_alt_off_outlined
                        : Icons.people_outline_rounded,
                    title: filters.hasActiveFilters
                        ? 'لا توجد نتائج مطابقة للفلاتر'
                        : 'لا يوجد موظفون مشمولون بالمحفظة',
                    subtitle: filters.hasActiveFilters
                        ? 'جرّب تخفيف الفلاتر أو مسحها لعرض جميع الموظفين.'
                        : 'أضف حسابات الموظفين من لوحة الإدارة أولاً.',
                  );
                }

                return TabBarView(
                  controller: _tabController,
                  children: [
                    WalletReportTableView(
                      report: report,
                      isLeaves: false,
                      sortBy: filters.sortBy,
                      onSortChanged: (nextSort) {
                        ref.read(walletReportFiltersProvider.notifier).state =
                            filters.copyWith(sortBy: nextSort);
                      },
                      hintText:
                          'اضغط على اسم أو صف أي موظف لعرض الأيام وتاريخ الإدخال والاعتماد.',
                      onRefresh: () async =>
                          ref.invalidate(walletTeamReportProvider),
                      onEmployeeTap: (emp) => _openEmployeeDrillDown(
                        emp,
                        report.year,
                        report.month,
                        false,
                      ),
                    ),
                    WalletReportTableView(
                      report: report,
                      isLeaves: true,
                      sortBy: filters.sortBy,
                      onSortChanged: (nextSort) {
                        ref.read(walletReportFiltersProvider.notifier).state =
                            filters.copyWith(sortBy: nextSort);
                      },
                      hintText:
                          'اضغط على أي موظف لعرض تواريخ الإجازات، اعتمادها، أو تعديل/إضافة أيام لرصيده.',
                      onRefresh: () async =>
                          ref.invalidate(walletTeamReportProvider),
                      onEmployeeTap: (emp) => _openEmployeeDrillDown(
                        emp,
                        report.year,
                        report.month,
                        true,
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

class _AdvancedFiltersSheet extends ConsumerStatefulWidget {
  const _AdvancedFiltersSheet({
    required this.initial,
    required this.daysInMonth,
  });

  final WalletReportFilters initial;
  final int daysInMonth;

  static Future<WalletReportFilters?> show(
    BuildContext context, {
    required WalletReportFilters initial,
    required int daysInMonth,
  }) {
    return showModalBottomSheet<WalletReportFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AdvancedFiltersSheet(
        initial: initial,
        daysInMonth: daysInMonth,
      ),
    );
  }

  @override
  ConsumerState<_AdvancedFiltersSheet> createState() =>
      _AdvancedFiltersSheetState();
}

class _AdvancedFiltersSheetState extends ConsumerState<_AdvancedFiltersSheet> {
  late Set<String> _roles;
  late Set<String> _employeeIds;
  late Set<WalletEntryType> _entryTypes;
  int? _dayFrom;
  int? _dayTo;
  late bool _onlyWithEntries;
  late String _sortBy;
  late bool _includeDailyDetails;

  static const _eligibleRoles = [
    'worker',
    'wallet_only',
    'supervisor',
    'shipping',
    'admin',
  ];

  static const _sortOptions = [
    'name_asc',
    'overtime_desc',
    'allowances_desc',
    'net_desc',
    'leaves_month_desc',
    'leaves_remaining_asc',
  ];

  @override
  void initState() {
    super.initState();
    _roles = Set<String>.from(widget.initial.roles);
    _employeeIds = Set<String>.from(widget.initial.employeeIds);
    _entryTypes = Set<WalletEntryType>.from(widget.initial.entryTypes);
    _dayFrom = widget.initial.dayFrom;
    _dayTo = widget.initial.dayTo;
    _onlyWithEntries = widget.initial.onlyWithEntries;
    _sortBy = widget.initial.sortBy;
    _includeDailyDetails = widget.initial.includeDailyDetails;
  }

  void _reset() {
    setState(() {
      _roles.clear();
      _employeeIds.clear();
      _entryTypes.clear();
      _dayFrom = null;
      _dayTo = null;
      _onlyWithEntries = false;
      _sortBy = 'name_asc';
      _includeDailyDetails = false;
    });
  }

  void _apply() {
    final result = WalletReportFilters(
      search: widget.initial.search,
      roles: _roles,
      employeeIds: _employeeIds,
      entryTypes: _entryTypes,
      dayFrom: _dayFrom,
      dayTo: _dayTo,
      onlyWithEntries: _onlyWithEntries,
      sortBy: _sortBy,
      includeDailyDetails: _includeDailyDetails,
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final allEmployeesAsync = ref.watch(walletReportAllEmployeesProvider);
    final days = List<int>.generate(widget.daysInMonth, (i) => i + 1);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'فلاتر التقرير والطباعة والمشاركة',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: _reset,
                  child: const Text('إعادة ضبط'),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Text(
              'أي فلتر تطبقه هنا ينطبق تلقائياً على العرض والطباعة (PDF) وعلى روابط المشاركة المؤقتة.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const Divider(height: 18),
            Expanded(
              child: ListView(
                controller: scrollController,
                children: [
                  const Text(
                    'الترتيب',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    key: ValueKey('sort_$_sortBy'),
                    initialValue: _sortBy,
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.sort_rounded),
                    ),
                    items: _sortOptions
                        .map(
                          (k) => DropdownMenuItem(
                            value: k,
                            child: Text(WalletReportFilters.sortLabel(k)),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (v) {
                      if (v != null) setState(() => _sortBy = v);
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'فترة الأيام داخل الشهر (اختياري)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          key: ValueKey('day_from_$_dayFrom'),
                          initialValue: _dayFrom,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'من يوم',
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('بداية الشهر'),
                            ),
                            for (final d in days)
                              DropdownMenuItem<int?>(
                                value: d,
                                child: Text('$d'),
                              ),
                          ],
                          onChanged: (v) => setState(() => _dayFrom = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          key: ValueKey('day_to_$_dayTo'),
                          initialValue: _dayTo,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'إلى يوم',
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('نهاية الشهر'),
                            ),
                            for (final d in days)
                              DropdownMenuItem<int?>(
                                value: d,
                                child: Text('$d'),
                              ),
                          ],
                          onChanged: (v) => setState(() => _dayTo = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'أنواع البنود المضمنة',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final type in WalletEntryType.values)
                        FilterChip(
                          avatar: Icon(type.icon, size: 15, color: type.color),
                          label: Text(type.label),
                          selected: _entryTypes.contains(type),
                          onSelected: (checked) {
                            setState(() {
                              if (checked) {
                                _entryTypes.add(type);
                              } else {
                                _entryTypes.remove(type);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'الأدوار الوظيفية',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final roleKey in _eligibleRoles)
                        FilterChip(
                          label: Text(WalletReportFilters.roleLabel(roleKey)),
                          selected: _roles.contains(roleKey),
                          onSelected: (checked) {
                            setState(() {
                              if (checked) {
                                _roles.add(roleKey);
                              } else {
                                _roles.remove(roleKey);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'إظهار أصحاب الحركات فقط',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'إخفاء الموظفين الذين رصيد حركاتهم صفر خلال الفترة المحددة',
                    ),
                    value: _onlyWithEntries,
                    onChanged: (v) => setState(() => _onlyWithEntries = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'تضمين تفصيل الأيام في الطباعة (PDF)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'إضافة جدول تفصيلي بحركات وتواريخ كل موظف أسفل الملخص المجمع',
                    ),
                    value: _includeDailyDetails,
                    onChanged: (v) =>
                        setState(() => _includeDailyDetails = v),
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'تحديد موظفين معينين (${_employeeIds.isEmpty ? 'الكل' : _employeeIds.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (_employeeIds.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              setState(() => _employeeIds.clear()),
                          child: const Text('إلغاء التحديد'),
                        ),
                    ],
                  ),
                  allEmployeesAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, _) => Text(
                      SupabaseErrorMapper.map(err).message,
                      style: const TextStyle(color: AppTheme.errorColor),
                    ),
                    data: (emps) => Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final emp in emps)
                          FilterChip(
                            label: Text(
                              '${emp.fullName} (${emp.employeeCode})',
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: _employeeIds.contains(emp.userId),
                            onSelected: (checked) {
                              setState(() {
                                if (checked) {
                                  _employeeIds.add(emp.userId);
                                } else {
                                  _employeeIds.remove(emp.userId);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _apply,
              icon: const Icon(Icons.check_rounded),
              label: const Text('تطبيق الفلاتر'),
            ),
          ],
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
                  label: Text('بنود الفترة (${_entries.length})'),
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
    required this.activeFilters,
    required this.employeeNames,
    required this.buildUrl,
  });

  final WalletTeamReport report;
  final WalletReportFilters activeFilters;
  final Map<String, String> employeeNames;
  final String Function(String token) buildUrl;

  static Future<void> show(
    BuildContext context, {
    required WalletTeamReport report,
    required WalletReportFilters activeFilters,
    required Map<String, String> employeeNames,
    required String Function(String token) buildUrl,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ShareLinksSheet(
        report: report,
        activeFilters: activeFilters,
        employeeNames: employeeNames,
        buildUrl: buildUrl,
      ),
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
            filters: widget.activeFilters,
          );
      final url = widget.buildUrl(share.token);
      await Clipboard.setData(ClipboardData(text: url));
      ref.invalidate(walletReportSharesProvider);
      FeedbackService.onSuccess();
      if (!mounted) return;
      _titleController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إنشاء الرابط المؤقت بالبيانات المفلترة ونسخه تلقائياً!'),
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
    final filterLabels = widget.activeFilters
        .summaryLabels(employeeNames: widget.employeeNames);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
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
              'يتم قفل الفلاتر الحالية داخل الرابط على السيرفر، بحيث لا يرى المستلم إلا البيانات المفلترة فقط، ويُغلق الرابط تلقائياً بعد انتهاء الوقت المحدد.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F9FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBAE6FD)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'نطاق البيانات المحفوظ بالرابط (${widget.report.employees.length} موظف):',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    filterLabels.isEmpty
                        ? 'بدون فلاتر إضافية • حالة البنود: ${WalletReportPdfGenerator.statusFilterLabel(widget.report.statusFilter)}'
                        : '${WalletReportPdfGenerator.statusFilterLabel(widget.report.statusFilter)} • ${filterLabels.join(' • ')}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF0C4A6E),
                    ),
                  ),
                ],
              ),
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
                _creating
                    ? 'جاري الإنشاء...'
                    : 'إنشاء ونسخ الرابط المؤقت بالفلتر الحالي',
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
                    final sFilters = s.filters
                        .summaryLabels(employeeNames: widget.employeeNames);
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
                          '${s.reportTypeLabel}'
                          '${sFilters.isNotEmpty ? ' • مفلتر: ${sFilters.join('، ')}' : ''}\n'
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
