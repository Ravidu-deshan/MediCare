import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Background messages are displayed automatically by the FCM SDK.
  // No extra work needed here unless you need to update local state.
}

class FcmService {
  FcmService._();

  static final _messaging = FirebaseMessaging.instance;
  static final _db        = FirebaseFirestore.instance;

  static Future<void> init() async {
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Keep token fresh — re-save whenever FCM rotates it
    _messaging.onTokenRefresh.listen((token) {
      // uid not available here; token will be saved on next login or by dashboard
    });
  }

  /// Save the FCM token for [uid] to Firestore.
  /// Call this right after a successful sign-in.
  static Future<void> saveFcmToken(String uid) async {
    try {
      final token = await _messaging.getToken();
      if (token == null || token.isEmpty) return;
      await _db.collection('users').doc(uid).update({'fcmToken': token});
    } catch (_) {}
  }
}
