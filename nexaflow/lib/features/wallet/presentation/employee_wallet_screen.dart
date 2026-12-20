import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/errors/supabase_error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/empty_state_view.dart';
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(walletSelectedMonthProvider);
    final entriesAsync = ref.watch(walletEntriesProvider);
    final monthLabel = DateFormat('MMMM yyyy', 'ar').format(selectedMonth);

    return Scaffold(
      appBar: AppBar(
        title: const Text('محفظتي الشخصية'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة بند'),
      ),
      body: Column(
        children: [
          // تنبيه الخصوصية واختيار الشهر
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
                        'محفظتك خاصة بك وحدك — لا يراها أي موظف أو مدير.',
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
                onRetry: () => ref.invalidate(walletEntriesProvider),
              ),
              data: (entries) {
                double overtimeHours = 0;
                double leaveDays = 0;
                double allowances = 0;
                double bonuses = 0;
                double deductions = 0;

                for (final e in entries) {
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
                  onRefresh: () async => ref.invalidate(walletEntriesProvider),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                    children: [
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
                            title: 'أيام الإجازات',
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
                                title: Text(
                                  entry.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${entry.entryType.label} • ${AppDateFormatter.formatShortDate(entry.entryDate)}',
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
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_numFormat.format(entry.value)} ${entry.unitLabel}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: entry.entryType.color,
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
                  'التاريخ: ${AppDateFormatter.formatShortDate(_entryDate)}',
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
