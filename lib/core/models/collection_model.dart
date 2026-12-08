// ══════════════════════════════════════════════
//  Subscription Collection Model
//  Firestore: subscription_collections/{id}
// ══════════════════════════════════════════════

import '../utils/firestore_parse.dart';

class SubscriptionCollection {
  final String id;
  final String partnerId;
  final String partnerName;
  final String subscriptionId;
  final String assignmentId;
  final String customerName;
  final String customerPhone;
  final String mealType;       // Breakfast / Lunch / Dinner
  final String planTitle;
  final String planType;       // 'Weekly' | 'Monthly'
  final double amount;         // 400 / 1600 etc.
  final String status;         // 'collected' | 'pending'
  final DateTime collectedAt;
  final String weekStart;
  final String weekEnd;

  SubscriptionCollection({
    required this.id,
    required this.partnerId,
    required this.partnerName,
    required this.subscriptionId,
    required this.assignmentId,
    required this.customerName,
    required this.customerPhone,
    required this.mealType,
    required this.planTitle,
    required this.planType,
    required this.amount,
    required this.status,
    required this.collectedAt,
    required this.weekStart,
    required this.weekEnd,
  });

  factory SubscriptionCollection.fromFirestore(Map<String, dynamic> d) =>
      SubscriptionCollection(
        id:             d['id'] ?? '',
        partnerId:      d['partnerId'] ?? '',
        partnerName:    d['partnerName'] ?? '',
        subscriptionId: d['subscriptionId'] ?? '',
        assignmentId:   d['assignmentId'] ?? '',
        customerName:   d['customerName'] ?? '',
        customerPhone:  d['customerPhone'] ?? '',
        mealType:       d['mealType'] ?? '',
        planTitle:      d['planTitle'] ?? '',
        planType:       d['planType'] ?? 'Weekly',
        amount:         (d['amount'] ?? 0).toDouble(),
        status:         d['status'] ?? 'pending',
        collectedAt:    parseFirestoreDate(d['collectedAt']),
        weekStart:      d['weekStart'] ?? '',
        weekEnd:        d['weekEnd'] ?? '',
      );

  Map<String, dynamic> toMap() => {
    'id':             id,
    'partnerId':      partnerId,
    'partnerName':    partnerName,
    'subscriptionId': subscriptionId,
    'assignmentId':   assignmentId,
    'customerName':   customerName,
    'customerPhone':  customerPhone,
    'mealType':       mealType,
    'planTitle':      planTitle,
    'planType':       planType,
    'amount':         amount,
    'status':         status,
    'collectedAt':    collectedAt.toIso8601String(),
    'weekStart':      weekStart,
    'weekEnd':        weekEnd,
  };
}
