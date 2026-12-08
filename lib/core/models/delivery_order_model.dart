import '../utils/firestore_parse.dart';

class DeliveryOrder {
  final String id;
  final String userName;
  final String userPhone;
  final String address;
  final String hotelName;
  final String hotelPhone;
  final String hotelAddress;
  final List<Map<String, dynamic>> items;
  final double totalAmount;
  final String timeSlot;
  final String paymentMethod;
  final int status;
  final String statusLabel;
  final String assignedPartnerId;
  final DateTime placedAt;
  // ✅ FIX — the actual moment this delivery was completed (written by
  // DeliveryService.updateStatus() when status flips to 4). Today/This
  // Month earnings must be based on WHEN THE DELIVERY HAPPENED, not when
  // the customer originally placed the order — an order placed last month
  // but delivered today must count toward today's earnings. `placedAt`
  // alone can never do that. Null for any order this field predates.
  final DateTime? deliveredAt;
  final String deliveryOtp;
  final double? deliveryLat;
  final double? deliveryLng;
  final bool reachedRestaurant; // ✅ checkpoint between Accept and Mark Delivered
  final bool pickedUp; // ✅ NEW — food collected from restaurant, heading to customer
  final bool reachedCustomer; // ✅ NEW — arrived at customer's location

  DeliveryOrder({
    required this.id,
    required this.userName,
    required this.userPhone,
    required this.address,
    required this.hotelName,
    this.hotelPhone = '',
    this.hotelAddress = '',
    required this.items,
    required this.totalAmount,
    required this.timeSlot,
    required this.paymentMethod,
    required this.status,
    required this.statusLabel,
    required this.assignedPartnerId,
    required this.placedAt,
    this.deliveredAt,
    this.deliveryOtp = '',
    this.deliveryLat,
    this.deliveryLng,
    this.reachedRestaurant = false,
    this.pickedUp = false,
    this.reachedCustomer = false,
  });

  factory DeliveryOrder.fromFirestore(Map<String, dynamic> d, [String? docId]) {
    // Every write/update targets orders/{id} via this value, so it must
    // never be empty. Fall back to the real document id.
    final id = pickString(d, ['id', 'orderId', 'orderNo', 'orderNumber'],
        fallback: docId ?? '');

    // Customer name / phone / address — the customer app may name these
    // fields any of a dozen reasonable ways (or nest them under a
    // `customer` / `user` object). Try them all before giving up.
    final userName = pickString(d, [
      'userName', 'customerName', 'name', 'fullName', 'clientName',
      'customer.name', 'user.name', 'customerDetails.name', 'userDetails.name',
      'address.name', 'deliveryAddress.name', 'shippingAddress.name',
    ], fallback: 'Customer');
    final userPhone = pickPhone(d, [
      'userPhone', 'customerPhone', 'phone', 'mobile', 'mobileNo',
      'phoneNumber', 'contact', 'contactNumber', 'customerMobile', 'userMobile',
      'customer.phone', 'user.phone', 'customerDetails.phone',
      'address.phone', 'deliveryAddress.phone', 'deliveryAddress.mobile',
    ]);
    final address = pickAddress(d, [
      'address', 'customerAddress', 'deliveryAddress', 'fullAddress',
      'shippingAddress', 'dropAddress', 'addressLine', 'formattedAddress',
      'customer.address', 'user.address', 'deliveryDetails.address',
    ]);
    final loc = pickLatLng(d);

    final order = DeliveryOrder(
      id: id,
      userName: userName,
      userPhone: userPhone,
      address: address,
      hotelName: pickString(d,
          ['hotelName', 'restaurantName', 'storeName', 'vendorName', 'shopName']),
      hotelPhone: pickPhone(d,
          ['hotelPhone', 'restaurantPhone', 'storePhone', 'vendorPhone']),
      hotelAddress: pickAddress(d,
          ['hotelAddress', 'restaurantAddress', 'storeAddress', 'pickupAddress',
            'vendorAddress']),
      items: pickItems(d),
      totalAmount: (d['totalAmount'] ?? d['grandTotal'] ?? d['total'] ??
          d['amount'] ?? d['payableAmount'] ?? 0).toDouble(),
      timeSlot: pickString(d,
          ['timeSlot', 'deliverySlot', 'slot', 'deliveryTime', 'timeslot']),
      paymentMethod: pickString(d,
          ['paymentMethod', 'paymentMode', 'payment', 'paymentType'],
          fallback: 'Cash on Delivery'),
      status: _parseStatus(d['status'] ?? d['orderStatus']),
      statusLabel: pickString(d, ['statusLabel', 'statusText'],
          fallback: 'Order Placed'),
      assignedPartnerId: pickString(d,
          ['assignedPartnerId', 'partnerId', 'deliveryPartnerId', 'riderId']),
      placedAt: parseFirestoreDate(
          d['placedAt'] ?? d['createdAt'] ?? d['orderedAt'] ?? d['timestamp']),
      // Only set when the raw field is genuinely present — an order
      // predating this field, or one not yet delivered, correctly gets
      // `null` rather than silently defaulting to "now" (parseFirestoreDate's
      // fallback), which would wrongly count it as delivered today.
      deliveredAt: d['deliveredAt'] == null
          ? null
          : parseFirestoreDate(d['deliveredAt']),
      deliveryOtp: pickString(d,
          ['deliveryOtp', 'otp', 'deliveryCode', 'confirmationCode']),
      deliveryLat: loc.lat,
      deliveryLng: loc.lng,
      reachedRestaurant: d['reachedRestaurant'] == true,
      pickedUp: d['pickedUp'] == true,
      reachedCustomer: d['reachedCustomer'] == true,
    );

    warnMissing('order', id, d, {
      'customer name': userName == 'Customer' ? '' : userName,
      'customer phone': userPhone,
      'delivery address': address,
    });
    return order;
  }

  /// The date to use for any earnings/history date-range calculation —
  /// the actual delivery-completion time when known, falling back to
  /// `placedAt` only for older orders saved before `deliveredAt` existed.
  DateTime get earningsDate => deliveredAt ?? placedAt;

  /// Sum of `price × quantity` across [items]. May be 0 if the order doc
  /// carries no priced line items.
  double get itemsSubtotal {
    var sum = 0.0;
    for (final it in items) {
      final price = (it['price'] as num?)?.toDouble() ?? 0;
      final qty = (it['quantity'] as num?)?.toDouble() ?? 1;
      sum += price * qty;
    }
    return sum;
  }

  /// Taxes/fees already baked into [totalAmount] (positive) or a net
  /// discount (negative). `totalAmount` is authoritative — never add this
  /// on top of it. Zero when there are no priced items to compare against.
  double get includedTaxesAndFees =>
      itemsSubtotal > 0 ? totalAmount - itemsSubtotal : 0;

  /// What the partner must physically collect from the customer.
  double get amountToCollect =>
      paymentMethod == 'Cash on Delivery' ? totalAmount : 0;

  /// Canonical order status — shared as an int across the customer,
  /// restaurant, delivery apps and the Cloud Functions:
  ///   0 placed · 1 confirmed · 2 preparing/ready · 3 out for delivery ·
  ///   4 delivered · 5 cancelled
  /// (The restaurant maps both its "cooking" and "ready" kitchen stages to
  ///  int 2 — an order at 2 is what the delivery pool shows.)
  ///
  /// Accepts that int, or a string label as a fallback.
  static int _parseStatus(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) {
      switch (v.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '')) {
        case 'placed':
        case 'pending':
        case 'orderplaced':
        case 'new':
          return 0;
        case 'confirmed':
        case 'accepted':
          return 1;
        case 'preparing':
        case 'cooking':
        case 'ready':
        case 'readyforpickup':
        case 'prepared':
          return 2;
        case 'outfordelivery':
        case 'ontheway':
        case 'dispatched':
        case 'pickedup':
        case 'shipped':
          return 3;
        case 'delivered':
        case 'completed':
        case 'complete':
          return 4;
        case 'cancelled':
        case 'canceled':
        case 'rejected':
          return 5;
      }
    }
    return 0;
  }

  bool get isCancelled => status == 5;

  // Status labels
  static String labelFor(int status) {
    switch (status) {
      case 0: return 'Order Placed';
      case 1: return 'Confirmed';
      case 2: return 'Ready for Pickup';
      case 3: return 'Out for Delivery';
      case 4: return 'Delivered';
      case 5: return 'Cancelled';
      default: return 'Unknown';
    }
  }
}