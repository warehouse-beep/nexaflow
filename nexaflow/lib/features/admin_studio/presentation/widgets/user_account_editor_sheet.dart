import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/errors/supabase_error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../reports/domain/firebase_excel_models.dart';
import '../../../reports/presentation/reports_providers.dart';
import '../../domain/admin_user_record.dart';
import '../admin_studio_providers.dart';

class UserAccountEditorSheet extends ConsumerStatefulWidget {
  const UserAccountEditorSheet({super.key, this.existing});

  final AdminUserRecord? existing;

  static Future<bool?> show(
    BuildContext context, {
    AdminUserRecord? existing,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => UserAccountEditorSheet(existing: existing),
    );
  }

  @override
  ConsumerState<UserAccountEditorSheet> createState() =>
      _UserAccountEditorSheetState();
}

class _UserAccountEditorSheetState
    extends ConsumerState<UserAccountEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();
  late UserRole _role;
  late bool _isActive;
  late bool _canViewReports;
  late bool _allReportsAccess;
  late Set<String> _selectedScopes;
  late bool _canViewConsolidatedReport;
  late bool _canViewTeamEngagement;
  late LogEditScope _editLogsScope;
  late LogEditScope _deleteLogsScope;
  late bool _canViewWalletReports;
  late final TextEditingController _leaveBalanceController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.fullName ?? '');
    _codeController = TextEditingController(text: e?.employeeCode ?? '');
    _emailController = TextEditingController(text: e?.email ?? '');
    final bal = e?.annualLeaveBalance ?? 21;
    _leaveBalanceController = TextEditingController(
      text: bal.toStringAsFixed(bal % 1 == 0 ? 0 : 1),
    );
    _role = e?.role ?? UserRole.worker;
    _isActive = e?.isActive ?? true;
    _canViewReports = e?.canViewReports ?? false;
    final existingScopes = e?.allowedReportScopes ?? const <String>[];
    _allReportsAccess = existingScopes.contains('*');
    _selectedScopes = existingScopes.where((s) => s != '*').toSet();
    _canViewConsolidatedReport = e?.canViewConsolidatedReport ?? false;
    _canViewTeamEngagement = e?.canViewTeamEngagement ?? false;
    _editLogsScope = e?.editLogsScope ?? LogEditScope.none;
    _deleteLogsScope = e?.deleteLogsScope ?? LogEditScope.none;
    _canViewWalletReports = e?.canViewWalletReports ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _leaveBalanceController.dispose();
    super.dispose();
  }

  List<String> _buildFinalScopes() {
    if (_role == UserRole.admin) return const ['*'];
    if (!_canViewReports) return const [];
    if (_allReportsAccess) return const ['*'];
    return _selectedScopes.toList(growable: false);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    final isWalletOnly = _role == UserRole.walletOnly;
    final isViewer = _role == UserRole.viewer;
    final finalCanViewReports =
        _role == UserRole.admin ? true : (isWalletOnly ? false : _canViewReports);
    final finalScopes = isWalletOnly ? const <String>[] : _buildFinalScopes();
    final finalCanViewConsolidated = _role == UserRole.admin
        ? true
        : (isWalletOnly ? false : _canViewConsolidatedReport);
    final finalCanViewEngagement = _role == UserRole.admin
        ? true
        : (isWalletOnly ? false : _canViewTeamEngagement);
    final finalEditScope = _role == UserRole.admin
        ? LogEditScope.all
        : ((isWalletOnly || isViewer) ? LogEditScope.none : _editLogsScope);
    final finalDeleteScope = _role == UserRole.admin
        ? LogEditScope.all
        : ((isWalletOnly || isViewer) ? LogEditScope.none : _deleteLogsScope);
    final finalCanViewWalletReports = _role == UserRole.admin
        ? true
        : (isWalletOnly ? false : _canViewWalletReports);
    final parsedBalance =
        double.tryParse(_leaveBalanceController.text.trim()) ?? 21;
    final finalLeaveBalance = isViewer ? 0.0 : parsedBalance.clamp(0.0, 365.0);

    if (finalCanViewReports && _role != UserRole.admin && finalScopes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر «صلاحية كاملة» أو حدد ملفاً/شيتاً واحداً على الأقل للموظف.',
          ),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(adminStudioRepositoryProvider);
      if (widget.existing == null) {
        await repo.createUserAccount(
          email: _emailController.text,
          password: _passwordController.text,
          fullName: _nameController.text,
          employeeCode: _codeController.text,
          role: _role,
          canViewReports: finalCanViewReports,
          allowedReportScopes: finalScopes,
          canViewConsolidatedReport: finalCanViewConsolidated,
          canViewTeamEngagement: finalCanViewEngagement,
          editLogsScope: finalEditScope,
          deleteLogsScope: finalDeleteScope,
          canViewWalletReports: finalCanViewWalletReports,
          annualLeaveBalance: finalLeaveBalance,
        );
      } else {
        await repo.updateUserAccount(
          userId: widget.existing!.id,
          fullName: _nameController.text,
          employeeCode: _codeController.text,
          role: _role,
          isActive: _isActive,
          canViewReports: finalCanViewReports,
          allowedReportScopes: finalScopes,
          canViewConsolidatedReport: finalCanViewConsolidated,
          canViewTeamEngagement: finalCanViewEngagement,
          editLogsScope: finalEditScope,
          deleteLogsScope: finalDeleteScope,
          canViewWalletReports: finalCanViewWalletReports,
          annualLeaveBalance: finalLeaveBalance,
        );
      }

      ref.invalidate(adminUsersProvider);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SupabaseErrorMapper.map(error).message),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  void _toggleWholeFile(ExcelFileCatalogItem file, bool checked) {
    setState(() {
      if (checked) {
        _selectedScopes.add(file.fileKey);
        for (final s in file.sheets) {
          _selectedScopes.remove('${file.fileKey}::${s.sheetKey}');
        }
      } else {
        _selectedScopes.remove(file.fileKey);
      }
    });
  }

  void _toggleSheet(ExcelFileCatalogItem file, String sheetKey, bool checked) {
    final fullKey = '${file.fileKey}::$sheetKey';
    setState(() {
      if (_selectedScopes.contains(file.fileKey)) {
        _selectedScopes.remove(file.fileKey);
        for (final s in file.sheets) {
          if (s.sheetKey != sheetKey) {
            _selectedScopes.add('${file.fileKey}::${s.sheetKey}');
          }
        }
        if (checked) {
          _selectedScopes.add(fullKey);
        }
        return;
      }

      if (checked) {
        _selectedScopes.add(fullKey);
      } else {
        _selectedScopes.remove(fullKey);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'تعديل حساب موظف' : 'إنشاء حساب موظف جديد',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم الكامل للموظف',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) => v == null || v.trim().length < 2
                    ? 'أدخل الاسم الكامل (حرفين على الأقل)'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _codeController,
                decoration: const InputDecoration(
                  labelText: 'كود الموظف',
                  hintText: 'مثال: WH-105',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) => v == null || v.trim().length < 2
                    ? 'أدخل كود الموظف'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                enabled: !isEdit,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني للدخول',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  if (isEdit) return null;
                  if (v == null || !v.contains('@')) {
                    return 'أدخل بريداً إلكترونياً صحيحاً';
                  }
                  return null;
                },
              ),
              if (!isEdit) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'كلمة المرور',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                  validator: (v) => v == null || v.length < 6
                      ? 'يجب أن تكون كلمة المرور 6 أحرف على الأقل'
                      : null,
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<UserRole>(
                initialValue: _role,
                decoration: const InputDecoration(
                  labelText: 'الصلاحية / الدور الوظيفي',
                  prefixIcon: Icon(Icons.security_rounded),
                ),
                items: UserRole.values
                    .map(
                      (r) => DropdownMenuItem(
                        value: r,
                        child: Text(r.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (val) {
                  if (val != null) setState(() => _role = val);
                },
              ),
              if (isEdit) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('حساب نشط (يسمح له بالدخول)'),
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
              ],
              if (_role != UserRole.viewer) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _leaveBalanceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'رصيد الإجازات السنوي (يوم)',
                    hintText: 'مثال: 21 أو 30',
                    prefixIcon: Icon(Icons.beach_access_rounded),
                  ),
                  validator: (v) {
                    if (_role == UserRole.viewer) return null;
                    final parsed = double.tryParse((v ?? '').trim());
                    if (parsed == null || parsed < 0 || parsed > 365) {
                      return 'أدخل رقماً صحيحاً بين 0 و 365';
                    }
                    return null;
                  },
                ),
              ],
              const Divider(height: 24),
              Text(
                'صلاحيات قسم الأرصدة والتقارير (Firebase)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (_role == UserRole.admin)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'مدير النظام يمتلك صلاحية كاملة على جميع الملفات والشيتات وتقارير المحفظة تلقائياً.',
                    style: TextStyle(fontSize: 13),
                  ),
                )
              else if (_role == UserRole.walletOnly)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.successColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.successColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    'هذا الحساب مخصص لأفراد المخازن: يظهر له فقط محفظته الشخصية، رصيد إجازاته، تاريخ ميلاده، وبانر الإدارة — مع حجب كامل لكل حركات المخازن والأصناف والتقارير.',
                    style: TextStyle(fontSize: 13),
                  ),
                )
              else ...[
                if (_role == UserRole.viewer) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Text(
                      'حساب المشاهد مخصص للعرض فقط وهو خارج منظومة المحفظة تماماً: لا يملك محفظة شخصية ولا يظهر في تقارير المحفظة أو لوحة الشرف أو أعياد الميلاد، ولا يمكنه تسجيل أو تعديل حركات. يمكنك تحديد التقارير المسموح له بمشاهدتها أدناه.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('السماح بعرض قسم الأرصدة والتقارير'),
                  value: _canViewReports,
                  onChanged: (v) => setState(() => _canViewReports = v),
                ),
                if (_canViewReports) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('صلاحية كاملة لكل الملفات والشيتات'),
                    subtitle: const Text(
                      'عند الإيقاف يمكنك تحديد شيتات معينة فقط لهذا الموظف',
                    ),
                    value: _allReportsAccess,
                    onChanged: (v) => setState(() => _allReportsAccess = v),
                  ),
                  if (!_allReportsAccess) ...[
                    const SizedBox(height: 6),
                    _ReportScopesSelector(
                      selectedScopes: _selectedScopes,
                      onToggleFile: _toggleWholeFile,
                      onToggleSheet: _toggleSheet,
                    ),
                  ],
                ],
                const Divider(height: 20),
                Text(
                  'صلاحيات التقارير والمتابعة الجديدة',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('التقرير اليومي المجمع للأقسام'),
                  subtitle: const Text(
                    'عرض جدول جميع الأقسام في صفحة واحدة ومشاركته للواتساب',
                  ),
                  value: _canViewConsolidatedReport,
                  onChanged: (v) =>
                      setState(() => _canViewConsolidatedReport = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('شاشة تفاعل ونشاط الفريق'),
                  subtitle: const Text(
                    'الاطلاع على أكثر الموظفين تسجيلاً وزيارةً وإصدار تقارير التفاعل',
                  ),
                  value: _canViewTeamEngagement,
                  onChanged: (v) =>
                      setState(() => _canViewTeamEngagement = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تقارير المحفظة وأرصدة الإجازات'),
                  subtitle: const Text(
                    'عرض تقارير الإضافي والبدلات والإجازات لكل الموظفين، اعتماد البنود، تعديل الأرصدة، وإنشاء روابط المشاركة المؤقتة',
                  ),
                  value: _canViewWalletReports,
                  onChanged: (v) =>
                      setState(() => _canViewWalletReports = v),
                ),
                if (_role != UserRole.viewer) ...[
                  const Divider(height: 20),
                  Text(
                    'صلاحية تعديل الحركات بعد تسجيلها',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('السماح بتعديل الحركات المسجلة'),
                    value: _editLogsScope != LogEditScope.none,
                    onChanged: (enabled) {
                      setState(() {
                        _editLogsScope =
                            enabled ? LogEditScope.own : LogEditScope.none;
                      });
                    },
                  ),
                  if (_editLogsScope != LogEditScope.none)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DropdownButtonFormField<LogEditScope>(
                        initialValue: _editLogsScope,
                        decoration: const InputDecoration(
                          labelText: 'نطاق التعديل المسموح',
                          prefixIcon: Icon(Icons.edit_note_rounded),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: LogEditScope.own,
                            child: Text('تعديل إدخالاته فقط'),
                          ),
                          DropdownMenuItem(
                            value: LogEditScope.all,
                            child: Text('تعديل إدخالاته وإدخالات الغير'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _editLogsScope = val);
                          }
                        },
                      ),
                    ),
                  const Divider(height: 20),
                  Text(
                    'صلاحية حذف الحركات المسجلة',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('السماح بحذف الحركات المسجلة'),
                    subtitle: const Text(
                      'الحذف نهائي من السجل العام ويخضع لسياسة الأمان على الخادم',
                    ),
                    value: _deleteLogsScope != LogEditScope.none,
                    onChanged: (enabled) {
                      setState(() {
                        _deleteLogsScope =
                            enabled ? LogEditScope.own : LogEditScope.none;
                      });
                    },
                  ),
                  if (_deleteLogsScope != LogEditScope.none)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DropdownButtonFormField<LogEditScope>(
                        initialValue: _deleteLogsScope,
                        decoration: const InputDecoration(
                          labelText: 'نطاق الحذف المسموح',
                          prefixIcon: Icon(Icons.delete_outline_rounded),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: LogEditScope.own,
                            child: Text('حذف إدخالاته فقط'),
                          ),
                          DropdownMenuItem(
                            value: LogEditScope.all,
                            child: Text('حذف إدخالاته وإدخالات الغير'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _deleteLogsScope = val);
                          }
                        },
                      ),
                    ),
                ],
              ],
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _isSaving ? null : _submit,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(isEdit ? Icons.save_rounded : Icons.person_add_rounded),
                label: Text(
                  _isSaving
                      ? 'جاري التنفيذ...'
                      : (isEdit ? 'حفظ التعديلات' : 'إنشاء الحساب فوراً'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportScopesSelector extends ConsumerWidget {
  const _ReportScopesSelector({
    required this.selectedScopes,
    required this.onToggleFile,
    required this.onToggleSheet,
  });

  final Set<String> selectedScopes;
  final void Function(ExcelFileCatalogItem file, bool checked) onToggleFile;
  final void Function(
    ExcelFileCatalogItem file,
    String sheetKey,
    bool checked,
  ) onToggleSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scopesAsync = ref.watch(adminAllReportScopesProvider);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFCBD5E1)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'اختر الملفات والشيتات المصرح بها:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              TextButton.icon(
                onPressed: () => ref.invalidate(adminAllReportScopesProvider),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('تحديث'),
              ),
            ],
          ),
          scopesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                SupabaseErrorMapper.map(err).message,
                style: const TextStyle(color: AppTheme.errorColor, fontSize: 12),
              ),
            ),
            data: (files) {
              if (files.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('لا توجد ملفات حالياً داخل excel_data.'),
                );
              }

              return Column(
                children: files.map((file) {
                  final wholeFileSelected =
                      selectedScopes.contains(file.fileKey);
                  return ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(right: 16),
                    title: Row(
                      children: [
                        Checkbox(
                          value: wholeFileSelected,
                          onChanged: (val) =>
                              onToggleFile(file, val ?? false),
                        ),
                        Expanded(
                          child: Text(
                            file.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      wholeFileSelected
                          ? 'جميع الشيتات (${file.sheets.length})'
                          : '${file.sheets.length} شيت',
                      style: const TextStyle(fontSize: 12),
                    ),
                    children: file.sheets.map((sheet) {
                      final fullKey = '${file.fileKey}::${sheet.sheetKey}';
                      final sheetSelected = wholeFileSelected ||
                          selectedScopes.contains(fullKey);
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(sheet.sheetName),
                        value: sheetSelected,
                        onChanged: (val) => onToggleSheet(
                          file,
                          sheet.sheetKey,
                          val ?? false,
                        ),
                      );
                    }).toList(growable: false),
                  );
                }).toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }
}
