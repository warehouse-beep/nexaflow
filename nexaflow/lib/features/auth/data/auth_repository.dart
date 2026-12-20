import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/user_profile.dart';

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  User? get currentAuthUser => _client.auth.currentUser;

  Future<UserProfile> signIn({
    required String identifier,
    required String password,
  }) async {
    final trimmedIdentifier = identifier.trim();
    if (trimmedIdentifier.isEmpty || password.isEmpty) {
      throw const AppException(
        'يرجى إدخال البريد الإلكتروني أو كود الموظف مع كلمة المرور.',
      );
    }

    try {
      String emailToUse = trimmedIdentifier;

      if (!trimmedIdentifier.contains('@')) {
        final dynamic rpcResult = await _client.rpc(
          'resolve_email_by_employee_code',
          params: {'p_employee_code': trimmedIdentifier},
        );
        final resolvedEmail = rpcResult?.toString().trim();

        if (resolvedEmail == null || resolvedEmail.isEmpty) {
          throw const AppException(
            'كود الموظف غير مسجل أو الحساب غير نشط.',
          );
        }
        emailToUse = resolvedEmail;
      }

      final response = await _client.auth.signInWithPassword(
        email: emailToUse,
        password: password,
      );

      final user = response.user;
      if (user == null) {
        throw const AppException('تعذر تسجيل الدخول. يرجى المحاولة مجدداً.');
      }

      final profile = await fetchProfileById(user.id);
      if (!profile.isActive) {
        await _client.auth.signOut();
        throw const AppException(
          'تم إيقاف هذا الحساب. يرجى التواصل مع مشرف المخازن أو مدير النظام.',
        );
      }

      return profile;
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<UserProfile?> getCurrentActiveProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return null;
    }

    try {
      final profile = await fetchProfileById(user.id);
      if (!profile.isActive) {
        await _client.auth.signOut();
        throw const AppException(
          'تم إيقاف حسابك الحالي. يرجى مراجعة الإدارة.',
        );
      }
      return profile;
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<UserProfile> fetchProfileById(String userId) async {
    try {
      final data =
          await _client.from('profiles').select().eq('id', userId).single();

      return UserProfile.fromJson(data);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> updateMyBirthDate(DateTime? birthDate) async {
    try {
      final dateStr = birthDate == null
          ? null
          : '${birthDate.year.toString().padLeft(4, '0')}-${birthDate.month.toString().padLeft(2, '0')}-${birthDate.day.toString().padLeft(2, '0')}';
      await _client.rpc(
        'set_my_birth_date',
        params: {'p_birth_date': dateStr},
      );
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }
}
