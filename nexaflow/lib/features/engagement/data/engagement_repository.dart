import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/team_celebrations.dart';
import '../domain/user_engagement_models.dart';

class EngagementRepository {
  EngagementRepository(this._client);

  final SupabaseClient _client;

  Future<void> logActivityEvent({
    required String eventType,
    String? screenName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _client.from('user_activity_events').insert({
        'user_id': userId,
        'event_type': eventType,
        if (screenName != null) 'screen_name': screenName,
      });
    } catch (_) {
      // تتبع التفاعل في الخلفية يجب ألا يعطل تجربة المستخدم
    }
  }

  Future<List<UserEngagementMetric>> fetchEngagementReport({
    required DateTime start,
    required DateTime end,
    UserRole? role,
    List<String>? userIds,
  }) async {
    try {
      final dynamic result = await _client.rpc(
        'get_user_engagement_report',
        params: {
          'p_start': start.toUtc().toIso8601String(),
          'p_end': end.toUtc().toIso8601String(),
          'p_role': role?.dbValue,
          'p_user_ids': (userIds == null || userIds.isEmpty) ? null : userIds,
        },
      );

      if (result is! List) return const [];
      return result
          .map<UserEngagementMetric>(
            (row) =>
                UserEngagementMetric.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<MyWarehouseAnalytics> fetchMyAnalytics({
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final dynamic result = await _client.rpc(
        'get_my_warehouse_analytics',
        params: {
          'p_start': start.toUtc().toIso8601String(),
          'p_end': end.toUtc().toIso8601String(),
        },
      );

      if (result is List && result.isNotEmpty) {
        return MyWarehouseAnalytics.fromJson(
          Map<String, dynamic>.from(result.first as Map),
        );
      }
      if (result is Map) {
        return MyWarehouseAnalytics.fromJson(Map<String, dynamic>.from(result));
      }
      return MyWarehouseAnalytics.empty;
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<TeamCelebrations> fetchTeamCelebrations() async {
    try {
      final dynamic result = await _client.rpc('get_team_celebrations');
      if (result is Map) {
        return TeamCelebrations.fromJson(Map<String, dynamic>.from(result));
      }
      return TeamCelebrations.empty;
    } catch (_) {
      return TeamCelebrations.empty;
    }
  }
}
