import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/delivery_order_model.dart';
import '../models/partner_model.dart';

// Flat per-delivered-order earning rate — single source of truth so the
// Earnings screen's totals and the Order History screen's per-order
// "+₹.. earned" badge can never drift apart from each other.
const double kPerDeliveryEarning = 40.0;

class DeliveryService {
  static final _db   = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  static String get uid => _auth.currentUser?.uid ?? '';

  // ── Partner profile load ──
  static Future<PartnerModel?> getPartner() async {
    try {
      final doc = await _db.collection('delivery_users').doc(uid).get();
      if (!doc.exists) return null;
      return PartnerModel.fromFirestore(doc.data()!, uid);
    } catch (_) { return null; }
  }

  // ── Lightweight public directory (name/area/isOnline/uid ONLY) ──
  // delivery_users also carries bank account number/IFSC/earnings, which
  // must never be visible to another partner. getOnlinePartners() (the
  // transfer "pick a partner" screen) reads THIS collection instead —
  // never delivery_users directly for anyone but the signed-in partner.
  static Future<void> _syncDirectory(Map<String, dynamic> fields) async {
    try {
      await _db.collection('delivery_partners_directory').doc(uid).set(
          {...fields, 'uid': uid}, SetOptions(merge: true));
    } catch (_) {/* best-effort — the real profile write above already succeeded */}
  }

  // ── Online/Offline toggle ──
  static Future<void> setOnlineStatus(bool isOnline) async {
    await _db.collection('delivery_users').doc(uid)
        .update({'isOnline': isOnline});
    await _syncDirectory({'isOnline': isOnline});
  }

  // Parses a Firestore doc into a DeliveryOrder, returning null (instead of
  // throwing) on malformed data — so one bad/legacy doc can't take down
  // the whole stream and silently hide every other order from the list.
  static DeliveryOrder? _safeParse(Map<String, dynamic> data, String docId) {
    try {
      return DeliveryOrder.fromFirestore(data, docId);
    } catch (e) {
      // ignore: avoid_print
      print('⚠️ Skipping malformed order doc $docId: $e');
      return null;
    }
  }

  // ── My active orders (assigned, not delivered) ──
  static Stream<List<DeliveryOrder>> getMyOrders() {
    return _db.collection('orders')
        .where('assignedPartnerId', isEqualTo: uid)
        .snapshots()
        .map((snap) => snap.docs
        .map((d) => _safeParse(d.data(), d.id))
        .whereType<DeliveryOrder>()
        .where((o) => o.status < 4)
        .toList());
  }

  // ── All my orders including completed (for stats) ──
  static Stream<List<DeliveryOrder>> getAllMyOrders() {
    return _db.collection('orders')
        .where('assignedPartnerId', isEqualTo: uid)
        .snapshots()
        .map((snap) => snap.docs
        .map((d) => _safeParse(d.data(), d.id))
        .whereType<DeliveryOrder>()
        .toList());
  }

  // ── Available orders (status==2, no partner assigned) ──
  static Stream<List<DeliveryOrder>> getPendingOrders() {
    return _db.collection('orders')
        .where('status', isEqualTo: 2)
        .snapshots()
        .map((snap) => snap.docs
        .map((d) => _safeParse(d.data(), d.id))
        .whereType<DeliveryOrder>()
        .where((o) => o.assignedPartnerId.isEmpty)
        .toList());
  }

  // ── Raw snapshot stream for pending orders (used to detect newly-added
  // orders for local notification alerts) ──
  static Stream<QuerySnapshot<Map<String, dynamic>>> getPendingOrdersSnapshots() {
    return _db.collection('orders')
        .where('status', isEqualTo: 2)
        .snapshots();
  }

  // ── Accept order (ATOMIC — race-condition safe) ──
  // Uses a Firestore transaction: reads the order fresh, checks it's still
  // unassigned, and only then locks it to this partner. If another partner's
  // transaction already claimed it a split-second earlier, this throws
  // OrderAlreadyTakenException so the UI can tell the partner it's gone.
  // ✅ NEW — a delivery partner can hold at most this many orders at once
  // (still in progress, i.e. accepted but not yet delivered). Keeps food
  // quality/delivery times reasonable instead of one partner over-committing.
  static const int maxActiveOrders = 2;

  static Future<void> acceptOrder(String orderId) async {
    final docId = orderId.replaceAll('#', '');
    final docRef = _db.collection('orders').doc(docId);
    final partnerRef = _db.collection('delivery_users').doc(uid);

    // ✅ NEW — checked before the transaction starts, since Firestore
    // transactions only support direct document reads (txn.get(docRef)),
    // not compound queries like this one.
    final activeSnap = await _db.collection('orders')
        .where('assignedPartnerId', isEqualTo: uid)
        .where('status', isEqualTo: 3)
        .get();
    if (activeSnap.docs.length >= maxActiveOrders) {
      throw MaxActiveOrdersException(
        'You already have $maxActiveOrders active orders — complete one before accepting another.',
      );
    }

    await _db.runTransaction((txn) async {
      // Both reads must happen before any writes in a Firestore transaction.
      final snap = await txn.get(docRef);
      final partnerSnap = await txn.get(partnerRef);

      if (!snap.exists) {
        throw OrderAlreadyTakenException('Order not found.');
      }

      final data = snap.data() as Map<String, dynamic>;
      final currentAssignee = (data['assignedPartnerId'] ?? '').toString();
      final currentStatus = data['status'] ?? 0;

      // Someone else already grabbed it (or it moved on) — reject.
      if (currentAssignee.isNotEmpty || currentStatus != 2) {
        throw OrderAlreadyTakenException(
          currentAssignee == uid
              ? 'You already accepted this order.'
              : 'This order was already accepted by another partner.',
        );
      }

      final partnerData = partnerSnap.data() ?? {};

      txn.update(docRef, {
        'assignedPartnerId': uid,
        // Embedded directly on the order so the customer/admin can see
        // who's delivering without a separate delivery_users lookup.
        'assignedPartnerName': partnerData['name'] ?? '',
        'assignedPartnerPhone': partnerData['phone'] ?? '',
        'status': 3,
        'statusLabel': 'Out for Delivery',
        'acceptedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // Shared guard for every "this partner acts on their own out-for-delivery
  // order" mutation. Runs in a transaction so the check and the write can't
  // be split by a concurrent update, verifies ownership + status, optionally
  // enforces checkpoint ordering, and no-ops (instead of re-stamping) when
  // the checkpoint is already set. Client-side defence-in-depth — the
  // Firestore rules must enforce the same (see SECURITY_RULES_REQUIRED.md).
  static Future<void> _updateMyActiveOrder(
      String orderId, {
        required Map<String, Object?> data,
        String? requirePriorCheckpoint,
        String? skipIfFieldTrue,
      }) async {
    final docId = orderId.replaceAll('#', '');
    if (docId.isEmpty) throw OrderStateException('Missing order id.');
    final ref = _db.collection('orders').doc(docId);

    await _db.runTransaction((txn) async {
      final snap = await txn.get(ref);
      if (!snap.exists) throw OrderStateException('Order not found.');
      final d = snap.data() as Map<String, dynamic>;

      if ((d['assignedPartnerId'] ?? '').toString() != uid) {
        throw OrderStateException('This order is not assigned to you.');
      }
      if ((d['status'] ?? 0) != 3) {
        throw OrderStateException('This order is not out for delivery.');
      }
      if (skipIfFieldTrue != null && d[skipIfFieldTrue] == true) {
        return; // already at this checkpoint — nothing to do
      }
      if (requirePriorCheckpoint != null && d[requirePriorCheckpoint] != true) {
        throw OrderStateException('Complete the previous step first.');
      }
      txn.update(ref, data);
    });
  }

  // ── Reached Restaurant — checkpoint between Accept and Mark Delivered.
  static Future<void> markReachedRestaurant(String orderId) =>
      _updateMyActiveOrder(orderId, skipIfFieldTrue: 'reachedRestaurant', data: {
        'reachedRestaurant': true,
        'reachedRestaurantAt': FieldValue.serverTimestamp(),
      });

  // ── Picked Up: food collected, heading to the customer.
  static Future<void> markPickedUp(String orderId) => _updateMyActiveOrder(
    orderId,
    requirePriorCheckpoint: 'reachedRestaurant',
    skipIfFieldTrue: 'pickedUp',
    data: {
      'pickedUp': true,
      'pickedUpAt': FieldValue.serverTimestamp(),
      'postPickupReminderSent': false,
    },
  );

  // ── Reached Customer: arrived at the delivery location.
  static Future<void> markReachedCustomer(String orderId) => _updateMyActiveOrder(
    orderId,
    requirePriorCheckpoint: 'pickedUp',
    skipIfFieldTrue: 'reachedCustomer',
    data: {
      'reachedCustomer': true,
      'reachedCustomerAt': FieldValue.serverTimestamp(),
    },
  );

  // ── Update editable profile fields (name / phone / area) ──
  static Future<void> updateProfile({
    required String name,
    required String phone,
    required String area,
  }) async {
    await _db.collection('delivery_users').doc(uid).set({
      'name': name,
      'phone': phone,
      'area': area,
      'profileUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _syncDirectory({'name': name, 'area': area});
    // Keep the FirebaseAuth display name roughly in sync.
    try { await _auth.currentUser?.updateDisplayName(name); } catch (_) {}
  }

  // ✅ NEW — save/update the partner's bank details for weekly manual payout
  static Future<void> updateBankDetails({
    required String accountNumber,
    required String ifscCode,
    required String accountHolderName,
  }) async {
    await _db.collection('delivery_users').doc(uid).set({
      'bankAccountNumber': accountNumber,
      'bankIfscCode': ifscCode,
      'bankAccountHolderName': accountHolderName,
    }, SetOptions(merge: true));
  }

  // ✅ NEW — delivered orders for this partner, used to compute the
  // weekly earnings summary (grouped client-side by ISO week).
  static Stream<List<DeliveryOrder>> getDeliveredOrdersForEarnings() {
    return _db.collection('orders')
        .where('assignedPartnerId', isEqualTo: uid)
        .where('status', isEqualTo: 4)
        .snapshots()
        .map((snap) => snap.docs
        .map((d) => _safeParse(d.data(), d.id))
        .whereType<DeliveryOrder>()
        .toList());
  }

  // ── Reject order — return it to the available pool. Atomic: the order
  //    reset and the partner's rejection counter move together, and only
  //    if the order is still this partner's and still out for delivery.
  static Future<void> rejectOrder(String orderId, String reason) async {
    final docId = orderId.replaceAll('#', '');
    if (docId.isEmpty) throw OrderStateException('Missing order id.');
    final orderRef = _db.collection('orders').doc(docId);
    final partnerRef = _db.collection('delivery_users').doc(uid);

    await _db.runTransaction((txn) async {
      final snap = await txn.get(orderRef);
      if (!snap.exists) throw OrderStateException('Order not found.');
      final d = snap.data() as Map<String, dynamic>;
      if ((d['assignedPartnerId'] ?? '').toString() != uid) {
        throw OrderStateException('This order is not assigned to you.');
      }
      if ((d['status'] ?? 0) != 3) {
        throw OrderStateException('This order can no longer be rejected.');
      }
      txn.update(orderRef, {
        'assignedPartnerId': '',
        'assignedPartnerName': '',
        'assignedPartnerPhone': '',
        'status': 2,
        'statusLabel': 'Ready for Pickup',
        'lastRejectedBy': uid,
        'lastRejectedReason': reason,
        'rejectedAt': FieldValue.serverTimestamp(),
      });
      txn.update(partnerRef, {'totalRejections': FieldValue.increment(1)});
    });
  }

  // ── Mark delivered (status 4). Atomic + idempotent: verifies the order
  //    is this partner's, out for delivery, and the customer checkpoint is
  //    reached; then flips status AND credits the delivery in one
  //    transaction. If the order is already delivered it returns without
  //    re-crediting — a double tap or a retry can't pay ₹40 twice.
  static Future<void> updateStatus(String orderId, int status) async {
    if (status != 4) {
      // The app only ever advances an order to Delivered from here.
      throw OrderStateException('Unsupported status transition.');
    }
    final docId = orderId.replaceAll('#', '');
    if (docId.isEmpty) throw OrderStateException('Missing order id.');
    final orderRef = _db.collection('orders').doc(docId);

    await _db.runTransaction((txn) async {
      final snap = await txn.get(orderRef);
      if (!snap.exists) throw OrderStateException('Order not found.');
      final d = snap.data() as Map<String, dynamic>;

      final currentStatus = (d['status'] ?? 0) as int;
      if (currentStatus == 4) return; // already delivered — no double credit
      if ((d['assignedPartnerId'] ?? '').toString() != uid) {
        throw OrderStateException('This order is not assigned to you.');
      }
      if (currentStatus != 3) {
        throw OrderStateException('This order is not out for delivery.');
      }
      if (d['reachedCustomer'] != true) {
        throw OrderStateException('Mark "reached customer" before delivering.');
      }

      txn.update(orderRef, {
        'status': 4,
        'statusLabel': DeliveryOrder.labelFor(4),
        'deliveredAt': FieldValue.serverTimestamp(),
      });
      // Earnings are credited server-side (Cloud Function
      // creditDeliveryPartnerOnOrderDelivered, triggered on this exact
      // status edge) — the client no longer writes totalDeliveries/
      // totalEarnings itself, so a modified app can't fake a payout.
    });
  }

  // ── Get online available partners (for transfer) ──
  static Future<List<PartnerModel>> getOnlinePartners() async {
    // Reads the public directory (name/area/isOnline only), never
    // delivery_users — that doc also carries every partner's bank account
    // number/IFSC/earnings, which this "pick a partner" list must never
    // expose to other partners.
    final snap = await _db
        .collection('delivery_partners_directory')
        .where('isOnline', isEqualTo: true)
        .get();
    return snap.docs
        .map((d) => PartnerModel.fromFirestore(d.data(), d.id))
        .where((p) => p.uid != uid) // exclude self
        .toList();
  }

  // ── Completed orders — same query as getDeliveredOrdersForEarnings();
  // kept as a thin alias (rather than a second copy of the filter) so the
  // two can never quietly drift apart if this logic changes later.
  static Stream<List<DeliveryOrder>> getCompletedOrders() =>
      getDeliveredOrdersForEarnings();

  // ── Login ──
  static Future<void> login(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
    final doc = await _db.collection('delivery_users').doc(uid).get();
    if (!doc.exists) {
      await _auth.signOut();
      throw Exception('Not a registered delivery user.');
    }
  }

  static Future<void> logout() => _auth.signOut();
  static bool get isLoggedIn => _auth.currentUser != null;

  // ── Send a password-reset email ──
  static Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());
}

/// Thrown by [DeliveryService.acceptOrder] when the order was already
/// claimed by another delivery partner before this partner's transaction
/// could commit — i.e. they lost the race.
class OrderAlreadyTakenException implements Exception {
  final String message;
  OrderAlreadyTakenException(this.message);
  @override
  String toString() => message;
}

// ✅ NEW — thrown when a partner tries to accept a new order while already
// at the concurrent-order limit.
class MaxActiveOrdersException implements Exception {
  final String message;
  MaxActiveOrdersException(this.message);
  @override
  String toString() => message;
}

/// Thrown by the order-mutation helpers when the order isn't in a state
/// this partner is allowed to change (not theirs, wrong status, checkpoint
/// out of order, already delivered). Message is safe to show the user.
class OrderStateException implements Exception {
  final String message;
  OrderStateException(this.message);
  @override
  String toString() => message;
}