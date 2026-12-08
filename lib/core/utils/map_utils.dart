import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

/// Everything map-related in one place — no Google Maps SDK, no API key.
///
/// • In-app rendering  → `flutter_map` + OpenStreetMap raster tiles.
/// • External "get directions" hand-off → a vendor-neutral `geo:` intent
///   on Android (opens whichever maps/navigation app the user has —
///   Organic Maps, OsmAnd, Google Maps, …), falling back to the
///   openstreetmap.org web routing page (used directly on web).
///
/// To move to a paid / self-hosted tile server for production traffic,
/// change [tileUrlTemplate] (and add its key via a build-time environment
/// variable — never hardcode it here).
class MapUtils {
  MapUtils._();

  /// OSM's community tile server. Free, no key. Subject to the OSM
  /// Foundation Tile Usage Policy — fine at this app's scale (one tile
  /// batch per active delivery, heavy client-side caching by flutter_map),
  /// but a high-volume deployment should self-host or use a paid provider.
  /// https://operations.osmfoundation.org/policies/tiles/
  static const String tileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Sent as the HTTP User-Agent / Referer — required by the OSM tile policy
  /// so traffic is identifiable.
  static const String userAgentPackageName = 'com.bachelorfoodsfixed.delivery';

  static const String attribution = 'OpenStreetMap contributors';

  /// A configured OSM [TileLayer] with graceful failure handling: a tile
  /// that fails to load is dropped (the map stays usable, markers still
  /// render on the blank area) instead of showing a broken-image box.
  static TileLayer tileLayer() => TileLayer(
        urlTemplate: tileUrlTemplate,
        userAgentPackageName: userAgentPackageName,
        // Keep only tiles that actually loaded; silently discard failures.
        evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
        errorTileCallback: (tile, error, stackTrace) =>
            debugPrint('OSM tile failed (${tile.coordinates}): $error'),
      );

  /// The standard OSM attribution widget (licence requirement).
  static Widget attributionWidget() => const RichAttributionWidget(
        alignment: AttributionAlignment.bottomLeft,
        attributions: [TextSourceAttribution(attribution)],
      );

  /// `geo:` intent URI (Android) — opens the user's own maps/nav app.
  /// Returns null when there's nothing to point at.
  static Uri? geoUri({double? lat, double? lng, String? query, String? label}) {
    if (lat != null && lng != null) {
      final tag = label != null ? '(${Uri.encodeComponent(label)})' : '';
      return Uri.parse('geo:$lat,$lng?q=$lat,$lng$tag');
    }
    if (query != null && query.trim().isNotEmpty) {
      return Uri.parse('geo:0,0?q=${Uri.encodeComponent(query.trim())}');
    }
    return null;
  }

  /// openstreetmap.org URL — works on every platform incl. web builds.
  static Uri? osmWebUri({double? lat, double? lng, String? query}) {
    if (lat != null && lng != null) {
      return Uri.parse('https://www.openstreetmap.org/directions?to=$lat%2C$lng');
    }
    if (query != null && query.trim().isNotEmpty) {
      return Uri.parse(
          'https://www.openstreetmap.org/search?query=${Uri.encodeComponent(query.trim())}');
    }
    return null;
  }

  /// Open external directions/navigation to a coordinate or a free-text
  /// place. Tries a native maps app via `geo:` first (Android), then the
  /// OpenStreetMap web page. Shows a [SnackBar] via [messenger] if nothing
  /// can handle it. Returns true if something was launched.
  static Future<bool> openNavigation(
    ScaffoldMessengerState messenger, {
    double? lat,
    double? lng,
    String? query,
    String? label,
  }) async {
    // 1. Native maps/nav app (mobile) — user's own choice of app.
    if (!kIsWeb) {
      final geo = geoUri(lat: lat, lng: lng, query: query, label: label);
      if (geo != null && await _tryLaunch(geo)) return true;
    }

    // 2. OpenStreetMap web (works everywhere, including web builds).
    final osm = osmWebUri(lat: lat, lng: lng, query: query);
    if (osm != null && await _tryLaunch(osm)) return true;

    messenger.showSnackBar(const SnackBar(
      content: Text('No maps app available to open directions'),
      behavior: SnackBarBehavior.floating,
    ));
    return false;
  }

  static Future<bool> _tryLaunch(Uri uri) async {
    try {
      if (await canLaunchUrl(uri)) {
        return launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('map launch failed for $uri: $e');
    }
    return false;
  }
}
