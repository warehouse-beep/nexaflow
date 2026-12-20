import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/celebration_overlay.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/team_celebrations.dart';
import '../domain/user_engagement_models.dart';
import 'engagement_providers.dart';

class WarehouseEmployeeScreen extends ConsumerStatefulWidget {
  const WarehouseEmployeeScreen({super.key});

  @override
  ConsumerState<WarehouseEmployeeScreen> createState() =>
      _WarehouseEmployeeScreenState();
}

class _WarehouseEmployeeScreenState
    extends ConsumerState<WarehouseEmployeeScreen> {
  EngagementDatePreset _preset = EngagementDatePreset.last7Days;
  DateTimeRange? _customRange;
  Future<MyWarehouseAnalytics>? _future;

  final NumberFormat _numFormat = NumberFormat('#,##0.##', 'en');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(activityTrackerProvider).trackScreenView('/my-analytics');
    });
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
      _future = ref.read(engagementRepositoryProvider).fetchMyAnalytics(
            start: start,
            end: end,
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

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentUserProfileProvider);
    final (start, end) = _resolveDateRange();

    return Scaffold(
      appBar: AppBar(
        title: const Text('موظف مخازن'),
        actions: [
          IconButton(
            tooltip: 'تحديث التحليلات',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<MyWarehouseAnalytics>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const AppLoadingView(
              message: 'جاري تحميل تحليلاتك ومؤشرات تقدمك...',
            );
          }

          if (snapshot.hasError) {
            return AppErrorView(
              error: snapshot.error!,
              onRetry: _reload,
            );
          }

          final data = snapshot.data ?? MyWarehouseAnalytics.empty;
          final delta = data.todayVsYesterdayDelta;
          final deltaColor = delta > 0
              ? AppTheme.successColor
              : (delta < 0 ? const Color(0xFFD97706) : const Color(0xFF475569));
          final deltaLabel = delta > 0
              ? '+$delta عن أمس'
              : (delta < 0 ? '$delta عن أمس' : 'مساوٍ لأمس');

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
              children: [
                if (profile != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor:
                                AppTheme.primaryColor.withValues(alpha: 0.12),
                            child: const Icon(
                              Icons.badge_rounded,
                              color: AppTheme.primaryColor,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.fullName,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  'كود: ${profile.employeeCode} • ${profile.role.label}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: deltaColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'اليوم: ${data.todayLogs} حركة',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: deltaColor,
                                  ),
                                ),
                                Text(
                                  deltaLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: deltaColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                _BadgesAndLeaderboardSection(
                  analytics: data,
                  currentUserId: profile?.id,
                  celebrations: ref.watch(teamCelebrationsProvider).valueOrNull ??
                      TeamCelebrations.empty,
                ),
                const SizedBox(height: 12),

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
                const SizedBox(height: 6),
                Text(
                  'الفترة: ${AppDateFormatter.formatShortDate(start)} - ${AppDateFormatter.formatShortDate(end)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 12),

                // شبكة مؤشرات الأداء
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.75,
                  children: [
                    _PersonalKpiCard(
                      title: 'حركاتي المسجلة',
                      value: '${data.logsCount}',
                      icon: Icons.fact_check_outlined,
                      color: AppTheme.primaryColor,
                    ),
                    _PersonalKpiCard(
                      title: 'إجمالي الكميات',
                      value: _numFormat.format(data.totalQuantity),
                      icon: Icons.scale_outlined,
                      color: const Color(0xFF15803D),
                    ),
                    _PersonalKpiCard(
                      title: 'أيام النشاط',
                      value: '${data.activeDays} يوم',
                      icon: Icons.calendar_month_outlined,
                      color: const Color(0xFF2563EB),
                    ),
                    _PersonalKpiCard(
                      title: 'نسبة توثيق الصور',
                      value: data.logsCount == 0
                          ? '0%'
                          : '${data.imageCompliancePercent.round()}%',
                      icon: Icons.photo_camera_outlined,
                      color: const Color(0xFFD97706),
                    ),
                    _PersonalKpiCard(
                      title: 'زياراتي للتطبيق',
                      value: '${data.totalVisits}',
                      icon: Icons.login_rounded,
                      color: const Color(0xFF7C3AED),
                    ),
                    _PersonalKpiCard(
                      title: 'أوامر الشغل المشاركة',
                      value: '${data.workOrdersCount}',
                      icon: Icons.assignment_turned_in_outlined,
                      color: const Color(0xFF0369A1),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // توزيع الأقسام
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'توزيع حركاتي حسب الأقسام',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        _DepartmentProgressBar(
                          label: MainCategory.production.label,
                          count: data.productionLogs,
                          total: data.logsCount,
                          color: const Color(0xFF15803D),
                        ),
                        const SizedBox(height: 10),
                        _DepartmentProgressBar(
                          label: MainCategory.shipping.label,
                          count: data.shippingLogs,
                          total: data.logsCount,
                          color: const Color(0xFF1D4ED8),
                        ),
                        const SizedBox(height: 10),
                        _DepartmentProgressBar(
                          label: MainCategory.other.label,
                          count: data.otherLogs,
                          total: data.logsCount,
                          color: const Color(0xFF6D28D9),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // جدول التقدم اليومي
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'جدول التقدم اليومي',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        if (data.dailySeries.isEmpty)
                          const EmptyStateView(
                            icon: Icons.trending_up_rounded,
                            title: 'لا توجد حركات مسجلة في هذه الفترة',
                            subtitle:
                                'ابدأ بتسجيل الحركات ليظهر لك جدول تقدمك اليومي هنا.',
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isDesktop = constraints.maxWidth >= 700;
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: constraints.maxWidth,
                                  ),
                                  child: DataTable(
                                    headingRowHeight: isDesktop ? 48 : 40,
                                    dataRowMinHeight: isDesktop ? 46 : 40,
                                    dataRowMaxHeight: isDesktop ? 58 : 50,
                                    columnSpacing: isDesktop ? 36 : 22,
                                    horizontalMargin: isDesktop ? 22 : 14,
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
                                          'التاريخ',
                                          style: TextStyle(fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      DataColumn(
                                        numeric: true,
                                        label: Text(
                                          'الحركات',
                                          style: TextStyle(fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      DataColumn(
                                        numeric: true,
                                        label: Text(
                                          'إجمالي الكمية',
                                          style: TextStyle(fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ],
                                    rows: data.dailySeries.map((point) {
                                      final dt = DateTime.tryParse(point.dayIso);
                                      final dateLabel = dt != null
                                          ? AppDateFormatter.formatShortDate(dt)
                                          : point.dayIso;
                                      return DataRow(
                                        cells: [
                                          DataCell(Text(dateLabel)),
                                          DataCell(
                                            Text(
                                              '${point.logsCount}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: AppTheme.primaryColor,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              _numFormat.format(point.totalQuantity),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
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
                ),
                const SizedBox(height: 14),

                // جدول أكثر الأصناف التي عملت عليها
                if (data.topItems.isNotEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'أكثر الأصناف التي سجلتها',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isDesktop = constraints.maxWidth >= 700;
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: constraints.maxWidth,
                                  ),
                                  child: DataTable(
                                    headingRowHeight: isDesktop ? 48 : 40,
                                    dataRowMinHeight: isDesktop ? 46 : 40,
                                    dataRowMaxHeight: isDesktop ? 58 : 50,
                                    columnSpacing: isDesktop ? 32 : 18,
                                    horizontalMargin: isDesktop ? 22 : 14,
                                    headingRowColor: WidgetStatePropertyAll(
                                      const Color(0xFF15803D).withValues(alpha: 0.08),
                                    ),
                                    border: TableBorder.all(
                                      color: AppTheme.borderColor,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                              columns: const [
                                DataColumn(
                                  label: Text(
                                    '#',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'الصنف',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                DataColumn(
                                  numeric: true,
                                  label: Text(
                                    'الحركات',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                DataColumn(
                                  numeric: true,
                                  label: Text(
                                    'الكمية',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'الوحدة',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                              rows: data.topItems.asMap().entries.map((entry) {
                                final rank = entry.key + 1;
                                final item = entry.value;
                                return DataRow(
                                  cells: [
                                    DataCell(Text('$rank')),
                                    DataCell(
                                      Text(
                                        item.itemName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    DataCell(Text('${item.logsCount}')),
                                    DataCell(
                                      Text(
                                        _numFormat.format(item.totalQuantity),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF15803D),
                                        ),
                                      ),
                                    ),
                                    DataCell(Text(item.unit)),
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
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PersonalKpiCard extends StatelessWidget {
  const _PersonalKpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

class _DepartmentProgressBar extends StatelessWidget {
  const _DepartmentProgressBar({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  final String label;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    final pct = total == 0 ? 0 : ((count / total) * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            Text(
              '$count حركة ($pct%)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 9,
            backgroundColor: const Color(0xFFE2E8F0),
            color: color,
          ),
        ),
      ],
    );
  }
}

class _BadgesAndLeaderboardSection extends StatelessWidget {
  const _BadgesAndLeaderboardSection({
    required this.analytics,
    required this.currentUserId,
    required this.celebrations,
  });

  final MyWarehouseAnalytics analytics;
  final String? currentUserId;
  final TeamCelebrations celebrations;

  @override
  Widget build(BuildContext context) {
    final isTopStar = celebrations.leaderboard.isNotEmpty &&
        currentUserId != null &&
        celebrations.leaderboard.first.userId == currentUserId;

    final badges = <({String emoji, String title, bool earned, Color color})>[
      (
        emoji: '⚡',
        title: 'سريع البرق',
        earned: analytics.todayLogs >= 5,
        color: const Color(0xFF0284C7),
      ),
      (
        emoji: '📸',
        title: 'موثّق دقيق',
        earned: analytics.withImageCount >= 3,
        color: const Color(0xFF15803D),
      ),
      (
        emoji: '🔥',
        title: 'مثابر الأسبوع',
        earned: analytics.activeDays >= 4,
        color: const Color(0xFFD97706),
      ),
      (
        emoji: '🏆',
        title: 'نجم الأسبوع',
        earned: isTopStar,
        color: const Color(0xFF7C3AED),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'أوسمتي وإنجازاتي 🎖️',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: badges.map((b) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: b.earned
                          ? () {
                              FeedbackService.onCelebration();
                              CelebrationOverlay.show(
                                context,
                                message: '${b.emoji} وسام «${b.title}» مفتوح!',
                              );
                            }
                          : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: b.earned
                              ? b.color.withValues(alpha: 0.14)
                              : Colors.grey.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: b.earned
                                ? b.color.withValues(alpha: 0.45)
                                : Colors.grey.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              b.earned ? b.emoji : '🔒',
                              style: const TextStyle(fontSize: 16),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              b.title,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: b.earned
                                    ? b.color
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
        ),
        if (celebrations.leaderboard.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'لوحة شرف الفريق (آخر 7 أيام) 🏆',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0;
                      i < celebrations.leaderboard.length && i < 5;
                      i++) ...[
                    Builder(
                      builder: (context) {
                        final entry = celebrations.leaderboard[i];
                        final isMe = entry.userId == currentUserId;
                        final medal = i == 0
                            ? '🥇'
                            : (i == 1 ? '🥈' : (i == 2 ? '🥉' : '${i + 1}.'));
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? AppTheme.secondaryColor.withValues(alpha: 0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: isMe
                                ? Border.all(
                                    color: AppTheme.secondaryColor
                                        .withValues(alpha: 0.35),
                                  )
                                : null,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 28,
                                child: Text(
                                  medal,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  isMe
                                      ? '${entry.fullName} (أنت)'
                                      : entry.fullName,
                                  style: TextStyle(
                                    fontWeight: isMe
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '${entry.points} نقطة',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
