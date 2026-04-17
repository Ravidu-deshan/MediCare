import 'package:cloud_firestore/cloud_firestore.dart';

class GamificationService {
  static final _db = FirebaseFirestore.instance;
  static const int pointsPerDose   = 10;
  static const int bonusAllDayDone = 20;

  static Future<void> onMedicationTaken({
    required String userId,
    required bool allMedsTakenToday,
  }) async {
    final ref  = _db.collection('achievements').doc(userId);
    final doc  = await ref.get();
    final data = doc.data() ?? {};
    final currentPoints  = (data['totalPoints'] ?? 0) as int;
    final currentStreak  = (data['streakDays']  ?? 0) as int;
    final lastTaken      = (data['lastTakenAt'] as Timestamp?)?.toDate();
    final existingBadges = List<Map<String, dynamic>>.from(data['badges'] ?? []);

    int earned = pointsPerDose;
    if (allMedsTakenToday) earned += bonusAllDayDone;
    final newPoints = currentPoints + earned;

    final now = DateTime.now();
    int newStreak = currentStreak;
    if (allMedsTakenToday) {
      if (lastTaken == null) {
        newStreak = 1;
      } else {
        final lastDay = DateTime(lastTaken.year, lastTaken.month, lastTaken.day);
        final today   = DateTime(now.year,       now.month,       now.day);
        final diff    = today.difference(lastDay).inDays;
        // Continuing streak (took yesterday) or same day (multiple meds)
        newStreak = (diff == 1) ? currentStreak + 1 : (diff == 0 ? currentStreak : 1);
      }
    }

    final ids = existingBadges.map((b) => b['badgeId'] as String).toSet();
    void check(String id, bool cond) {
      if (cond && !ids.contains(id)) {
        existingBadges.add({'badgeId': id, 'earnedAt': DateTime.now().toIso8601String()});
        ids.add(id);
      }
    }
    check('bronze_star',     newPoints >= 50);
    check('silver_achiever', newPoints >= 150);
    check('gold_star',       newPoints >= 300);
    check('weekly_streak',   newStreak >= 7);
    check('discount_coupon', newPoints >= 500);

    // Calculate real monthly adherence
    final adherence = await _calculateMonthlyAdherence(userId);

    await ref.set({
      'userId':           userId,
      'totalPoints':      newPoints,
      'streakDays':       newStreak,
      'badges':           existingBadges,
      'adherencePercent': adherence,
      'lastTakenAt':      FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Calculates what % of days this month the patient took at least one medication.
  /// Formula: days with ≥1 intake_log entry ÷ days elapsed this month × 100
  static Future<double> _calculateMonthlyAdherence(String userId) async {
    try {
      final now        = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final today      = DateTime(now.year, now.month, now.day);
      final daysElapsed = today.difference(monthStart).inDays + 1; // inclusive

      if (daysElapsed <= 0) return 0.0;

      final snap = await _db
          .collection('intake_logs')
          .where('userId', isEqualTo: userId)
          .where('takenAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart))
          .where('takenAt',
              isLessThanOrEqualTo:
                  Timestamp.fromDate(today.add(const Duration(days: 1))))
          .get();

      // Count distinct calendar days with at least one entry
      final takenDays = <int>{};
      for (final doc in snap.docs) {
        final ts = doc.data()['takenAt'];
        if (ts != null) {
          final dt = (ts as Timestamp).toDate();
          takenDays.add(dt.day);
        }
      }

      return (takenDays.length / daysElapsed * 100).clamp(0.0, 100.0);
    } catch (_) {
      return 0.0;
    }
  }
}

// Fix: FieldValue.serverTimestamp not supported inside Firestore arrays
// Fix: FieldValue.serverTimestamp not supported inside Firestore arrays
