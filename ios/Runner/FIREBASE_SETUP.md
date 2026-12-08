# iOS Firebase setup — MANUAL ACTION REQUIRED

The `bachelor-foods` Firebase project currently has **no iOS app** registered,
and this repo has **no `GoogleService-Info.plist`**. iOS builds therefore
cannot talk to Firebase, and `DefaultFirebaseOptions.currentPlatform` throws
an `UnsupportedError` on iOS on purpose (so it never silently uses the *web*
credentials).

## Steps

1. **Pick the iOS bundle id.** Recommended: `com.bachelorfoodsfixed.delivery`
   (matches Android). Set it in Xcode → Runner target → *Signing &
   Capabilities* → Bundle Identifier (currently the default
   `com.example.bachelorFoodsDelivery`).

2. **Register the iOS app** in the [Firebase console](https://console.firebase.google.com/project/bachelor-foods/settings/general)
   → *Add app* → iOS, using that bundle id.

3. **Download `GoogleService-Info.plist`** and add it to `ios/Runner/` **via
   Xcode** (so it's added to the Runner target's *Copy Bundle Resources*).

4. **Regenerate `lib/firebase_options.dart`**:

   ```
   dart pub global activate flutterfire_cli
   flutterfire configure --project=bachelor-foods --platforms=android,ios,web
   ```

   or fill `DefaultFirebaseOptions.ios` by hand from the plist and change the
   `TargetPlatform.iOS` branch in `currentPlatform` from `throw …` to
   `return ios;`.

5. **Push notifications (APNs):** upload an APNs auth key (`.p8`) in
   *Project settings → Cloud Messaging → Apple app configuration*, and add the
   **Push Notifications** capability + **Background Modes → Remote
   notifications** in Xcode. `Info.plist` already declares
   `UIBackgroundModes` = `fetch`, `remote-notification`.

6. **CocoaPods:** run `flutter build ios` (or `cd ios && pod install`) on a Mac
   to generate the `Podfile` / `Podfile.lock` and pull the Firebase pods.

Nothing above can be done from this Windows/CI checkout — it needs the
Firebase console, an Apple developer account, and a Mac with Xcode.
