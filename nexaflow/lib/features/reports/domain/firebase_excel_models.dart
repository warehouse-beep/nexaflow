class ExcelSheetMeta {
  const ExcelSheetMeta({
    required this.sheetKey,
    required this.sheetName,
  });

  final String sheetKey;
  final String sheetName;

  factory ExcelSheetMeta.fromJson(Map<String, dynamic> json) {
    return ExcelSheetMeta(
      sheetKey: json['sheetKey'] as String? ?? 'default',
      sheetName: json['sheetName'] as String? ??
          (json['sheetKey'] as String? ?? 'البيانات'),
    );
  }
}

class ExcelFileCatalogItem {
  const ExcelFileCatalogItem({
    required this.fileKey,
    required this.displayName,
    this.updatedAt,
    required this.sheets,
  });

  final String fileKey;
  final String displayName;
  final String? updatedAt;
  final List<ExcelSheetMeta> sheets;

  factory ExcelFileCatalogItem.fromJson(Map<String, dynamic> json) {
    final rawSheets = json['sheets'];
    final sheets = rawSheets is List
        ? rawSheets
            .whereType<Map>()
            .map(
              (s) => ExcelSheetMeta.fromJson(Map<String, dynamic>.from(s)),
            )
            .toList(growable: false)
        : const <ExcelSheetMeta>[];

    return ExcelFileCatalogItem(
      fileKey: json['fileKey'] as String? ?? '',
      displayName:
          json['displayName'] as String? ?? (json['fileKey'] as String? ?? ''),
      updatedAt: json['updatedAt']?.toString(),
      sheets: sheets,
    );
  }
}

class NumericColumnSummary {
  const NumericColumnSummary({
    required this.columnName,
    required this.total,
    required this.count,
  });

  final String columnName;
  final double total;
  final int count;
}

class ExcelSheetData {
  const ExcelSheetData({
    required this.sheetKey,
    required this.sheetName,
    required this.columns,
    required this.rows,
  });

  final String sheetKey;
  final String sheetName;
  final List<String> columns;
  final List<Map<String, dynamic>> rows;

  List<NumericColumnSummary> computeNumericSummaries() {
    if (columns.isEmpty || rows.isEmpty) return const [];

    const ignoredKeywords = [
      'كود',
      'باركود',
      'تاريخ',
      'هاتف',
      'موبايل',
      'رقم السجل',
      'مسلسل',
      'م',
      'id',
      'code',
      'sku',
      'barcode',
      'date',
      'phone',
      'serial',
    ];

    final summaries = <NumericColumnSummary>[];

    for (final col in columns) {
      final lowerCol = col.trim().toLowerCase();
      if (lowerCol.isEmpty ||
          ignoredKeywords.any((kw) => lowerCol == kw || lowerCol.contains('barcode') || lowerCol.contains('باركود') || lowerCol.contains('تاريخ') || lowerCol.contains('date'))) {
        continue;
      }

      int nonEmpty = 0;
      int numericCount = 0;
      double sum = 0;

      for (final row in rows) {
        final raw = row[col];
        if (raw == null) continue;
        final str = raw.toString().trim();
        if (str.isEmpty) continue;
        nonEmpty++;

        final parsed = _tryParseNumber(raw);
        if (parsed != null) {
          numericCount++;
          sum += parsed;
        }
      }

      if (nonEmpty > 0 &&
          numericCount == nonEmpty &&
          !(lowerCol == '#' || lowerCol == 'no' || lowerCol == 'م')) {
        summaries.add(
          NumericColumnSummary(
            columnName: col,
            total: sum,
            count: numericCount,
          ),
        );
      }
    }

    return summaries;
  }

  static double? _tryParseNumber(dynamic raw) {
    if (raw is num) return raw.toDouble();
    final cleaned = raw
        .toString()
        .trim()
        .replaceAll(',', '')
        .replaceAll('٬', '')
        .replaceAll('٫', '.');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  factory ExcelSheetData.fromJson(Map<String, dynamic> json) {
    final rawCols = json['columns'];
    final cols = rawCols is List
        ? rawCols.map((c) => c.toString()).toList(growable: false)
        : const <String>[];

    final rawRows = json['rows'];
    final rows = rawRows is List
        ? rawRows
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList(growable: false)
        : const <Map<String, dynamic>>[];

    return ExcelSheetData(
      sheetKey: json['sheetKey'] as String? ?? 'default',
      sheetName: json['sheetName'] as String? ??
          (json['sheetKey'] as String? ?? 'البيانات'),
      columns: cols,
      rows: rows,
    );
  }
}

class ExcelFileDetails {
  const ExcelFileDetails({
    required this.fileKey,
    required this.displayName,
    this.updatedAt,
    required this.sheets,
  });

  final String fileKey;
  final String displayName;
  final String? updatedAt;
  final List<ExcelSheetData> sheets;

  factory ExcelFileDetails.fromJson(Map<String, dynamic> json) {
    final rawSheets = json['sheets'];
    final sheets = rawSheets is List
        ? rawSheets
            .whereType<Map>()
            .map((s) => ExcelSheetData.fromJson(Map<String, dynamic>.from(s)))
            .toList(growable: false)
        : const <ExcelSheetData>[];

    return ExcelFileDetails(
      fileKey: json['fileKey'] as String? ?? '',
      displayName:
          json['displayName'] as String? ?? (json['fileKey'] as String? ?? ''),
      updatedAt: json['updatedAt']?.toString(),
      sheets: sheets,
    );
  }
}
