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
}
