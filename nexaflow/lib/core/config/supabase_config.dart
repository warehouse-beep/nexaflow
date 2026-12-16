import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_constants.dart';

abstract final class SupabaseConfig {
  static Future<void> initialize() async {
    final cleanUrl =
        AppConstants.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final cleanAnonKey = AppConstants.supabaseAnonKey.trim();

    if (cleanUrl.isEmpty || cleanAnonKey.isEmpty) {
      throw StateError(
        'إعدادات Supabase غير مكتملة. يرجى تمرير SUPABASE_URL و SUPABASE_ANON_KEY عبر --dart-define أو env.json.',
      );
    }

    await Supabase.initialize(
      url: cleanUrl,
      anonKey: cleanAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        autoRefreshToken: true,
      ),
      realtimeClientOptions: const RealtimeClientOptions(
        eventsPerSecond: 10,
      ),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
