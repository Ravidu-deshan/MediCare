import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

/// Listens to order status changes in real-time and fires local notifications
/// when the status of any order belonging to the current patient changes.
/// Works while the app is in the foreground or background (local notifications only).
class OrderNotificationService {
  static StreamSubscription<QuerySnapshot>? _sub;

  static const _prefKeyPrefix = 'order_status_';

  /// Call this when a patient logs in or the app resumes.
  /// [userId] — the authenticated patient's UID.
  static Future<void> startListening(String userId) async {
    await _sub?.cancel();

    _sub = FirebaseFirestore.instance
        .collection('orders')
        .where('patientId', isEqualTo: userId)
        .snapshots()
        .listen((snap) async {
      final prefs = await SharedPreferences.getInstance();

      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          // Store initial status — don't notify on first load
          final data   = change.doc.data() ?? {};
          final status = data['status'] as String? ?? '';
          await prefs.setString('$_prefKeyPrefix${change.doc.id}', status);
          continue;
        }

        if (change.type == DocumentChangeType.modified) {
          final data      = change.doc.data() ?? {};
          final newStatus = data['status'] as String? ?? '';
          final savedKey  = '$_prefKeyPrefix${change.doc.id}';
          final oldStatus = prefs.getString(savedKey) ?? '';

          if (newStatus != oldStatus && newStatus.isNotEmpty) {
            await prefs.setString(savedKey, newStatus);
            final pharmacy = data['pharmacyName'] as String? ?? 'Pharmacy';
            _fireNotification(change.doc.id, newStatus, pharmacy);
          }
        }
      }
    });
  }

  /// Stop listening — call on sign-out.
  static Future<void> stopListening() async {
    await _sub?.cancel();
    _sub = null;
  }

  static void _fireNotification(
      String orderId, String status, String pharmacyName) {
    final shortId = orderId.length >= 8 ? orderId.substring(0, 8).toUpperCase() : orderId.toUpperCase();

    String title;
    String body;

    switch (status) {
      case 'processing':
        title = 'Order Being Processed';
        body  = '$pharmacyName is reviewing your prescription #$shortId.';
        break;
      case 'awaitingPatientConfirmation':
        title = '⚠️ Review Medicine List';
        body  = '$pharmacyName sent you a medicine list for order #$shortId. Tap to review.';
        break;
      case 'confirmed':
        title = 'Order Confirmed ✓';
        body  = 'Your order #$shortId has been confirmed and is being packed.';
        break;
      case 'readyForDelivery':
        title = 'Order Ready for Pickup';
        body  = 'Order #$shortId is packed and waiting for a delivery agent.';
        break;
      case 'outForDelivery':
        title = '🚴 Out for Delivery!';
        body  = 'Your medicines (#$shortId) are on the way. Tap to track live.';
        break;
      case 'rejectedByPatient':
        title = 'Order Rejected';
        body  = 'Order #$shortId was rejected. Try another pharmacy from the app.';
        break;
      case 'awaitingPatientReceipt':
        title = '📦 Medicines Delivered!';
        body  = 'Your medicines (#$shortId) have arrived. Please confirm receipt in the app.';
        break;
      case 'delivered':
        title = '✅ Order Complete!';
        body  = 'Order #$shortId is fully delivered. Thank you for using MediCare!';
        break;
      case 'cancelled':
        title = 'Order Cancelled';
        body  = 'Order #$shortId from $pharmacyName has been cancelled.';
        break;
      default:
        return; // Unknown status — skip
    }

    // Use a stable notification ID derived from the order ID + status
    final notifId = (orderId + status).hashCode.abs() % 99999;
    NotificationService.showNow(id: notifId, title: title, body: body);
  }
}
