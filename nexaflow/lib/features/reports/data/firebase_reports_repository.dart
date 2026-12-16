import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/firebase_excel_models.dart';

class FirebaseReportsRepository {
  FirebaseReportsRepository(this._client);

  final SupabaseClient _client;

  static const String _functionName = 'firebase-excel-reports';

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(
        _functionName,
        body: body,
      );

      final data = response.data;
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        if (map['error'] != null) {
          throw AppException(map['error'].toString());
        }
        return map;
      }
      return const {};
    } on FunctionException catch (e) {
      if (e.status == 404) {
        throw const AppException(
          'لم يتم العثور على دالة الأرصدة (firebase-excel-reports) في Supabase Edge Functions.',
        );
      }
      final details = e.details;
      if (details is Map && details['error'] != null) {
        throw AppException(details['error'].toString());
      }
      throw AppException('تعذر جلب بيانات الأرصدة (${e.status}): ${e.reasonPhrase ?? e.details ?? ''}');
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<List<ExcelFileCatalogItem>> fetchCatalog() async {
    final data = await _invoke({'action': 'list_catalog'});
    final rawFiles = data['files'];
    if (rawFiles is! List) return const [];
    return rawFiles
        .whereType<Map>()
        .map(
          (f) => ExcelFileCatalogItem.fromJson(Map<String, dynamic>.from(f)),
        )
        .toList(growable: false);
  }

  Future<ExcelFileDetails> fetchFileDetails(String fileKey) async {
    final data = await _invoke({
      'action': 'get_file',
      'fileKey': fileKey,
    });
    return ExcelFileDetails.fromJson(data);
  }

  Future<List<ExcelFileCatalogItem>> fetchAllAvailableScopes() async {
    final data = await _invoke({'action': 'list_all_scopes'});
    final rawFiles = data['files'];
    if (rawFiles is! List) return const [];
    return rawFiles
        .whereType<Map>()
        .map(
          (f) => ExcelFileCatalogItem.fromJson(Map<String, dynamic>.from(f)),
        )
        .toList(growable: false);
  }
}
