import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/celebration_overlay.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../admin_studio/domain/studio_settings.dart';
import '../../admin_studio/presentation/admin_studio_providers.dart';
import '../../auth/domain/user_profile.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../engagement/presentation/engagement_providers.dart';
import '../../shipping/presentation/shipping_providers.dart';
import '../domain/warehouse_log.dart';
import 'activity_feed_providers.dart';
import 'widgets/edit_warehouse_log_sheet.dart';
import 'widgets/warehouse_log_card.dart';

class ActivityFeedScreen extends ConsumerStatefulWidget {
  const ActivityFeedScreen({super.key});

  @override
  ConsumerState<ActivityFeedScreen> createState() => _ActivityFeedScreenState();
}

class _ActivityFeedScreenState extends ConsumerState<ActivityFeedScreen> {
  final _searchController = TextEditingController();
  bool _showAdvancedFilters = false;
  bool? _tableModeOverride;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatQty(double qty) {
    return qty == qty.truncateToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
  }

  Future<void> _confirmAndDeleteLog(WarehouseLog log) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حذف الحركة'),
        content: Text(
          'هل أنت متأكد من حذف حركة «${log.itemName}» (${_formatQty(log.quantity)} ${log.unit})؟\n'
          'لا يمكن التراجع عن هذا الإجراء بعد التنفيذ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(warehouseLogsRepositoryProvider).deleteLog(log.id);
      ref.invalidate(activityFeedStreamProvider);
      ref.invalidate(workOrdersSummaryStreamProvider);
      if (log.workOrderId != null) {
        ref.invalidate(workOrderDetailStreamProvider(log.workOrderId!));
        ref.invalidate(workOrderTimelineStreamProvider(log.workOrderId!));
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الحركة بنجاح'),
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(logFilterProvider);
    final filteredLogsAsync = ref.watch(filteredLogsProvider);
    final allLogs = ref.watch(activityFeedStreamProvider).valueOrNull ?? const [];
    final profile = ref.watch(currentUserProfileProvider);
    final studioConfig = ref.watch(studioConfigStreamProvider).valueOrNull ??
        StudioConfig.defaults;
    final celebrations = ref.watch(teamCelebrationsProvider).valueOrNull;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isTableMode = _tableModeOverride ?? (screenWidth >= 900);

    final canViewConsolidated = profile?.canAccessConsolidatedReport ?? false;
    final canViewEngagement = profile?.canAccessTeamEngagement ?? false;
    final canViewWalletReports = profile?.canAccessWalletReports ?? false;

    final now = DateTime.now();
    final myTodayLogs = profile == null
        ? 0
        : allLogs.where((l) {
            final d = l.createdAt.toLocal();
            return l.createdBy == profile.id &&
                d.year == now.year &&
                d.month == now.month &&
                d.day == now.day;
          }).length;
    final firstName = FeedbackService.firstNameOf(profile?.fullName ?? 'بطل');
    final todayBirthdays = celebrations?.todayBirthdays ?? const [];
    final isMyBirthday = (profile?.isBirthdayToday ?? false) ||
        (profile != null && todayBirthdays.any((b) => b.userId == profile.id));
    const dailyGoal = 10;
    final goalProgress = (myTodayLogs / dailyGoal).clamp(0.0, 1.0);

    final availableSubs = filter.mainCategory != null
        ? WarehouseHierarchy.subCategoriesFor(filter.mainCategory!)
        : SubCategory.values;
    final hasExtraFilters =
        filter.subCategory != null || filter.movementType != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('السجل العام للحركات'),
        actions: [
          IconButton(
            tooltip: isTableMode ? 'عرض كبطاقات' : 'عرض كجدول كامل',
            onPressed: () => setState(() => _tableModeOverride = !isTableMode),
            icon: Icon(
              isTableMode
                  ? Icons.view_agenda_outlined
                  : Icons.table_chart_outlined,
            ),
          ),
          IconButton(
            tooltip: isDark ? 'الوضع النهاري' : 'الوضع الليلي',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
          ),
          IconButton(
            tooltip: 'ساحة الإقصاء (لعبة الفريق)',
            onPressed: () => context.push('/arena'),
            icon: const Icon(Icons.sports_esports_rounded),
          ),
          IconButton(
            tooltip: 'موظف مخازن (تحليلاتي وتقدمي)',
            onPressed: () => context.push('/my-analytics'),
            icon: const Icon(Icons.person_pin_outlined),
          ),
          if (canViewEngagement)
            IconButton(
              tooltip: 'تفاعل ونشاط الفريق',
              onPressed: () => context.push('/team-engagement'),
              icon: const Icon(Icons.analytics_outlined),
            ),
          if (canViewConsolidated)
            IconButton(
              tooltip: 'التقرير اليومي المجمع للأقسام',
              onPressed: () => context.push('/consolidated-report'),
              icon: const Icon(Icons.summarize_outlined),
            ),
          if (canViewWalletReports)
            IconButton(
              tooltip: 'تقارير المحفظة وأرصدة الإجازات',
              onPressed: () => context.push('/wallet-reports'),
              icon: const Icon(Icons.payments_outlined),
            ),
          if (filter.hasActiveFilters)
            IconButton(
              tooltip: 'مسح الفلاتر',
              onPressed: () {
                _searchController.clear();
                ref.invalidate(logFilterProvider);
              },
              icon: const Icon(Icons.filter_alt_off_rounded),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(activityFeedStreamProvider),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // الترحيب والتنبيهات والفلاتر داخل التمرير حتى لا تستهلك شاشة الهاتف وتضغط منطقة البيانات
            SliverToBoxAdapter(
              child: Container(
                color: Theme.of(context).cardColor,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (profile != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF172A46), Color(0xFF132238)]
                                : const [Color(0xFFEFF6FF), Color(0xFFF0F9FF)],
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF284266)
                                : const Color(0xFFBFDBFE),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${FeedbackService.greetingForHour(now.hour)} $firstName ${FeedbackService.greetingEmojiForHour(now.hour)} • حركاتك اليوم: $myTodayLogs/$dailyGoal',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                if (profile.canUseWallet)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => context.push('/wallet'),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.account_balance_wallet_outlined,
                                            size: 15,
                                            color: AppTheme.secondaryColor,
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'محفظتي',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.secondaryColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: goalProgress,
                                minHeight: 4,
                                backgroundColor: isDark
                                    ? const Color(0xFF24344F)
                                    : const Color(0xFFDBEAFE),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  myTodayLogs >= dailyGoal
                                      ? AppTheme.successColor
                                      : AppTheme.secondaryColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (studioConfig.announcementBanner.isVisible) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF2C2310)
                              : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF785814)
                                : const Color(0xFFFDE68A),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              studioConfig.announcementBanner.emoji,
                              style: const TextStyle(fontSize: 16),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                studioConfig.announcementBanner.message,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFF92400E),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (isMyBirthday || todayBirthdays.isNotEmpty) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          FeedbackService.onCelebration();
                          CelebrationOverlay.show(
                            context,
                            message: isMyBirthday
                                ? 'كل سنة وانت طيب يا $firstName! 🎂🎉'
                                : 'كل سنة وفريقنا بألف خير! 🎂🎉',
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFCE7F3), Color(0xFFEDE9FE)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFF9A8D4)),
                          ),
                          child: Row(
                            children: [
                              const Text('🎂', style: TextStyle(fontSize: 16)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isMyBirthday
                                      ? 'عيد ميلاد سعيد يا $firstName! 🎉'
                                      : 'اليوم عيد ميلاد: ${todayBirthdays.map((b) => b.fullName).join('، ')} 🎉',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF9D174D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _CategoryFilterChip(
                            label: 'الكل',
                            selected: filter.mainCategory == null,
                            isDark: isDark,
                            onTap: () {
                              ref.read(logFilterProvider.notifier).state =
                                  filter.copyWith(
                                clearMainCategory: true,
                                clearSubCategory: true,
                              );
                            },
                          ),
                          const SizedBox(width: 6),
                          ...MainCategory.values.map((cat) {
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: _CategoryFilterChip(
                                label: cat.label,
                                selected: filter.mainCategory == cat,
                                isDark: isDark,
                                onTap: () {
                                  ref.read(logFilterProvider.notifier).state =
                                      filter.copyWith(
                                    mainCategory: cat,
                                    clearSubCategory: true,
                                  );
                                },
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (value) {
                              ref.read(logFilterProvider.notifier).state =
                                  filter.copyWith(searchQuery: value);
                            },
                            decoration: InputDecoration(
                              hintText: 'بحث بالصنف، الباركود، المرجع أو الموظف...',
                              prefixIcon: const Icon(Icons.search_rounded, size: 20),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        ref.read(logFilterProvider.notifier).state =
                                            filter.copyWith(searchQuery: '');
                                      },
                                      icon: const Icon(Icons.clear_rounded, size: 18),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            backgroundColor: (_showAdvancedFilters || hasExtraFilters)
                                ? AppTheme.primaryColor.withValues(alpha: 0.1)
                                : null,
                          ),
                          onPressed: () => setState(
                            () => _showAdvancedFilters = !_showAdvancedFilters,
                          ),
                          icon: Icon(
                            _showAdvancedFilters
                                ? Icons.expand_less_rounded
                                : Icons.tune_rounded,
                            size: 18,
                          ),
                          label: Text(
                            hasExtraFilters ? 'فلاتر (مفعل)' : 'فلاتر',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_showAdvancedFilters || hasExtraFilters) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<SubCategory?>(
                              key: ValueKey('sub_${filter.mainCategory}_${filter.subCategory}'),
                              initialValue: availableSubs.contains(filter.subCategory)
                                  ? filter.subCategory
                                  : null,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'القسم الفرعي',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<SubCategory?>(
                                  value: null,
                                  child: Text('كل الأقسام الفرعية'),
                                ),
                                ...availableSubs.map(
                                  (sub) => DropdownMenuItem<SubCategory?>(
                                    value: sub,
                                    child: Text(sub.label),
                                  ),
                                ),
                              ],
                              onChanged: (sub) {
                                ref.read(logFilterProvider.notifier).state =
                                    filter.copyWith(
                                  subCategory: sub,
                                  clearSubCategory: sub == null,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<MovementType?>(
                              key: ValueKey('mov_${filter.movementType}'),
                              initialValue: filter.movementType,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'نوع الحركة',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<MovementType?>(
                                  value: null,
                                  child: Text('كل الأنواع'),
                                ),
                                ...MovementType.values.map(
                                  (m) => DropdownMenuItem<MovementType?>(
                                    value: m,
                                    child: Text(m.label),
                                  ),
                                ),
                              ],
                              onChanged: (m) {
                                ref.read(logFilterProvider.notifier).state =
                                    filter.copyWith(
                                  movementType: m,
                                  clearMovementType: m == null,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: Divider(height: 1)),
            filteredLogsAsync.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: AppLoadingView(message: 'جاري تحميل السجل اللحظي...'),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: AppErrorView(
                  error: err,
                  onRetry: () => ref.invalidate(activityFeedStreamProvider),
                ),
              ),
              data: (logs) {
                if (logs.isEmpty) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStateView(
                      icon: Icons.receipt_long_outlined,
                      title: 'لا توجد حركات مسجلة',
                      subtitle:
                          'ستظهر هنا جميع الحركات المسجلة لحظياً بمجرد إضافتها من أي فرد بالفريق.',
                    ),
                  );
                }

                if (isTableMode) {
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                    sliver: SliverToBoxAdapter(
                      child: _buildDesktopLogsTable(
                        context: context,
                        logs: logs,
                        profile: profile,
                        isDark: isDark,
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final log = logs[index];
                        final canEdit =
                            profile != null && profile.canEditLog(log.createdBy);
                        final canDelete = profile != null &&
                            profile.canDeleteLog(log.createdBy);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: WarehouseLogCard(
                            log: log,
                            onWorkOrderTap: log.workOrderId == null
                                ? null
                                : () => context
                                    .push('/shipping/work-order/${log.workOrderId}'),
                            onEdit: canEdit
                                ? () => EditWarehouseLogSheet.show(context, log: log)
                                : null,
                            onDelete: canDelete
                                ? () => _confirmAndDeleteLog(log)
                                : null,
                          ),
                        );
                      },
                      childCount: logs.length,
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

  Widget _buildDesktopLogsTable({
    required BuildContext context,
    required List<WarehouseLog> logs,
    required UserProfile? profile,
    required bool isDark,
  }) {
    final headerBg = isDark
        ? AppTheme.primaryColor.withValues(alpha: 0.25)
        : AppTheme.primaryColor.withValues(alpha: 0.08);
    final evenBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final oddBg = isDark ? const Color(0xFF162033) : const Color(0xFFF8FAFC);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStatePropertyAll(headerBg),
                headingRowHeight: 48,
                dataRowMinHeight: 54,
                dataRowMaxHeight: 72,
                columnSpacing: 22,
                horizontalMargin: 18,
                columns: const [
                  DataColumn(
                    label: Text(
                      'التاريخ والوقت',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'القسم والحركة',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'الصنف والباركود',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  DataColumn(
                    numeric: true,
                    label: Text(
                      'الكمية',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'التفاصيل / التحويل',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'الموظف',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'إجراءات',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                ],
                rows: logs.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final log = entry.value;
                  final accent = WarehouseHierarchy.badgeColorFor(
                    mainCategory: log.mainCategory,
                    movementType: log.movementType,
                  );
                  final canEdit =
                      profile != null && profile.canEditLog(log.createdBy);
                  final canDelete =
                      profile != null && profile.canDeleteLog(log.createdBy);
                  final detailsParts = <String>[
                    if (log.fromWarehouse != null && log.toWarehouse != null)
                      '${log.fromWarehouse} ← ${log.toWarehouse}',
                    if (log.workOrderNumber != null)
                      'أمر شغل #${log.workOrderNumber}',
                    if (log.batchNumber != null) 'تشغيلة: ${log.batchNumber}',
                    if (log.referenceNo != null) 'مرجع: ${log.referenceNo}',
                    if (log.notes != null && log.notes!.isNotEmpty) log.notes!,
                  ];

                  return DataRow(
                    color: WidgetStatePropertyAll(idx.isEven ? evenBg : oddBg),
                    cells: [
                      DataCell(
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppDateFormatter.formatRelative(log.createdAt),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              AppDateFormatter.formatTimeOnly(log.createdAt),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            log.fullPathLabel,
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                log.itemName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                log.itemSku,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${_formatQty(log.quantity)} ${log.unit}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: accent,
                          ),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: Text(
                            detailsParts.isEmpty ? '—' : detailsParts.join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          log.createdByName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (log.workOrderId != null)
                              IconButton(
                                tooltip: 'أمر الشغل',
                                onPressed: () => context.push(
                                  '/shipping/work-order/${log.workOrderId}',
                                ),
                                icon: const Icon(
                                  Icons.assignment_outlined,
                                  size: 19,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            if (canEdit)
                              IconButton(
                                tooltip: 'تعديل',
                                onPressed: () =>
                                    EditWarehouseLogSheet.show(context, log: log),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 19,
                                ),
                              ),
                            if (canDelete)
                              IconButton(
                                tooltip: 'حذف',
                                onPressed: () => _confirmAndDeleteLog(log),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 19,
                                  color: AppTheme.errorColor,
                                ),
                              ),
                          ],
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
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected
              ? Colors.white
              : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B)),
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFF0F2942),
      backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      onSelected: (_) => onTap(),
    );
  }
}
