import '../../../core/constants/warehouse_categories.dart';

enum EngagementDatePreset {
  today('اليوم'),
  yesterday('أمس'),
  last7Days('آخر 7 أيام'),
  last30Days('آخر 30 يوماً'),
  custom('فترة مخصصة');

  const EngagementDatePreset(this.label);
  final String label;
}

enum EngagementSortBy {
  mostLogs('الأكثر تسجيلاً للحركات'),
  mostVisits('الأكثر زيارةً للتطبيق'),
  highestActivity('الأعلى تفاعلاً إجمالياً'),
  mostRecent('الأحدث ظهوراً');

  const EngagementSortBy(this.label);
  final String label;
}

class UserEngagementMetric {
  const UserEngagementMetric({
    required this.userId,
    required this.fullName,
    required this.employeeCode,
    required this.role,
    required this.isActive,
    required this.totalVisits,
    required this.screenViews,
    required this.logsCount,
    required this.totalQuantity,
    required this.productionLogs,
    required this.shippingLogs,
    required this.otherLogs,
    required this.withImageCount,
    required this.workOrdersCount,
    required this.activeDays,
    this.lastVisitAt,
    this.lastLogAt,
  });

  final String userId;
  final String fullName;
  final String employeeCode;
  final UserRole role;
  final bool isActive;
  final int totalVisits;
  final int screenViews;
  final int logsCount;
  final double totalQuantity;
  final int productionLogs;
  final int shippingLogs;
  final int otherLogs;
  final int withImageCount;
  final int workOrdersCount;
  final int activeDays;
  final DateTime? lastVisitAt;
  final DateTime? lastLogAt;

  int get activityScore => (logsCount * 3) + totalVisits + (workOrdersCount * 2);

  double get imageCompliancePercent =>
      logsCount == 0 ? 0 : (withImageCount / logsCount) * 100;

  bool get hasNoActivityInPeriod => logsCount == 0 && totalVisits == 0;

  DateTime? get lastActivityAt {
    if (lastVisitAt == null) return lastLogAt;
    if (lastLogAt == null) return lastVisitAt;
    return lastVisitAt!.isAfter(lastLogAt!) ? lastVisitAt : lastLogAt;
  }

  factory UserEngagementMetric.fromJson(Map<String, dynamic> json) {
    return UserEngagementMetric(
      userId: json['user_id'] as String,
      fullName: json['full_name'] as String? ?? 'موظف',
      employeeCode: json['employee_code'] as String? ?? '-',
      role: UserRole.fromDb(json['role'] as String? ?? 'worker'),
      isActive: json['is_active'] as bool? ?? true,
      totalVisits: (json['total_visits'] as num?)?.toInt() ?? 0,
      screenViews: (json['screen_views'] as num?)?.toInt() ?? 0,
      logsCount: (json['logs_count'] as num?)?.toInt() ?? 0,
      totalQuantity: (json['total_quantity'] as num?)?.toDouble() ?? 0,
      productionLogs: (json['production_logs'] as num?)?.toInt() ?? 0,
      shippingLogs: (json['shipping_logs'] as num?)?.toInt() ?? 0,
      otherLogs: (json['other_logs'] as num?)?.toInt() ?? 0,
      withImageCount: (json['with_image_count'] as num?)?.toInt() ?? 0,
      workOrdersCount: (json['work_orders_count'] as num?)?.toInt() ?? 0,
      activeDays: (json['active_days'] as num?)?.toInt() ?? 0,
      lastVisitAt: json['last_visit_at'] != null
          ? DateTime.tryParse(json['last_visit_at'].toString())
          : null,
      lastLogAt: json['last_log_at'] != null
          ? DateTime.tryParse(json['last_log_at'].toString())
          : null,
    );
  }
}

class DailyAnalyticsPoint {
  const DailyAnalyticsPoint({
    required this.dayIso,
    required this.logsCount,
    required this.totalQuantity,
  });

  final String dayIso;
  final int logsCount;
  final double totalQuantity;

  factory DailyAnalyticsPoint.fromJson(Map<String, dynamic> json) {
    return DailyAnalyticsPoint(
      dayIso: json['day']?.toString() ?? '',
      logsCount: (json['logs_count'] as num?)?.toInt() ?? 0,
      totalQuantity: (json['total_quantity'] as num?)?.toDouble() ?? 0,
    );
  }
}

class TopProcessedItem {
  const TopProcessedItem({
    required this.itemName,
    required this.unit,
    required this.logsCount,
    required this.totalQuantity,
  });

  final String itemName;
  final String unit;
  final int logsCount;
  final double totalQuantity;

  factory TopProcessedItem.fromJson(Map<String, dynamic> json) {
    return TopProcessedItem(
      itemName: json['item_name']?.toString() ?? 'صنف',
      unit: json['unit']?.toString() ?? '-',
      logsCount: (json['logs_count'] as num?)?.toInt() ?? 0,
      totalQuantity: (json['total_quantity'] as num?)?.toDouble() ?? 0,
    );
  }
}

class MyWarehouseAnalytics {
  const MyWarehouseAnalytics({
    required this.logsCount,
    required this.totalQuantity,
    required this.productionLogs,
    required this.shippingLogs,
    required this.otherLogs,
    required this.withImageCount,
    required this.workOrdersCount,
    required this.activeDays,
    required this.totalVisits,
    required this.screenViews,
    required this.todayLogs,
    required this.yesterdayLogs,
    this.lastLogAt,
    this.lastVisitAt,
    this.dailySeries = const [],
    this.topItems = const [],
  });

  static const empty = MyWarehouseAnalytics(
    logsCount: 0,
    totalQuantity: 0,
    productionLogs: 0,
    shippingLogs: 0,
    otherLogs: 0,
    withImageCount: 0,
    workOrdersCount: 0,
    activeDays: 0,
    totalVisits: 0,
    screenViews: 0,
    todayLogs: 0,
    yesterdayLogs: 0,
  );

  final int logsCount;
  final double totalQuantity;
  final int productionLogs;
  final int shippingLogs;
  final int otherLogs;
  final int withImageCount;
  final int workOrdersCount;
  final int activeDays;
  final int totalVisits;
  final int screenViews;
  final int todayLogs;
  final int yesterdayLogs;
  final DateTime? lastLogAt;
  final DateTime? lastVisitAt;
  final List<DailyAnalyticsPoint> dailySeries;
  final List<TopProcessedItem> topItems;

  double get imageCompliancePercent =>
      logsCount == 0 ? 0 : (withImageCount / logsCount) * 100;

  int get todayVsYesterdayDelta => todayLogs - yesterdayLogs;

  factory MyWarehouseAnalytics.fromJson(Map<String, dynamic> json) {
    final rawDaily = json['daily_series'];
    final rawTop = json['top_items'];

    return MyWarehouseAnalytics(
      logsCount: (json['logs_count'] as num?)?.toInt() ?? 0,
      totalQuantity: (json['total_quantity'] as num?)?.toDouble() ?? 0,
      productionLogs: (json['production_logs'] as num?)?.toInt() ?? 0,
      shippingLogs: (json['shipping_logs'] as num?)?.toInt() ?? 0,
      otherLogs: (json['other_logs'] as num?)?.toInt() ?? 0,
      withImageCount: (json['with_image_count'] as num?)?.toInt() ?? 0,
      workOrdersCount: (json['work_orders_count'] as num?)?.toInt() ?? 0,
      activeDays: (json['active_days'] as num?)?.toInt() ?? 0,
      totalVisits: (json['total_visits'] as num?)?.toInt() ?? 0,
      screenViews: (json['screen_views'] as num?)?.toInt() ?? 0,
      todayLogs: (json['today_logs'] as num?)?.toInt() ?? 0,
      yesterdayLogs: (json['yesterday_logs'] as num?)?.toInt() ?? 0,
      lastLogAt: json['last_log_at'] != null
          ? DateTime.tryParse(json['last_log_at'].toString())
          : null,
      lastVisitAt: json['last_visit_at'] != null
          ? DateTime.tryParse(json['last_visit_at'].toString())
          : null,
      dailySeries: rawDaily is List
          ? rawDaily
              .map<DailyAnalyticsPoint>(
                (e) => DailyAnalyticsPoint.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(growable: false)
          : const [],
      topItems: rawTop is List
          ? rawTop
              .map<TopProcessedItem>(
                (e) => TopProcessedItem.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(growable: false)
          : const [],
    );
  }
}
