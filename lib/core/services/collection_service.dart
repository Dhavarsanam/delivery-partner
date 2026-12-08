import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/collection_model.dart';
import '../models/weekly_assignment_model.dart';

class CollectionService {
  static final _db   = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;
  static String get uid => _auth.currentUser?.uid ?? '';

  /// Thrown when a collection has already been recorded for this
  /// assignment (guards against a double tap creating two cash records).
  static Future<void> recordCollection({
    required WeeklyAssignment assignment,
    required String planType,
    required double amount,
  }) async {
    if (amount <= 0) {
      throw CollectionException('Collection amount must be greater than zero.');
    }
    // Dedupe: one collection per assignment. `subscription_collections`
    // documents use a random id, so without this a second submit would
    // create a second record and double-count `totalCollections`.
    if (await isAlreadyCollected(assignment.id)) {
      throw CollectionException('Payment for this week was already collected.');
    }

    final partnerSnap = await _db.collection('delivery_users').doc(uid).get();
    final partnerName = partnerSnap.data()?['name'] ?? 'Partner';

    final docId = 'COL${DateTime.now().millisecondsSinceEpoch}';

    final collection = SubscriptionCollection(
      id:             docId,
      partnerId:      uid,
      partnerName:    partnerName,
      subscriptionId: assignment.subscriptionId,
      assignmentId:   assignment.id,
      customerName:   assignment.customerName,
      customerPhone:  assignment.customerPhone,
      mealType:       assignment.mealType,
      planTitle:      assignment.planTitle,
      planType:       planType,
      amount:         amount,
      status:         'collected',
      collectedAt:    DateTime.now(),
      weekStart:      assignment.weekStart,
      weekEnd:        assignment.weekEnd,
    );

    // Save to subscription_collections
    await _db.collection('subscription_collections').doc(docId).set(collection.toMap());

    // Also update the correct user subscription collection
    // weekly_subscriptions or monthly_subscriptions
    final userCollectionName = planType == 'Monthly'
        ? 'monthly_subscriptions'
        : 'weekly_subscriptions';

    if (assignment.subscriptionId.isNotEmpty) {
      await _db
          .collection(userCollectionName)
          .doc(assignment.subscriptionId)
          .update({
        'lastCollectedAt': FieldValue.serverTimestamp(),
        'lastCollectedAmount': amount,
        'lastCollectedBy': partnerName,
      }).catchError((_) {}); // Ignore if subscription doc doesn't exist
    }

    // Mark assignment as payment collected. The assignment doc can live in
    // either the new subcollection or the old flat `weekly_assignments`
    // collection — try the new path first, fall back to the old one, and
    // never let this step fail the whole collection (the money is already
    // recorded above and the partner totals are updated below).
    final flag = {
      'paymentCollected': true,
      'paymentCollectedAt': FieldValue.serverTimestamp(),
    };
    try {
      final newRef = _db
          .collection('subscriptions')
          .doc('weekly_assignments')
          .collection('documents')
          .doc(assignment.id);
      if ((await newRef.get()).exists) {
        await newRef.update(flag);
      } else {
        await _db.collection('weekly_assignments').doc(assignment.id).update(flag);
      }
    } catch (_) {
      // Assignment doc not found in either path — non-fatal.
    }

    // Partner totals (totalCollections/collectionCount) are credited
    // server-side (Cloud Function creditDeliveryPartnerOnCollectionRecorded,
    // triggered on this doc's creation above) — not written by the client.
  }

  // ── Get my collections — NO orderBy to avoid composite index ──
  static Stream<List<SubscriptionCollection>> getMyCollections() {
    return _db
        .collection('subscription_collections')
        .where('partnerId', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => SubscriptionCollection.fromFirestore(d.data()))
          .toList();
      // Sort in memory — no index needed
      list.sort((a, b) => b.collectedAt.compareTo(a.collectedAt));
      return list;
    });
  }

  // ── This month's collections ──
  static Stream<List<SubscriptionCollection>> getThisMonthCollections() {
    return getMyCollections().map((list) {
      final now = DateTime.now();
      return list.where((c) =>
      c.collectedAt.month == now.month &&
          c.collectedAt.year == now.year).toList();
    });
  }

  // ── Check if already collected ──
  static Future<bool> isAlreadyCollected(String assignmentId) async {
    final snap = await _db
        .collection('subscription_collections')
        .where('assignmentId', isEqualTo: assignmentId)
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  // ── Total collections this month ──
  static Future<double> getThisMonthTotal() async {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1).toIso8601String();
    final snap = await _db
        .collection('subscription_collections')
        .where('partnerId', isEqualTo: uid)
        .where('collectedAt', isGreaterThanOrEqualTo: monthStart)
        .get();
    return snap.docs.fold<double>(0.0, (total, d) {
      final data = d.data();
      return total + ((data['amount'] ?? 0) as num).toDouble();
    });
  }
}

/// Thrown by [CollectionService.recordCollection] for a business-rule
/// failure (already collected, non-positive amount). Message is safe to
/// show the user.
class CollectionException implements Exception {
  final String message;
  CollectionException(this.message);
  @override
  String toString() => message;
}