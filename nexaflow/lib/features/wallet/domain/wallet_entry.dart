import 'package:flutter/material.dart';

enum WalletEntryType {
  overtime(
    dbValue: 'overtime',
    label: 'ساعات إضافية',
    defaultUnit: 'ساعة',
    color: Color(0xFF0284C7),
    icon: Icons.more_time_rounded,
  ),
  allowance(
    dbValue: 'allowance',
    label: 'بدل',
    defaultUnit: 'ج.م',
    color: Color(0xFF15803D),
    icon: Icons.account_balance_wallet_outlined,
  ),
  leave(
    dbValue: 'leave',
    label: 'إجازة',
    defaultUnit: 'يوم',
    color: Color(0xFF7C3AED),
    icon: Icons.beach_access_rounded,
  ),
  bonus(
    dbValue: 'bonus',
    label: 'مكافأة',
    defaultUnit: 'ج.م',
    color: Color(0xFFD97706),
    icon: Icons.workspace_premium_rounded,
  ),
  deduction(
    dbValue: 'deduction',
    label: 'خصم / سلفة',
    defaultUnit: 'ج.م',
    color: Color(0xFFDC2626),
    icon: Icons.remove_circle_outline_rounded,
  );

  const WalletEntryType({
    required this.dbValue,
    required this.label,
    required this.defaultUnit,
    required this.color,
    required this.icon,
  });

  final String dbValue;
  final String label;
  final String defaultUnit;
  final Color color;
  final IconData icon;

  static WalletEntryType fromDb(String value) {
    return WalletEntryType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => WalletEntryType.allowance,
    );
  }
}

enum WalletApprovalStatus {
  pending('pending', 'قيد المراجعة', Color(0xFFD97706), Icons.schedule_rounded),
  approved('approved', 'معتمد', Color(0xFF15803D), Icons.verified_rounded),
  rejected('rejected', 'مرفوض', Color(0xFFDC2626), Icons.cancel_outlined);

  const WalletApprovalStatus(
    this.dbValue,
    this.label,
    this.color,
    this.icon,
  );

  final String dbValue;
  final String label;
  final Color color;
  final IconData icon;

  static WalletApprovalStatus fromDb(String? value) {
    return WalletApprovalStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => WalletApprovalStatus.pending,
    );
  }
}

class WalletEntry {
  const WalletEntry({
    required this.id,
    required this.userId,
    required this.entryType,
    required this.title,
    required this.value,
    required this.unitLabel,
    required this.entryDate,
    this.notes,
    required this.createdAt,
    this.approvalStatus = WalletApprovalStatus.pending,
    this.reviewNote,
    this.reviewedAt,
  });

  final String id;
  final String userId;
  final WalletEntryType entryType;
  final String title;
  final double value;
  final String unitLabel;
  final DateTime entryDate;
  final String? notes;
  final DateTime createdAt;
  final WalletApprovalStatus approvalStatus;
  final String? reviewNote;
  final DateTime? reviewedAt;

  bool get countsInTotals => approvalStatus != WalletApprovalStatus.rejected;

  factory WalletEntry.fromJson(
    Map<String, dynamic> json, {
    String fallbackUserId = '',
  }) {
    final rawReviewedAt = json['reviewed_at']?.toString();
    return WalletEntry(
      id: json['id'] as String,
      userId: json['user_id']?.toString() ?? fallbackUserId,
      entryType: WalletEntryType.fromDb(json['entry_type'] as String),
      title: json['title'] as String,
      value: (json['value'] as num).toDouble(),
      unitLabel: json['unit_label'] as String? ?? '',
      entryDate: DateTime.parse(json['entry_date'].toString()),
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'].toString()),
      approvalStatus:
          WalletApprovalStatus.fromDb(json['approval_status']?.toString()),
      reviewNote: json['review_note']?.toString(),
      reviewedAt: rawReviewedAt != null && rawReviewedAt.isNotEmpty
          ? DateTime.tryParse(rawReviewedAt)
          : null,
    );
  }
}

class LeaveBalanceSummary {
  const LeaveBalanceSummary({
    required this.year,
    required this.allocated,
    required this.usedApproved,
    required this.usedPending,
    required this.usedRejected,
    required this.usedTotal,
    required this.remaining,
  });

  final int year;
  final double allocated;
  final double usedApproved;
  final double usedPending;
  final double usedRejected;
  final double usedTotal;
  final double remaining;

  factory LeaveBalanceSummary.fromJson(Map<String, dynamic> json) {
    return LeaveBalanceSummary(
      year: (json['year'] as num).toInt(),
      allocated: (json['allocated'] as num? ?? 21).toDouble(),
      usedApproved: (json['used_approved'] as num? ?? 0).toDouble(),
      usedPending: (json['used_pending'] as num? ?? 0).toDouble(),
      usedRejected: (json['used_rejected'] as num? ?? 0).toDouble(),
      usedTotal: (json['used_total'] as num? ?? 0).toDouble(),
      remaining: (json['remaining'] as num? ?? 0).toDouble(),
    );
  }
}

class WalletEmployeeReport {
  const WalletEmployeeReport({
    required this.userId,
    required this.fullName,
    required this.employeeCode,
    required this.role,
    required this.annualLeaveBalance,
    required this.yearLeavesUsed,
    required this.yearLeavesRemaining,
    required this.monthOvertime,
    required this.monthAllowances,
    required this.monthBonuses,
    required this.monthDeductions,
    required this.monthLeaves,
    required this.pendingCount,
    required this.monthEntriesCount,
    required this.entries,
    required this.yearLeaveEntries,
  });

  final String userId;
  final String fullName;
  final String employeeCode;
  final String role;
  final double annualLeaveBalance;
  final double yearLeavesUsed;
  final double yearLeavesRemaining;
  final double monthOvertime;
  final double monthAllowances;
  final double monthBonuses;
  final double monthDeductions;
  final double monthLeaves;
  final int pendingCount;
  final int monthEntriesCount;
  final List<WalletEntry> entries;
  final List<WalletEntry> yearLeaveEntries;

  double get netCash => monthAllowances + monthBonuses - monthDeductions;

  factory WalletEmployeeReport.fromJson(Map<String, dynamic> json) {
    final uid = json['user_id']?.toString() ?? '';
    final rawEntries = json['entries'];
    final rawYearLeaves = json['year_leave_entries'];
    return WalletEmployeeReport(
      userId: uid,
      fullName: json['full_name']?.toString() ?? '',
      employeeCode: json['employee_code']?.toString() ?? '',
      role: json['role']?.toString() ?? 'worker',
      annualLeaveBalance:
          (json['annual_leave_balance'] as num? ?? 21).toDouble(),
      yearLeavesUsed: (json['year_leaves_used'] as num? ?? 0).toDouble(),
      yearLeavesRemaining:
          (json['year_leaves_remaining'] as num? ?? 0).toDouble(),
      monthOvertime: (json['month_overtime'] as num? ?? 0).toDouble(),
      monthAllowances: (json['month_allowances'] as num? ?? 0).toDouble(),
      monthBonuses: (json['month_bonuses'] as num? ?? 0).toDouble(),
      monthDeductions: (json['month_deductions'] as num? ?? 0).toDouble(),
      monthLeaves: (json['month_leaves'] as num? ?? 0).toDouble(),
      pendingCount: (json['pending_count'] as num? ?? 0).toInt(),
      monthEntriesCount: (json['month_entries_count'] as num? ?? 0).toInt(),
      entries: rawEntries is List
          ? rawEntries
              .map(
                (e) => WalletEntry.fromJson(
                  Map<String, dynamic>.from(e as Map),
                  fallbackUserId: uid,
                ),
              )
              .toList(growable: false)
          : const [],
      yearLeaveEntries: rawYearLeaves is List
          ? rawYearLeaves
              .map(
                (e) => WalletEntry.fromJson(
                  Map<String, dynamic>.from(e as Map),
                  fallbackUserId: uid,
                ),
              )
              .toList(growable: false)
          : const [],
    );
  }
}

class WalletFilterEmployee {
  const WalletFilterEmployee({
    required this.userId,
    required this.fullName,
    required this.employeeCode,
    required this.role,
  });

  final String userId;
  final String fullName;
  final String employeeCode;
  final String role;

  factory WalletFilterEmployee.fromJson(Map<String, dynamic> json) {
    return WalletFilterEmployee(
      userId: json['user_id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      employeeCode: json['employee_code']?.toString() ?? '',
      role: json['role']?.toString() ?? 'worker',
    );
  }
}

class WalletReportFilters {
  const WalletReportFilters({
    this.search = '',
    this.roles = const {},
    this.employeeIds = const {},
    this.entryTypes = const {},
    this.dayFrom,
    this.dayTo,
    this.onlyWithEntries = false,
    this.sortBy = 'name_asc',
    this.includeDailyDetails = false,
  });

  final String search;
  final Set<String> roles;
  final Set<String> employeeIds;
  final Set<WalletEntryType> entryTypes;
  final int? dayFrom;
  final int? dayTo;
  final bool onlyWithEntries;
  final String sortBy;
  final bool includeDailyDetails;

  static String roleLabel(String roleDb) {
    switch (roleDb) {
      case 'admin':
        return 'مدير النظام';
      case 'supervisor':
        return 'مشرف';
      case 'shipping':
        return 'شحن';
      case 'wallet_only':
        return 'محفظة فقط';
      default:
        return 'موظف مخزن';
    }
  }

  static String sortLabel(String sort) {
    switch (sort) {
      case 'overtime_desc':
        return 'الأعلى إضافياً';
      case 'allowances_desc':
        return 'الأعلى بدلات';
      case 'net_desc':
        return 'الأعلى صافياً';
      case 'leaves_month_desc':
        return 'الأكثر إجازات بالشهر';
      case 'leaves_remaining_asc':
        return 'الأقل رصيداً متبقياً';
      default:
        return 'الاسم (أ - ي)';
    }
  }

  bool get hasDateRange => dayFrom != null || dayTo != null;

  bool get hasActiveFilters =>
      search.trim().isNotEmpty ||
      roles.isNotEmpty ||
      employeeIds.isNotEmpty ||
      entryTypes.isNotEmpty ||
      hasDateRange ||
      onlyWithEntries ||
      sortBy != 'name_asc' ||
      includeDailyDetails;

  int get activeBadgeCount {
    var count = 0;
    if (roles.isNotEmpty) count++;
    if (employeeIds.isNotEmpty) count++;
    if (entryTypes.isNotEmpty) count++;
    if (hasDateRange) count++;
    if (onlyWithEntries) count++;
    if (sortBy != 'name_asc') count++;
    return count;
  }

  List<String> summaryLabels({Map<String, String>? employeeNames}) {
    final items = <String>[];
    if (search.trim().isNotEmpty) {
      items.add('بحث: «${search.trim()}»');
    }
    if (employeeIds.isNotEmpty) {
      if (employeeIds.length <= 2 && employeeNames != null) {
        final names = employeeIds
            .map((id) => employeeNames[id])
            .whereType<String>()
            .toList(growable: false);
        items.add(
          names.isNotEmpty
              ? 'الموظفون: ${names.join('، ')}'
              : 'موظفون محددون (${employeeIds.length})',
        );
      } else {
        items.add('موظفون محددون (${employeeIds.length})');
      }
    }
    if (roles.isNotEmpty) {
      items.add('الأدوار: ${roles.map(roleLabel).join('، ')}');
    }
    if (entryTypes.isNotEmpty) {
      items.add('البنود: ${entryTypes.map((e) => e.label).join('، ')}');
    }
    if (hasDateRange) {
      final f = dayFrom ?? 1;
      final t = dayTo ?? 31;
      items.add('الفترة: من يوم $f إلى $t');
    }
    if (onlyWithEntries) {
      items.add('أصحاب الحركات فقط');
    }
    if (sortBy != 'name_asc') {
      items.add('الترتيب: ${sortLabel(sortBy)}');
    }
    if (includeDailyDetails) {
      items.add('شامل تفصيل الأيام');
    }
    return items;
  }

  WalletReportFilters copyWith({
    String? search,
    Set<String>? roles,
    Set<String>? employeeIds,
    Set<WalletEntryType>? entryTypes,
    int? dayFrom,
    int? dayTo,
    bool clearDateRange = false,
    bool? onlyWithEntries,
    String? sortBy,
    bool? includeDailyDetails,
  }) {
    return WalletReportFilters(
      search: search ?? this.search,
      roles: roles ?? this.roles,
      employeeIds: employeeIds ?? this.employeeIds,
      entryTypes: entryTypes ?? this.entryTypes,
      dayFrom: clearDateRange ? null : (dayFrom ?? this.dayFrom),
      dayTo: clearDateRange ? null : (dayTo ?? this.dayTo),
      onlyWithEntries: onlyWithEntries ?? this.onlyWithEntries,
      sortBy: sortBy ?? this.sortBy,
      includeDailyDetails: includeDailyDetails ?? this.includeDailyDetails,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (roles.isNotEmpty) 'roles': roles.toList(growable: false),
      if (employeeIds.isNotEmpty)
        'employee_ids': employeeIds.toList(growable: false),
      if (entryTypes.isNotEmpty)
        'entry_types': entryTypes.map((e) => e.dbValue).toList(growable: false),
      if (dayFrom != null) 'day_from': dayFrom,
      if (dayTo != null) 'day_to': dayTo,
      if (onlyWithEntries) 'only_with_entries': true,
      if (sortBy != 'name_asc') 'sort_by': sortBy,
      if (includeDailyDetails) 'include_daily_details': true,
    };
  }

  factory WalletReportFilters.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return const WalletReportFilters();
    final rawRoles = json['roles'];
    final rawEmps = json['employee_ids'];
    final rawTypes = json['entry_types'];
    final rawFrom = json['day_from'];
    final rawTo = json['day_to'];
    return WalletReportFilters(
      search: json['search']?.toString() ?? '',
      roles: rawRoles is List
          ? rawRoles.map((e) => e.toString()).toSet()
          : const {},
      employeeIds: rawEmps is List
          ? rawEmps.map((e) => e.toString()).toSet()
          : const {},
      entryTypes: rawTypes is List
          ? rawTypes
              .map((e) => WalletEntryType.fromDb(e.toString()))
              .toSet()
          : const {},
      dayFrom: rawFrom is num
          ? rawFrom.toInt()
          : int.tryParse(rawFrom?.toString() ?? ''),
      dayTo: rawTo is num
          ? rawTo.toInt()
          : int.tryParse(rawTo?.toString() ?? ''),
      onlyWithEntries: json['only_with_entries'] == true,
      sortBy: json['sort_by']?.toString() ?? 'name_asc',
      includeDailyDetails: json['include_daily_details'] == true,
    );
  }
}

class WalletTeamReport {
  const WalletTeamReport({
    required this.year,
    required this.month,
    required this.statusFilter,
    required this.reportType,
    this.filters = const WalletReportFilters(),
    required this.employees,
  });

  final int year;
  final int month;
  final String statusFilter;
  final String reportType;
  final WalletReportFilters filters;
  final List<WalletEmployeeReport> employees;

  double get totalOvertime =>
      employees.fold(0, (s, e) => s + e.monthOvertime);
  double get totalAllowances =>
      employees.fold(0, (s, e) => s + e.monthAllowances);
  double get totalBonuses => employees.fold(0, (s, e) => s + e.monthBonuses);
  double get totalDeductions =>
      employees.fold(0, (s, e) => s + e.monthDeductions);
  double get totalNetCash => employees.fold(0, (s, e) => s + e.netCash);
  double get totalMonthLeaves =>
      employees.fold(0, (s, e) => s + e.monthLeaves);
  double get totalYearLeavesUsed =>
      employees.fold(0, (s, e) => s + e.yearLeavesUsed);
  double get totalYearLeavesRemaining =>
      employees.fold(0, (s, e) => s + e.yearLeavesRemaining);
  int get totalPending => employees.fold(0, (s, e) => s + e.pendingCount);

  factory WalletTeamReport.fromJson(Map<String, dynamic> json) {
    final rawEmps = json['employees'];
    final rawFilters = json['filters'];
    return WalletTeamReport(
      year: (json['year'] as num).toInt(),
      month: (json['month'] as num).toInt(),
      statusFilter: json['status_filter']?.toString() ?? 'all_active',
      reportType: json['report_type']?.toString() ?? 'both',
      filters: rawFilters is Map
          ? WalletReportFilters.fromJson(
              Map<String, dynamic>.from(rawFilters),
            )
          : const WalletReportFilters(),
      employees: rawEmps is List
          ? rawEmps
              .map(
                (e) => WalletEmployeeReport.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(growable: false)
          : const [],
    );
  }
}

class WalletReportShare {
  const WalletReportShare({
    required this.id,
    required this.token,
    this.title,
    required this.reportType,
    required this.reportYear,
    required this.reportMonth,
    required this.statusFilter,
    this.filters = const WalletReportFilters(),
    required this.expiresAt,
    this.revokedAt,
    required this.createdAt,
  });

  final String id;
  final String token;
  final String? title;
  final String reportType;
  final int reportYear;
  final int reportMonth;
  final String statusFilter;
  final WalletReportFilters filters;
  final DateTime expiresAt;
  final DateTime? revokedAt;
  final DateTime createdAt;

  bool get isActive =>
      revokedAt == null && expiresAt.isAfter(DateTime.now());

  String get reportTypeLabel {
    switch (reportType) {
      case 'overtime_allowances':
        return 'الإضافي والبدلات فقط';
      case 'leaves':
        return 'الإجازات والأرصدة فقط';
      default:
        return 'التقرير الشامل (الكل)';
    }
  }

  factory WalletReportShare.fromJson(Map<String, dynamic> json) {
    final rawRevoked = json['revoked_at']?.toString();
    final rawFilters = json['filters'];
    return WalletReportShare(
      id: json['id']?.toString() ?? '',
      token: json['token']?.toString() ?? '',
      title: json['title']?.toString(),
      reportType: json['report_type']?.toString() ?? 'both',
      reportYear: (json['report_year'] as num).toInt(),
      reportMonth: (json['report_month'] as num).toInt(),
      statusFilter: json['status_filter']?.toString() ?? 'all_active',
      filters: rawFilters is Map
          ? WalletReportFilters.fromJson(
              Map<String, dynamic>.from(rawFilters),
            )
          : const WalletReportFilters(),
      expiresAt: DateTime.parse(json['expires_at'].toString()),
      revokedAt: rawRevoked != null && rawRevoked.isNotEmpty
          ? DateTime.tryParse(rawRevoked)
          : null,
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }
}

class SharedWalletReportResult {
  const SharedWalletReportResult({
    required this.status,
    this.title,
    this.expiresAt,
    this.filters = const WalletReportFilters(),
    this.report,
  });

  final String status; // 'ok' | 'expired' | 'revoked' | 'invalid'
  final String? title;
  final DateTime? expiresAt;
  final WalletReportFilters filters;
  final WalletTeamReport? report;

  factory SharedWalletReportResult.fromJson(Map<String, dynamic> json) {
    final status = json['status']?.toString() ?? 'invalid';
    final shareMap = json['share'] is Map
        ? Map<String, dynamic>.from(json['share'] as Map)
        : null;
    final rawExp =
        shareMap?['expires_at']?.toString() ?? json['expires_at']?.toString();
    final rawFilters = shareMap?['filters'];
    return SharedWalletReportResult(
      status: status,
      title: shareMap?['title']?.toString(),
      expiresAt:
          rawExp != null && rawExp.isNotEmpty ? DateTime.tryParse(rawExp) : null,
      filters: rawFilters is Map
          ? WalletReportFilters.fromJson(
              Map<String, dynamic>.from(rawFilters),
            )
          : const WalletReportFilters(),
      report: status == 'ok' && json['report'] is Map
          ? WalletTeamReport.fromJson(
              Map<String, dynamic>.from(json['report'] as Map),
            )
          : null,
    );
  }
}
