import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';

abstract final class WhatsAppShareHelper {
  static Future<void> sharePdfBytes(
    BuildContext context, {
    required Uint8List bytes,
    required String filename,
  }) async {
    try {
      final ok = await Printing.sharePdf(
        bytes: bytes,
        filename: filename,
      );
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح نافذة مشاركة ملف PDF على هذا الجهاز.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء مشاركة ملف التقرير PDF.'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  static Future<void> previewAndSavePdf(
    BuildContext context, {
    required Future<Uint8List> Function() buildPdf,
    required String filename,
  }) async {
    try {
      await Printing.layoutPdf(
        name: filename,
        onLayout: (_) => buildPdf(),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر معاينة أو حفظ ملف PDF حالياً.'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  static Future<void> shareText(BuildContext context, String text) async {
    final encoded = Uri.encodeComponent(text);
    final waWebUri = Uri.parse('https://wa.me/?text=$encoded');

    try {
      final launched = await launchUrl(
        waWebUri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    } catch (_) {
      // Fallback below
    }

    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم نسخ التقرير إلى الحافظة (يمكنك لصقه مباشرة في جروب الواتساب)',
        ),
        backgroundColor: AppTheme.successColor,
      ),
    );
  }

  static String _truncateCell(String value, int maxLen) {
    final clean = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= maxLen) return clean;
    return '${clean.substring(0, (maxLen - 1).clamp(1, maxLen))}…';
  }

  static String formatMonospaceTable(
    List<String> headers,
    List<List<String>> rows, {
    int maxColWidth = 16,
  }) {
    final widths = List<int>.generate(headers.length, (idx) {
      var w = _truncateCell(headers[idx], maxColWidth).length;
      for (final row in rows) {
        final cell = idx < row.length ? row[idx] : '';
        final len = _truncateCell(cell, maxColWidth).length;
        if (len > w) w = len;
      }
      return w;
    });

    String padRow(List<String> cols) {
      return List<String>.generate(headers.length, (idx) {
        final raw = idx < cols.length ? cols[idx] : '';
        return _truncateCell(raw, maxColWidth).padRight(widths[idx]);
      }).join(' | ');
    }

    final buf = StringBuffer();
    buf.writeln('```');
    buf.writeln(padRow(headers));
    buf.writeln(widths.map((w) => '-' * w).join('-+-'));
    for (final r in rows) {
      buf.writeln(padRow(r));
    }
    buf.write('```');
    return buf.toString();
  }
}
