import 'package:flutter/services.dart';

abstract final class FeedbackService {
  static Future<void> onBarcodeScanned() async {
    try {
      await HapticFeedback.mediumImpact();
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {
      // غير مدعوم على بعض المنصات
    }
  }

  static Future<void> onSuccess() async {
    try {
      await HapticFeedback.lightImpact();
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {
      // غير مدعوم على بعض المنصات
    }
  }

  static Future<void> onCelebration() async {
    try {
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      await HapticFeedback.mediumImpact();
    } catch (_) {
      // غير مدعوم على بعض المنصات
    }
  }

  static String greetingForHour(int hour) {
    if (hour >= 5 && hour < 12) return 'صباح الفل يا';
    if (hour >= 12 && hour < 17) return 'يومك سعيد يا';
    if (hour >= 17 && hour < 21) return 'مساء النور يا';
    return 'يعطيك العافية يا';
  }

  static String greetingEmojiForHour(int hour) {
    if (hour >= 5 && hour < 12) return '☀️';
    if (hour >= 12 && hour < 17) return '💪';
    if (hour >= 17 && hour < 21) return '🌆';
    return '🌙';
  }

  static String firstNameOf(String fullName) {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return 'بطل';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  static String motivationalMessage({
    required String firstName,
    required int todayLogs,
  }) {
    if (todayLogs == 0) {
      return 'جاهزين لبداية يوم قوي يا $firstName! 🚀';
    }
    if (todayLogs == 1) {
      return 'أحلى بداية يا $firstName! أول حركة النهاردة ✨';
    }
    if (todayLogs < 5) {
      return 'شغل ممتاز يا $firstName! كمل بنفس الحماس 🔥';
    }
    if (todayLogs < 10) {
      return 'عاش يا بطل! قربت تكمل هدف اليوم (${10 - todayLogs} متبقية) ⚡';
    }
    return 'إنت نجم اليوم يا $firstName! عدّيت الهدف بـ $todayLogs حركة 🏆';
  }
}
