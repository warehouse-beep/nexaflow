import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../engagement/presentation/engagement_providers.dart';
import '../data/auth_repository.dart';
import '../domain/user_profile.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(SupabaseConfig.client);
});

final authControllerProvider =
    AsyncNotifierProvider<AuthController, UserProfile?>(AuthController.new);

class AuthController extends AsyncNotifier<UserProfile?> {
  StreamSubscription<AuthState>? _authSub;
  bool _isSigningInManually = false;

  @override
  Future<UserProfile?> build() async {
    final repo = ref.watch(authRepositoryProvider);

    _authSub?.cancel();
    _authSub = repo.authStateChanges.listen((authState) async {
      if (_isSigningInManually) return;

      if (authState.event == AuthChangeEvent.signedOut) {
        state = const AsyncData(null);
      } else if (authState.event == AuthChangeEvent.signedIn ||
          authState.event == AuthChangeEvent.tokenRefreshed) {
        try {
          final profile = await repo.getCurrentActiveProfile();
          state = AsyncData(profile);
        } catch (_) {
          state = const AsyncData(null);
        }
      }
    });

    ref.onDispose(() {
      _authSub?.cancel();
    });

    try {
      final profile = await repo.getCurrentActiveProfile();
      if (profile != null && profile.isActive) {
        unawaited(ref.read(activityTrackerProvider).trackAppOpen());
      }
      return profile;
    } catch (_) {
      return null;
    }
  }

  Future<UserProfile> signIn({
    required String identifier,
    required String password,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    _isSigningInManually = true;
    try {
      final profile = await repo.signIn(
        identifier: identifier,
        password: password,
      );
      state = AsyncData(profile);
      unawaited(ref.read(activityTrackerProvider).trackLogin());
      return profile;
    } finally {
      _isSigningInManually = false;
    }
  }

  Future<void> signOut() async {
    final repo = ref.read(authRepositoryProvider);
    await repo.signOut();
    state = const AsyncData(null);
  }
}

final currentUserProfileProvider = Provider<UserProfile?>((ref) {
  return ref.watch(authControllerProvider).valueOrNull;
});
