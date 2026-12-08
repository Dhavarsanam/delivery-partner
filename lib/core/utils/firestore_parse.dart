import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Robust date coercion for values coming out of Firestore.
///
/// Different writers (this app, the customer app, the admin web dashboard,
/// Cloud Functions) store timestamps in different shapes:
///   • Firestore [Timestamp]         — `FieldValue.serverTimestamp()` etc.
///   • ISO-8601 [String]             — `DateTime.toIso8601String()`
///   • epoch milliseconds [int]      — `DateTime.millisecondsSinceEpoch`
///   • an already-decoded [DateTime]
///
/// Never throws: on anything it can't understand it returns [fallback]
/// (default: `DateTime.now()`).
DateTime parseFirestoreDate(dynamic value, {DateTime? fallback}) {
  final fb = fallback ?? DateTime.now();
  if (value == null) return fb;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(
        value < 100000000000 ? value * 1000 : value);
  }
  if (value is String) return DateTime.tryParse(value) ?? fb;
  return fb;
}

// ─────────────────────────────────────────────────────────────────────────
//  Field-name–tolerant readers.
//
//  The order/subscription documents this app READS are written by other
//  apps (customer app, admin dashboard) whose exact field names we don't
//  control and can't see from this repo. Rather than hard-code one guess
//  (`userName`, `address`, …) and show blanks when the writer used a
//  different-but-equally-reasonable name (`customerName`, `deliveryAddress`,
//  a nested `customer` object, a `GeoPoint`, …), these helpers try a
//  prioritised list of candidates and one level of nesting.
// ─────────────────────────────────────────────────────────────────────────

/// First non-empty String among [keys] (checked in order) on [d]. A key may
/// be dotted (`customer.name`) to read one level into a nested map.
String pickString(Map<String, dynamic> d, List<String> keys,
    {String fallback = ''}) {
  for (final key in keys) {
    final v = _read(d, key);
    if (v == null) continue;
    if (v is String && v.trim().isNotEmpty) return v.trim();
    if (v is num) return v.toString();
  }
  return fallback;
}

/// First non-empty phone-ish value. Digits/`+` only are kept; anything with
/// no digits is skipped (so a stray label doesn't become the "number").
String pickPhone(Map<String, dynamic> d, List<String> keys) {
  for (final key in keys) {
    final v = _read(d, key);
    final s = v is num ? v.toString() : (v is String ? v.trim() : null);
    if (s == null || s.isEmpty) continue;
    if (RegExp(r'\d').hasMatch(s)) return s;
  }
  return '';
}

/// A delivery address assembled from whatever the writer stored: a flat
/// string, or a structured map (`line1`/`area`/`city`/`pincode`/…), checked
/// across several candidate container keys.
String pickAddress(Map<String, dynamic> d, List<String> keys) {
  for (final key in keys) {
    final v = _read(d, key);
    if (v is String && v.trim().isNotEmpty) return v.trim();
    if (v is Map) {
      final parts = <String>[];
      for (final part in const [
        'flat', 'house', 'houseNo', 'building', 'line1', 'addressLine1',
        'line2', 'addressLine2', 'street', 'area', 'landmark', 'locality',
        'city', 'district', 'state', 'pincode', 'pin', 'zip', 'zipcode',
      ]) {
        final pv = v[part];
        if (pv is String && pv.trim().isNotEmpty) parts.add(pv.trim());
        else if (pv is num) parts.add(pv.toString());
      }
      if (parts.isNotEmpty) return parts.join(', ');
      // Unknown map shape — join its non-empty string values.
      final vals = v.values
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (vals.isNotEmpty) return vals.join(', ');
    }
  }
  return '';
}

/// A `(lat, lng)` pair from any of the shapes writers use:
///   • a Firestore `GeoPoint` under `location` / `deliveryLocation` / …
///   • separate number fields (`deliveryLat`+`deliveryLng`, `lat`+`lng`,
///     `latitude`+`longitude`, `customerLat`+`customerLng`)
///   • a `{lat, lng}` / `{latitude, longitude}` map
///   • a "lat,lng" string
({double? lat, double? lng}) pickLatLng(Map<String, dynamic> d) {
  // 1. GeoPoint containers.
  for (final key in const [
    'deliveryLocation', 'customerLocation', 'location', 'geo', 'geopoint',
    'coordinates', 'coords', 'latLng', 'latlng'
  ]) {
    final v = _read(d, key);
    if (v is GeoPoint) return (lat: v.latitude, lng: v.longitude);
    if (v is Map) {
      final la = _toD(v['lat'] ?? v['latitude'] ?? v['_latitude']);
      final ln = _toD(v['lng'] ?? v['lon'] ?? v['long'] ?? v['longitude'] ??
          v['_longitude']);
      if (la != null && ln != null) return (lat: la, lng: ln);
    }
    if (v is String && v.contains(',')) {
      final p = v.split(',');
      final la = _toD(p[0]);
      final ln = p.length > 1 ? _toD(p[1]) : null;
      if (la != null && ln != null) return (lat: la, lng: ln);
    }
  }
  // 2. Separate scalar fields.
  const latKeys = [
    'deliveryLat', 'customerLat', 'userLat', 'lat', 'latitude'
  ];
  const lngKeys = [
    'deliveryLng', 'deliveryLon', 'customerLng', 'userLng', 'lng', 'lon',
    'long', 'longitude'
  ];
  double? la, ln;
  for (final k in latKeys) {
    la ??= _toD(_read(d, k));
  }
  for (final k in lngKeys) {
    ln ??= _toD(_read(d, k));
  }
  return (lat: la, lng: ln);
}

/// Normalise a food-items list to `List<Map<String,dynamic>>` with at least
/// `name` / `quantity` keys, from:
///   • `List<Map>` (already structured)
///   • `List<String>` (just names)
///   • `Map<String,int>` (name → qty)
List<Map<String, dynamic>> pickItems(Map<String, dynamic> d,
    [List<String> keys = const [
      'items', 'orderItems', 'foodItems', 'products', 'cartItems',
      'menu', 'menuItems', 'dishes', 'meals', 'foods'
    ]]) {
  for (final key in keys) {
    final raw = _read(d, key);
    if (raw is List && raw.isNotEmpty) {
      return raw.map<Map<String, dynamic>>((e) {
        if (e is Map) {
          final m = Map<String, dynamic>.from(e);
          m['name'] = pickString(m, ['name', 'title', 'itemName', 'productName',
            'foodName', 'dish'], fallback: 'Item');
          m['quantity'] ??= m['qty'] ?? m['count'] ?? m['nos'] ?? 1;
          return m;
        }
        return {'name': e.toString(), 'quantity': 1};
      }).toList();
    }
    if (raw is Map && raw.isNotEmpty) {
      return raw.entries
          .map((e) => {'name': e.key.toString(), 'quantity': e.value ?? 1})
          .toList();
    }
  }
  return const [];
}

/// Log (debug only) which of the "must have" keys came back empty, plus the
/// raw keys the doc actually has — so a still-wrong field name is obvious
/// in the console instead of silently blank on screen.
void warnMissing(String what, String id, Map<String, dynamic> d,
    Map<String, String> resolved) {
  final missing =
  resolved.entries.where((e) => e.value.trim().isEmpty).map((e) => e.key);
  if (missing.isEmpty) return;
  debugPrint('⚠️ $what $id — empty: ${missing.join(", ")}. '
      'Doc keys present: ${d.keys.toList()}');
}

// ── internals ──

dynamic _read(Map<String, dynamic> d, String dottedKey) {
  if (!dottedKey.contains('.')) return d[dottedKey];
  final parts = dottedKey.split('.');
  dynamic cur = d;
  for (final p in parts) {
    if (cur is Map && cur.containsKey(p)) {
      cur = cur[p];
    } else {
      return null;
    }
  }
  return cur;
}

double? _toD(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}