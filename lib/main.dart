import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'core/services/push_notification_service.dart';
import 'core/services/preferences_service.dart';
import 'features/auth/splash_screen.dart';
import 'core/localization/app_strings.dart';

// ── Global theme notifier ──
final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Never let a failed init leave a blank white screen — always runApp.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await PreferencesService.load();
    themeNotifier.value =
        PreferencesService.darkMode.value ? ThemeMode.dark : ThemeMode.light;
    languageNotifier.value = PreferencesService.language.value;
    await PushNotificationService.init();
  } catch (e, st) {
    debugPrint('Startup init failed: $e\n$st');
  }

  runApp(const DeliveryApp());
}

class DeliveryApp extends StatelessWidget {
  const DeliveryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) => LocaleProvider(
        child: MaterialApp(
          title: 'Delivery Partner',
          debugShowCheckedModeBanner: false,
          navigatorKey: PushNotificationService.navigatorKey,
          themeMode: mode,

          // ── Light Theme ──
          theme: ThemeData(
            colorSchemeSeed: const Color(0xFFFF6B2C),
            useMaterial3: true,
            brightness: Brightness.light,
            fontFamily: 'Roboto',
            scaffoldBackgroundColor: const Color(0xFFF8F9FA),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFFFF6B2C),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),

          // ── Dark Theme ──
          darkTheme: ThemeData(
            colorSchemeSeed: const Color(0xFFFF6B2C),
            useMaterial3: true,
            brightness: Brightness.dark,
            fontFamily: 'Roboto',
            scaffoldBackgroundColor: const Color(0xFF121212),
            cardColor: const Color(0xFF1E1E1E),
            dividerColor: Colors.white12,
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFFFF6B2C),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            bottomNavigationBarTheme: const BottomNavigationBarThemeData(
              backgroundColor: Color(0xFF1E1E1E),
              selectedItemColor: Color(0xFFFF6B2C),
              unselectedItemColor: Colors.grey,
            ),
          ),

          home: const SplashScreen(),
        ),
      ),
    );
  }
}