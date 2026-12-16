import 'package:intl/intl.dart';

abstract final class AppDateFormatter {
  static final DateFormat _fullDateTimeFormat =
      DateFormat('yyyy/MM/dd - hh:mm a', 'ar');
  static final DateFormat _shortDateFormat = DateFormat('yyyy/MM/dd', 'ar');
  static final DateFormat _timeOnlyFormat = DateFormat('hh:mm a', 'ar');

  static String formatFull(DateTime dateTime) {
    return _fullDateTimeFormat.format(dateTime.toLocal());
  }

  static String formatShortDate(DateTime dateTime) {
    return _shortDateFormat.format(dateTime.toLocal());
  }

  static String formatTimeOnly(DateTime dateTime) {
    return _timeOnlyFormat.format(dateTime.toLocal());
  }

  static String formatRelative(DateTime dateTime) {
    final local = dateTime.toLocal();
    final diff = DateTime.now().difference(local);

    if (diff.isNegative || diff.inSeconds < 60) {
      return 'الآن';
    }
    if (diff.inMinutes == 1) {
      return 'منذ دقيقة';
    }
    if (diff.inMinutes == 2) {
      return 'منذ دقيقتين';
    }
    if (diff.inMinutes <= 10) {
      return 'منذ ${diff.inMinutes} دقائق';
    }
    if (diff.inMinutes < 60) {
      return 'منذ ${diff.inMinutes} دقيقة';
    }
    if (diff.inHours == 1) {
      return 'منذ ساعة';
    }
    if (diff.inHours == 2) {
      return 'منذ ساعتين';
    }
    if (diff.inHours <= 10) {
      return 'منذ ${diff.inHours} ساعات';
    }
    if (diff.inHours < 24) {
      return 'منذ ${diff.inHours} ساعة';
    }
    if (diff.inDays == 1) {
      return 'أمس';
    }
    if (diff.inDays == 2) {
      return 'منذ يومين';
    }
    if (diff.inDays <= 10) {
      return 'منذ ${diff.inDays} أيام';
    }
    return formatShortDate(local);
  }
}
