import '../../../core/constants/warehouse_categories.dart';

class LogFilter {
  const LogFilter({
    this.mainCategory,
    this.subCategory,
    this.movementType,
    this.searchQuery = '',
  });

  final MainCategory? mainCategory;
  final SubCategory? subCategory;
  final MovementType? movementType;
  final String searchQuery;

  LogFilter copyWith({
    MainCategory? mainCategory,
    bool clearMainCategory = false,
    SubCategory? subCategory,
    bool clearSubCategory = false,
    MovementType? movementType,
    bool clearMovementType = false,
    String? searchQuery,
  }) {
    return LogFilter(
      mainCategory:
          clearMainCategory ? null : (mainCategory ?? this.mainCategory),
      subCategory: clearSubCategory ? null : (subCategory ?? this.subCategory),
      movementType:
          clearMovementType ? null : (movementType ?? this.movementType),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  bool get hasActiveFilters =>
      mainCategory != null ||
      subCategory != null ||
      movementType != null ||
      searchQuery.trim().isNotEmpty;
}
