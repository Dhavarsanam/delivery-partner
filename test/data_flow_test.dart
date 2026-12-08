import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bachelor_foods_delivery/core/models/delivery_order_model.dart';
import 'package:bachelor_foods_delivery/core/models/weekly_assignment_model.dart';
import 'package:bachelor_foods_delivery/core/utils/firestore_parse.dart';

void main() {
  group('DeliveryOrder — customer name / phone / address are field-name tolerant', () {
    test('reads customer* names (not just user*)', () {
      final o = DeliveryOrder.fromFirestore({
        'id': 'O1',
        'customerName': 'Ravi Kumar',
        'customerPhone': '9876543210',
        'customerAddress': '12, 4th Cross, Indiranagar, Bengaluru 560038',
      });
      expect(o.userName, 'Ravi Kumar');
      expect(o.userPhone, '9876543210');
      expect(o.address, contains('Indiranagar'));
    });

    test('reads a nested customer object', () {
      final o = DeliveryOrder.fromFirestore({
        'id': 'O2',
        'customer': {'name': 'Meena', 'phone': '+91 90000 11111'},
        'deliveryAddress': {'line1': '5B Palm Grove', 'area': 'Adyar', 'city': 'Chennai', 'pincode': '600020'},
      });
      expect(o.userName, 'Meena');
      expect(o.userPhone, '+91 90000 11111');
      expect(o.address, '5B Palm Grove, Adyar, Chennai, 600020');
    });

    test('reads a GeoPoint delivery location', () {
      final o = DeliveryOrder.fromFirestore({
        'id': 'O3',
        'deliveryLocation': const GeoPoint(12.9716, 77.5946),
      });
      expect(o.deliveryLat, closeTo(12.9716, 1e-6));
      expect(o.deliveryLng, closeTo(77.5946, 1e-6));
    });

    test('reads separate lat/lng or latitude/longitude fields', () {
      expect(
        DeliveryOrder.fromFirestore({'id': 'a', 'lat': 1.5, 'lng': 2.5}).deliveryLat,
        1.5,
      );
      expect(
        DeliveryOrder.fromFirestore({'id': 'b', 'latitude': 3, 'longitude': 4}).deliveryLng,
        4,
      );
    });

    test('genuinely missing fields degrade to safe placeholders, not a crash', () {
      final o = DeliveryOrder.fromFirestore({'id': 'O4'});
      expect(o.userName, 'Customer');
      expect(o.userPhone, '');
      expect(o.address, '');
      expect(o.deliveryLat, isNull);
    });
  });

  group('pickItems — normalises every food-items shape', () {
    test('list of strings', () {
      final items = pickItems({'items': ['Idli', 'Vada']});
      expect(items, [
        {'name': 'Idli', 'quantity': 1},
        {'name': 'Vada', 'quantity': 1},
      ]);
    });
    test('list of maps with alt keys', () {
      final items = pickItems({'foodItems': [
        {'title': 'Meals', 'qty': 2, 'price': 120},
      ]});
      expect(items.first['name'], 'Meals');
      expect(items.first['quantity'], 2);
      expect(items.first['price'], 120);
    });
    test('map of name -> qty', () {
      final items = pickItems({'menu': {'Dosa': 3}});
      expect(items, [{'name': 'Dosa', 'quantity': 3}]);
    });
  });

  group('WeeklyAssignment — subscription assignment parses fully', () {
    test('customer fields, food items, ids and plan type from varied keys', () {
      final a = WeeklyAssignment.fromFirestore({
        'name': 'Anita',
        'mobile': '9998887776',
        'address': 'Flat 3, Sea View Apartments, Bandra',
        'plan': 'Royal Thali Monthly',
        'meal': 'Lunch',
        'subscriptionId': 'SUB_99',
        'status': 'assigned',
        'foodItems': [
          {'name': 'Roti', 'qty': 4},
          {'name': 'Dal', 'qty': 1},
        ],
        'dailyDeliveries': [
          {'day': 'Mon', 'date': '2026-08-31', 'status': 'pending'},
        ],
      }, 'ASGN_1');

      expect(a.id, 'ASGN_1'); // docId fallback when no 'id' field
      expect(a.customerName, 'Anita');
      expect(a.customerPhone, '9998887776');
      expect(a.customerAddress, contains('Bandra'));
      expect(a.planType, 'Monthly'); // normalised from "Royal Thali Monthly"
      expect(a.mealType, 'Lunch');
      expect(a.subscriptionId, 'SUB_99');
      expect(a.items.length, 2);
      expect(a.menuSummary, 'Roti ×4, Dal');
      expect(a.totalDays, 1);
    });

    test('no items → menuSummary states the plan, never invents dishes', () {
      final a = WeeklyAssignment.fromFirestore({
        'customerName': 'X', 'planTitle': 'Basic Breakfast', 'mealType': 'Breakfast',
        'dailyDeliveries': const [],
      }, 'A2');
      expect(a.items, isEmpty);
      expect(a.menuSummary, 'As per the Basic Breakfast Breakfast menu');
    });

    test('unclaimed detection across status labels', () {
      for (final s in ['pending', 'pending_assignment', 'unassigned', 'open']) {
        final a = WeeklyAssignment.fromFirestore(
            {'status': s, 'planTitle': 'p', 'dailyDeliveries': const []}, 'a');
        expect(a.isUnclaimed, isTrue, reason: s);
      }
    });
  });
}
