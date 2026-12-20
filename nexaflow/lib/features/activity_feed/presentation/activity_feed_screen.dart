import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/celebration_overlay.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../admin_studio/domain/studio_settings.dart';
import '../../admin_studio/presentation/admin_studio_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../engagement/presentation/engagement_providers.dart';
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
    final dailyGoal = 10;
    final goalProgress = (myTodayLogs / dailyGoal).clamp(0.0, 1.0);

    final availableSubs = filter.mainCategory != null
        ? WarehouseHierarchy.subCategoriesFor(filter.mainCategory!)
        : SubCategory.values;

    return Scaffold(
      appBar: AppBar(
        title: const Text('السجل العام للحركات'),
        actions: [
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
      body: Column(
        children: [
          Container(
            color: Theme.of(context).cardColor,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                if (profile != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFF172A46), Color(0xFF132238)]
                            : const [Color(0xFFEFF6FF), Color(0xFFF0F9FF)],
                      ),
                      borderRadius: BorderRadius.circular(12),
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
                                '${FeedbackService.greetingForHour(now.hour)} $firstName ${FeedbackService.greetingEmojiForHour(now.hour)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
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
                                        size: 16,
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
                        const SizedBox(height: 3),
                        Text(
                          FeedbackService.motivationalMessage(
                            firstName: firstName,
                            todayLogs: myTodayLogs,
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: goalProgress,
                            minHeight: 5,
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
                      vertical: 8,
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
                          style: const TextStyle(fontSize: 18),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            studioConfig.announcementBanner.message,
                            style: TextStyle(
                              fontSize: 12.5,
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
                        vertical: 8,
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
                          const Text('🎂', style: TextStyle(fontSize: 18)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isMyBirthday
                                  ? 'عيد ميلاد سعيد يا $firstName! عيلة بستانا بتحتفل بيك 🎉'
                                  : 'اليوم عيد ميلاد: ${todayBirthdays.map((b) => b.fullName).join('، ')} — اضغط للاحتفال! 🎉',
                              style: const TextStyle(
                                fontSize: 12.5,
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
                        onTap: () {
                          ref.read(logFilterProvider.notifier).state =
                              filter.copyWith(
                            clearMainCategory: true,
                            clearSubCategory: true,
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      ...MainCategory.values.map((cat) {
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _CategoryFilterChip(
                            label: cat.label,
                            selected: filter.mainCategory == cat,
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
                const SizedBox(height: 10),
                TextField(
                  controller: _searchController,
                  onChanged: (value) {
                    ref.read(logFilterProvider.notifier).state =
                        filter.copyWith(searchQuery: value);
                  },
                  decoration: InputDecoration(
                    hintText:
                        'بحث بالصنف، التشغيلة، المرجع، أمر الشغل أو الموظف...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              ref.read(logFilterProvider.notifier).state =
                                  filter.copyWith(searchQuery: '');
                            },
                            icon: const Icon(Icons.clear_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<SubCategory?>(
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
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<MovementType?>(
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
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: filteredLogsAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'جاري تحميل السجل اللحظي...'),
              error: (err, _) => AppErrorView(
                error: err,
                onRetry: () => ref.invalidate(activityFeedStreamProvider),
              ),
              data: (logs) {
                if (logs.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'لا توجد حركات مسجلة',
                    subtitle:
                        'ستظهر هنا جميع الحركات المسجلة لحظياً بمجرد إضافتها من أي فرد بالفريق.',
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(activityFeedStreamProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: logs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      final canEdit =
                          profile != null && profile.canEditLog(log.createdBy);
                      return WarehouseLogCard(
                        log: log,
                        onWorkOrderTap: log.workOrderId == null
                            ? null
                            : () => context
                                .push('/shipping/work-order/${log.workOrderId}'),
                        onEdit: canEdit
                            ? () => EditWarehouseLogSheet.show(context, log: log)
                            : null,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  const _CategoryFilterChip({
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
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : const Color(0xFF1E293B),
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFF0F2942),
      backgroundColor: const Color(0xFFF1F5F9),
      onSelected: (_) => onTap(),
    );
  }
}
