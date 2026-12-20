import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/wallet_entry.dart';

class WalletRepository {
  WalletRepository(this._client);

  final SupabaseClient _client;

  static String _fmtDate(DateTime d) {
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<List<WalletEntry>> fetchEntriesForMonth(DateTime month) async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];

    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 0);

    try {
      final rows = await _client
          .from('employee_wallet_entries')
          .select()
          .eq('user_id', user.id)
          .gte('entry_date', _fmtDate(start))
          .lte('entry_date', _fmtDate(end))
          .order('entry_date', ascending: false)
          .order('created_at', ascending: false);

      return rows
          .map<WalletEntry>((r) => WalletEntry.fromJson(r))
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<LeaveBalanceSummary> fetchMyLeaveBalance(int year) async {
    try {
      final dynamic result = await _client.rpc(
        'get_my_leave_balance',
        params: {'p_year': year},
      );
      if (result is Map) {
        return LeaveBalanceSummary.fromJson(Map<String, dynamic>.from(result));
      }
      throw const AppException('تعذر قراءة رصيد الإجازات.');
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WalletEntry> createEntry({
    required WalletEntryType entryType,
    required String title,
    required double value,
    required String unitLabel,
    required DateTime entryDate,
    String? notes,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('يجب تسجيل الدخول أولاً.');
    }

    try {
      final inserted = await _client
          .from('employee_wallet_entries')
          .insert({
            'user_id': user.id,
            'entry_type': entryType.dbValue,
            'title': title.trim(),
            'value': value,
            'unit_label': unitLabel.trim(),
            'entry_date': _fmtDate(entryDate),
            'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
          })
          .select()
          .single();

      return WalletEntry.fromJson(inserted);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WalletEntry> updateEntry({
    required String id,
    required WalletEntryType entryType,
    required String title,
    required double value,
    required String unitLabel,
    required DateTime entryDate,
    String? notes,
  }) async {
    try {
      final updated = await _client
          .from('employee_wallet_entries')
          .update({
            'entry_type': entryType.dbValue,
            'title': title.trim(),
            'value': value,
            'unit_label': unitLabel.trim(),
            'entry_date': _fmtDate(entryDate),
            'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
          })
          .eq('id', id)
          .select()
          .single();

      return WalletEntry.fromJson(updated);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> deleteEntry(String id) async {
    try {
      await _client.from('employee_wallet_entries').delete().eq('id', id);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WalletTeamReport> fetchTeamReport({
    required int year,
    required int month,
    String statusFilter = 'all_active',
    WalletReportFilters filters = const WalletReportFilters(),
  }) async {
    try {
      final dynamic result = await _client.rpc(
        'get_wallet_team_report',
        params: {
          'p_year': year,
          'p_month': month,
          'p_status_filter': statusFilter,
          'p_filters': filters.toJson(),
        },
      );
      if (result is Map) {
        return WalletTeamReport.fromJson(Map<String, dynamic>.from(result));
      }
      throw const AppException('تعذر تحميل التقرير المجمع.');
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<List<WalletFilterEmployee>> listEmployeesForFilter() async {
    try {
      final dynamic result =
          await _client.rpc('list_wallet_employees_for_filter');
      if (result is! List) return const [];
      return result
          .map(
            (e) => WalletFilterEmployee.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<double> updateEmployeeLeaveBalance({
    required String userId,
    double? newBalance,
    double? delta,
  }) async {
    try {
      final dynamic result = await _client.rpc(
        'update_employee_leave_balance',
        params: {
          'p_user_id': userId,
          'p_new_balance': newBalance,
          'p_delta': delta,
        },
      );
      if (result is num) return result.toDouble();
      return double.tryParse(result.toString()) ?? 0;
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> reviewWalletEntry({
    required String entryId,
    required WalletApprovalStatus status,
    String? reviewNote,
  }) async {
    try {
      await _client.rpc(
        'review_wallet_entry',
        params: {
          'p_entry_id': entryId,
          'p_status': status.dbValue,
          'p_review_note': reviewNote?.trim(),
        },
      );
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WalletReportShare> createShareLink({
    required String reportType,
    required int year,
    required int month,
    required int durationHours,
    String statusFilter = 'all_active',
    String? title,
    WalletReportFilters filters = const WalletReportFilters(),
  }) async {
    try {
      final dynamic result = await _client.rpc(
        'create_wallet_report_share',
        params: {
          'p_report_type': reportType,
          'p_year': year,
          'p_month': month,
          'p_duration_hours': durationHours,
          'p_status_filter': statusFilter,
          'p_title': title?.trim(),
          'p_filters': filters.toJson(),
        },
      );
      if (result is Map) {
        return WalletReportShare.fromJson(Map<String, dynamic>.from(result));
      }
      throw const AppException('تعذر إنشاء رابط المشاركة.');
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<List<WalletReportShare>> listShareLinks() async {
    try {
      final dynamic result = await _client.rpc('list_wallet_report_shares');
      if (result is! List) return const [];
      return result
          .map(
            (e) => WalletReportShare.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> revokeShareLink(String shareId) async {
    try {
      await _client.rpc(
        'revoke_wallet_report_share',
        params: {'p_share_id': shareId},
      );
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<SharedWalletReportResult> fetchSharedReport(String token) async {
    try {
      final dynamic result = await _client.rpc(
        'get_shared_wallet_report',
        params: {'p_token': token},
      );
      if (result is Map) {
        return SharedWalletReportResult.fromJson(
          Map<String, dynamic>.from(result),
        );
      }
      return const SharedWalletReportResult(status: 'invalid');
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }
}
