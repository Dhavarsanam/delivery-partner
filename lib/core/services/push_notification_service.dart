import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../firebase_options.dart';
import 'notification_service.dart';
import 'preferences_service.dart';
import '../../features/orders/order_detail_screen.dart';
import '../../core/models/delivery_order_model.dart';

// ─────────────────────────────────────────────
//  Background isolate handler — MUST be a top-level function and is
//  invoked in a separate isolate when an FCM message arrives while the
//  app is backgrounded or terminated. Keep it lightweight.
// ─────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    // If the payload carries an FCM `notification` block the OS already shows
    // it. For data-only messages we surface our own local notification.
    if (message.notification == null) {
      final data = message.data;
      if ((data['type'] ?? '') == 'new_order') {
        // Honour the "notifications off" preference even in this isolate,
        // where PreferencesService's in-memory notifier hasn't been loaded.
        await PreferencesService.load();
        if (!PreferencesService.notificationsEnabled.value) return;
        await NotificationService.init();
        await NotificationService.showNewOrderAlert(
          orderId: (data['orderId'] ?? data['id'] ?? '').toString(),
          amount: double.tryParse((data['totalAmount'] ?? '0').toString()) ?? 0,
        );
      }
    }
  } catch (e) {
    debugPrint('background FCM handler failed: $e');
  }
}

// ─────────────────────────────────────────────
//  PushNotificationService — delivery app
//
//  Registers/refreshes this device's FCM token on delivery_users/{uid}
//  and routes the four message states (foreground, background-tap,
//  terminated-tap, background-data) into the app.
// ─────────────────────────────────────────────
class PushNotificationService {
  static final _messaging = FirebaseMessaging.instance;
  static final _navigatorKey = GlobalKey<NavigatorState>();
  static GlobalKey<NavigatorState> get navigatorKey => _navigatorKey;

  static Future<void> init() async {
    // 1. Background / terminated isolate handler (mobile only — web uses a
    //    service worker registered separately).
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    }

    // 2. Permission (Android 13+, iOS).
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    // 3. iOS: also show alerts while the app is in the foreground.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true, badge: true, sound: true);

    // 4. Local-notifications plugin (channel + tap routing).
    NotificationService.onNotificationTap = _openOrder;
    await NotificationService.init();

    // 5. Token now + on refresh.
    await saveToken();
    _messaging.onTokenRefresh.listen(_writeToken);

    // 6. Foreground messages → local notification (respecting the user's
    //    notification preference), instead of a bare SnackBar.
    FirebaseMessaging.onMessage.listen((message) {
      final data = message.data;
      final isNewOrder = (data['type'] ?? '') == 'new_order';
      final orderId = (data['orderId'] ?? data['id'] ?? '').toString();

      if (isNewOrder && orderId.isNotEmpty) {
        NotificationService.showNewOrderAlert(
          orderId: orderId,
          amount: double.tryParse((data['totalAmount'] ??
                  message.notification?.body ?? '0')
              .toString()) ??
              0,
        );
        return;
      }

      // Any other push: a lightweight in-app banner if we have a context
      // and the partner hasn't muted notifications.
      if (!PreferencesService.notificationsEnabled.value) return;
      final ctx = _navigatorKey.currentContext;
      final notif = message.notification;
      if (ctx == null || notif == null) return;
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
        content: Text('${notif.title ?? ''}\n${notif.body ?? ''}'.trim()),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ));
    });

    // 7. User tapped a notification that opened / resumed the app.
    FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);
    final initial = await _messaging.getInitialMessage();
    if (initial != null) {
      // Defer until the first frame so a Navigator exists.
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _handleOpenedMessage(initial));
    }
  }

  static void _handleOpenedMessage(RemoteMessage message) {
    final data = message.data;
    final orderId = (data['orderId'] ?? data['id'] ?? '').toString();
    if (orderId.isNotEmpty) _openOrder(orderId);
  }

  /// Fetch the order and push its detail screen.
  static Future<void> _openOrder(String orderId) async {
    final nav = _navigatorKey.currentState;
    if (nav == null || orderId.isEmpty) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('orders')
          .doc(orderId.replaceAll('#', ''))
          .get();
      if (!doc.exists || doc.data() == null) return;
      final order = DeliveryOrder.fromFirestore(doc.data()!, doc.id);
      nav.push(MaterialPageRoute(
          builder: (_) => OrderDetailScreen(order: order)));
    } catch (_) {
      // Non-fatal — the partner can still open the order from the list.
    }
  }

  /// Public entry point used by the auth screens after sign-in.
  static Future<void> saveToken() => _writeToken(null);

  static Future<void> _writeToken(String? refreshed) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final token = refreshed ?? await _messaging.getToken();
      if (token == null || token.isEmpty) return;
      await FirebaseFirestore.instance
          .collection('delivery_users')
          .doc(uid)
          .set({
        'fcmToken': token,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
        'platform': defaultTargetPlatform.name,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('⚠️ Could not save FCM token: $e');
    }
  }

  /// Clear this device's token from the current user's doc (call on logout
  /// so a signed-out phone stops receiving that partner's order pushes).
  static Future<void> clearToken() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('delivery_users')
          .doc(uid)
          .set({'fcmToken': FieldValue.delete()}, SetOptions(merge: true));
    } catch (_) {/* non-fatal */}
  }
}
