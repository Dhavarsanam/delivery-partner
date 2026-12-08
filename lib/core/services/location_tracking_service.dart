import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

// ─────────────────────────────────────────────
//  LocationTrackingService
//
//  While a delivery partner has an order in "Out for Delivery" (status 3),
//  this pushes their live GPS position onto that order's own doc every
//  ~12 seconds — partnerLat / partnerLng — which the customer app's
//  order tracking screen listens to for the moving map marker.
//
//  Deliberately simple (foreground-only, periodic polling rather than a
//  true background service) — matches this app's scale; a full
//  background-location foreground-service setup is a much bigger,
//  platform-specific undertaking and isn't needed unless delivery
//  partners routinely background the app mid-delivery.
// ─────────────────────────────────────────────
class LocationTrackingService {
  static Timer? _timer;
  static String? _activeOrderId;

  static bool get isTracking => _timer != null;

  static Future<void> startTracking(String orderId) async {
    if (_activeOrderId == orderId && isTracking) return; // already on it
    await stopTracking();

    final hasPermission = await _ensurePermission();
    if (!hasPermission) return;

    _activeOrderId = orderId;
    // Push once immediately, then every ~12 seconds.
    await _pushLocation(orderId);
    _timer = Timer.periodic(const Duration(seconds: 12), (_) => _pushLocation(orderId));
  }

  static Future<void> stopTracking() async {
    _timer?.cancel();
    _timer = null;
    _activeOrderId = null;
  }

  static Future<void> _pushLocation(String orderId) async {
    try {
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      await FirebaseFirestore.instance.collection('orders').doc(orderId).update({
        'partnerLat': pos.latitude,
        'partnerLng': pos.longitude,
        'partnerLocationUpdatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // ignore: avoid_print
      print('⚠️ Location push failed: $e');
    }
  }

  static Future<bool> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }
}