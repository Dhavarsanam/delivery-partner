// Smoke + unit tests that don't require a live Firebase connection.
//
// The previous version of this file was the unmodified Flutter "counter"
// template test, which referenced widgets this app doesn't have and also
// tried to build the whole Firebase-backed app — so `flutter test` always
// failed. These tests cover pure logic that's easy to get wrong.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:bachelor_foods_delivery/core/utils/firestore_parse.dart';
import 'package:bachelor_foods_delivery/core/models/delivery_order_model.dart';
import 'package:bachelor_foods_delivery/core/localization/app_strings.dart';

void main() {
  group('parseFirestoreDate', () {
    final fb = DateTime(2020, 1, 1);

    test('handles Firestore Timestamp', () {
      final ts = Timestamp.fromDate(DateTime(2026, 8, 29, 10, 30));
      expect(parseFirestoreDate(ts), DateTime(2026, 8, 29, 10, 30));
    });

    test('handles ISO-8601 string', () {
      expect(parseFirestoreDate('2026-08-29T10:30:00.000'),
          DateTime(2026, 8, 29, 10, 30));
    });

    test('handles epoch milliseconds', () {
      final d = DateTime(2026, 8, 29);
      expect(parseFirestoreDate(d.millisecondsSinceEpoch), d);
    });

    test('handles an already-decoded DateTime', () {
      final d = DateTime(2026, 8, 29);
      expect(parseFirestoreDate(d), d);
    });

    test('falls back instead of throwing on garbage / null', () {
      expect(parseFirestoreDate(null, fallback: fb), fb);
      expect(parseFirestoreDate('not a date', fallback: fb), fb);
      expect(parseFirestoreDate(const {}, fallback: fb), fb);
    });
  });

  group('DeliveryOrder.fromFirestore', () {
    test('uses the document id when the doc has no explicit id field', () {
      final o = DeliveryOrder.fromFirestore(const {}, 'ORDER123');
      expect(o.id, 'ORDER123');
    });

    test('prefers the explicit id field when present', () {
      final o = DeliveryOrder.fromFirestore({'id': '#42'}, 'ORDER123');
      expect(o.id, '#42');
    });

    test('does not throw when placedAt is a Timestamp', () {
      final o = DeliveryOrder.fromFirestore({
        'id': 'x',
        'placedAt': Timestamp.fromDate(DateTime(2026, 8, 29)),
      });
      expect(o.placedAt, DateTime(2026, 8, 29));
    });
  });

  group('AppStrings', () {
    testWidgets('falls back to English for an unsupported language', (t) async {
      languageNotifier.value = 'English';
      late String value;
      await t.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          value = AppStrings.of(context, 'accept');
          return const SizedBox();
        }),
      ));
      expect(value, 'Accept');
    });

    testWidgets('returns the key itself for an unknown key', (t) async {
      late String value;
      await t.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          value = AppStrings.of(context, 'no_such_key_exists');
          return const SizedBox();
        }),
      ));
      expect(value, 'no_such_key_exists');
    });
  });
}
