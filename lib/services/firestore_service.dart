import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/order_model.dart';

class FirestoreService {
  static final _db = FirebaseFirestore.instance;

  // ── Users ─────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>?> getUserDoc(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    return doc.data();
  }

  static Future<void> updateUserDoc(String uid, Map<String, dynamic> data) {
    return _db.collection('users').doc(uid).set(data, SetOptions(merge: true));
  }

  // ── Medications ───────────────────────────────────────────────────────────

  static Future<String> addMedication({
    required String userId,
    required String medicineName,
    required String dosage,
    required String frequency,
    required String time,
    required List<String> days,
    String notes = '',
  }) async {
    final ref = await _db.collection('medications').add({
      'userId': userId,
      'medicineName': medicineName,
      'dosage': dosage,
      'frequency': frequency,
      'time': time,
      'days': days,
      'notes': notes,
      'isActive': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  static Stream<QuerySnapshot> medicationsStream(String userId) {
    return _db
        .collection('medications')
        .where('userId', isEqualTo: userId)
        .where('isActive', isEqualTo: true)
        .snapshots();
  }

  static Future<List<QueryDocumentSnapshot>> getMedications(String userId) async {
    final snap = await _db
        .collection('medications')
        .where('userId', isEqualTo: userId)
        .where('isActive', isEqualTo: true)
        .get();
    return snap.docs;
  }

  static Future<void> deleteMedication(String docId) {
    return _db.collection('medications').doc(docId).update({'isActive': false});
  }

  static Future<void> updateMedication(String docId, Map<String, dynamic> data) {
    return _db.collection('medications').doc(docId).update({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ── Intake Logs ───────────────────────────────────────────────────────────

  static Future<void> logIntake({
    required String userId,
    required String medicationId,
    required String scheduledTime,
    String status = 'taken',
  }) {
    return _db.collection('intake_logs').add({
      'userId': userId,
      'medicationId': medicationId,
      'scheduledTime': scheduledTime,
      'status': status,
      'takenAt': FieldValue.serverTimestamp(),
    });
  }

  /// Returns the set of medicationIds already logged as taken today.
  static Future<Set<String>> getTodayTakenMedicationIds(String userId) async {
    final now   = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end   = start.add(const Duration(days: 1));

    final snap = await _db
        .collection('intake_logs')
        .where('userId', isEqualTo: userId)
        .where('takenAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('takenAt', isLessThan: Timestamp.fromDate(end))
        .get();

    return snap.docs
        .map((d) => (d.data()['medicationId'] as String?) ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  // ── Pharmacy ──────────────────────────────────────────────────────────────

  static Future<void> setPharmacyOnline(String uid, bool online) {
    return _db.collection('users').doc(uid).set(
      {'isOnline': online},
      SetOptions(merge: true),
    );
  }

  static Stream<QuerySnapshot> onlinePharmaciesStream() {
    // Single-field filter only — avoids needing a composite index.
    // The UI filters out non-pharmacy docs via the 'role' field client-side.
    return _db
        .collection('users')
        .where('role', isEqualTo: 'pharmacy')
        .snapshots();
  }

  // ── Orders ────────────────────────────────────────────────────────────────

  static Future<String> createOrder({
    required String patientId,
    required String patientName,
    required String pharmacyId,
    required String pharmacyName,
    required String prescriptionUrl,
    List<String> prescriptionUrls = const [],
    String? notes,
    String? deliveryAddress,
    String? patientPhone,
    double? patientLat,
    double? patientLng,
  }) async {
    final allUrls = prescriptionUrls.isEmpty
        ? (prescriptionUrl.isNotEmpty ? [prescriptionUrl] : <String>[])
        : prescriptionUrls;
    final ref = await _db.collection('orders').add({
      'patientId':           patientId,
      'patientName':         patientName,
      'pharmacyId':          pharmacyId,
      'pharmacyName':        pharmacyName,
      'prescriptionUrl':     prescriptionUrl,
      'prescriptionUrls':    allUrls,
      'status':              'pending',
      'notes':               notes ?? '',
      'deliveryAddress':     deliveryAddress ?? '',
      'patientPhone':        patientPhone ?? '',
      'dismissedByPharmacy': false,
      'pickedUp':            false,
      if (patientLat != null) 'patientLat': patientLat,
      if (patientLng != null) 'patientLng': patientLng,
      'createdAt':           FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  /// Delivery agent tapped "Picked Up from Pharmacy".
  static Future<void> markPickedUp(String orderId) {
    return _db.collection('orders').doc(orderId).update({
      'pickedUp':  true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Stream<List<OrderModel>> getOrdersForPatient(String patientId) {
    return _db
        .collection('orders')
        .where('patientId', isEqualTo: patientId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(OrderModel.fromDoc).toList());
  }

  static Stream<List<OrderModel>> getOrdersForPharmacy(String pharmacyId) {
    return _db
        .collection('orders')
        .where('pharmacyId', isEqualTo: pharmacyId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        // Filter out orders the pharmacy has archived/dismissed (client-side
        // to avoid composite-index issues with the bool field on old docs).
        .map((snap) => snap.docs
            .map(OrderModel.fromDoc)
            .where((o) => !o.dismissedByPharmacy)
            .toList());
  }

  static Stream<List<OrderModel>> getOrdersForDeliveryAgent(String agentId) {
    return _db
        .collection('orders')
        .where('deliveryAgentId', isEqualTo: agentId)
        .snapshots()
        .map((snap) => snap.docs.map(OrderModel.fromDoc).toList()
          ..retainWhere((o) =>
              o.status == OrderStatus.outForDelivery ||
              o.status == OrderStatus.readyForDelivery));
  }

  static Future<void> updateAgentLocation(
      String orderId, double lat, double lng) {
    return _db.collection('orders').doc(orderId).update({
      'agentLat': lat,
      'agentLng': lng,
      'agentUpdatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Stream<List<OrderModel>> getReadyOrdersStream() {
    return _db
        .collection('orders')
        .where('status', isEqualTo: 'readyForDelivery')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(OrderModel.fromDoc).toList());
  }

  static Future<void> updateOrderStatus(String orderId, String status) {
    return _db.collection('orders').doc(orderId).update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> updateOrderWithAmount(
      String orderId, double amount, String status, {String? notes}) {
    return _db.collection('orders').doc(orderId).update({
      'totalAmount': amount,
      'status': status,
      if (notes != null && notes.isNotEmpty) 'pharmacyNotes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> cancelOrder(String orderId) {
    return _db.collection('orders').doc(orderId).update({
      'status': 'cancelled',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Pharmacy sends per-medicine availability list + total to patient.
  static Future<void> sendMedicineListToPatient({
    required String orderId,
    required List<Map<String, dynamic>> medicineList,
    required double totalAmount,
    String pharmacyNotes = '',
  }) {
    return _db.collection('orders').doc(orderId).update({
      'medicineList':  medicineList,
      'totalAmount':   totalAmount,
      'status':        'awaitingPatientConfirmation',
      'pharmacyNotes': pharmacyNotes,
      'updatedAt':     FieldValue.serverTimestamp(),
    });
  }

  /// Patient rejects the medicine list — they can try another pharmacy.
  static Future<void> rejectOrder(String orderId) {
    return _db.collection('orders').doc(orderId).update({
      'status':    'rejectedByPatient',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Delivery agent physically drops off the package.
  /// Status moves to awaitingPatientReceipt until the patient confirms.
  static Future<void> markOrderDeliveredByAgent(String orderId) {
    return _db.collection('orders').doc(orderId).update({
      'status':           'awaitingPatientReceipt',
      'agentDeliveredAt': FieldValue.serverTimestamp(),
      'updatedAt':        FieldValue.serverTimestamp(),
    });
  }

  /// Patient confirms they received their medicines → order is fully delivered.
  static Future<void> confirmReceipt(String orderId) {
    return _db.collection('orders').doc(orderId).update({
      'status':                    'delivered',
      'patientReceiptConfirmedAt': FieldValue.serverTimestamp(),
      'updatedAt':                 FieldValue.serverTimestamp(),
    });
  }

  static Future<void> assignDeliveryAgent(
      String orderId, String agentName, String agentId) async {
    // Fetch pharmacy location to embed in order for agent navigation
    final orderDoc = await _db.collection('orders').doc(orderId).get();
    final pharmacyId = orderDoc.data()?['pharmacyId'] as String?;

    Map<String, dynamic> extra = {};
    if (pharmacyId != null && pharmacyId.isNotEmpty) {
      final pharmDoc = await _db.collection('users').doc(pharmacyId).get();
      final pharmData = pharmDoc.data();
      if (pharmData != null) {
        final lat = (pharmData['latitude']  as num?)?.toDouble();
        final lng = (pharmData['longitude'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          extra = {'pharmacyLat': lat, 'pharmacyLng': lng};
        }
      }
    }

    return _db.collection('orders').doc(orderId).update({
      'deliveryAgentName': agentName,
      'deliveryAgentId': agentId,
      'status': 'outForDelivery',
      'updatedAt': FieldValue.serverTimestamp(),
      ...extra,
    });
  }

  /// Pharmacy hides a completed/rejected order from their dashboard view.
  static Future<void> archiveOrderForPharmacy(String orderId) {
    return _db.collection('orders').doc(orderId).update({
      'dismissedByPharmacy': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Completed deliveries for an agent (awaitingPatientReceipt + delivered).
  static Stream<List<OrderModel>> getCompletedOrdersForAgent(String agentId) {
    return _db
        .collection('orders')
        .where('deliveryAgentId', isEqualTo: agentId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map(OrderModel.fromDoc)
          .where((o) =>
              o.status == OrderStatus.awaitingPatientReceipt ||
              o.status == OrderStatus.delivered)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  // ── Ratings ───────────────────────────────────────────────────────────────

  /// Submit a post-delivery rating from patient.
  static Future<void> submitRating({
    required String orderId,
    required String patientId,
    required String pharmacyId,
    String?        agentId,
    required int   pharmacyRating,
    int?           agentRating,
  }) {
    return _db.collection('ratings').doc(orderId).set({
      'orderId':        orderId,
      'patientId':      patientId,
      'pharmacyId':     pharmacyId,
      if (agentId != null && agentId.isNotEmpty) 'agentId': agentId,
      'pharmacyRating': pharmacyRating,
      if (agentRating != null) 'agentRating': agentRating,
      'createdAt':      FieldValue.serverTimestamp(),
    });
  }

  /// True if a rating already exists for [orderId].
  static Future<bool> hasRating(String orderId) async {
    final doc = await _db.collection('ratings').doc(orderId).get();
    return doc.exists;
  }

  /// Returns (avgRating, ratingCount) for a pharmacy.
  static Future<(double, int)> getPharmacyRatingStats(String pharmacyId) async {
    final snap = await _db
        .collection('ratings')
        .where('pharmacyId', isEqualTo: pharmacyId)
        .get();
    if (snap.docs.isEmpty) return (0.0, 0);
    final total = snap.docs.fold<double>(
        0,
        (sum, d) =>
            sum + ((d.data()['pharmacyRating'] as num?)?.toDouble() ?? 0));
    return (total / snap.docs.length, snap.docs.length);
  }

  // ── Achievements ──────────────────────────────────────────────────────────

  static Stream<DocumentSnapshot> achievementsStream(String uid) {
    return _db.collection('achievements').doc(uid).snapshots();
  }
}

// assignDeliveryAgent: fetches and embeds pharmacyLat and pharmacyLng into order
// Fix: replaced MapEntry type mismatch with direct data cast in assignDeliveryAgent
// assignDeliveryAgent: fetches and embeds pharmacyLat and pharmacyLng into order

// Fix: replaced MapEntry type mismatch with direct data cast in assignDeliveryAgent

// Ratings: submitRating, hasRating, getPharmacyRatingStats - post-delivery review system
