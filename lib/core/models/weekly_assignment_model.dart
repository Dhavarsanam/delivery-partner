import '../utils/firestore_parse.dart';

class DailyDelivery {
  final String day;
  final String date;
  final String status;
  final String? note;

  DailyDelivery({
    required this.day,
    required this.date,
    required this.status,
    this.note,
  });

  factory DailyDelivery.fromMap(Map<String, dynamic> m) => DailyDelivery(
    day: (m['day'] ?? m['weekday'] ?? '').toString(),
    date: (m['date'] ?? '').toString(),
    status: (m['status'] ?? 'pending').toString(),
    note: m['note']?.toString(),
  );

  Map<String, dynamic> toMap() => {
    'day': day,
    'date': date,
    'status': status,
    if (note != null) 'note': note,
  };
}

class WeeklyAssignment {
  final String id;
  final String partnerId;
  final String partnerName;
  final String subscriptionId;
  final String customerName;
  final String customerPhone;
  final String customerAddress;
  final double? customerLat;
  final double? customerLng;
  final String mealType;
  final String planTitle;
  final String planEmoji;
  final String planType; // 'Weekly' | 'Monthly'
  final String weekStart;
  final String weekEnd;
  final List<DailyDelivery> dailyDeliveries;

  /// The food that makes up this subscription meal, when the admin/customer
  /// app denormalises it onto the assignment. Empty when the menu is only
  /// defined on the plan itself (see [menuSummary] for a safe display
  /// fallback that is NOT dummy data).
  final List<Map<String, dynamic>> items;

  final double amount; // plan price for this period, if stored
  final String status;
  final String transferredTo;
  final String timeSlot;
  final bool paymentCollected;

  WeeklyAssignment({
    required this.id,
    required this.partnerId,
    required this.partnerName,
    required this.subscriptionId,
    required this.customerName,
    required this.customerPhone,
    required this.customerAddress,
    this.customerLat,
    this.customerLng,
    required this.mealType,
    required this.planTitle,
    this.planEmoji = '',
    this.planType = 'Weekly',
    required this.weekStart,
    required this.weekEnd,
    required this.dailyDeliveries,
    this.items = const [],
    this.amount = 0,
    required this.status,
    required this.transferredTo,
    required this.timeSlot,
    this.paymentCollected = false,
  });

  /// Map whatever the backend stored ('monthly', 'Month', '30 days',
  /// 'Royal Thali Monthly', …) onto the two tabs the app shows. Defaults
  /// to Weekly.
  static String _normalisePlanType(String raw) {
    final s = raw.toLowerCase();
    if (s.contains('month') || s.contains('30')) return 'Monthly';
    return 'Weekly';
  }

  factory WeeklyAssignment.fromFirestore(Map<String, dynamic> d,
      [String? docId]) {
    final id = pickString(
        d, ['id', 'assignmentId', 'docId'], fallback: docId ?? '');

    final rawDays = d['dailyDeliveries'] ??
        d['deliveries'] ??
        d['schedule'] ??
        d['days'] ??
        const [];
    final days = (rawDays is List ? rawDays : const [])
        .whereType<Map>()
        .map((e) => DailyDelivery.fromMap(Map<String, dynamic>.from(e)))
        .toList();

    final loc = pickLatLng(d);

    final a = WeeklyAssignment(
      id: id,
      partnerId: pickString(d,
          ['partnerId', 'deliveryPartnerId', 'assignedPartnerId', 'riderId']),
      partnerName: pickString(d, ['partnerName', 'deliveryPartnerName']),
      subscriptionId: pickString(d,
          ['subscriptionId', 'subId', 'planId', 'orderId', 'subscription']),
      customerName: pickString(d, [
        'customerName', 'userName', 'name', 'fullName', 'clientName',
        'customer.name', 'user.name', 'customerDetails.name',
      ]),
      customerPhone: pickPhone(d, [
        'customerPhone', 'userPhone', 'phone', 'mobile', 'mobileNo',
        'phoneNumber', 'contact', 'contactNumber', 'customerMobile',
        'customer.phone', 'user.phone', 'customerDetails.phone',
      ]),
      customerAddress: pickAddress(d, [
        'customerAddress', 'address', 'deliveryAddress', 'fullAddress',
        'shippingAddress', 'customer.address', 'user.address',
      ]),
      customerLat: loc.lat,
      customerLng: loc.lng,
      mealType: pickString(d,
          ['mealType', 'meal', 'mealCategory', 'category', 'type']),
      planTitle: pickString(d, [
        'planTitle', 'planName', 'plan', 'subscriptionTitle', 'packageName',
        'title', 'planTitleName',
      ]),
      planEmoji: pickString(d, ['planEmoji', 'emoji', 'planIcon']),
      planType: _normalisePlanType(
          pickString(d, ['planType', 'planDuration', 'duration', 'planTitle',
            'plan', 'subscriptionType', 'type', 'billingCycle', 'frequency',
            'cycle', 'interval'])),
      weekStart: pickString(d,
          ['weekStart', 'startDate', 'periodStart', 'fromDate']),
      weekEnd: pickString(d,
          ['weekEnd', 'endDate', 'periodEnd', 'toDate']),
      dailyDeliveries: days,
      items: pickItems(d),
      amount: (d['amount'] ??
          d['price'] ??
          d['planPrice'] ??
          d['weeklyPrice'] ??
          d['monthlyPrice'] ??
          d['totalAmount'] ??
          0)
          .toDouble(),
      status: pickString(d, ['status', 'assignmentStatus', 'state'],
          fallback: 'active'),
      transferredTo: pickString(d, ['transferredTo', 'transferTo']),
      timeSlot: pickString(d,
          ['timeSlot', 'deliverySlot', 'slot', 'deliveryTime', 'timeslot']),
      paymentCollected: d['paymentCollected'] == true ||
          d['isPaymentCollected'] == true ||
          d['paid'] == true,
    );

    warnMissing('assignment', id, d, {
      'customer name': a.customerName,
      'customer phone': a.customerPhone,
      'customer address': a.customerAddress,
      'plan title': a.planTitle,
    });
    return a;
  }

  /// Safe, non-dummy label for the food when [items] is empty: it states
  /// the truth ("as per the <plan> <meal> menu") rather than inventing
  /// dishes.
  String get menuSummary {
    if (items.isNotEmpty) {
      return items
          .map((i) => '${i['name'] ?? ''}'
          '${(i['quantity'] ?? 1) is num && (i['quantity'] as num) > 1 ? ' ×${i['quantity']}' : ''}')
          .where((s) => s.trim().isNotEmpty)
          .join(', ');
    }
    final plan = planTitle.trim();
    final meal = mealType.trim();
    if (plan.isEmpty && meal.isEmpty) return '';
    return 'As per the ${[plan, meal].where((s) => s.isNotEmpty).join(' ')} menu';
  }

  bool get hasLocation => customerLat != null && customerLng != null;

  /// No partner has taken this on yet — show it in the "available" pool.
  bool get isUnclaimed =>
      partnerId.isEmpty &&
          const {'pending_assignment', 'pending', 'unassigned', 'open', 'available'}
              .contains(status.toLowerCase());

  DailyDelivery? get todayDelivery {
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    try {
      return dailyDeliveries.firstWhere((d) => d.date == todayStr);
    } catch (_) {
      return null;
    }
  }

  int get deliveredCount =>
      dailyDeliveries.where((d) => d.status == 'delivered').length;

  int get totalDays => dailyDeliveries.length;
}