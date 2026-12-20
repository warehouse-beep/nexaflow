import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loading_view.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../domain/firebase_excel_models.dart';
import 'reports_providers.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String? _selectedFileKey;
  String? _selectedSheetKey;
  String _searchQuery = '';
  bool? _tableMode;
  final TextEditingController _searchController = TextEditingController();
  final NumberFormat _numFormat = NumberFormat('#,##0.##', 'en');

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(reportsCatalogProvider);
    if (_selectedFileKey != null) {
      ref.invalidate(reportFileDetailsProvider(_selectedFileKey!));
    }
  }

  Future<void> _copyCsv(
    ExcelSheetData sheet,
    List<Map<String, dynamic>> rows,
  ) async {
    if (sheet.columns.isEmpty || rows.isEmpty) return;

    String escapeCell(dynamic v) {
      final s = (v ?? '').toString().replaceAll('"', '""');
      return '"$s"';
    }

    final buffer = StringBuffer();
    buffer.writeln(sheet.columns.map(escapeCell).join(','));
    for (final row in rows) {
      buffer.writeln(
        sheet.columns.map((c) => escapeCell(row[c])).join(','),
      );
    }

    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم نسخ ${rows.length} صف بصيغة CSV للحافظة'),
        backgroundColor: AppTheme.successColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(reportsCatalogProvider);
    final isTableMode = _tableMode ?? (MediaQuery.sizeOf(context).width >= 600);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الأرصدة والتقارير'),
        actions: [
          IconButton(
            tooltip: isTableMode ? 'عرض كبطاقات' : 'عرض كجدول',
            onPressed: () => setState(() => _tableMode = !isTableMode),
            icon: Icon(
              isTableMode
                  ? Icons.view_agenda_outlined
                  : Icons.table_chart_outlined,
            ),
          ),
          IconButton(
            tooltip: 'تحديث من Firebase',
            onPressed: _refreshAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: catalogAsync.when(
        loading: () => const AppLoadingView(
          message: 'جاري جلب ملفات الأرصدة والتقارير...',
        ),
        error: (err, _) => AppErrorView(
          error: err,
          onRetry: _refreshAll,
        ),
        data: (files) {
          if (files.isEmpty) {
            return const EmptyStateView(
              icon: Icons.folder_off_outlined,
              title: 'لا توجد ملفات أو شيتات متاحة لك حالياً',
              subtitle:
                  'تواصل مع مدير النظام لتحديد الشيتات المسموح لك بمشاهدتها من الاستديو، أو تأكد من وجود ملفات داخل excel_data.',
            );
          }

          final activeFile = files.firstWhere(
            (f) => f.fileKey == _selectedFileKey,
            orElse: () => files.first,
          );

          final detailsAsync =
              ref.watch(reportFileDetailsProvider(activeFile.fileKey));

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // شريط اختيار ملف الإكسيل
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.description_outlined,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'ملفات الأرصدة (${files.length}):',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: files.map((file) {
                          final selected = file.fileKey == activeFile.fileKey;
                          return Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: ChoiceChip(
                              label: Text(file.displayName),
                              selected: selected,
                              onSelected: (_) {
                                setState(() {
                                  _selectedFileKey = file.fileKey;
                                  _selectedSheetKey = null;
                                  _searchQuery = '';
                                  _searchController.clear();
                                });
                              },
                            ),
                          );
                        }).toList(growable: false),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: detailsAsync.when(
                  loading: () => AppLoadingView(
                    message: 'جاري تحميل شيتات "${activeFile.displayName}"...',
                  ),
                  error: (err, _) => AppErrorView(
                    error: err,
                    onRetry: () => ref.invalidate(
                      reportFileDetailsProvider(activeFile.fileKey),
                    ),
                  ),
                  data: (details) {
                    if (details.sheets.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.table_rows_outlined,
                        title: 'لا توجد شيتات مصرح بها داخل هذا الملف',
                      );
                    }

                    final activeSheet = details.sheets.firstWhere(
                      (s) => s.sheetKey == _selectedSheetKey,
                      orElse: () => details.sheets.first,
                    );

                    final query = _searchQuery.trim().toLowerCase();
                    final filteredRows = activeSheet.rows.where((row) {
                      if (query.isEmpty) return true;
                      return activeSheet.columns.any((col) {
                        final val = row[col];
                        return val != null &&
                            val.toString().toLowerCase().contains(query);
                      });
                    }).toList(growable: false);

                    final filteredSheet = ExcelSheetData(
                      sheetKey: activeSheet.sheetKey,
                      sheetName: activeSheet.sheetName,
                      columns: activeSheet.columns,
                      rows: filteredRows,
                    );
                    final summaries = filteredSheet.computeNumericSummaries();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // شريط اختيار الشيتات داخل الملف + البحث
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (details.sheets.length > 1) ...[
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: details.sheets.map((sheet) {
                                      final isSel =
                                          sheet.sheetKey == activeSheet.sheetKey;
                                      return Padding(
                                        padding: const EdgeInsets.only(left: 8),
                                        child: FilterChip(
                                          label: Text(
                                            '${sheet.sheetName} (${sheet.rows.length})',
                                          ),
                                          selected: isSel,
                                          onSelected: (_) {
                                            setState(() {
                                              _selectedSheetKey = sheet.sheetKey;
                                            });
                                          },
                                        ),
                                      );
                                    }).toList(growable: false),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _searchController,
                                      onChanged: (v) =>
                                          setState(() => _searchQuery = v),
                                      decoration: InputDecoration(
                                        hintText:
                                            'ابحث داخل "${activeSheet.sheetName}"...',
                                        prefixIcon:
                                            const Icon(Icons.search_rounded),
                                        suffixIcon: _searchQuery.isNotEmpty
                                            ? IconButton(
                                                onPressed: () {
                                                  _searchController.clear();
                                                  setState(
                                                    () => _searchQuery = '',
                                                  );
                                                },
                                                icon: const Icon(
                                                  Icons.clear_rounded,
                                                ),
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 50,
                                    child: OutlinedButton.icon(
                                      onPressed: filteredRows.isEmpty
                                          ? null
                                          : () => _copyCsv(
                                                activeSheet,
                                                filteredRows,
                                              ),
                                      icon: const Icon(Icons.copy_all_rounded),
                                      label: const Text('نسخ CSV'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _SummaryBadge(
                                      label: 'عدد السجلات',
                                      value: _numFormat.format(
                                        filteredRows.length,
                                      ),
                                      color: AppTheme.primaryColor,
                                    ),
                                    ...summaries.take(5).map(
                                          (s) => Padding(
                                            padding: const EdgeInsets.only(
                                              right: 8,
                                            ),
                                            child: _SummaryBadge(
                                              label: 'إجمالي ${s.columnName}',
                                              value: _numFormat.format(s.total),
                                              color: const Color(0xFF15803D),
                                            ),
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: filteredRows.isEmpty
                              ? const EmptyStateView(
                                  icon: Icons.search_off_rounded,
                                  title: 'لا توجد صفوف مطابقة لبحثك',
                                )
                              : RefreshIndicator(
                                  onRefresh: () async {
                                    ref.invalidate(
                                      reportFileDetailsProvider(
                                        activeFile.fileKey,
                                      ),
                                    );
                                  },
                                  child: isTableMode
                                      ? _SheetTableView(
                                          columns: activeSheet.columns,
                                          rows: filteredRows,
                                        )
                                      : _SheetCardsView(
                                          columns: activeSheet.columns,
                                          rows: filteredRows,
                                        ),
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryBadge extends StatelessWidget {
  const _SummaryBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetTableView extends StatelessWidget {
  const _SheetTableView({
    required this.columns,
    required this.rows,
  });

  final List<String> columns;
  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    if (columns.isEmpty) {
      return const EmptyStateView(
        icon: Icons.table_chart_outlined,
        title: 'الشيت فارغ لا يحتوي على أعمدة',
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final evenBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final oddBg = isDark ? const Color(0xFF162033) : const Color(0xFFF8FAFC);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 800;
        final minTableWidth = math.max(0.0, constraints.maxWidth - 24);
        return Scrollbar(
          thumbVisibility: true,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: minTableWidth),
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(
                      AppTheme.primaryColor.withValues(alpha: isDark ? 0.24 : 0.08),
                    ),
                    headingRowHeight: isDesktop ? 50 : 44,
                    dataRowMinHeight: isDesktop ? 48 : 42,
                    dataRowMaxHeight: isDesktop ? 68 : 56,
                    columnSpacing: isDesktop ? 34 : 22,
                    horizontalMargin: isDesktop ? 22 : 16,
                    columns: columns
                        .map(
                          (col) => DataColumn(
                            label: Text(
                              col,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: isDesktop ? 14 : 13,
                                color: isDark
                                    ? const Color(0xFF93C5FD)
                                    : AppTheme.primaryColor,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                    rows: rows.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final row = entry.value;
                      return DataRow(
                        color: WidgetStateProperty.all(
                          idx.isEven ? evenBg : oddBg,
                        ),
                        cells: columns
                            .map(
                              (col) => DataCell(
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: isDesktop ? 380 : 260,
                                  ),
                                  child: Text(
                                    (row[col] ?? '').toString(),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2,
                                    style: TextStyle(
                                      fontSize: isDesktop ? 13.5 : 13,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(growable: false),
                      );
                    }).toList(growable: false),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SheetCardsView extends StatelessWidget {
  const _SheetCardsView({
    required this.columns,
    required this.rows,
  });

  final List<String> columns;
  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final row = rows[index];
        final titleCol = columns.isNotEmpty ? columns.first : null;
        final otherCols =
            columns.length > 1 ? columns.sublist(1) : const <String>[];

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (titleCol != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${titleCol}: ${row[titleCol] ?? '-'}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppTheme.primaryColor,
                          ),
                    ),
                  ),
                ...otherCols.map((col) {
                  final val = (row[col] ?? '').toString().trim();
                  if (val.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$col: ',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                            fontSize: 13,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            val,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}
