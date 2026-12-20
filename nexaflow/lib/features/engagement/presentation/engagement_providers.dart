import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../data/engagement_repository.dart';
import '../domain/team_celebrations.dart';

final engagementRepositoryProvider = Provider<EngagementRepository>((ref) {
  return EngagementRepository(SupabaseConfig.client);
});

final teamCelebrationsProvider =
    FutureProvider.autoDispose<TeamCelebrations>((ref) async {
  return ref.read(engagementRepositoryProvider).fetchTeamCelebrations();
});

class ActivityTrackerService {
  ActivityTrackerService(this._repo);

  final EngagementRepository _repo;
  DateTime? _lastAppOpenAt;
  final Map<String, DateTime> _lastScreenViews = {};

  Future<void> trackLogin() async {
    _lastAppOpenAt = DateTime.now();
    await _repo.logActivityEvent(eventType: 'login');
  }

  Future<void> trackAppOpen() async {
    final now = DateTime.now();
    if (_lastAppOpenAt != null &&
        now.difference(_lastAppOpenAt!) < const Duration(minutes: 10)) {
      return;
    }
    _lastAppOpenAt = now;
    await _repo.logActivityEvent(eventType: 'app_open');
  }

  Future<void> trackScreenView(String screenName) async {
    final now = DateTime.now();
    final prev = _lastScreenViews[screenName];
    if (prev != null && now.difference(prev) < const Duration(minutes: 3)) {
      return;
    }
    _lastScreenViews[screenName] = now;
    await _repo.logActivityEvent(
      eventType: 'screen_view',
      screenName: screenName,
    );
  }
}

final activityTrackerProvider = Provider<ActivityTrackerService>((ref) {
  return ActivityTrackerService(ref.watch(engagementRepositoryProvider));
});
