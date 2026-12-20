import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/app_error_view.dart';
import '../../../../core/widgets/app_loading_view.dart';
import '../../../../core/widgets/empty_state_view.dart';
import '../../domain/user_engagement_models.dart';
import '../engagement_providers.dart';
import '../whatsapp_share_helper.dart';

class UserEngagementScreen extends StatelessWidget {
  const UserEngagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير تفاعل ونشاط الفريق'),
      ),
      body: const UserEngagementTab(),
    );
  }
}

class UserEngagementTab extends ConsumerStatefulWidget {
  const UserEngagementTab({super.key});

  @override
  ConsumerState<UserEngagementTab> createState() => _UserEngagementTabState();
}

class _UserEngagementTabState extends ConsumerState<UserEngagementTab> {
  EngagementDatePreset _preset = EngagementDatePreset.last7Days;
  DateTimeRange? _customRange;
  UserRole? _roleFilter;
  EngagementSortBy _sortBy = EngagementSortBy.mostLogs;
  final Set<String> _selectedUserIds = {};
  String _searchQuery = '';
  bool _onlyInactive = false;
  bool _showAsTable = true;

  Future<List<UserEngagementMetric>>? _future;
  final NumberFormat _numFormat = NumberFormat('#,##0.##', 'en');

  @override
  void initState() {
    super.initState();
    _reload();
  }

  (DateTime, DateTime) _resolveDateRange() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    switch (_preset) {
      case EngagementDatePreset.today:
        return (todayStart, todayEnd);
      case EngagementDatePreset.yesterday:
        final y = todayStart.subtract(const Duration(days: 1));
        return (y, DateTime(y.year, y.month, y.day, 23, 59, 59));
      case EngagementDatePreset.last7Days:
        return (todayStart.subtract(const Duration(days: 6)), todayEnd);
      case EngagementDatePreset.last30Days:
        return (todayStart.subtract(const Duration(days: 29)), todayEnd);
      case EngagementDatePreset.custom:
        if (_customRange != null) {
          final s = _customRange!.start;
          final e = _customRange!.end;
          return (
            DateTime(s.year, s.month, s.day),
            DateTime(e.year, e.month, e.day, 23, 59, 59),
          );
        }
        return (todayStart.subtract(const Duration(days: 6)), todayEnd);
    }
  }

  void _reload() {
    final (start, end) = _resolveDateRange();
    setState(() {
      _future = ref.read(engagementRepositoryProvider).fetchEngagementReport(
            start: start,
            end: end,
            role: _roleFilter,
            userIds: _selectedUserIds.isEmpty
                ? null
                : _selectedUserIds.toList(growable: false),
          );
    });
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
    );
    if (picked != null) {
      _preset = EngagementDatePreset.custom;
      _customRange = picked;
      _reload();
    }
  }

  Future<void> _openUserFilterDialog(
    List<UserEngagementMetric> currentList,
  ) async {
    final (start, end) = _resolveDateRange();
    final allUsers = await ref
        .read(engagementRepositoryProvider)
        .fetchEngagementReport(start: start, end: end);
    if (!mounted) return;

    final tempSelected = Set<String>.from(_selectedUserIds);
    String localQuery = '';

    final applied = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final visible = allUsers.where((u) {
            final q = localQuery.trim().toLowerCase();
            if (q.isEmpty) return true;
            return u.fullName.toLowerCase().contains(q) ||
                u.employeeCode.toLowerCase().contains(q);
          }).toList(growable: false);

          return AlertDialog(
            title: const Text('تحديد مستخدمين للتقرير'),
            content: SizedBox(
              width: 380,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    onChanged: (v) => setDialogState(() => localQuery = v),
                    decoration: const InputDecoration(
                      hintText: 'بحث بالاسم أو الكود...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setDialogState(() {
                            tempSelected.addAll(visible.map((u) => u.userId));
                          });
                        },
                        child: const Text('تحديد الكل'),
                      ),
                      TextButton(
                        onPressed: () {
                          setDialogState(tempSelected.clear);
                        },
                        child: const Text('إلغاء التحديد'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (_, idx) {
                        final u = visible[idx];
                        final checked = tempSelected.contains(u.userId);
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: checked,
                          title: Text('${u.fullName} (${u.employeeCode})'),
                          subtitle: Text(
                            '${u.role.label} • ${u.logsCount} حركة • ${u.totalVisits} زيارة',
                          ),
                          onChanged: (val) {
                            setDialogState(() {
                              if (val == true) {
                                tempSelected.add(u.userId);
                              } else {
                                tempSelected.remove(u.userId);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(minimumSize: const Size(100, 44)),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('تطبيق الفلتر'),
              ),
            ],
          );
        },
      ),
    );

    if (applied == true) {
      _selectedUserIds
        ..clear()
        ..addAll(tempSelected);
      _reload();
    }
  }

  List<UserEngagementMetric> _applyClientFilterAndSort(
    List<UserEngagementMetric> raw,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    final list = raw.where((u) {
      if (_onlyInactive && !u.hasNoActivityInPeriod) return false;
      if (q.isEmpty) return true;
      return u.fullName.toLowerCase().contains(q) ||
          u.employeeCode.toLowerCase().contains(q);
    }).toList();

    list.sort((a, b) {
      switch (_sortBy) {
        case EngagementSortBy.mostLogs:
          final cmp = b.logsCount.compareTo(a.logsCount);
          return cmp != 0 ? cmp : b.totalVisits.compareTo(a.totalVisits);
        case EngagementSortBy.mostVisits:
          final cmp = b.totalVisits.compareTo(a.totalVisits);
          return cmp != 0 ? cmp : b.logsCount.compareTo(a.logsCount);
        case EngagementSortBy.highestActivity:
          return b.activityScore.compareTo(a.activityScore);
        case EngagementSortBy.mostRecent:
          final ad = a.lastActivityAt;
          final bd = b.lastActivityAt;
          if (ad == null && bd == null) return 0;
          if (ad == null) return 1;
          if (bd == null) return -1;
          return bd.compareTo(ad);
      }
    });

    return list;
  }

  String _buildEngagementReportText(List<UserEngagementMetric> users) {
    final (start, end) = _resolveDateRange();
    final totalLogs = users.fold<int>(0, (s, u) => s + u.logsCount);
    final totalVisits = users.fold<int>(0, (s, u) => s + u.totalVisits);
    final inactiveCount = users.where((u) => u.hasNoActivityInPeriod).length;

    final buf = StringBuffer();
    buf.writeln('👥 *تقرير تفاعل ونشاط المستخدمين*');
    buf.writeln(
      '📅 الفترة: ${AppDateFormatter.formatShortDate(start)} - ${AppDateFormatter.formatShortDate(end)}',
    );
    if (_roleFilter != null) {
      buf.writeln('🛡️ الدور المحدد: ${_roleFilter!.label}');
    }
    if (_selectedUserIds.isNotEmpty) {
      buf.writeln('🎯 مستخدمون محددون: ${users.length}');
    }
    buf.writeln(
      '📊 الإجمالي: *$totalLogs* حركة | *$totalVisits* زيارة | خاملين: *$inactiveCount*',
    );
    buf.writeln('━━━━━━━━━━━━━━━━━━');

    final table = WhatsAppShareHelper.formatMonospaceTable(
      const ['#', 'الموظف', 'التسجيلات', 'الزيارات', 'أيام', 'الكمية'],
      users.asMap().entries.map((entry) {
        final rank = entry.key + 1;
        final u = entry.value;
        return [
          '$rank',
          '${u.fullName} (${u.employeeCode})',
          '${u.logsCount}',
          '${u.totalVisits}',
          '${u.activeDays}',
          _numFormat.format(u.totalQuantity),
        ];
      }).toList(growable: false),
      maxColWidth: 18,
    );
    buf.writeln(table);

    return buf.toString();
  }

  Future<void> _copyEngagementCsv(List<UserEngagementMetric> users) async {
    final buf = StringBuffer();
    buf.writeln(
      '"الموظف","الكود","الدور","الحركات المسجلة","إجمالي الكميات","الزيارات","مشاهدات الشاشات","أيام النشاط","${MainCategory.production.label}","${MainCategory.shipping.label}","${MainCategory.other.label}","نسبة الصور %","آخر تفاعل"',
    );
    for (final u in users) {
      final lastAct = u.lastActivityAt != null
          ? AppDateFormatter.formatFull(u.lastActivityAt!)
          : '-';
      buf.writeln(
        '"${u.fullName}","${u.employeeCode}","${u.role.label}",${u.logsCount},${u.totalQuantity},${u.totalVisits},${u.screenViews},${u.activeDays},${u.productionLogs},${u.shippingLogs},${u.otherLogs},${u.imageCompliancePercent.round()},"$lastAct"',
      );
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ تقرير التفاعل بصيغة CSV للحافظة'),
        backgroundColor: AppTheme.successColor,
      ),
    );
  }

  Future<void> _showExportReportSheet(List<UserEngagementMetric> users) async {
    if (users.isEmpty) return;
    final reportText = _buildEngagementReportText(users);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'تقرير حالة التفاعل (${users.length} مستخدم)',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SelectableText(
                    reportText,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                WhatsAppShareHelper.shareText(context, reportText);
              },
              icon: const Icon(Icons.share_rounded),
              label: const Text('إرسال الجدول إلى واتساب'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: reportText));
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم نسخ جدول التقرير بنجاح'),
                          backgroundColor: AppTheme.successColor,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('نسخ النص'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _copyEngagementCsv(users);
                    },
                    icon: const Icon(Icons.table_chart_outlined),
                    label: const Text('نسخ CSV'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<UserEngagementMetric>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const AppLoadingView(
            message: 'جاري تحليل تفاعل المستخدمين...',
          );
        }

        if (snapshot.hasError) {
          return AppErrorView(
            error: snapshot.error!,
            onRetry: _reload,
          );
        }

        final rawUsers = snapshot.data ?? const <UserEngagementMetric>[];
        final users = _applyClientFilterAndSort(rawUsers);

        final topLogger = rawUsers.isEmpty
            ? null
            : ([...rawUsers]
                  ..sort((a, b) => b.logsCount.compareTo(a.logsCount)))
                .first;
        final topVisitor = rawUsers.isEmpty
            ? null
            : ([...rawUsers]
                  ..sort((a, b) => b.totalVisits.compareTo(a.totalVisits)))
                .first;
        final inactiveCount =
            rawUsers.where((u) => u.hasNoActivityInPeriod).length;
        final maxLogs = rawUsers.fold<int>(
          1,
          (m, u) => u.logsCount > m ? u.logsCount : m,
        );

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            children: [
              // شريط الفترة الزمنية
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: EngagementDatePreset.values.map((p) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(p.label),
                        selected: _preset == p,
                        onSelected: (_) {
                          if (p == EngagementDatePreset.custom) {
                            _pickCustomRange();
                          } else {
                            _preset = p;
                            _reload();
                          }
                        },
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 10),
              // فلاتر المستخدمين والدور والبحث والترتيب
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: const InputDecoration(
                        hintText: 'ابحث باسم الموظف أو الكود...',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: () => _openUserFilterDialog(rawUsers),
                      icon: const Icon(Icons.people_alt_outlined),
                      label: Text(
                        _selectedUserIds.isEmpty
                            ? 'فلتر المستخدمين'
                            : 'محدد (${_selectedUserIds.length})',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilterChip(
                        label: const Text('كل الأدوار'),
                        selected: _roleFilter == null,
                        onSelected: (_) {
                          _roleFilter = null;
                          _reload();
                        },
                      ),
                    ),
                    ...UserRole.values.map((r) {
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: FilterChip(
                          label: Text(r.label),
                          selected: _roleFilter == r,
                          onSelected: (_) {
                            _roleFilter = _roleFilter == r ? null : r;
                            _reload();
                          },
                        ),
                      );
                    }),
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilterChip(
                        label: Text('غير نشطين ($inactiveCount)'),
                        selected: _onlyInactive,
                        onSelected: (v) => setState(() => _onlyInactive = v),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<EngagementSortBy>(
                      initialValue: _sortBy,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'ترتيب القائمة حسب',
                        prefixIcon: Icon(Icons.sort_rounded),
                      ),
                      items: EngagementSortBy.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.label),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (val) {
                        if (val != null) setState(() => _sortBy = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 54),
                      ),
                      onPressed: users.isEmpty
                          ? null
                          : () => _showExportReportSheet(users),
                      icon: const Icon(Icons.summarize_rounded),
                      label: const Text('إصدار تقرير التفاعل'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // بطاقات الصدارة (الأكثر تسجيلاً / الأكثر زيارةً)
              Row(
                children: [
                  Expanded(
                    child: _LeaderHighlightCard(
                      title: 'الأكثر تسجيلاً',
                      name: topLogger != null && topLogger.logsCount > 0
                          ? topLogger.fullName
                          : 'لا يوجد',
                      value: topLogger != null && topLogger.logsCount > 0
                          ? '${topLogger.logsCount} حركة'
                          : '-',
                      icon: Icons.emoji_events_rounded,
                      color: const Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _LeaderHighlightCard(
                      title: 'الأكثر زيارةً',
                      name: topVisitor != null && topVisitor.totalVisits > 0
                          ? topVisitor.fullName
                          : 'لا يوجد',
                      value: topVisitor != null && topVisitor.totalVisits > 0
                          ? '${topVisitor.totalVisits} زيارة'
                          : '-',
                      icon: Icons.visibility_rounded,
                      color: const Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // شريط اختيار طريقة العرض: جدول (افتراضي) أو بطاقات
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'تفاعل الموظفين (${users.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.table_chart_outlined, size: 18),
                        label: Text('جدول'),
                      ),
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.view_agenda_outlined, size: 18),
                        label: Text('بطاقات'),
                      ),
                    ],
                    selected: {_showAsTable},
                    onSelectionChanged: (s) {
                      setState(() => _showAsTable = s.first);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (users.isEmpty)
                const EmptyStateView(
                  icon: Icons.person_search_rounded,
                  title: 'لا توجد بيانات مطابقة للفلتر',
                )
              else if (_showAsTable)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isDesktop = constraints.maxWidth >= 800;
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: constraints.maxWidth),
                            child: DataTable(
                              headingRowHeight: isDesktop ? 50 : 42,
                              dataRowMinHeight: isDesktop ? 48 : 42,
                              dataRowMaxHeight: isDesktop ? 62 : 54,
                              columnSpacing: isDesktop ? 28 : 16,
                              horizontalMargin: isDesktop ? 20 : 12,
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
                              '#',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'الموظف',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'الكود',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'الدور',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            numeric: true,
                            label: Text(
                              'التسجيلات',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            numeric: true,
                            label: Text(
                              'الزيارات',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            numeric: true,
                            label: Text(
                              'أيام النشاط',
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
                            numeric: true,
                            label: Text(
                              'توثيق الصور',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'آخر تفاعل',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                        rows: users.asMap().entries.map((entry) {
                          final rank = entry.key + 1;
                          final u = entry.value;
                          final inactive = u.hasNoActivityInPeriod;
                          return DataRow(
                            color: inactive
                                ? WidgetStatePropertyAll(
                                    AppTheme.errorColor.withValues(alpha: 0.04),
                                  )
                                : null,
                            cells: [
                              DataCell(
                                Text(
                                  '$rank',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: inactive
                                        ? AppTheme.errorColor
                                        : AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  u.fullName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              DataCell(Text(u.employeeCode)),
                              DataCell(Text(u.role.label)),
                              DataCell(
                                Text(
                                  '${u.logsCount}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${u.totalVisits}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                              DataCell(Text('${u.activeDays}')),
                              DataCell(Text(_numFormat.format(u.totalQuantity))),
                              DataCell(
                                Text(
                                  u.logsCount == 0
                                      ? '-'
                                      : '${u.imageCompliancePercent.round()}%',
                                ),
                              ),
                              DataCell(
                                Text(
                                  u.lastActivityAt != null
                                      ? AppDateFormatter.formatRelative(
                                          u.lastActivityAt!,
                                        )
                                      : 'خامل',
                                  style: TextStyle(
                                    color: inactive
                                        ? AppTheme.errorColor
                                        : const Color(0xFF475569),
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
                  ),
                )
              else
                ...users.asMap().entries.map((entry) {
                  final rank = entry.key + 1;
                  final u = entry.value;
                  final ratio = u.logsCount / maxLogs;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: u.hasNoActivityInPeriod
                                      ? AppTheme.errorColor
                                          .withValues(alpha: 0.12)
                                      : AppTheme.primaryColor
                                          .withValues(alpha: 0.12),
                                  child: Text(
                                    '#$rank',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: u.hasNoActivityInPeriod
                                          ? AppTheme.errorColor
                                          : AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${u.fullName} (${u.employeeCode})',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        '${u.role.label} • ${u.lastActivityAt != null ? 'آخر تفاعل: ${AppDateFormatter.formatRelative(u.lastActivityAt!)}' : 'بدون تفاعل في الفترة'}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: u.hasNoActivityInPeriod
                                              ? AppTheme.errorColor
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio.clamp(0.0, 1.0),
                                minHeight: 7,
                                backgroundColor: const Color(0xFFE2E8F0),
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _MetricPill(
                                  label: 'التسجيلات',
                                  value: '${u.logsCount} حركة',
                                  color: AppTheme.primaryColor,
                                ),
                                _MetricPill(
                                  label: 'الزيارات',
                                  value: '${u.totalVisits} زيارة',
                                  color: const Color(0xFF15803D),
                                ),
                                _MetricPill(
                                  label: 'أيام النشاط',
                                  value: '${u.activeDays} يوم',
                                  color: const Color(0xFF2563EB),
                                ),
                                _MetricPill(
                                  label: 'الكميات',
                                  value: _numFormat.format(u.totalQuantity),
                                  color: const Color(0xFF7C3AED),
                                ),
                                if (u.logsCount > 0)
                                  _MetricPill(
                                    label: 'توثيق الصور',
                                    value:
                                        '${u.imageCompliancePercent.round()}%',
                                    color: const Color(0xFFD97706),
                                  ),
                              ],
                            ),
                            if (u.logsCount > 0) ...[
                              const SizedBox(height: 8),
                              Text(
                                'توزيع الأقسام: ${MainCategory.production.label} (${u.productionLogs}) • ${MainCategory.shipping.label} (${u.shippingLogs}) • ${MainCategory.other.label} (${u.otherLogs})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _LeaderHighlightCard extends StatelessWidget {
  const _LeaderHighlightCard({
    required this.title,
    required this.name,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String name;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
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

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
