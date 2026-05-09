import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../services/app_localizations.dart';
import '../../services/firestore_service.dart';
import '../../services/gamification_service.dart';
import '../../services/notification_service.dart';
import '../../services/order_notification_service.dart';
import 'medication_list_screen.dart';
import 'patient_orders_screen.dart';
import 'progress_rewards_screen.dart';
import 'profile_screen.dart';

class PatientDashboardScreen extends StatefulWidget {
  const PatientDashboardScreen({super.key});
  @override
  State<PatientDashboardScreen> createState() => _PatientDashboardScreenState();
}

class _PatientDashboardScreenState extends State<PatientDashboardScreen> {
  int     _tab      = 0;
  String  _userName = '';
  int     _streak   = 0;
  int     _points   = 0;
  double  _adherence = 0;
  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAlarmPermission());
    _startOrderNotifications();
  }

  Future<void> _startOrderNotifications() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await OrderNotificationService.startListening(uid);
    }
  }

  @override
  void dispose() {
    OrderNotificationService.stopListening();
    super.dispose();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final achDoc  = await FirebaseFirestore.instance.collection('achievements').doc(uid).get();
      if (mounted) {
        setState(() {
          _userName  = userDoc.data()?['name'] ?? '';
          _streak    = achDoc.data()?['streakDays'] ?? 0;
          _points    = achDoc.data()?['totalPoints'] ?? 0;
          _adherence = (achDoc.data()?['adherencePercent'] ?? 0.0).toDouble();
        });
      }
    } catch (_) {}
  }

  Future<void> _checkAlarmPermission() async {
    final ok = await NotificationService.canScheduleExactAlarms();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Enable exact alarms so medication reminders work'),
        backgroundColor: Colors.orange.shade700,
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Enable Now',
          textColor: Colors.white,
          onPressed: () => NotificationService.openAlarmPermissionSettings(),
        ),
      ));
    }
  }

  Future<void> _signOut() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cached_role_$uid');
    }
    await OrderNotificationService.stopListening();
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.roleSelection);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('MediCare'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: _signOut),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _TodayTab(
            userName: _userName,
            streak: _streak,
            points: _points,
            adherence: _adherence,
            onRefresh: _load,
            onSwitchTab: (i) => setState(() => _tab = i),
          ),
          const MedicationListScreen(),
          const PatientOrdersScreen(),
          const ProgressRewardsScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.medication_outlined), selectedIcon: Icon(Icons.medication), label: 'Medicines'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.star_outline), selectedIcon: Icon(Icons.star), label: 'Progress'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

// ── Today Tab ─────────────────────────────────────────────────────────────────
class _TodayTab extends StatelessWidget {
  final String userName;
  final int    streak;
  final int    points;
  final double adherence;
  final VoidCallback onRefresh;
  final ValueChanged<int> onSwitchTab;

  const _TodayTab({
    required this.userName,
    required this.streak,
    required this.points,
    required this.adherence,
    required this.onRefresh,
    required this.onSwitchTab,
  });

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Greeting
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              CircleAvatar(
                backgroundColor: Colors.white,
                radius: 28,
                child: Text(
                  userName.isNotEmpty ? userName[0].toUpperCase() : 'P',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.primary),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hello, ${userName.isNotEmpty ? userName : 'Patient'}!',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const Text("Here's your health summary",
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),

          // Stats row
          Row(children: [
            _StatCard(AppLocalizations.t('dashboard_streak'), '$streak days', Icons.local_fire_department, AppColors.streak),
            const SizedBox(width: 12),
            _StatCard(AppLocalizations.t('dashboard_points'), '$points pts', Icons.star, AppColors.gold),
            const SizedBox(width: 12),
            _StatCard(AppLocalizations.t('dashboard_adherence'), '${adherence.toStringAsFixed(0)}%', Icons.check_circle, AppColors.primary),
          ]),
          const SizedBox(height: 20),

          // Today's medications
          Text(AppLocalizations.t('dashboard_todays_meds'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _TodayMedications(uid: uid),
          const SizedBox(height: 20),

          // ── Order medicines banner ─────────────────────────────────────
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, AppRoutes.pharmacyMap),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.pharmacyRole, Color(0xFF1565C0)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(
                    color: AppColors.pharmacyRole.withOpacity(0.3),
                    blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: Row(children: [
                Container(
                  width: 50, height: 50,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.local_pharmacy_rounded,
                      color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Order Medicines',
                        style: TextStyle(color: Colors.white, fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text('Find pharmacy • Upload prescription • Track delivery',
                        style: TextStyle(color: Colors.white70, fontSize: 11)),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 26),
              ]),
            ),
          ),
          const SizedBox(height: 20),

          // Quick actions
          Text(AppLocalizations.t('dashboard_quick_actions'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(children: [
            _QuickAction(
              icon: Icons.add_circle_outline,
              label: AppLocalizations.t('dashboard_action_add_med'),
              color: AppColors.primary,
              onTap: () => Navigator.pushNamed(context, AppRoutes.addMedication),
            ),
            const SizedBox(width: 12),
            _QuickAction(
              icon: Icons.receipt_long_outlined,
              label: AppLocalizations.t('dashboard_action_my_orders'),
              color: AppColors.pharmacyRole,
              onTap: () => onSwitchTab(2),
            ),
          ]),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            Text(label,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center),
          ]),
        ),
      );
}

class _TodayMedications extends StatelessWidget {
  final String uid;
  const _TodayMedications({required this.uid});

  String _todayAbbr() {
    const days = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    return days[DateTime.now().weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    final today = _todayAbbr();
    return StreamBuilder<QuerySnapshot>(
      stream: FirestoreService.medicationsStream(uid),
      builder: (ctx, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs.where((d) {
          final data = d.data() as Map<String, dynamic>;
          final days = List<String>.from(data['days'] ?? []);
          return days.contains(today) || days.isEmpty;
        }).toList();

        if (docs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(AppLocalizations.t('dashboard_no_meds'),
                  style: const TextStyle(color: AppColors.textSecondary)),
            ),
          );
        }

        return Column(
          children: docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return _MedTile(
              name: data['medicineName'] ?? '',
              dosage: data['dosage'] ?? '',
              time: data['time'] ?? '',
              docId: doc.id,
              uid: uid,
            );
          }).toList(),
        );
      },
    );
  }
}

class _MedTile extends StatefulWidget {
  final String name;
  final String dosage;
  final String time;
  final String docId;
  final String uid;
  const _MedTile({required this.name, required this.dosage, required this.time,
      required this.docId, required this.uid});

  @override
  State<_MedTile> createState() => _MedTileState();
}

class _MedTileState extends State<_MedTile> {
  bool _taken = false;

  Future<void> _markTaken() async {
    if (_taken) return;
    setState(() => _taken = true);
    await FirestoreService.logIntake(
      userId: widget.uid,
      medicationId: widget.docId,
      scheduledTime: widget.time,
    );

    // Determine whether every medication scheduled for today has now been taken.
    final todayAbbr = _todayAbbr();
    final allMeds   = await FirestoreService.getMedications(widget.uid);
    final todayMeds = allMeds.where((d) {
      final days = List<String>.from((d.data() as Map<String, dynamic>)['days'] ?? []);
      return days.contains(todayAbbr) || days.isEmpty;
    }).toList();

    final takenIds  = await FirestoreService.getTodayTakenMedicationIds(widget.uid);
    final allTaken  = todayMeds.isNotEmpty &&
        todayMeds.every((d) => takenIds.contains(d.id));

    await GamificationService.onMedicationTaken(
        userId: widget.uid, allMedsTakenToday: allTaken);
  }

  String _todayAbbr() {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[DateTime.now().weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _taken ? AppColors.primary.withOpacity(0.08) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: _taken ? AppColors.primary.withOpacity(0.3) : Colors.grey.shade200),
      ),
      child: Row(children: [
        Icon(Icons.medication,
            color: _taken ? AppColors.primary : AppColors.textSecondary, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.name,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _taken ? AppColors.primary : AppColors.textPrimary)),
            Text('${widget.dosage}  •  ${widget.time}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ),
        SizedBox(
          width: 84,
          height: 36,
          child: ElevatedButton(
            onPressed: _taken ? null : _markTaken,
            style: ElevatedButton.styleFrom(
              backgroundColor: _taken ? Colors.green : AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(
              _taken ? '${AppLocalizations.t('med_taken')} ✓' : AppLocalizations.t('med_take'),
              style: const TextStyle(fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ]),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            child: Column(children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 8),
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13),
                  textAlign: TextAlign.center),
            ]),
          ),
        ),
      );
}

