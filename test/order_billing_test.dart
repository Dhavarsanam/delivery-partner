import 'package:flutter_test/flutter_test.dart';
import 'package:bachelor_foods_delivery/core/models/delivery_order_model.dart';

DeliveryOrder _order({
  required double total,
  required String pay,
  List<Map<String, dynamic>> items = const [],
}) =>
    DeliveryOrder.fromFirestore({
      'id': 'O1',
      'totalAmount': total,
      'paymentMethod': pay,
      'items': items,
    });

void main() {
  group('DeliveryOrder billing — totalAmount is authoritative', () {
    test('taxes/fees are backed OUT of the total, never added on top', () {
      final o = _order(total: 315, pay: 'Cash on Delivery', items: [
        {'name': 'Meals', 'price': 150, 'quantity': 2},
      ]);
      expect(o.itemsSubtotal, 300);
      expect(o.includedTaxesAndFees, 15); // 315 - 300, already inside total
      // The amount the customer pays / partner collects is exactly total.
      expect(o.amountToCollect, 315);
    });

    test('a net discount shows as negative included amount', () {
      final o = _order(total: 280, pay: 'Cash on Delivery', items: [
        {'name': 'Meals', 'price': 150, 'quantity': 2},
      ]);
      expect(o.includedTaxesAndFees, -20);
    });

    test('no priced items → no synthetic breakdown, collect the total', () {
      final o = _order(total: 200, pay: 'Cash on Delivery');
      expect(o.itemsSubtotal, 0);
      expect(o.includedTaxesAndFees, 0);
      expect(o.amountToCollect, 200);
    });

    test('prepaid / online orders collect nothing', () {
      final o = _order(total: 500, pay: 'Online');
      expect(o.amountToCollect, 0);
    });
  });
}
