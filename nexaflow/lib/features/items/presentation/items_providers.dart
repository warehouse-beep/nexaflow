import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../data/items_repository.dart';
import '../domain/warehouse_item.dart';

final itemsRepositoryProvider = Provider<ItemsRepository>((ref) {
  return ItemsRepository(SupabaseConfig.client);
});

final itemsSearchQueryProvider = StateProvider<String>((ref) => '');

final itemsListProvider = FutureProvider<List<WarehouseItem>>((ref) async {
  final repo = ref.watch(itemsRepositoryProvider);
  final query = ref.watch(itemsSearchQueryProvider);
  return repo.fetchItems(searchQuery: query);
});

final allItemsProvider = FutureProvider<List<WarehouseItem>>((ref) async {
  final repo = ref.watch(itemsRepositoryProvider);
  return repo.fetchItems();
});
