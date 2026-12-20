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

final myLeaveBalanceProvider =
    FutureProvider.autoDispose<LeaveBalanceSummary>((ref) async {
  final month = ref.watch(walletSelectedMonthProvider);
  return ref.read(walletRepositoryProvider).fetchMyLeaveBalance(month.year);
});

final walletReportMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

final walletReportStatusFilterProvider = StateProvider<String>((ref) {
  return 'all_active';
});

final walletReportFiltersProvider = StateProvider<WalletReportFilters>((ref) {
  return const WalletReportFilters();
});

final walletReportAllEmployeesProvider =
    FutureProvider.autoDispose<List<WalletFilterEmployee>>((ref) async {
  return ref.read(walletRepositoryProvider).listEmployeesForFilter();
});

final walletTeamReportProvider =
    FutureProvider.autoDispose<WalletTeamReport>((ref) async {
  final month = ref.watch(walletReportMonthProvider);
  final statusFilter = ref.watch(walletReportStatusFilterProvider);
  final filters = ref.watch(walletReportFiltersProvider);
  return ref.read(walletRepositoryProvider).fetchTeamReport(
        year: month.year,
        month: month.month,
        statusFilter: statusFilter,
        filters: filters,
      );
});

final walletReportSharesProvider =
    FutureProvider.autoDispose<List<WalletReportShare>>((ref) async {
  return ref.read(walletRepositoryProvider).listShareLinks();
});

final sharedWalletReportProvider = FutureProvider.autoDispose
    .family<SharedWalletReportResult, String>((ref, token) async {
  return ref.read(walletRepositoryProvider).fetchSharedReport(token);
});
