import 'package:flutter_test/flutter_test.dart';
import 'package:bachelor_foods_delivery/core/utils/map_utils.dart';

void main() {
  group('MapUtils — OpenStreetMap only, no Google Maps / no API key', () {
    test('tile URL points at the OSM tile server and carries no key', () {
      expect(MapUtils.tileUrlTemplate, contains('tile.openstreetmap.org'));
      expect(MapUtils.tileUrlTemplate.toLowerCase(), isNot(contains('google')));
      expect(MapUtils.tileUrlTemplate.toLowerCase(), isNot(contains('key=')));
      expect(MapUtils.tileUrlTemplate.toLowerCase(), isNot(contains('apikey')));
      expect(MapUtils.tileUrlTemplate.toLowerCase(), isNot(contains('access_token')));
    });

    test('attribution credits OpenStreetMap', () {
      expect(MapUtils.attribution.toLowerCase(), contains('openstreetmap'));
    });

    test('geoUri builds a coordinate intent with a label', () {
      final u = MapUtils.geoUri(lat: 12.9, lng: 77.6, label: 'Ramesh');
      expect(u.toString(), 'geo:12.9,77.6?q=12.9,77.6(Ramesh)');
      expect(u.toString().toLowerCase(), isNot(contains('google')));
    });

    test('geoUri falls back to a text query', () {
      final u = MapUtils.geoUri(query: '5th Cross, Indiranagar');
      expect(u.toString(), startsWith('geo:0,0?q='));
      expect(u.toString(), contains('5th%20Cross'));
    });

    test('geoUri is null with nothing to point at', () {
      expect(MapUtils.geoUri(), isNull);
      expect(MapUtils.geoUri(query: '   '), isNull);
    });

    test('osmWebUri uses openstreetmap.org for coords and text', () {
      expect(MapUtils.osmWebUri(lat: 12.9, lng: 77.6).toString(),
          'https://www.openstreetmap.org/directions?to=12.9%2C77.6');
      expect(MapUtils.osmWebUri(query: 'Indiranagar').toString(),
          'https://www.openstreetmap.org/search?query=Indiranagar');
      expect(MapUtils.osmWebUri(lat: 1, lng: 2)!.host, 'www.openstreetmap.org');
    });
  });
}
