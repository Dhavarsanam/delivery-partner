import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/transfer_request_model.dart';
import '../models/partner_model.dart';
import '../models/delivery_order_model.dart';
import '../models/weekly_assignment_model.dart';

/// Thrown when a transfer request can't be created or accepted for a
/// business reason (duplicate request, order already delivered, the sender
/// no longer owns the order, …). Carries a message safe to show the user.
class TransferException implements Exception {
  final String message;
  TransferException(this.message);
  @override
  String toString() => message;
}

class TransferService {
  static final _db   = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;
  static String get uid => _auth.currentUser?.uid ?? '';

  static CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('transfer_requests');

  // Weekly assignments live in one of two collections (legacy flat, or the
  // newer sub-collection). Resolve the right doc ref for [assignmentId].
  static Future<DocumentReference<Map<String, dynamic>>> _weeklyRef(
      String assignmentId) async {
    final newRef = _db
        .collection('subscriptions')
        .doc('weekly_assignments')
        .collection('documents')
        .doc(assignmentId);
    if ((await newRef.get()).exists) return newRef;
    return _db.collection('weekly_assignments').doc(assignmentId);
  }

  // ── Send transfer request (Order) ──
  static Future<void> requestOrderTransfer({
    required DeliveryOrder order,
    required PartnerModel toPartner,
    required String reason,
    required String fromPartnerName,
  }) async {
    if (toPartner.uid == uid) {
      throw TransferException("You can't transfer an order to yourself.");
    }
    if (order.assignedPartnerId != uid) {
      throw TransferException("You can only transfer an order you're handling.");
    }
    if (order.status >= 4) {
      throw TransferException('This order is already completed.');
    }
    // One pending request per order at a time.
    final existing = await _requests
        .where('orderId', isEqualTo: order.id)
        .where('fromPartnerId', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      throw TransferException(
          'You already have a pending transfer request for this order.');
    }

    final id = 'TR_${DateTime.now().millisecondsSinceEpoch}';
    final request = TransferRequest(
      id:              id,
      fromPartnerId:   uid,
      fromPartnerName: fromPartnerName,
      toPartnerId:     toPartner.uid,
      toPartnerName:   toPartner.name,
      orderId:         order.id,
      assignmentId:    '',
      type:            'order',
      reason:          reason,
      status:          'pending',
      createdAt:       DateTime.now(),
      customerName:    order.userName,
      customerAddress: order.address,
      timeSlot:        order.timeSlot,
      amount:          order.totalAmount,
      mealType:        '',
      weekStart:       '',
      weekEnd:         '',
    );

    await _requests.doc(id).set(request.toJson());
  }

  // ── Send transfer request (Weekly) ──
  static Future<void> requestWeeklyTransfer({
    required WeeklyAssignment assignment,
    required PartnerModel toPartner,
    required String reason,
    required String fromPartnerName,
  }) async {
    if (toPartner.uid == uid) {
      throw TransferException("You can't transfer a week to yourself.");
    }
    final existing = await _requests
        .where('assignmentId', isEqualTo: assignment.id)
        .where('fromPartnerId', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      throw TransferException(
          'You already have a pending transfer request for this week.');
    }

    final id = 'TR_${DateTime.now().millisecondsSinceEpoch}';
    final request = TransferRequest(
      id:              id,
      fromPartnerId:   uid,
      fromPartnerName: fromPartnerName,
      toPartnerId:     toPartner.uid,
      toPartnerName:   toPartner.name,
      orderId:         '',
      assignmentId:    assignment.id,
      type:            'weekly',
      reason:          reason,
      status:          'pending',
      createdAt:       DateTime.now(),
      customerName:    assignment.customerName,
      customerAddress: assignment.customerAddress,
      timeSlot:        assignment.timeSlot,
      amount:          0,
      mealType:        assignment.mealType,
      weekStart:       assignment.weekStart,
      weekEnd:         assignment.weekEnd,
    );

    await _requests.doc(id).set(request.toJson());
  }

  // ── Incoming transfer requests (to me) ──
  static Stream<List<TransferRequest>> getIncomingRequests() {
    return _requests
        .where('toPartnerId', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => TransferRequest.fromFirestore(d.data()))
            .toList());
  }

  /// Count of pending incoming requests — for a menu badge.
  static Stream<int> incomingCount() =>
      getIncomingRequests().map((l) => l.length);

  // ── My sent requests ──
  static Stream<List<TransferRequest>> getSentRequests() {
    return _requests
        .where('fromPartnerId', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => TransferRequest.fromFirestore(d.data()))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  // ── Accept transfer ──
  // Validates that the transfer is still legitimate, moves the order /
  // assignment to me *with* the embedded partner name+phone updated (so
  // the customer/admin don't keep seeing the old partner), and only then
  // marks the request accepted. An order that's been delivered, cancelled,
  // or already moved to someone else can't be "accepted".
  static Future<void> acceptTransfer(TransferRequest req) async {
    final mine = await FirebaseFirestore.instance
        .collection('delivery_users')
        .doc(uid)
        .get();
    final myName = mine.data()?['name'] ?? '';
    final myPhone = mine.data()?['phone'] ?? '';

    if (req.type == 'order') {
      final docId = req.orderId.replaceAll('#', '');
      final orderRef = _db.collection('orders').doc(docId);

      await _db.runTransaction((txn) async {
        final snap = await txn.get(orderRef);
        if (!snap.exists) {
          throw TransferException('That order no longer exists.');
        }
        final data = snap.data() as Map<String, dynamic>;
        final status = (data['status'] ?? 0) as int;
        final assignee = (data['assignedPartnerId'] ?? '').toString();

        if (status >= 4) {
          throw TransferException('That order has already been completed.');
        }
        if (assignee != req.fromPartnerId) {
          throw TransferException(
              'That order is no longer held by the partner who sent this request.');
        }

        txn.update(orderRef, {
          'assignedPartnerId':    uid,
          'assignedPartnerName':  myName,
          'assignedPartnerPhone': myPhone,
          'transferredFrom':      req.fromPartnerId,
          'transferredAt':        FieldValue.serverTimestamp(),
        });
        txn.update(_requests.doc(req.id), {
          'status': 'accepted',
          'respondedAt': FieldValue.serverTimestamp(),
        });
      });
    } else {
      final ref = await _weeklyRef(req.assignmentId);
      final snap = await ref.get();
      if (!snap.exists) {
        throw TransferException('That weekly assignment no longer exists.');
      }
      final data = snap.data() as Map<String, dynamic>;
      if ((data['partnerId'] ?? '').toString() != req.fromPartnerId) {
        throw TransferException(
            'That week is no longer held by the partner who sent this request.');
      }
      if ((data['status'] ?? '') == 'completed') {
        throw TransferException('That week is already completed.');
      }
      await ref.update({
        'partnerId':       uid,
        'partnerName':     myName,
        'transferredFrom': req.fromPartnerId,
        'transferredAt':   FieldValue.serverTimestamp(),
        'status':          'active',
      });
      await _requests.doc(req.id).update({
        'status': 'accepted',
        'respondedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ── Reject transfer ──
  static Future<void> rejectTransfer(
      TransferRequest req, String reason) async {
    await _requests.doc(req.id).update({
      'status':       'rejected',
      'rejectReason': reason,
      'respondedAt':  FieldValue.serverTimestamp(),
    });
  }

  // ── Cancel a request I sent (while still pending) ──
  static Future<void> cancelRequest(TransferRequest req) async {
    await _requests.doc(req.id).update({
      'status': 'cancelled',
      'respondedAt': FieldValue.serverTimestamp(),
    });
  }

  // ── Get online partners ──
  // Reads the public directory (name/area/isOnline only) — never
  // delivery_users, which also holds bank account number/IFSC/earnings
  // that must never be exposed to another partner via this picker.
  static Future<List<PartnerModel>> getOnlinePartners() async {
    final snap = await _db
        .collection('delivery_partners_directory')
        .where('isOnline', isEqualTo: true)
        .get();
    return snap.docs
        .map((d) => PartnerModel.fromFirestore(d.data(), d.id))
        .where((p) => p.uid != uid)
        .toList();
  }

  // ── Transfer history (sent) ──
  static Stream<List<TransferRequest>> getTransferHistory() => getSentRequests();
}
