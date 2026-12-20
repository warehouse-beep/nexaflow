import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../core/widgets/celebration_overlay.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../admin_studio/domain/custom_field_definition.dart';
import '../../admin_studio/presentation/widgets/custom_data_badges.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../engagement/presentation/engagement_providers.dart';
import '../../updates/presentation/widgets/app_update_widgets.dart';
import 'items_providers.dart';
import 'item_barcode_audit_screen.dart';
import 'widgets/add_item_sheet.dart';
import 'widgets/edit_item_dialog.dart';

class ItemsScreen extends ConsumerStatefulWidget {
  const ItemsScreen({super.key});

  @override
  ConsumerState<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends ConsumerState<ItemsScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _scanToSearch() async {
    final code = await BarcodeScannerSheet.show(
      context,
      title: 'ابحث عن صنف بالباركود',
    );
    if (code != null && mounted) {
      _searchController.text = code;
      ref.read(itemsSearchQueryProvider.notifier).state = code;
    }
  }

  Future<void> _pickBirthDate(DateTime? current) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1945),
      lastDate: now,
      helpText: 'اختر تاريخ ميلادك (اليوم والشهر فقط يظهران للفريق)',
    );
    if (picked == null || !mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).updateBirthDate(picked);
      ref.invalidate(teamCelebrationsProvider);
      if (!mounted) return;
      FeedbackService.onSuccess();
      if (picked.month == now.month && picked.day == now.day) {
        CelebrationOverlay.show(
          context,
          message: 'كل سنة وانت طيب يا بطل! 🎂🎉',
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حفظ تاريخ ميلادك: ${AppDateFormatter.formatShortDate(picked)}',
          ),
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

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حسابك الحالي؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(100, 44),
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
  Widget build(BuildContext context) {
    final profile = ref.watch(currentUserProfileProvider);
    final itemsAsync = ref.watch(itemsListProvider);
    final canManageItems = profile?.canManageWorkOrdersAndItems ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('دليل الأصناف وحسابي'),
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: _confirmSignOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      floatingActionButton: canManageItems
          ? FloatingActionButton.extended(
              onPressed: () async {
                final created = await AddItemSheet.show(context);
                if (created != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('تم إضافة الصنف: ${created.name}'),
                      backgroundColor: AppTheme.successColor,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('صنف جديد'),
            )
          : null,
      body: Column(
        children: [
          if (profile != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor:
                            AppTheme.primaryColor.withValues(alpha: 0.12),
                        child: const Icon(
                          Icons.person_rounded,
                          color: AppTheme.primaryColor,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.fullName,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'كود الموظف: ${profile.employeeCode} • ${profile.role.label}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.successColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'نشط',
                          style: TextStyle(
                            color: AppTheme.successColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (profile != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 46),
                          ),
                          onPressed: () => context.push('/my-analytics'),
                          icon: const Icon(Icons.trending_up_rounded),
                          label: const Text('تقدمي وأوسمتي'),
                        ),
                      ),
                      if (profile.canUseWallet) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                            ),
                            onPressed: () => context.push('/wallet'),
                            icon: const Icon(
                              Icons.account_balance_wallet_outlined,
                            ),
                            label: const Text('محفظتي'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (profile.canUseWallet) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44),
                            ),
                            onPressed: () => _pickBirthDate(profile.birthDate),
                            icon: const Icon(Icons.cake_outlined, size: 18),
                            label: Text(
                              profile.birthDate == null
                                  ? 'تاريخ ميلادي'
                                  : 'ميلادي: ${profile.birthDate!.day}/${profile.birthDate!.month}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => checkAppUpdateManually(context, ref),
                        icon: const Icon(Icons.system_update_outlined, size: 18),
                        label: Text('v${AppConstants.appVersion}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => context.push('/arena'),
                      icon: const Icon(Icons.sports_esports_rounded, size: 19),
                      label: const Text('ساحة الإقصاء — لعبة الفريق'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(
                              ref.watch(themeModeProvider) == ThemeMode.dark
                                  ? Icons.dark_mode_rounded
                                  : Icons.light_mode_rounded,
                            ),
                            title: const Text(
                              'الوضع الليلي',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            value: ref.watch(themeModeProvider) ==
                                ThemeMode.dark,
                            onChanged: (v) => ref
                                .read(themeModeProvider.notifier)
                                .setDarkMode(v),
                          ),
                          if (LocalNotificationService.isSupported)
                            SwitchListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              secondary: const Icon(
                                Icons.notifications_active_outlined,
                              ),
                              title: const Text(
                                'تذكير الاطمئنان (24 ساعة)',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              value: ref.watch(checkInReminderEnabledProvider),
                              onChanged: (v) => ref
                                  .read(checkInReminderEnabledProvider.notifier)
                                  .setEnabled(v, fullName: profile.fullName),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) {
                          setState(() {});
                          ref.read(itemsSearchQueryProvider.notifier).state = val;
                        },
                        decoration: InputDecoration(
                          hintText: 'ابحث باسم الصنف أو الباركود...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                    ref
                                        .read(itemsSearchQueryProvider.notifier)
                                        .state = '';
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        onPressed: _scanToSearch,
                        child: const Icon(Icons.qr_code_scanner_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    minimumSize: const Size(0, 46),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ItemBarcodeAuditScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('فحص شامل للصنف والحركات بالباركود'),
                ),
              ],
            ),
          ),
          Expanded(
            child: itemsAsync.when(
              loading: () => const AppLoadingView(message: 'جاري تحميل الأصناف...'),
              error: (err, _) => AppErrorView(
                error: err,
                onRetry: () => ref.invalidate(itemsListProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'لا توجد أصناف مطابقة',
                    subtitle: canManageItems
                        ? 'اضغط على "صنف جديد" لإضافة أول صنف في الدليل.'
                        : 'لم يتم العثور على أصناف مطابقة لبحثك.',
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(itemsListProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.primaryColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.inventory_2_rounded,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                          title: Text(
                            item.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SKU: ${item.skuBarcode}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(color: const Color(0xFF64748B)),
                                ),
                                if (item.customData.isNotEmpty)
                                  CustomDataBadges(
                                    targetEntity: FieldTargetEntity.item,
                                    customData: item.customData,
                                  ),
                              ],
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.defaultUnit,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                              if (canManageItems) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: 'تعديل الصنف',
                                  onPressed: () => EditItemDialog.show(
                                    context,
                                    item: item,
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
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
