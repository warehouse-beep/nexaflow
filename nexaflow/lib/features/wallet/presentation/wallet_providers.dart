import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../data/wallet_repository.dart';
import '../domain/wallet_entry.dart';

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return WalletRepository(SupabaseConfig.client);
});

final walletSelectedMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

final walletEntriesProvider =
    FutureProvider.autoDispose<List<WalletEntry>>((ref) async {
  final month = ref.watch(walletSelectedMonthProvider);
  return ref.read(walletRepositoryProvider).fetchEntriesForMonth(month);
});
