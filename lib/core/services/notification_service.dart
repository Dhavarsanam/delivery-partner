import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:permission_handler/permission_handler.dart';

import 'preferences_service.dart';

/// Handles local push-style alerts (notification + sound + vibration)
/// whenever a new order becomes available for delivery partners.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static final AudioPlayer _player = AudioPlayer();

  static bool _initialized = false;

  // ⬆️ Channel id is versioned: Android caches a channel's settings the
  // first time it's created and ignores later changes, so switching the
  // sound on required a new id.
  static const String channelId = 'new_order_channel_v2';

  /// Order ids we've already alerted for this session — prevents the same
  /// order re-triggering a sound/notification when Firestore replays it
  /// (reconnect, tab switch, a later unrelated field update, …).
  static final Set<String> _alertedOrderIds = <String>{};

  /// Optional callback invoked when the user taps a new-order notification,
  /// wired up by [PushNotificationService] so the app can route to the
  /// available-orders list.
  static void Function(String orderId)? onNotificationTap;

  /// Call once at app startup (main()).
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    // flutter_local_notifications / audioplayers custom-asset playback have
    // no web implementation — skip cleanly there (FCM still shows browser
    // notifications via the service worker).
    if (kIsWeb) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings =
        InitializationSettings(android: androidInit, iOS: iosInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (resp) {
        final payload = resp.payload;
        if (payload != null && payload.isNotEmpty) {
          onNotificationTap?.call(payload);
        }
      },
    );

    // Android 13+ runtime notification permission
    await Permission.notification.request();

    // High-importance channel so sound / heads-up works. The custom sound
    // lives at android/app/src/main/res/raw/new_order.wav.
    const channel = AndroidNotificationChannel(
      channelId,
      'New Orders',
      description: 'Alerts when a new order is available for pickup',
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('new_order'),
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  /// Whether an alert for [orderId] would actually be shown right now —
  /// i.e. the partner hasn't disabled notifications and we haven't already
  /// alerted for this order.
  static bool shouldAlertFor(String orderId) {
    if (!PreferencesService.notificationsEnabled.value) return false;
    return !_alertedOrderIds.contains(orderId);
  }

  /// Show alert for a newly available order. No-ops (without touching the
  /// dedupe set) when the partner has notifications turned off, and is
  /// idempotent per [orderId] for the life of the process.
  static Future<void> showNewOrderAlert({
    required String orderId,
    required double amount,
  }) async {
    if (!PreferencesService.notificationsEnabled.value) return;
    if (!_alertedOrderIds.add(orderId)) return; // already alerted
    if (kIsWeb) return;

    final androidDetails = AndroidNotificationDetails(
      channelId,
      'New Orders',
      channelDescription: 'Alerts when a new order is available for pickup',
      importance: Importance.max,
      priority: Priority.high,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 400, 200, 400]),
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('new_order'),
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'new_order.wav',
    );

    await _plugin.show(
      orderId.hashCode,
      '🛵 New Order Available!',
      'Order $orderId • ₹${amount.toStringAsFixed(0)} — tap to view',
      NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: orderId,
    );

    // Extra emphasis while the app is in the foreground. On Android the
    // channel sound already plays; audioplayers only reliably fires in the
    // foreground, so a failure here is harmless.
    _playAlertSound();
  }

  /// Lets callers pre-seed the dedupe set with the orders that already
  /// existed when the partner opened the app, so only genuinely-new orders
  /// alert. Respects nothing else — pure bookkeeping.
  static void markSeen(Iterable<String> orderIds) =>
      _alertedOrderIds.addAll(orderIds);

  static Future<void> _playAlertSound() async {
    try {
      await _player.play(AssetSource('sounds/new_order.wav'));
    } catch (e) {
      debugPrint('new_order chime skipped: $e');
    }
  }
}
