// Contract tests against the EXACT documents the other apps write:
//   • orders/{docId}                                — bachelor_foods (customer)
//       order_service.dart Order.toJson + saveOrder
//   • subscriptions/weekly_assignments/documents/{id} — functions/index.js
//       createSubscriptionAssignment
// If either writer changes a field name, one of these fails.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bachelor_foods_delivery/core/models/delivery_order_model.dart';
import 'package:bachelor_foods_delivery/core/models/weekly_assignment_model.dart';

void main() {
  // ── Exact shape written by the customer app's order_service.dart ──
  Map<String, dynamic> realOrderDoc() => {
        'id': '#BF1712345678ABCD',
        'userId': 'cust_1',
        'userName': 'Ramesh Kumar',
        'userEmail': 'ramesh@example.com',
        'userPhone': '9876543210',
        'items': [
          {'name': 'Masala Dosa', 'emoji': '🥘', 'price': 90, 'quantity': 2},
          {'name': 'Filter Coffee', 'emoji': '☕', 'price': 30, 'quantity': 1},
        ],
        'totalAmount': 210,
        'placedAt': '2026-08-29T09:15:00.000',
        'paymentMethod': 'Cash on Delivery',
        'address': '12, 3rd Cross, Indiranagar, Bengaluru 560038',
        'timeSlot': '9:00 AM - 10:00 AM',
        'status': 2, // restaurant marked it ready
        'statusLabel': 'Preparing',
        'assignedPartnerId': '',
        'deliveryOtp': '4821',
        'deliveryLat': 12.97160,
        'deliveryLng': 77.59460,
        'hotelName': 'Anna Tiffin Center',
        'hotelPhone': '9000011111',
        'hotelAddress': '5, 100ft Rd, Indiranagar',
        'createdAt': Timestamp.now(),
      };

  group('Normal order — customer app order_service.dart schema', () {
    test('every delivery-partner-facing field resolves', () {
      final o = DeliveryOrder.fromFirestore(realOrderDoc(), 'BF1712345678ABCD');
      expect(o.id, '#BF1712345678ABCD');
      expect(o.userName, 'Ramesh Kumar');
      expect(o.userPhone, '9876543210');
      expect(o.address, contains('Indiranagar'));
      expect(o.deliveryLat, closeTo(12.9716, 1e-4));
      expect(o.deliveryLng, closeTo(77.5946, 1e-4));
      expect(o.items.length, 2);
      expect(o.items.first['name'], 'Masala Dosa');
      expect(o.items.first['quantity'], 2);
      expect(o.deliveryOtp, '4821');
      expect(o.timeSlot, '9:00 AM - 10:00 AM');
      expect(o.paymentMethod, 'Cash on Delivery');
      expect(o.hotelName, 'Anna Tiffin Center');
      expect(o.status, 2); // shows in the available pool
      expect(o.isCancelled, isFalse);
    });

    test('status ints map to the shared 0..5 scale', () {
      int s(int v) =>
          DeliveryOrder.fromFirestore({...realOrderDoc(), 'status': v}).status;
      expect(s(0), 0); // placed
      expect(s(1), 1); // confirmed
      expect(s(2), 2); // preparing / ready
      expect(s(3), 3); // out for delivery
      expect(s(4), 4); // delivered
      expect(s(5), 5); // cancelled
      expect(DeliveryOrder.fromFirestore({...realOrderDoc(), 'status': 5}).isCancelled, isTrue);
      expect(DeliveryOrder.labelFor(5), 'Cancelled');
    });

    test('doc-id fallback when the id field is absent', () {
      final d = realOrderDoc()..remove('id');
      expect(DeliveryOrder.fromFirestore(d, 'BF_DOCID').id, 'BF_DOCID');
    });
  });

  // ── Exact shape written by functions/index.js createSubscriptionAssignment ──
  Map<String, dynamic> realAssignmentDoc() => {
        'id': 'WA_sub_abc123',
        'userId': 'cust_9',
        'subscriptionId': 'sub_abc123',
        'partnerId': '',
        'partnerName': '',
        'customerName': 'Divya S',
        'customerPhone': '9812345678',
        'customerAddress': 'Flat 4B, Lake View, Koramangala',
        'customerLat': 12.9352,
        'customerLng': 77.6245,
        'mealType': 'Lunch',
        'planTitle': 'Full Thali',
        'planType': 'Weekly',
        'planEmoji': '🥙',
        'items': const [],
        'amount': 950,
        'timeSlot': '12:00 PM - 1:00 PM',
        'weekStart': '2026-08-31',
        'weekEnd': '2026-09-06',
        'dailyDeliveries': [
          {'day': 'Mon', 'date': '2026-08-31', 'status': 'pending'},
          {'day': 'Tue', 'date': '2026-09-01', 'status': 'pending'},
        ],
        'status': 'pending_assignment',
        'paymentCollected': true,
        'createdAt': Timestamp.now(),
      };

  group('Subscription assignment — functions/index.js schema', () {
    test('customer contact + location + plan all resolve', () {
      final a = WeeklyAssignment.fromFirestore(realAssignmentDoc());
      expect(a.id, 'WA_sub_abc123');
      expect(a.subscriptionId, 'sub_abc123');
      expect(a.customerName, 'Divya S');
      expect(a.customerPhone, '9812345678');
      expect(a.customerAddress, contains('Koramangala'));
      expect(a.customerLat, closeTo(12.9352, 1e-4));
      expect(a.customerLng, closeTo(77.6245, 1e-4));
      expect(a.hasLocation, isTrue);
      expect(a.mealType, 'Lunch');
      expect(a.planTitle, 'Full Thali');
      expect(a.planEmoji, '🥙');
      expect(a.planType, 'Weekly');
      expect(a.amount, 950);
      expect(a.timeSlot, '12:00 PM - 1:00 PM');
      expect(a.totalDays, 2);
    });

    test('created "pending_assignment" is visible as unclaimed', () {
      final a = WeeklyAssignment.fromFirestore(realAssignmentDoc());
      expect(a.isUnclaimed, isTrue);
    });

    test('after a partner accepts it (status active, partnerId set) it is theirs', () {
      final a = WeeklyAssignment.fromFirestore({
        ...realAssignmentDoc(),
        'partnerId': 'dp_1',
        'partnerName': 'Suresh',
        'status': 'active',
      });
      expect(a.isUnclaimed, isFalse);
      expect(a.partnerId, 'dp_1');
    });

    test('no per-dish menu → menuSummary states the plan, never fake dishes', () {
      final a = WeeklyAssignment.fromFirestore(realAssignmentDoc());
      expect(a.items, isEmpty);
      expect(a.menuSummary, 'As per the Full Thali Lunch menu');
    });

    test('when the plan DOES carry items, they show', () {
      final a = WeeklyAssignment.fromFirestore({
        ...realAssignmentDoc(),
        'items': [
          {'name': 'Rice', 'quantity': 1},
          {'name': 'Roti', 'quantity': 3},
          {'name': 'Dal'},
        ],
      });
      expect(a.items.length, 3);
      expect(a.menuSummary, 'Rice, Roti ×3, Dal');
    });
  });
}
