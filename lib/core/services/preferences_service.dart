import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local user preferences, persisted with [SharedPreferences].
///
/// Exposes each preference as a [ValueNotifier] so widgets can rebuild
/// immediately, while [load] restores the saved values on cold start and
/// every setter writes straight back to disk.
class PreferencesService {
  PreferencesService._();

  static const _kNotifications = 'pref_notifications_enabled';
  static const _kDarkMode = 'pref_dark_mode';
  static const _kLanguage = 'pref_language';

  /// Whether new-order alerts (local notification + chime) should fire.
  static final ValueNotifier<bool> notificationsEnabled = ValueNotifier(true);

  /// Whether the app is in dark mode. `null` was never set.
  static final ValueNotifier<bool> darkMode = ValueNotifier(false);

  /// Selected UI language (matches `AppStrings.supportedLanguages`).
  static final ValueNotifier<String> language = ValueNotifier('English');

  static SharedPreferences? _prefs;

  /// Call once during app start-up, before `runApp`.
  static Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      notificationsEnabled.value = _prefs!.getBool(_kNotifications) ?? true;
      darkMode.value = _prefs!.getBool(_kDarkMode) ?? false;
      language.value = _prefs!.getString(_kLanguage) ?? 'English';
    } catch (_) {
      // First run / platform without a backing store — keep defaults.
    }
  }

  static Future<void> setNotificationsEnabled(bool value) async {
    notificationsEnabled.value = value;
    await _prefs?.setBool(_kNotifications, value);
  }

  static Future<void> setDarkMode(bool value) async {
    darkMode.value = value;
    await _prefs?.setBool(_kDarkMode, value);
  }

  static Future<void> setLanguage(String value) async {
    language.value = value;
    await _prefs?.setString(_kLanguage, value);
  }
}
