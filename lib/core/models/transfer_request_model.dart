import '../utils/firestore_parse.dart';

class TransferRequest {
  final String id;
  final String fromPartnerId;
  final String fromPartnerName;
  final String toPartnerId;
  final String toPartnerName;
  final String orderId;          // for order transfer
  final String assignmentId;     // for weekly transfer
  final String type;             // 'order' | 'weekly'
  final String reason;
  final String status;           // 'pending' | 'accepted' | 'rejected'
  final DateTime createdAt;
  // Order details (for display)
  final String customerName;
  final String customerAddress;
  final String timeSlot;
  final double amount;
  // Weekly details
  final String mealType;
  final String weekStart;
  final String weekEnd;

  TransferRequest({
    required this.id,
    required this.fromPartnerId,
    required this.fromPartnerName,
    required this.toPartnerId,
    required this.toPartnerName,
    required this.orderId,
    required this.assignmentId,
    required this.type,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.customerName,
    required this.customerAddress,
    required this.timeSlot,
    required this.amount,
    required this.mealType,
    required this.weekStart,
    required this.weekEnd,
  });

  factory TransferRequest.fromFirestore(Map<String, dynamic> d) =>
      TransferRequest(
        id:              d['id'] ?? '',
        fromPartnerId:   d['fromPartnerId'] ?? '',
        fromPartnerName: d['fromPartnerName'] ?? '',
        toPartnerId:     d['toPartnerId'] ?? '',
        toPartnerName:   d['toPartnerName'] ?? '',
        orderId:         d['orderId'] ?? '',
        assignmentId:    d['assignmentId'] ?? '',
        type:            d['type'] ?? 'order',
        reason:          d['reason'] ?? '',
        status:          d['status'] ?? 'pending',
        createdAt:       parseFirestoreDate(d['createdAt']),
        customerName:    d['customerName'] ?? '',
        customerAddress: d['customerAddress'] ?? '',
        timeSlot:        d['timeSlot'] ?? '',
        amount:          (d['amount'] ?? 0).toDouble(),
        mealType:        d['mealType'] ?? '',
        weekStart:       d['weekStart'] ?? '',
        weekEnd:         d['weekEnd'] ?? '',
      );

  Map<String, dynamic> toJson() => {
    'id':              id,
    'fromPartnerId':   fromPartnerId,
    'fromPartnerName': fromPartnerName,
    'toPartnerId':     toPartnerId,
    'toPartnerName':   toPartnerName,
    'orderId':         orderId,
    'assignmentId':    assignmentId,
    'type':            type,
    'reason':          reason,
    'status':          status,
    'createdAt':       createdAt.toIso8601String(),
    'customerName':    customerName,
    'customerAddress': customerAddress,
    'timeSlot':        timeSlot,
    'amount':          amount,
    'mealType':        mealType,
    'weekStart':       weekStart,
    'weekEnd':         weekEnd,
  };
}
