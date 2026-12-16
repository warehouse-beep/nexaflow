import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/app_release_info.dart';

class AppUpdatesRepository {
  AppUpdatesRepository(this._client);

  final SupabaseClient _client;

  Future<AppReleaseInfo?> fetchLatestRelease() async {
    try {
      final row = await _client
          .from('app_releases')
          .select()
          .order('build_number', ascending: false)
          .order('published_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (row == null) return null;
      return AppReleaseInfo.fromJson(row);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Stream<AppReleaseInfo?> watchLatestRelease() {
    late StreamController<AppReleaseInfo?> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      try {
        final release = await fetchLatestRelease();
        if (!controller.isClosed) {
          controller.add(release);
        }
      } catch (_) {
        // أخطاء التحقق من التحديث لا يجب أن توقف التطبيق
        if (!controller.isClosed) {
          controller.add(null);
        }
      }
    }

    controller = StreamController<AppReleaseInfo?>(
      onListen: () {
        reload();
        final channelName =
            'app_releases_rt_${DateTime.now().microsecondsSinceEpoch}';
        channel = _client
            .channel(channelName)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'app_releases',
              callback: (_) => reload(),
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel != null) {
          await _client.removeChannel(channel!);
        }
        await controller.close();
      },
    );

    return controller.stream;
  }
}
