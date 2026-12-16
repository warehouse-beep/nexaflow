import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../data/app_updates_repository.dart';
import '../domain/app_release_info.dart';

final appUpdatesRepositoryProvider = Provider<AppUpdatesRepository>((ref) {
  return AppUpdatesRepository(SupabaseConfig.client);
});

final latestAppReleaseStreamProvider = StreamProvider<AppReleaseInfo?>((ref) {
  final repo = ref.watch(appUpdatesRepositoryProvider);
  return repo.watchLatestRelease();
});

final dismissedUpdateBuildProvider = StateProvider<int?>((ref) => null);
