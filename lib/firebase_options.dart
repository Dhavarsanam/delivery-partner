import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Per-platform Firebase configuration for the `bachelor-foods` project.
///
/// Web + Android are wired from real console values. iOS / macOS are NOT
/// configured yet (no iOS app registered in the project, no
/// GoogleService-Info.plist) — rather than fall back to the *web*
/// credentials (which silently break FCM and API-key restrictions), those
/// platforms throw a descriptive error. See `ios/Runner/FIREBASE_SETUP.md`.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'Firebase is not configured for iOS yet. Register an iOS app for '
          'bundle id "com.bachelorfoodsfixed.delivery" in the Firebase '
          'console (project bachelor-foods), add GoogleService-Info.plist to '
          'ios/Runner via Xcode, then run `flutterfire configure` (or fill '
          'DefaultFirebaseOptions.ios below). See ios/Runner/FIREBASE_SETUP.md.',
        );
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'Firebase is not configured for macOS. This app targets Android '
          '(and web); configure macOS only if you add it as a real target.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for '
          '$defaultTargetPlatform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBuW_waWGKb-5wC17NB2cRmw_cuYkH_k8Y',
    authDomain: 'bachelor-foods.firebaseapp.com',
    projectId: 'bachelor-foods',
    storageBucket: 'bachelor-foods.firebasestorage.app',
    messagingSenderId: '685477622876',
    appId: '1:685477622876:web:f9f133ad17920b24a9a299',
    measurementId: 'G-RN4MPEYC73',
  );

  // Values must match android/app/google-services.json for the
  // com.bachelorfoodsfixed.delivery client — using the web appId/apiKey
  // here breaks FCM token registration (and risks API-key referrer
  // restrictions) on real Android devices.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCtpKq8hObEfG_YVxYHpxsJ8vmIswmvKf4',
    projectId: 'bachelor-foods',
    storageBucket: 'bachelor-foods.firebasestorage.app',
    messagingSenderId: '685477622876',
    appId: '1:685477622876:android:808ce10bd18931f6a9a299',
  );

  // ⚠️ NOT CONFIGURED. Fill from GoogleService-Info.plist once an iOS app is
  // registered in the Firebase console, then wire it into `currentPlatform`
  // above (replace the `throw` for TargetPlatform.iOS with `return ios;`).
  //
  // static const FirebaseOptions ios = FirebaseOptions(
  //   apiKey: '<IOS_API_KEY>',
  //   appId: '1:685477622876:ios:<...>',
  //   messagingSenderId: '685477622876',
  //   projectId: 'bachelor-foods',
  //   storageBucket: 'bachelor-foods.firebasestorage.app',
  //   iosBundleId: 'com.bachelorfoodsfixed.delivery',
  // );
}
