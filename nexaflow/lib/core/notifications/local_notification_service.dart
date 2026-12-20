import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../utils/feedback_service.dart';

const String _kCheckInEnabledPrefKey = 'bostana_checkin_reminder_enabled';
const int _kCheckInNotificationId = 1001;
const int _kBirthdayNotificationId = 1002;

final checkInReminderEnabledProvider =
    StateNotifierProvider<CheckInReminderNotifier, bool>((ref) {
  return CheckInReminderNotifier();
});

class CheckInReminderNotifier extends StateNotifier<bool> {
  CheckInReminderNotifier() : super(true) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_kCheckInEnabledPrefKey) ?? true;
    } catch (_) {
      // ignore
    }
  }

  Future<void> setEnabled(
    bool enabled, {
    required String fullName,
  }) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kCheckInEnabledPrefKey, enabled);
    } catch (_) {
      // ignore
    }
    if (enabled) {
      await LocalNotificationService.rescheduleCheckInReminder(fullName);
    } else {
      await LocalNotificationService.cancelCheckInReminder();
    }
  }
}

abstract final class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    if (!isSupported || _initialized) return;
    try {
      tz_data.initializeTimeZones();
      try {
        tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
      } catch (_) {
        // fallback to UTC if timezone not found
      }

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(initSettings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();

      _initialized = true;
    } catch (_) {
      // لا نعطل التطبيق إذا تعذر تهيئة الإشعارات
    }
  }

  static Future<void> rescheduleCheckInReminder(String fullName) async {
    if (!isSupported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(_kCheckInEnabledPrefKey) ?? true;
      if (!enabled) {
        await cancelCheckInReminder();
        return;
      }

      await initialize();
      if (!_initialized) return;

      await _plugin.cancel(_kCheckInNotificationId);

      final firstName = FeedbackService.firstNameOf(fullName);
      final scheduledTime =
          tz.TZDateTime.now(tz.local).add(const Duration(hours: 24));

      const androidDetails = AndroidNotificationDetails(
        'bostana_checkin_channel',
        'اطمئنان وتذكير بستانا',
        channelDescription:
            'إشعار لطيف للاطمئنان على الموظف بعد 24 ساعة بدون نشاط',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

      await _plugin.zonedSchedule(
        _kCheckInNotificationId,
        'وحشتنا يا $firstName 👋',
        'مرّت 24 ساعة ومفيش حركات جديدة.. كله تمام؟ يلا نطمن عليك ونبدأ يوم جديد!',
        scheduledTime,
        const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      // تجاهل الأخطاء الصامتة في الخلفية
    }
  }

  static Future<void> cancelCheckInReminder() async {
    if (!isSupported) return;
    try {
      await _plugin.cancel(_kCheckInNotificationId);
    } catch (_) {
      // ignore
    }
  }

  static Future<void> scheduleBirthdayNotification({
    required String fullName,
    required DateTime? birthDate,
  }) async {
    if (!isSupported) return;
    try {
      await initialize();
      if (!_initialized) return;

      await _plugin.cancel(_kBirthdayNotificationId);
      if (birthDate == null) return;

      final firstName = FeedbackService.firstNameOf(fullName);
      final now = tz.TZDateTime.now(tz.local);
      var target = tz.TZDateTime(
        tz.local,
        now.year,
        birthDate.month,
        birthDate.month == 2 && birthDate.day == 29 && !_isLeapYear(now.year)
            ? 28
            : birthDate.day,
        9,
        0,
      );
      if (!target.isAfter(now)) {
        final nextYear = now.year + 1;
        target = tz.TZDateTime(
          tz.local,
          nextYear,
          birthDate.month,
          birthDate.month == 2 && birthDate.day == 29 && !_isLeapYear(nextYear)
              ? 28
              : birthDate.day,
          9,
          0,
        );
      }

      const androidDetails = AndroidNotificationDetails(
        'bostana_birthday_channel',
        'أعياد ميلاد فريق بستانا',
        channelDescription: 'تهنئة بعيد ميلاد الموظف تلقائياً',
        importance: Importance.high,
        priority: Priority.high,
      );

      await _plugin.zonedSchedule(
        _kBirthdayNotificationId,
        'كل سنة وانت طيب يا $firstName 🎂🎉',
        'عيلة بستانا بتتمنالك سنة جديدة كلها صحة ونجاح وخير!',
        target,
        const NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      // ignore
    }
  }

  static bool _isLeapYear(int year) {
    return (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
  }
}
