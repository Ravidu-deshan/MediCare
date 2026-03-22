import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../models/order_model.dart';
import '../../services/firestore_service.dart';
import '../../services/pharmacy_notification_service.dart';
import 'prescription_review_screen.dart';
import 'pharmacy_profile_screen.dart';

class PharmacyDashboardScreen extends StatefulWidget {
  const PharmacyDashboardScreen({super.key});
  @override
  State<PharmacyDashboardScreen> createState() => _PharmacyDashboardScreenState();
}

class _PharmacyDashboardScreenState extends State<PharmacyDashboardScreen> {
  bool   _isOnline        = true;
  bool   _nameLoaded      = false;
  bool   _onlineConfirmed = false;
  String _pharmacyName    = '';
  double _avgRating       = 0;
  int    _ratingCount     = 0;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    // Wait for Firebase Auth to finish restoring session before init
    FirebaseAuth.instance.authStateChanges().first.then((_) {
      if (mounted) _initDashboard();
    });
  }

  Future<void> _initDashboard() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return;

    // Load pharmacy name from Firestore
    try {
      final data = await FirestoreService.getUserDoc(uid);
      final name = (data?['name'] as String?)?.trim() ?? '';
      if (mounted) {
        setState(() {
          _pharmacyName = name.isNotEmpty
              ? name
              : (FirebaseAuth.instance.currentUser?.displayName ?? 'Pharmacy');
          _nameLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pharmacyName = FirebaseAuth.instance.currentUser?.displayName ?? 'Pharmacy';
          _nameLoaded = true;
        });
      }
    }

    // Mark pharmacy online — retry up to 3 times
    if (mounted) setState(() => _isOnline = true);
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        await FirestoreService.setPharmacyOnline(uid, true);
        if (mounted) setState(() => _onlineConfirmed = true);
        break;
      } catch (_) {
        await Future.delayed(const Duration(seconds: 2));
      }
    }

    // Start real-time order notifications for pharmacy
    if (uid.isNotEmpty) {
      await PharmacyNotificationService.startListening(uid);
    }

    // Load pharmacy rating stats
    try {
      final stats = await FirestoreService.getPharmacyRatingStats(uid);
      if (mounted) setState(() { _avgRating = stats.$1; _ratingCount = stats.$2; });
    } catch (_) {}
  }

  Future<void> _toggleOnline(bool val) async {
    setState(() => _isOnline = val);
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return;
    try {
      await FirestoreService.setPharmacyOnline(uid, val);
    } catch (_) {}
  }

  Future<void> _signOut() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    try {
      if (uid.isNotEmpty) await FirestoreService.setPharmacyOnline(uid, false);
    } catch (_) {}
    await PharmacyNotificationService.stopListening();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cached_role_$_uid');
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.roleSelection);
  }

  @override
  Widget build(BuildContext context) {
    if (!_nameLoaded) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator(color: AppColors.pharmacyRole)),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: StreamBuilder<List<OrderModel>>(
        stream: FirestoreService.getOrdersForPharmacy(_uid),
        builder: (context, snapshot) {
          final orders     = snapshot.data ?? [];
          final pending    = orders.where((o) => o.status == OrderStatus.pending).length;
          final processing = orders.where((o) =>
              o.status == OrderStatus.processing ||
              o.status == OrderStatus.awaitingPatientConfirmation ||
              o.status == OrderStatus.confirmed).length;
          final ready     = orders.where((o) => o.status == OrderStatus.readyForDelivery).length;
          final delivered = orders.where((o) => o.status == OrderStatus.delivered).length;

          return RefreshIndicator(
            onRefresh: _initDashboard,
            color: AppColors.pharmacyRole,
            child: CustomScrollView(
            slivers: [
              _buildAppBar(context),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildOnlineToggle(),
                      _buildRatingRow(),
                      const SizedBox(height: 16),
                      _buildCategories(pending, processing, ready, delivered),
                      const SizedBox(height: 20),
                      const Text('Orders',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const Center(child: CircularProgressIndicator(color: AppColors.pharmacyRole))
                      else if (orders.isEmpty)
                        _emptyState()
                      else
                        ...orders.map((o) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _orderCard(context, o),
                            )),
                    ],
                  ),
                ),
              ),
            ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 150,
      pinned: true,
      backgroundColor: AppColors.pharmacyRole,
      foregroundColor: Colors.white,
      automaticallyImplyLeading: false,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Center(
            child: Container(
              width: 10, height: 10,
              decoration: BoxDecoration(
                color: _isOnline ? Colors.greenAccent : Colors.grey.shade400,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.person_outline_rounded),
          tooltip: 'Profile',
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const PharmacyProfileScreen())),
        ),
        IconButton(
          icon: const Icon(Icons.logout_rounded),
          onPressed: _signOut,
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.pharmacyRole, AppColors.pharmacyRole.withValues(alpha:0.7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 50, 20, 16),
              child: Row(children: [
                const CircleAvatar(
                  backgroundColor: Colors.white,
                  radius: 28,
                  child: Icon(Icons.storefront_rounded, color: AppColors.pharmacyRole, size: 30),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Pharmacy Dashboard',
                        style: TextStyle(color: Colors.white70, fontSize: 13)),
                    Text(_pharmacyName,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  ],
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOnlineToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:0.06), blurRadius: 6)],
      ),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            color: (_isOnline ? AppColors.pharmacyRole : Colors.grey).withValues(alpha:0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.storefront_rounded,
              color: _isOnline ? AppColors.pharmacyRole : Colors.grey, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(
                _isOnline ? 'Online' : 'Offline',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: _isOnline ? AppColors.pharmacyRole : Colors.grey.shade600,
                ),
              ),
              if (_isOnline && _onlineConfirmed) ...[
                const SizedBox(width: 6),
                const Icon(Icons.verified, color: Colors.green, size: 14),
              ],
              if (_isOnline && !_onlineConfirmed) ...[
                const SizedBox(width: 6),
                const SizedBox(width: 12, height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ]),
            Text(
              _isOnline
                  ? _onlineConfirmed
                      ? 'Patients can see you and send prescriptions'
                      : 'Setting you online...'
                  : 'You are hidden from patients',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ]),
        ),
        Switch(
          value: _isOnline,
          onChanged: _toggleOnline,
          activeTrackColor: AppColors.pharmacyRole,
        ),
      ]),
    );
  }

  Widget _buildRatingRow() {
    if (_ratingCount == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6)],
      ),
      child: Row(children: [
        const Icon(Icons.star_rounded, color: Colors.amber, size: 22),
        const SizedBox(width: 8),
        Text(_avgRating.toStringAsFixed(1),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(width: 6),
        Text('/ 5.0  ($_ratingCount rating${_ratingCount == 1 ? '' : 's'})',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500)),
        const Spacer(),
        ...List.generate(5, (i) => Icon(
          i < _avgRating.round() ? Icons.star_rounded : Icons.star_outline_rounded,
          color: Colors.amber, size: 16,
        )),
      ]),
    );
  }

  Widget _buildCategories(int pending, int processing, int ready, int delivered) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Order Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.6,
          children: [
            _catCard('Pending', pending, Colors.orange, Icons.pending_rounded),
            _catCard('Processing', processing, Colors.blue, Icons.inventory_2_rounded),
            _catCard('Ready', ready, AppColors.pharmacyRole, Icons.check_circle_rounded),
            _catCard('Delivered', delivered, Colors.grey.shade600, Icons.done_all_rounded),
          ],
        ),
      ],
    );
  }

  Widget _catCard(String label, int count, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:0.06), blurRadius: 6)],
      ),
      child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
              color: color.withValues(alpha:0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$count', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ]),
    );
  }

  Widget _orderCard(BuildContext context, OrderModel order) {
    final color = _statusColor(order.status);
    return GestureDetector(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => PrescriptionReviewScreen(order: order))),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:0.06), blurRadius: 6)],
        ),
        child: Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
                color: color.withValues(alpha:0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.receipt_long_rounded, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(order.patientName,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              Text('Order #${order.id.substring(0, 8)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
              Text(_timeAgo(order.createdAt),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
              child: Text(order.statusLabel,
                  style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 4),
            // Dismiss button for terminal-bad statuses
            if (order.status == OrderStatus.rejectedByPatient ||
                order.status == OrderStatus.cancelled)
              GestureDetector(
                onTap: () async {
                  try { await FirestoreService.archiveOrderForPharmacy(order.id); } catch (_) {}
                },
                child: const Tooltip(
                  message: 'Dismiss from dashboard',
                  child: Icon(Icons.close_rounded, size: 16, color: Colors.grey),
                ),
              )
            else
              const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Colors.grey),
          ]),
        ]),
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:0.06), blurRadius: 6)],
      ),
      child: Center(
        child: Column(children: [
          Icon(Icons.inbox_rounded, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text('No orders yet', style: TextStyle(color: Colors.grey.shade500, fontSize: 14)),
          const SizedBox(height: 4),
          Text('Go online so patients can find you',
              style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
        ]),
      ),
    );
  }

  Color _statusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:                    return Colors.orange;
      case OrderStatus.awaitingPatientConfirmation: return Colors.amber.shade600;
      case OrderStatus.confirmed:                  return Colors.blue;
      case OrderStatus.processing:                 return Colors.blue;
      case OrderStatus.rejectedByPatient:          return Colors.red.shade400;
      case OrderStatus.readyForDelivery:           return Colors.green;
      case OrderStatus.outForDelivery:             return Colors.teal;
      case OrderStatus.awaitingPatientReceipt:     return Colors.blue.shade300;
      case OrderStatus.delivered:                  return Colors.grey;
      case OrderStatus.cancelled:                  return Colors.red;
    }
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
