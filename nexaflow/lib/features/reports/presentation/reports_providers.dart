import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../data/firebase_reports_repository.dart';
import '../domain/firebase_excel_models.dart';

final firebaseReportsRepositoryProvider =
    Provider<FirebaseReportsRepository>((ref) {
  return FirebaseReportsRepository(SupabaseConfig.client);
});

final reportsCatalogProvider =
    FutureProvider<List<ExcelFileCatalogItem>>((ref) async {
  final repo = ref.watch(firebaseReportsRepositoryProvider);
  return repo.fetchCatalog();
});

final reportFileDetailsProvider =
    FutureProvider.family<ExcelFileDetails, String>((ref, fileKey) async {
  final repo = ref.watch(firebaseReportsRepositoryProvider);
  return repo.fetchFileDetails(fileKey);
});

final adminAllReportScopesProvider =
    FutureProvider<List<ExcelFileCatalogItem>>((ref) async {
  final repo = ref.watch(firebaseReportsRepositoryProvider);
  return repo.fetchAllAvailableScopes();
});
