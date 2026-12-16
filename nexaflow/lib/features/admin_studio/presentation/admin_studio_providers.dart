import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../data/admin_studio_repository.dart';
import '../domain/admin_user_record.dart';
import '../domain/custom_field_definition.dart';
import '../domain/studio_settings.dart';

final adminStudioRepositoryProvider = Provider<AdminStudioRepository>((ref) {
  return AdminStudioRepository(SupabaseConfig.client);
});

final customFieldsStreamProvider =
    StreamProvider<List<CustomFieldDefinition>>((ref) {
  final repo = ref.watch(adminStudioRepositoryProvider);
  return repo.watchCustomFields();
});

final studioConfigStreamProvider = StreamProvider<StudioConfig>((ref) {
  final repo = ref.watch(adminStudioRepositoryProvider);
  return repo.watchStudioConfig();
});

final adminUsersProvider = FutureProvider<List<AdminUserRecord>>((ref) async {
  final repo = ref.watch(adminStudioRepositoryProvider);
  return repo.fetchAllUsers();
});
