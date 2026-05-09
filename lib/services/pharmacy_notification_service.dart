import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

/// Listens to orders assigned to this pharmacy and fires local notifications
/// when a patient places an order, confirms, or rejects the medicine list.
class PharmacyNotificationService {
  static StreamSubscription<QuerySnapshot>? _sub;
  static const _prefKey = 'pharm_order_status_';

  /// Call this when a pharmacy logs in / dashboard loads.
  static Future<void> startListening(String pharmacyId) async {
    await _sub?.cancel();

    _sub = FirebaseFirestore.instance
        .collection('orders')
        .where('pharmacyId', isEqualTo: pharmacyId)
        .snapshots()
        .listen((snap) async {
      final prefs = await SharedPreferences.getInstance();

      for (final change in snap.docChanges) {
        final data        = change.doc.data() ?? {};
        final status      = data['status']      as String? ?? '';
        final patientName = data['patientName'] as String? ?? 'Patient';
        final savedKey    = '$_prefKey${change.doc.id}';

        if (change.type == DocumentChangeType.added) {
          await prefs.setString(savedKey, status);
          // Notify pharmacy only about genuinely new pending orders
          if (status == 'pending') {
            _fire(change.doc.id, 'pending', patientName);
          }
          continue;
        }

        if (change.type == DocumentChangeType.modified) {
          final oldStatus = prefs.getString(savedKey) ?? '';
          if (status != oldStatus && status.isNotEmpty) {
            await prefs.setString(savedKey, status);
            _fire(change.doc.id, status, patientName);
          }
        }
      }
    });
  }

  /// Call this when pharmacy signs out.
  static Future<void> stopListening() async {
    await _sub?.cancel();
    _sub = null;
  }

  static void _fire(String orderId, String status, String patient) {
    final id = orderId.length >= 8
        ? orderId.substring(0, 8).toUpperCase()
        : orderId.toUpperCase();

    String title, body;
    switch (status) {
      case 'pending':
        title = '🆕 New Prescription Order!';
        body  = '$patient sent you a prescription. Tap to review.';
        break;
      case 'confirmed':
        title = '✅ Order #$id Confirmed!';
        body  = '$patient accepted your medicine list. Pack it now!';
        break;
      case 'rejectedByPatient':
        title = '❌ Order #$id Rejected';
        body  = '$patient rejected the medicine list. Tap to revise or cancel.';
        break;
      case 'delivered':
        title = '🎉 Order #$id Complete!';
        body  = '$patient confirmed receipt. Order is fully closed.';
        break;
      default:
        return; // pharmacy doesn't need notifications for other transitions
    }

    NotificationService.showNow(
      id:    (orderId + status).hashCode.abs() % 99999,
      title: title,
      body:  body,
    );
  }
}
