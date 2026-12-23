import '../../../core/constants/warehouse_categories.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.employeeCode,
    required this.role,
    required this.isActive,
    required this.createdAt,
    this.canViewReports = false,
    this.allowedReportScopes = const [],
    this.canViewConsolidatedReport = false,
    this.canViewTeamEngagement = false,
    this.editLogsScope = LogEditScope.none,
    this.deleteLogsScope = LogEditScope.none,
    this.birthDate,
    this.canViewWalletReports = false,
    this.annualLeaveBalance = 21,
  });

  final String id;
  final String fullName;
  final String employeeCode;
  final UserRole role;
  final bool isActive;
  final DateTime createdAt;
  final bool canViewReports;
  final List<String> allowedReportScopes;
  final bool canViewConsolidatedReport;
  final bool canViewTeamEngagement;
  final LogEditScope editLogsScope;
  final LogEditScope deleteLogsScope;
  final DateTime? birthDate;
  final bool canViewWalletReports;
  final double annualLeaveBalance;

  bool get isWalletOnly => role == UserRole.walletOnly;
  bool get isViewer => role == UserRole.viewer;
  bool get canUseWallet => !isViewer;
  bool get canAddWarehouseTasks => !isWalletOnly && !isViewer;
  bool get canManageWorkOrdersAndItems => role.canManageWorkOrdersAndItems;
  bool get canAccessReports =>
      !isWalletOnly && (role == UserRole.admin || canViewReports);
  bool get canAccessConsolidatedReport =>
      !isWalletOnly && (role == UserRole.admin || canViewConsolidatedReport);
  bool get canAccessTeamEngagement =>
      !isWalletOnly && (role == UserRole.admin || canViewTeamEngagement);
  bool get canAccessWalletReports =>
      !isWalletOnly && (role == UserRole.admin || canViewWalletReports);

  bool get isBirthdayToday {
    if (birthDate == null) return false;
    final now = DateTime.now();
    return birthDate!.month == now.month && birthDate!.day == now.day;
  }

  UserProfile copyWith({
    DateTime? birthDate,
    bool clearBirthDate = false,
    double? annualLeaveBalance,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName,
      employeeCode: employeeCode,
      role: role,
      isActive: isActive,
      createdAt: createdAt,
      canViewReports: canViewReports,
      allowedReportScopes: allowedReportScopes,
      canViewConsolidatedReport: canViewConsolidatedReport,
      canViewTeamEngagement: canViewTeamEngagement,
      editLogsScope: editLogsScope,
      deleteLogsScope: deleteLogsScope,
      birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
      canViewWalletReports: canViewWalletReports,
      annualLeaveBalance: annualLeaveBalance ?? this.annualLeaveBalance,
    );
  }

  bool canEditLog(String logCreatedBy) {
    if (isWalletOnly || isViewer) return false;
    if (role == UserRole.admin || editLogsScope == LogEditScope.all) {
      return true;
    }
    if (editLogsScope == LogEditScope.own) {
      return logCreatedBy == id;
    }
    return false;
  }

  bool canDeleteLog(String logCreatedBy) {
    if (isWalletOnly || isViewer) return false;
    if (role == UserRole.admin || deleteLogsScope == LogEditScope.all) {
      return true;
    }
    if (deleteLogsScope == LogEditScope.own) {
      return logCreatedBy == id;
    }
    return false;
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['allowed_report_scopes'];
    final scopes = rawScopes is List
        ? rawScopes.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    final parsedRole = UserRole.fromDb(json['role'] as String);
    final rawBirth = json['birth_date']?.toString();
    final rawBalance = json['annual_leave_balance'];

    return UserProfile(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      employeeCode: json['employee_code'] as String,
      role: parsedRole,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      canViewReports: json['can_view_reports'] as bool? ?? false,
      allowedReportScopes: scopes,
      canViewConsolidatedReport:
          json['can_view_consolidated_report'] as bool? ?? false,
      canViewTeamEngagement:
          json['can_view_team_engagement'] as bool? ?? false,
      editLogsScope: parsedRole == UserRole.admin
          ? LogEditScope.all
          : LogEditScope.fromDb(json['edit_logs_scope'] as String?),
      deleteLogsScope: parsedRole == UserRole.admin
          ? LogEditScope.all
          : LogEditScope.fromDb(json['delete_logs_scope'] as String?),
      birthDate: rawBirth != null && rawBirth.isNotEmpty
          ? DateTime.tryParse(rawBirth)
          : null,
      canViewWalletReports: json['can_view_wallet_reports'] as bool? ?? false,
      annualLeaveBalance: rawBalance is num
          ? rawBalance.toDouble()
          : (double.tryParse(rawBalance?.toString() ?? '') ?? 21),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'full_name': fullName,
      'employee_code': employeeCode,
      'role': role.dbValue,
      'is_active': isActive,
      'can_view_reports': canViewReports,
      'allowed_report_scopes': allowedReportScopes,
      'can_view_consolidated_report': canViewConsolidatedReport,
      'can_view_team_engagement': canViewTeamEngagement,
      'edit_logs_scope': editLogsScope.dbValue,
      'delete_logs_scope': deleteLogsScope.dbValue,
      'can_view_wallet_reports': canViewWalletReports,
      'annual_leave_balance': annualLeaveBalance,
      'birth_date': birthDate != null
          ? '${birthDate!.year.toString().padLeft(4, '0')}-${birthDate!.month.toString().padLeft(2, '0')}-${birthDate!.day.toString().padLeft(2, '0')}'
          : null,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
