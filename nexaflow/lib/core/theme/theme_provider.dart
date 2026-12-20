import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kDarkModePrefKey = 'bostana_dark_mode_enabled';

final themeModeProvider =
    StateNotifierProvider<ThemeModeController, ThemeMode>((ref) {
  return ThemeModeController();
});

class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController() : super(ThemeMode.light) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isDark = prefs.getBool(_kDarkModePrefKey) ?? false;
      state = isDark ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {
      // ignore preference errors
    }
  }

  Future<void> setDarkMode(bool enabled) async {
    state = enabled ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDarkModePrefKey, enabled);
    } catch (_) {
      // ignore preference errors
    }
  }

  Future<void> toggle() async {
    await setDarkMode(state != ThemeMode.dark);
  }
}
