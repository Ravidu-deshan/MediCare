import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../models/order_model.dart';
import '../../services/firestore_service.dart';
import '../../services/agent_notification_service.dart';
import '../common/order_chat_screen.dart';
import 'delivery_profile_screen.dart';

class DeliveryDashboardScreen extends StatefulWidget {
  const DeliveryDashboardScreen({super.key});
  @override
  State<DeliveryDashboardScreen> createState() => _DeliveryDashboardScreenState();
}

class _DeliveryDashboardScreenState extends State<DeliveryDashboardScreen> {
  bool   _nameLoaded  = false;
  String _agentName   = '';
  int    _tab         = 0;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _loadAgent();
    AgentNotificationService.startListening();
  }

  Future<void> _loadAgent() async {
    if (_uid.isEmpty) return;
    try {
      final data = await FirestoreService.getUserDoc(_uid);
      if (mounted) {
        setState(() {
          _agentName  = (data?['name'] as String?)?.trim() ?? 'Agent';
          _nameLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() { _agentName = 'Agent'; _nameLoaded = true; });
    }
  }

  Future<void> _signOut() async {
    await AgentNotificationService.stopListening();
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
        body: Center(child: CircularProgressIndicator(color: AppColors.deliveryRole)),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Delivery Dashboard'),
        backgroundColor: AppColors.deliveryRole,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline),
            tooltip: 'Profile',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const DeliveryProfileScreen())),
          ),
          IconButton(icon: const Icon(Icons.logout), onPressed: _signOut),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _AvailableOrdersTab(agentName: _agentName, agentId: _uid),
          _MyOrdersTab(agentId: _uid),
          _CompletedOrdersTab(agentId: _uid),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.inbox_outlined),
            selectedIcon: Icon(Icons.inbox),
            label: 'Available',
          ),
          NavigationDestination(
            icon: Icon(Icons.delivery_dining_outlined),
            selectedIcon: Icon(Icons.delivery_dining),
            label: 'My Deliveries',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'History',
          ),
        ],
      ),
    );
  }
}

// ── Available orders to pick up ───────────────────────────────────────────────
class _AvailableOrdersTab extends StatelessWidget {
  final String agentName;
  final String agentId;
  const _AvailableOrdersTab({required this.agentName, required this.agentId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<OrderModel>>(
      stream: FirestoreService.getReadyOrdersStream(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: AppColors.deliveryRole));
        }
        final orders = snap.data ?? [];
        return RefreshIndicator(
          onRefresh: () => Future.delayed(const Duration(milliseconds: 600)),
          color: AppColors.deliveryRole,
          child: orders.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: MediaQuery.of(ctx).size.height * 0.65,
                      child: Center(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.delivery_dining_outlined, size: 64, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          const Text('No orders ready for delivery',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 15)),
                          const SizedBox(height: 8),
                          const Text('Pull down to refresh',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                        ]),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: orders.length,
                  itemBuilder: (ctx, i) => _AvailableOrderCard(
                      order: orders[i], agentName: agentName, agentId: agentId),
                ),
        );
      },
    );
  }
}

class _AvailableOrderCard extends StatelessWidget {
  final OrderModel order;
  final String agentName;
  final String agentId;
  const _AvailableOrderCard({required this.order, required this.agentName, required this.agentId});

  @override
  Widget build(BuildContext context) {
    final address = order.deliveryAddress;
    final phone   = order.patientPhone;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.local_shipping, color: Colors.green, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(order.patientName,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              Text('From: ${order.pharmacyName}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          if (order.totalAmount != null)
            Text('LKR ${order.totalAmount!.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.deliveryRole)),
        ]),
        if (address.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.location_on, color: Colors.red, size: 16),
            const SizedBox(width: 4),
            Expanded(child: Text(address,
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))),
          ]),
        ],
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.phone, color: AppColors.deliveryRole, size: 16),
            const SizedBox(width: 4),
            Text(phone, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.directions_bike),
            label: const Text('Accept Delivery'),
            onPressed: () async {
              try {
                await FirestoreService.assignDeliveryAgent(order.id, agentName, agentId);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Delivery accepted! Start your live tracking.'),
                      backgroundColor: Colors.green));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('Error: $e'), backgroundColor: AppColors.error));
                }
              }
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deliveryRole,
                minimumSize: const Size.fromHeight(44)),
          ),
        ),
      ]),
    );
  }
}

// ── My active deliveries ──────────────────────────────────────────────────────
class _MyOrdersTab extends StatelessWidget {
  final String agentId;
  const _MyOrdersTab({required this.agentId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<OrderModel>>(
      stream: FirestoreService.getOrdersForDeliveryAgent(agentId),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: AppColors.deliveryRole));
        }
        final orders = snap.data ?? [];
        return RefreshIndicator(
          onRefresh: () => Future.delayed(const Duration(milliseconds: 600)),
          color: AppColors.deliveryRole,
          child: orders.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: MediaQuery.of(ctx).size.height * 0.65,
                      child: Center(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.check_circle_outline, size: 64, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          const Text('No active deliveries',
                              style: TextStyle(color: AppColors.textSecondary)),
                          const SizedBox(height: 8),
                          const Text('Pull down to refresh',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                        ]),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: orders.length,
                  itemBuilder: (ctx, i) => _ActiveDeliveryCard(order: orders[i], agentId: agentId),
                ),
        );
      },
    );
  }
}

// ── Completed deliveries history ──────────────────────────────────────────────
class _CompletedOrdersTab extends StatelessWidget {
  final String agentId;
  const _CompletedOrdersTab({required this.agentId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<OrderModel>>(
      stream: FirestoreService.getCompletedOrdersForAgent(agentId),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: AppColors.deliveryRole));
        }
        final orders = snap.data ?? [];

        // Compute stats
        final completedCount = orders.length;
        final totalEarned = orders
            .where((o) => o.status == OrderStatus.delivered)
            .fold<double>(0.0, (sum, o) => sum + (o.totalAmount ?? 0.0));

        return RefreshIndicator(
          onRefresh: () => Future.delayed(const Duration(milliseconds: 600)),
          color: AppColors.deliveryRole,
          child: orders.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: MediaQuery.of(ctx).size.height * 0.65,
                      child: Center(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.history, size: 64, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          const Text('No completed deliveries yet',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 15)),
                        ]),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: orders.length + 1,
                  itemBuilder: (ctx, i) {
                    if (i == 0) {
                      // Stats header card
                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.deliveryRole,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8),
                          ],
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Completed Deliveries',
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text('$completedCount',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold)),
                            ]),
                          ),
                          Container(
                            width: 1,
                            height: 48,
                            color: Colors.white38,
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Total Earned',
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text('LKR ${totalEarned.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                            ]),
                          ),
                        ]),
                      );
                    }
                    final order = orders[i - 1];
                    final isDelivered = order.status == OrderStatus.delivered;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8),
                        ],
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.check_circle, color: Colors.green, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(order.patientName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15)),
                            const SizedBox(height: 2),
                            Text('Order #${order.id.substring(0, 8)}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSecondary)),
                            const SizedBox(height: 2),
                            Text('From: ${order.pharmacyName}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textSecondary)),
                            if (order.totalAmount != null) ...[
                              const SizedBox(height: 4),
                              Text('LKR ${order.totalAmount!.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.deliveryRole,
                                      fontSize: 13)),
                            ],
                          ]),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: isDelivered
                                ? Colors.green.withOpacity(0.1)
                                : Colors.blue.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            isDelivered ? 'Delivered' : 'Awaiting Receipt',
                            style: TextStyle(
                              color: isDelivered ? Colors.green : Colors.blue,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ]),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ── Active delivery card with live tracking ───────────────────────────────────
class _ActiveDeliveryCard extends StatefulWidget {
  final OrderModel order;
  final String agentId;
  const _ActiveDeliveryCard({required this.order, required this.agentId});
  @override
  State<_ActiveDeliveryCard> createState() => _ActiveDeliveryCardState();
}

class _ActiveDeliveryCardState extends State<_ActiveDeliveryCard> {
  StreamSubscription<Position>? _positionSub;
  bool _tracking = false;

  @override
  void initState() {
    super.initState();
    if (widget.order.status == OrderStatus.outForDelivery) {
      _startTracking();
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }

  void _showLocationMap({
    required BuildContext context,
    required LatLng point,
    required String title,
    required String badge,
    required Color pinColor,
    required IconData pinIcon,
  }) {

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.62,
        child: Column(children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(children: [
              Icon(pinIcon, color: pinColor),
              const SizedBox(width: 8),
              Expanded(child: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: pinColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Text(badge,
                    style: TextStyle(fontSize: 11, color: pinColor,
                        fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          Expanded(
            child: FlutterMap(
              options: MapOptions(initialCenter: point, initialZoom: 15),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.medicare_app',
                  maxZoom: 19,
                ),
                MarkerLayer(markers: [
                  Marker(
                    point: point,
                    width: 52, height: 52,
                    child: Stack(alignment: Alignment.center, children: [
                      Icon(Icons.location_on, color: pinColor, size: 52),
                      Positioned(
                        top: 6,
                        child: Icon(pinIcon, color: Colors.white, size: 17),
                      ),
                    ]),
                  ),
                ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _openMapsNavigation({double? lat, double? lng, String? address}) async {
    Uri uri;
    if (lat != null && lng != null) {
      // GPS coordinates → Google Maps navigation turn-by-turn
      uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
    } else if (address != null && address.isNotEmpty) {
      uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}');
    } else {
      return;
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _startTracking() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;

      if (mounted) setState(() => _tracking = true);

      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10, // update every 10 metres
        ),
      ).listen((pos) async {
        try {
          await FirestoreService.updateAgentLocation(
              widget.order.id, pos.latitude, pos.longitude);
        } catch (_) {}
      });
    } catch (_) {}
  }

  void _stopTracking() {
    _positionSub?.cancel();
    _positionSub = null;
    if (mounted) setState(() => _tracking = false);
  }

  @override
  Widget build(BuildContext context) {
    final isOut   = widget.order.status == OrderStatus.outForDelivery;
    final address = widget.order.deliveryAddress;
    final phone   = widget.order.patientPhone;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
                color: AppColors.deliveryRole.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.delivery_dining, color: AppColors.deliveryRole, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.order.patientName,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              Text('Order #${widget.order.id.substring(0, 8)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
                color: AppColors.deliveryRole.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20)),
            child: Text(widget.order.statusLabel,
                style: const TextStyle(
                    color: AppColors.deliveryRole, fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ]),

        if (address.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              const Icon(Icons.location_on, color: Colors.red, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(address,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
            ]),
          ),
        ],
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.phone, color: AppColors.deliveryRole, size: 16),
            const SizedBox(width: 6),
            Text(phone, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ]),
        ],

        // Live tracking indicator
        if (isOut) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _tracking ? Colors.green.shade50 : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: _tracking ? Colors.green.shade200 : Colors.grey.shade300),
            ),
            child: Row(children: [
              Icon(_tracking ? Icons.gps_fixed : Icons.gps_off,
                  color: _tracking ? Colors.green : Colors.grey, size: 18),
              const SizedBox(width: 8),
              Text(_tracking ? 'Live tracking ON — patient can see you'
                             : 'Live tracking OFF',
                  style: TextStyle(
                      fontSize: 12,
                      color: _tracking ? Colors.green.shade700 : Colors.grey.shade600,
                      fontWeight: FontWeight.w500)),
              const Spacer(),
              GestureDetector(
                onTap: _tracking ? _stopTracking : _startTracking,
                child: Text(_tracking ? 'Stop' : 'Start',
                    style: TextStyle(
                        fontSize: 12,
                        color: _tracking ? Colors.red : Colors.green,
                        fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
        ],

        // ── STAGE A: Go pick up from pharmacy ────────────────────────
        if (isOut && !widget.order.pickedUp) ...[
          // Stage indicator
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(children: [
              const Icon(Icons.local_pharmacy, color: Colors.orange, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Stage 1: Go to pharmacy & pick up order',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                        color: Colors.orange)),
              ),
            ]),
          ),
          // Navigate to pharmacy on map
          if (widget.order.pharmacyLat != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined, color: AppColors.pharmacyRole),
              label: const Text('View Pharmacy on Map',
                  style: TextStyle(color: AppColors.pharmacyRole)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.pharmacyRole),
                minimumSize: const Size(double.infinity, 44),
              ),
              onPressed: () => _showLocationMap(
                context: context,
                point: LatLng(widget.order.pharmacyLat!, widget.order.pharmacyLng!),
                title: widget.order.pharmacyName,
                badge: 'PICKUP HERE',
                pinColor: Colors.green.shade700,
                pinIcon: Icons.local_pharmacy,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.navigation_outlined, color: AppColors.pharmacyRole),
              label: const Text('Navigate to Pharmacy (GPS)',
                  style: TextStyle(color: AppColors.pharmacyRole)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.pharmacyRole),
                minimumSize: const Size(double.infinity, 44),
              ),
              onPressed: () => _openMapsNavigation(
                lat: widget.order.pharmacyLat, lng: widget.order.pharmacyLng),
            ),
          ],
          // Picked Up confirmation button
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.inventory_2_rounded),
              label: const Text('✅ Picked Up from Pharmacy'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Confirm Pickup?'),
                    content: const Text(
                        'Confirm that you have collected the medicines from the pharmacy and are heading to the patient.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.deliveryRole),
                        child: const Text('Yes, Picked Up'),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
                try {
                  await FirestoreService.markPickedUp(widget.order.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Great! Now deliver to the patient.'),
                        backgroundColor: Colors.green));
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('Error: $e'),
                        backgroundColor: AppColors.error));
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deliveryRole,
                  minimumSize: const Size.fromHeight(44)),
            ),
          ),
        ],

        // ── STAGE B: Deliver to patient ───────────────────────────────
        if (isOut && widget.order.pickedUp) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(children: [
              const Icon(Icons.home, color: Colors.green, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Stage 2: Deliver to patient home',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                        color: Colors.green)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.green, borderRadius: BorderRadius.circular(6)),
                child: const Text('PACKAGE ON BOARD',
                    style: TextStyle(fontSize: 10, color: Colors.white,
                        fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          // Patient GPS map (if coords available)
          if (widget.order.patientLat != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined, color: Colors.red),
              label: const Text('View Patient Home on Map',
                  style: TextStyle(color: Colors.red)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                minimumSize: const Size(double.infinity, 44),
              ),
              onPressed: () => _showLocationMap(
                context: context,
                point: LatLng(widget.order.patientLat!, widget.order.patientLng!),
                title: '${widget.order.patientName}\'s Home',
                badge: 'DROP OFF HERE',
                pinColor: Colors.red,
                pinIcon: Icons.home,
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Navigate to Patient (GPS)'),
              onPressed: () => _openMapsNavigation(
                  lat: widget.order.patientLat, lng: widget.order.patientLng),
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  minimumSize: const Size(double.infinity, 44)),
            ),
          ] else if (address.isNotEmpty) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.navigation_outlined, color: Colors.red),
              label: const Text('Navigate to Patient Address',
                  style: TextStyle(color: Colors.red)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                minimumSize: const Size(double.infinity, 44),
              ),
              onPressed: () => _openMapsNavigation(address: address),
            ),
          ],
        ],

        // Chat button — always visible
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.chat_outlined, color: AppColors.deliveryRole),
          label: const Text('Chat with Pharmacy',
              style: TextStyle(color: AppColors.deliveryRole)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.deliveryRole),
            minimumSize: const Size(double.infinity, 44),
          ),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OrderChatScreen(
                orderId:        widget.order.id,
                otherPartyName: widget.order.pharmacyName,
                themeColor:     AppColors.deliveryRole,
              ),
            ),
          ),
        ),

        // Mark as Delivered — Stage B only
        const SizedBox(height: 12),
        if (isOut && widget.order.pickedUp)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.door_front_door_rounded),
              label: const Text('Mark as Delivered'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Confirm Delivery?'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Did you hand over the package to the patient?'),
                        if (widget.order.totalAmount != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Icon(Icons.payments, color: Colors.green, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Collect LKR ${widget.order.totalAmount!.toStringAsFixed(2)} cash from the patient before confirming.',
                                  style: const TextStyle(
                                      fontSize: 13, color: Colors.green,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ]),
                          ),
                        ],
                        const SizedBox(height: 12),
                        const Text('The patient will be asked to confirm receipt.',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textSecondary)),
                      ],
                    ),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                        child: const Text('Yes, Delivered'),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
                _stopTracking();
                try {
                  await FirestoreService.markOrderDeliveredByAgent(widget.order.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Marked as delivered! Waiting for patient to confirm receipt.'),
                        backgroundColor: Colors.green));
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('Error: $e'), backgroundColor: AppColors.error));
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: const Size.fromHeight(44)),
            ),
          ),
      ]),
    );
  }
}

// GPS live tracking - Geolocator position stream, updates every 10 metres
// Two-stage delivery: Stage 1 pharmacy pickup, Stage 2 patient GPS dropoff
// GPS live tracking - Geolocator position stream, updates every 10 metres

// Two-stage delivery: Stage 1 pharmacy pickup, Stage 2 patient GPS dropoff

// Navigation: GPS coords open Google Maps turn-by-turn, address falls back to search
