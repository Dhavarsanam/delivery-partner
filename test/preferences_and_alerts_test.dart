import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bachelor_foods_delivery/core/services/preferences_service.dart';
import 'package:bachelor_foods_delivery/core/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PreferencesService', () {
    test('defaults when nothing is stored', () async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.load();
      expect(PreferencesService.notificationsEnabled.value, true);
      expect(PreferencesService.darkMode.value, false);
      expect(PreferencesService.language.value, 'English');
    });

    test('restores stored values', () async {
      SharedPreferences.setMockInitialValues({
        'pref_notifications_enabled': false,
        'pref_dark_mode': true,
        'pref_language': 'தமிழ்',
      });
      await PreferencesService.load();
      expect(PreferencesService.notificationsEnabled.value, false);
      expect(PreferencesService.darkMode.value, true);
      expect(PreferencesService.language.value, 'தமிழ்');
    });

    test('setters persist and update the notifier', () async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.load();
      await PreferencesService.setNotificationsEnabled(false);
      expect(PreferencesService.notificationsEnabled.value, false);

      // A fresh load sees the persisted value.
      await PreferencesService.load();
      expect(PreferencesService.notificationsEnabled.value, false);
    });
  });

  group('NotificationService new-order dedupe + preference gate', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PreferencesService.notificationsEnabled.value = true;
    });

    test('a seen order never alerts again; a new one does', () {
      NotificationService.markSeen(['#100', '#101']);
      expect(NotificationService.shouldAlertFor('#100'), false);
      expect(NotificationService.shouldAlertFor('#999'), true);
    });

    test('disabling notifications suppresses all alerts', () {
      PreferencesService.notificationsEnabled.value = false;
      expect(NotificationService.shouldAlertFor('#brand-new'), false);
    });
  });
}
