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

  bool get canManageWorkOrdersAndItems => role.canManageWorkOrdersAndItems;
  bool get canAccessReports => role == UserRole.admin || canViewReports;
  bool get canAccessConsolidatedReport =>
      role == UserRole.admin || canViewConsolidatedReport;
  bool get canAccessTeamEngagement =>
      role == UserRole.admin || canViewTeamEngagement;

  bool canEditLog(String logCreatedBy) {
    if (role == UserRole.admin || editLogsScope == LogEditScope.all) {
      return true;
    }
    if (editLogsScope == LogEditScope.own) {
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
      'created_at': createdAt.toIso8601String(),
    };
  }
}
