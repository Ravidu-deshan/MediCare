import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

/// Listens for orders that become ready for delivery and notifies the agent.
/// Works while the app is in the foreground or background.
class AgentNotificationService {
  static StreamSubscription<QuerySnapshot>? _sub;
  static const _seenPref = 'agent_seen_order_';

  /// Call this when an agent logs in / dashboard loads.
  static Future<void> startListening() async {
    await _sub?.cancel();

    _sub = FirebaseFirestore.instance
        .collection('orders')
        .where('status', isEqualTo: 'readyForDelivery')
        .snapshots()
        .listen((snap) async {
      final prefs = await SharedPreferences.getInstance();

      for (final change in snap.docChanges) {
        // Only fire on newly-available orders
        if (change.type != DocumentChangeType.added) continue;

        final key = '$_seenPref${change.doc.id}';
        if (prefs.getBool(key) == true) continue; // already notified
        await prefs.setBool(key, true);

        final data        = change.doc.data() ?? {};
        final patientName = data['patientName']     as String? ?? 'Patient';
        final address     = data['deliveryAddress'] as String? ?? '';
        final short       = change.doc.id.length >= 8
            ? change.doc.id.substring(0, 8).toUpperCase()
            : change.doc.id.toUpperCase();

        NotificationService.showNow(
          id:    change.doc.id.hashCode.abs() % 99999,
          title: '📦 New Delivery Available!',
          body:  'Order #$short for $patientName'
              '${address.isNotEmpty ? " → $address" : ""}. Tap to accept!',
        );
      }
    });
  }

  /// Call this when agent signs out.
  static Future<void> stopListening() async {
    await _sub?.cancel();
    _sub = null;
  }
}
