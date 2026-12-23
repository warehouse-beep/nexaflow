import '../../../core/constants/warehouse_categories.dart';

class AdminUserRecord {
  const AdminUserRecord({
    required this.id,
    required this.fullName,
    required this.employeeCode,
    required this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
    this.canViewReports = false,
    this.allowedReportScopes = const [],
    this.canViewConsolidatedReport = false,
    this.canViewTeamEngagement = false,
    this.editLogsScope = LogEditScope.none,
    this.deleteLogsScope = LogEditScope.none,
    this.canViewWalletReports = false,
    this.annualLeaveBalance = 21,
  });

  final String id;
  final String fullName;
  final String employeeCode;
  final String email;
  final UserRole role;
  final bool isActive;
  final DateTime createdAt;
  final bool canViewReports;
  final List<String> allowedReportScopes;
  final bool canViewConsolidatedReport;
  final bool canViewTeamEngagement;
  final LogEditScope editLogsScope;
  final LogEditScope deleteLogsScope;
  final bool canViewWalletReports;
  final double annualLeaveBalance;

  bool get hasAllReportsAccess =>
      role == UserRole.admin || allowedReportScopes.contains('*');

  factory AdminUserRecord.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['allowed_report_scopes'];
    final scopes = rawScopes is List
        ? rawScopes.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    final parsedRole = UserRole.fromDb(json['role'] as String);
    final rawBalance = json['annual_leave_balance'];

    return AdminUserRecord(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      employeeCode: json['employee_code'] as String,
      email: json['email'] as String? ?? '',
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
      canViewWalletReports: json['can_view_wallet_reports'] as bool? ?? false,
      annualLeaveBalance: rawBalance is num
          ? rawBalance.toDouble()
          : (double.tryParse(rawBalance?.toString() ?? '') ?? 21),
    );
  }
}
