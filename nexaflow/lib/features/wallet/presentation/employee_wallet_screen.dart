import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/notifications/local_notification_service.dart';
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
import '../../auth/presentation/auth_providers.dart';
import '../../engagement/presentation/engagement_providers.dart';
import '../domain/wallet_entry.dart';
import 'wallet_providers.dart';

class EmployeeWalletScreen extends ConsumerWidget {
  const EmployeeWalletScreen({super.key});

  static final NumberFormat _numFormat = NumberFormat('#,##0.##', 'en');

  void _shiftMonth(WidgetRef ref, int delta) {
    final cur = ref.read(walletSelectedMonthProvider);
    ref.read(walletSelectedMonthProvider.notifier).state =
        DateTime(cur.year, cur.month + delta, 1);
  }

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    WalletEntry? existing,
  }) async {
    final ok = await _WalletEntrySheet.show(
      context,
      existing: existing,
    );
    if (ok == true) {
      ref.invalidate(walletEntriesProvider);
      ref.invalidate(myLeaveBalanceProvider);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    WalletEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف البند'),
        content: Text('هل تريد حذف «${entry.title}» من محفظتك الشخصية؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(90, 44),
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(walletRepositoryProvider).deleteEntry(entry.id);
      ref.invalidate(walletEntriesProvider);
      ref.invalidate(myLeaveBalanceProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف البند من المحفظة')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _pickBirthDate(
    BuildContext context,
    WidgetRef ref,
    DateTime? current,
  ) async {
    final now = DateTime.now();
    final initial = current ?? DateTime(now.year - 25, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1940, 1, 1),
      lastDate: now,
      helpText: 'اختر تاريخ ميلادك (اليوم والشهر فقط يظهران للتهنئة)',
    );
    if (picked == null) return;
    try {
      await ref.read(authControllerProvider.notifier).updateBirthDate(picked);
      ref.invalidate(teamCelebrationsProvider);
      if (!context.mounted) return;
      FeedbackService.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ تاريخ ميلادك بنجاح')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حسابك؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(90, 44),
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(walletSelectedMonthProvider);
    final entriesAsync = ref.watch(walletEntriesProvider);
    final leaveBalanceAsync = ref.watch(myLeaveBalanceProvider);
    final profile = ref.watch(currentUserProfileProvider);
    final isWalletOnly = profile?.isWalletOnly ?? false;
    final canManageReports = profile?.canAccessWalletReports ?? false;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final monthLabel = DateFormat('MMMM yyyy', 'ar').format(selectedMonth);

    return Scaffold(
      appBar: AppBar(
        title: Text(isWalletOnly ? 'بوابة الموظف ومحفظتي' : 'محفظتي الشخصية'),
        actions: [
          if (canManageReports)
            IconButton(
              tooltip: 'تقارير المحفظة المجمعة',
              onPressed: () => context.push('/wallet-reports'),
              icon: const Icon(Icons.summarize_outlined),
            ),
          if (isWalletOnly) ...[
            IconButton(
              tooltip: isDark ? 'الوضع النهاري' : 'الوضع الليلي',
              onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
              icon: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              ),
            ),
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: () => _confirmSignOut(context, ref),
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة بند'),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            color: Theme.of(context).cardColor,
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: AppTheme.successColor,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'محفظتك خاصة بك ولا يراها أي موظف آخر — تظهر فقط للمصرح لهم بإدارة التقارير.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.successColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton.outlined(
                      tooltip: 'الشهر السابق',
                      onPressed: () => _shiftMonth(ref, -1),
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
                      onPressed: () => _shiftMonth(ref, 1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: entriesAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'جاري تحميل محفظتك الشخصية...'),
              error: (err, _) => AppErrorView(
                error: err,
                onRetry: () {
                  ref.invalidate(walletEntriesProvider);
                  ref.invalidate(myLeaveBalanceProvider);
                },
              ),
              data: (entries) {
                double overtimeHours = 0;
                double leaveDays = 0;
                double allowances = 0;
                double bonuses = 0;
                double deductions = 0;

                for (final e in entries) {
                  if (!e.countsInTotals) continue;
                  switch (e.entryType) {
                    case WalletEntryType.overtime:
                      overtimeHours += e.value;
                    case WalletEntryType.leave:
                      leaveDays += e.value;
                    case WalletEntryType.allowance:
                      allowances += e.value;
                    case WalletEntryType.bonus:
                      bonuses += e.value;
                    case WalletEntryType.deduction:
                      deductions += e.value;
                  }
                }
                final netCash = allowances + bonuses - deductions;

                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(walletEntriesProvider);
                    ref.invalidate(myLeaveBalanceProvider);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                    children: [
                      if (isWalletOnly && profile != null) ...[
                        _WalletOnlyWelcomeHeader(
                          profileName: profile.fullName,
                          employeeCode: profile.employeeCode,
                          birthDate: profile.birthDate,
                          onPickBirthDate: () =>
                              _pickBirthDate(context, ref, profile.birthDate),
                        ),
                        const SizedBox(height: 12),
                      ],
                      // بطاقة رصيد الإجازات السنوي
                      leaveBalanceAsync.when(
                        loading: () => const SizedBox.shrink(),
                        error: (_, __) => const SizedBox.shrink(),
                        data: (bal) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _LeaveBalanceCard(balance: bal),
                        ),
                      ),
                      if (canManageReports)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: OutlinedButton.icon(
                            onPressed: () => context.push('/wallet-reports'),
                            icon: const Icon(Icons.summarize_outlined),
                            label: const Text(
                              'فتح تقارير الإضافي والبدلات والإجازات للموظفين',
                            ),
                          ),
                        ),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.75,
                        children: [
                          _WalletSummaryCard(
                            title: 'الساعات الإضافية',
                            value: '${_numFormat.format(overtimeHours)} ساعة',
                            icon: WalletEntryType.overtime.icon,
                            color: WalletEntryType.overtime.color,
                          ),
                          _WalletSummaryCard(
                            title: 'إجازات الشهر',
                            value: '${_numFormat.format(leaveDays)} يوم',
                            icon: WalletEntryType.leave.icon,
                            color: WalletEntryType.leave.color,
                          ),
                          _WalletSummaryCard(
                            title: 'إجمالي البدلات',
                            value: '${_numFormat.format(allowances)} ج.م',
                            icon: WalletEntryType.allowance.icon,
                            color: WalletEntryType.allowance.color,
                          ),
                          _WalletSummaryCard(
                            title: 'الصافي (بدل/مكافأة/خصم)',
                            value: '${_numFormat.format(netCash)} ج.م',
                            icon: Icons.savings_outlined,
                            color: netCash >= 0
                                ? const Color(0xFFD97706)
                                : AppTheme.errorColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'سجل بنود الشهر (${entries.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (entries.isEmpty)
                        const EmptyStateView(
                          icon: Icons.account_balance_wallet_outlined,
                          title: 'لا توجد بنود مسجلة في هذا الشهر',
                          subtitle:
                              'اضغط على «إضافة بند» لتسجيل ساعات إضافية، بدل، إجازة، مكافأة أو سلفة.',
                        )
                      else
                        for (final entry in entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                leading: CircleAvatar(
                                  backgroundColor: entry.entryType.color
                                      .withValues(alpha: 0.14),
                                  child: Icon(
                                    entry.entryType.icon,
                                    color: entry.entryType.color,
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        entry.title,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          decoration: entry.approvalStatus ==
                                                  WalletApprovalStatus.rejected
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                    ),
                                    _ApprovalStatusChip(
                                      status: entry.approvalStatus,
                                    ),
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${entry.entryType.label} • تاريخ البند: ${AppDateFormatter.formatShortDate(entry.entryDate)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                    if (entry.notes != null &&
                                        entry.notes!.isNotEmpty)
                                      Text(
                                        entry.notes!,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    if (entry.reviewNote != null &&
                                        entry.reviewNote!.isNotEmpty)
                                      Text(
                                        'ملاحظة المراجعة: ${entry.reviewNote!}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: entry.approvalStatus.color,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_numFormat.format(entry.value)} ${entry.unitLabel}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: entry.approvalStatus ==
                                                WalletApprovalStatus.rejected
                                            ? const Color(0xFF94A3B8)
                                            : entry.entryType.color,
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      onSelected: (v) {
                                        if (v == 'edit') {
                                          _openEditor(
                                            context,
                                            ref,
                                            existing: entry,
                                          );
                                        } else if (v == 'delete') {
                                          _confirmDelete(context, ref, entry);
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('تعديل'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('حذف'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      if (isWalletOnly && LocalNotificationService.isSupported)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Card(
                            child: SwitchListTile(
                              secondary: const Icon(
                                Icons.notifications_active_outlined,
                              ),
                              title: const Text(
                                'تذكير الاطمئنان اليومي',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: const Text(
                                'إشعار لطيف بعد 24 ساعة من آخر فتح للتطبيق',
                              ),
                              value: ref.watch(checkInReminderEnabledProvider),
                              onChanged: (v) => ref
                                  .read(checkInReminderEnabledProvider.notifier)
                                  .setEnabled(
                                    v,
                                    fullName: profile?.fullName ?? 'بطل',
                                  ),
                            ),
                          ),
                        ),
                    ],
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

class _WalletOnlyWelcomeHeader extends ConsumerWidget {
  const _WalletOnlyWelcomeHeader({
    required this.profileName,
    required this.employeeCode,
    required this.birthDate,
    required this.onPickBirthDate,
  });

  final String profileName;
  final String employeeCode;
  final DateTime? birthDate;
  final VoidCallback onPickBirthDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final studioConfig = ref.watch(studioConfigStreamProvider).valueOrNull ??
        StudioConfig.defaults;
    final celebrations = ref.watch(teamCelebrationsProvider).valueOrNull;
    final profile = ref.watch(currentUserProfileProvider);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final now = DateTime.now();
    final firstName = FeedbackService.firstNameOf(profileName);
    final todayBirthdays = celebrations?.todayBirthdays ?? const [];
    final isMyBirthday = (profile?.isBirthdayToday ?? false) ||
        (profile != null && todayBirthdays.any((b) => b.userId == profile.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF172A46), Color(0xFF132238)]
                  : const [Color(0xFFEFF6FF), Color(0xFFF0F9FF)],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF284266) : const Color(0xFFBFDBFE),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.14),
                child: const Icon(
                  Icons.person_rounded,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${FeedbackService.greetingForHour(now.hour)} $firstName ${FeedbackService.greetingEmojiForHour(now.hour)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'كود الموظف: $employeeCode • حساب محفظة الموظف',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: onPickBirthDate,
                icon: const Icon(Icons.cake_outlined, size: 16),
                label: Text(
                  birthDate == null
                      ? 'ميلادي'
                      : '${birthDate!.day}/${birthDate!.month}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        if (studioConfig.announcementBanner.isVisible) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color:
                  isDark ? const Color(0xFF2C2310) : const Color(0xFFFFFBEB),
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
        ],
        if (isMyBirthday || todayBirthdays.isNotEmpty) ...[
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              FeedbackService.onCelebration();
              CelebrationOverlay.show(
                context,
                title: isMyBirthday
                    ? 'كل سنة وانت طيب يا $firstName!'
                    : 'عيد ميلاد سعيد في فريق بستانا!',
                subtitle: isMyBirthday
                    ? 'عيلة بستانا بتتمنالك سنة سعيدة مليانة خير ونجاح!'
                    : 'نحتفل اليوم بـ ${todayBirthdays.map((b) => b.fullName).join('، ')}',
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF3B1D4A), Color(0xFF4A1D3B)]
                      : const [Color(0xFFFCE7F3), Color(0xFFEDE9FE)],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF831843)
                      : const Color(0xFFF9A8D4),
                ),
              ),
              child: Row(
                children: [
                  const Text('🎂', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isMyBirthday
                          ? 'عيد ميلاد سعيد يا $firstName! اضغط للاحتفال 🎉'
                          : 'اليوم عيد ميلاد: ${todayBirthdays.map((b) => b.fullName).join('، ')} 🎉',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? const Color(0xFFFBCFE8)
                            : const Color(0xFF831843),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LeaveBalanceCard extends StatelessWidget {
  const _LeaveBalanceCard({required this.balance});

  final LeaveBalanceSummary balance;

  static final NumberFormat _nf = NumberFormat('#,##0.##', 'en');

  @override
  Widget build(BuildContext context) {
    final progress = balance.allocated <= 0
        ? 0.0
        : (balance.usedTotal / balance.allocated).clamp(0.0, 1.0);
    final isOver = balance.remaining < 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.beach_access_rounded,
                  color: Color(0xFF7C3AED),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'رصيد إجازاتي السنوي (${balance.year})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (isOver
                            ? AppTheme.errorColor
                            : const Color(0xFF7C3AED))
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'المتبقي: ${_nf.format(balance.remaining)} يوم',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isOver
                          ? AppTheme.errorColor
                          : const Color(0xFF7C3AED),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor:
                    const Color(0xFF7C3AED).withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation<Color>(
                  isOver ? AppTheme.errorColor : const Color(0xFF7C3AED),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _MiniStat(
                  label: 'المخصص',
                  value: '${_nf.format(balance.allocated)} يوم',
                ),
                _MiniStat(
                  label: 'المسحوب (إجمالي)',
                  value: '${_nf.format(balance.usedTotal)} يوم',
                ),
                _MiniStat(
                  label: 'معتمد / قيد المراجعة',
                  value:
                      '${_nf.format(balance.usedApproved)} / ${_nf.format(balance.usedPending)}',
                ),
              ],
            ),
            if (balance.usedRejected > 0) ...[
              const SizedBox(height: 6),
              Text(
                'مرفوض (لم يُخصم من الرصيد): ${_nf.format(balance.usedRejected)} يوم',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.errorColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _ApprovalStatusChip extends StatelessWidget {
  const _ApprovalStatusChip({required this.status});

  final WalletApprovalStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 12, color: status.color),
          const SizedBox(width: 3),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: status.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletSummaryCard extends StatelessWidget {
  const _WalletSummaryCard({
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
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletEntrySheet extends ConsumerStatefulWidget {
  const _WalletEntrySheet({this.existing});

  final WalletEntry? existing;

  static Future<bool?> show(
    BuildContext context, {
    WalletEntry? existing,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _WalletEntrySheet(existing: existing),
    );
  }

  @override
  ConsumerState<_WalletEntrySheet> createState() => _WalletEntrySheetState();
}

class _WalletEntrySheetState extends ConsumerState<_WalletEntrySheet> {
  final _formKey = GlobalKey<FormState>();
  late WalletEntryType _type;
  late final TextEditingController _titleController;
  late final TextEditingController _valueController;
  late final TextEditingController _unitController;
  late final TextEditingController _notesController;
  late DateTime _entryDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.entryType ?? WalletEntryType.overtime;
    _titleController = TextEditingController(text: e?.title ?? _type.label);
    _valueController = TextEditingController(
      text: e == null
          ? ''
          : (e.value == e.value.truncateToDouble()
              ? e.value.toInt().toString()
              : e.value.toString()),
    );
    _unitController =
        TextEditingController(text: e?.unitLabel ?? _type.defaultUnit);
    _notesController = TextEditingController(text: e?.notes ?? '');
    _entryDate = e?.entryDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _valueController.dispose();
    _unitController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _entryDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _entryDate = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final parsed = double.tryParse(_valueController.text.trim());
    if (parsed == null || parsed <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل قيمة صحيحة أكبر من صفر')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(walletRepositoryProvider);
      if (widget.existing == null) {
        await repo.createEntry(
          entryType: _type,
          title: _titleController.text,
          value: parsed,
          unitLabel: _unitController.text,
          entryDate: _entryDate,
          notes: _notesController.text,
        );
      } else {
        await repo.updateEntry(
          id: widget.existing!.id,
          entryType: _type,
          title: _titleController.text,
          value: parsed,
          unitLabel: _unitController.text,
          entryDate: _entryDate,
          notes: _notesController.text,
        );
      }
      FeedbackService.onSuccess();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'تعديل بند في المحفظة' : 'إضافة بند جديد للمحفظة',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: WalletEntryType.values.map((t) {
                  return ChoiceChip(
                    avatar: Icon(t.icon, size: 16, color: t.color),
                    label: Text(t.label),
                    selected: _type == t,
                    onSelected: (_) {
                      setState(() {
                        final prevDefaultTitle = _type.label;
                        _type = t;
                        if (_titleController.text.trim().isEmpty ||
                            _titleController.text.trim() == prevDefaultTitle) {
                          _titleController.text = t.label;
                        }
                        _unitController.text = t.defaultUnit;
                      });
                    },
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'الوصف / العنوان',
                  hintText: 'مثال: سهر تعبئة، بدل وجبة، إجازة سنوية...',
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل وصف البند' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _valueController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'القيمة / العدد'),
                      validator: (v) {
                        final n = double.tryParse(v?.trim() ?? '');
                        if (n == null || n <= 0) return 'قيمة غير صحيحة';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _unitController,
                      decoration: const InputDecoration(labelText: 'الوحدة'),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'مطلوب' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  'تاريخ البند: ${AppDateFormatter.formatShortDate(_entryDate)}',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(_saving ? 'جاري الحفظ...' : 'حفظ في محفظتي'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
