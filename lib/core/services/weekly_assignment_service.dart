import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/weekly_assignment_model.dart' show WeeklyAssignment;
import '../models/partner_model.dart';

class WeeklyAssignmentService {
  static final _db   = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;
  static String get uid => _auth.currentUser?.uid ?? '';

  // New subcollection path
  static CollectionReference get _newCol =>
      _db.collection('subscriptions').doc('weekly_assignments').collection('documents');

  // Old flat collection path
  static CollectionReference get _oldCol =>
      _db.collection('weekly_assignments');

  // Statuses that mean "this assignment is over / not mine any more" — the
  // ONLY reason to hide an assignment that carries my partnerId.
  static const _deadStatuses = {
    'cancelled', 'canceled', 'rejected', 'declined', 'transferred', 'removed',
    'deleted', 'expired', 'inactive',
  };

  static bool _isMine(String docPartnerId, String status) =>
      docPartnerId == uid && !_deadStatuses.contains(status.toLowerCase());

  static bool _isUnclaimed(String docPartnerId, String status) =>
      docPartnerId.isEmpty &&
      const {'pending_assignment', 'pending', 'unassigned', 'open', 'available'}
          .contains(status.toLowerCase());

  // ── My assignments — fetch from BOTH old and new paths ──
  //
  // A subscription assignment must show for the partner it belongs to
  // *whatever* status string the admin used ('active', 'assigned',
  // 'ongoing', 'in_progress', …) — the old code only accepted the literal
  // strings 'active'/'completed', so an assignment written with any other
  // label (and its food/customer details) never appeared. It now hides an
  // assignment only when the status is explicitly a "dead" one.
  static Stream<List<WeeklyAssignment>> getMyAssignments() {
    return _newCol.snapshots().asyncMap((newSnap) async {
      // Old flat collection — every doc with my partnerId (single-field
      // index, no composite needed); dead ones filtered in memory.
      final oldSnap =
          await _oldCol.where('partnerId', isEqualTo: uid).get();

      final Map<String, WeeklyAssignment> seen = {};

      void add(Map<String, dynamic> data, String fallbackId) {
        final a = WeeklyAssignment.fromFirestore(data, fallbackId);
        seen[a.id.isEmpty ? fallbackId : a.id] = a;
      }

      for (final doc in oldSnap.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final status = (data['status'] ?? '').toString();
        if (!_deadStatuses.contains(status.toLowerCase())) {
          add(data, doc.id);
        }
      }

      // New sub-collection — filter by partnerId in memory.
      for (final doc in newSnap.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final docPartnerId = (data['partnerId'] ?? '').toString();
        final status = (data['status'] ?? '').toString();
        if (_isMine(docPartnerId, status) ||
            _isUnclaimed(docPartnerId, status)) {
          add(data, doc.id);
        }
      }

      final list = seen.values.toList()
        ..sort((a, b) => b.weekStart.compareTo(a.weekStart));
      return list;
    });
  }

  // ── Get correct collection ref for an assignment ──
  static Future<DocumentReference> _getDocRef(String assignmentId) async {
    // Check new path first
    final newDoc = await _newCol.doc(assignmentId).get();
    if (newDoc.exists) return _newCol.doc(assignmentId);
    // Fall back to old path
    return _oldCol.doc(assignmentId);
  }

  // ── Accept a pending (unclaimed) assignment ──
  // ✅ NEW — this is what actually resolves "assigned food/details not
  // showing": a pending_assignment record now shows up for every partner
  // (see getMyAssignments() above), and this is how one of them claims it.
  // Mirrors DeliveryService.acceptOrder() for regular orders.
  static Future<void> acceptAssignment(String assignmentId) async {
    final partnerDoc = await _db.collection('delivery_users').doc(uid).get();
    final partnerName = partnerDoc.data()?['name'] ?? '';
    final ref = await _getDocRef(assignmentId);
    await ref.update({
      'partnerId': uid,
      'partnerName': partnerName,
      'status': 'active',
    });
  }

  // ── Re-fetch a single assignment (used to refresh the detail screen
  //    after marking a day delivered/missed) ──
  static Future<WeeklyAssignment?> getAssignmentById(String assignmentId) async {
    final ref = await _getDocRef(assignmentId);
    final doc = await ref.get();
    if (!doc.exists) return null;
    return WeeklyAssignment.fromFirestore(
        doc.data() as Map<String, dynamic>, doc.id);
  }

  // ── Mark delivered ──
  // Runs in a transaction against a FRESH read of the assignment so a
  // double tap / stale screen / second device can't flip the same day
  // twice. Earnings are credited server-side (Cloud Function
  // creditWeeklyDeliveryFlat/Nested, triggered on this exact day-status
  // edge) — the client no longer writes totalDeliveries/totalEarnings
  // itself, so a modified app can't fake a payout.
  static Future<void> markDelivered(WeeklyAssignment assignment, String date) async {
    final ref = await _getDocRef(assignment.id);

    await _db.runTransaction((txn) async {
      final snap = await txn.get(ref);
      if (!snap.exists) return;
      final data = snap.data() as Map<String, dynamic>;
      final days = (data['dailyDeliveries'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final idx = days.indexWhere((d) => d['date'] == date);
      if (idx == -1) return;
      if (days[idx]['status'] == 'delivered') return; // already — no re-credit

      days[idx] = {
        ...days[idx],
        'status': 'delivered',
        'deliveredAt': DateTime.now().toIso8601String(),
      };
      final allDone = days.every((d) => d['status'] == 'delivered');

      txn.update(ref, {
        'dailyDeliveries': days,
        if (allDone) 'status': 'completed',
      });
    });
  }

  // ── Mark missed ──
  static Future<void> markMissed(WeeklyAssignment assignment, String date, String reason) async {
    final deliveries = assignment.dailyDeliveries.map((d) {
      if (d.date == date) {
        return {...d.toMap(), 'status': 'missed', 'note': reason};
      }
      return d.toMap();
    }).toList();

    final ref = await _getDocRef(assignment.id);
    await ref.update({'dailyDeliveries': deliveries});
  }

  // ── Transfer ──
  static Future<void> transferAssignment(
      String assignmentId, String toPartnerId, String toPartnerName) async {
    final ref = await _getDocRef(assignmentId);
    await ref.update({
      'partnerId':       toPartnerId,
      'partnerName':     toPartnerName,
      'transferredFrom': uid,
      'transferredAt':   FieldValue.serverTimestamp(),
      'status':          'active',
    });
  }

  // ── Completed history ──
  static Stream<List<WeeklyAssignment>> getCompletedAssignments() {
    return _oldCol
        .where('partnerId', isEqualTo: uid)
        .where('status', isEqualTo: 'completed')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => WeeklyAssignment.fromFirestore(
                d.data() as Map<String, dynamic>, d.id))
            .toList());
  }

  // ── Online partners ──
  static Future<List<PartnerModel>> getOnlinePartners() async {
    final snap = await _db
        .collection('delivery_users')
        .where('isOnline', isEqualTo: true)
        .get();
    return snap.docs
        .map((d) => PartnerModel.fromFirestore(d.data(), d.id))
        .where((p) => p.uid != uid)
        .toList();
  }
}