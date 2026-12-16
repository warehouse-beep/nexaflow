import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/warehouse_item.dart';

class ItemsRepository {
  ItemsRepository(this._client);

  final SupabaseClient _client;

  Future<List<WarehouseItem>> fetchItems({String? searchQuery}) async {
    try {
      var query = _client.from('items').select();

      final trimmed = searchQuery?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        query = query.or('name.ilike.%$trimmed%,sku_barcode.ilike.%$trimmed%');
      }

      final rows = await query.order('name', ascending: true);
      return rows
          .map<WarehouseItem>((row) => WarehouseItem.fromJson(row))
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WarehouseItem?> findByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    try {
      final row = await _client
          .from('items')
          .select()
          .eq('sku_barcode', trimmed)
          .maybeSingle();

      if (row == null) {
        return null;
      }
      return WarehouseItem.fromJson(row);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WarehouseItem> createItem({
    required String skuBarcode,
    required String name,
    required String defaultUnit,
    Map<String, dynamic> customData = const {},
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('يجب تسجيل الدخول أولاً.');
    }

    try {
      final inserted = await _client
          .from('items')
          .insert({
            'sku_barcode': skuBarcode.trim(),
            'name': name.trim(),
            'default_unit': defaultUnit.trim(),
            'custom_data': customData,
            'created_by': user.id,
          })
          .select()
          .single();

      return WarehouseItem.fromJson(inserted);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<WarehouseItem> updateItem({
    required String id,
    required String skuBarcode,
    required String name,
    required String defaultUnit,
  }) async {
    try {
      final updated = await _client
          .from('items')
          .update({
            'sku_barcode': skuBarcode.trim(),
            'name': name.trim(),
            'default_unit': defaultUnit.trim(),
          })
          .eq('id', id)
          .select()
          .single();

      return WarehouseItem.fromJson(updated);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }
}
