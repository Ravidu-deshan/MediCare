import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../models/order_model.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _tab = 0;

  Future<void> _signOut() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cached_role_$uid');
    }
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.roleSelection);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Admin Panel'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: _signOut),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: const [
          _StatsTab(),
          _UsersTab(),
          _OrdersTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Stats',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Users',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
        ],
      ),
    );
  }
}

// ── Stats Tab ─────────────────────────────────────────────────────────────────
class _StatsTab extends StatelessWidget {
  const _StatsTab();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (ctx, usersSnap) {
        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance.collection('orders').snapshots(),
          builder: (ctx2, ordersSnap) {
            final users  = usersSnap.data?.docs ?? [];
            final orders = ordersSnap.data?.docs ?? [];

            final patients   = users.where((u) => (u.data() as Map)['role'] == 'patient').length;
            final pharmacies = users.where((u) => (u.data() as Map)['role'] == 'pharmacy').length;
            final agents     = users.where((u) => (u.data() as Map)['role'] == 'agent').length;
            final admins     = users.where((u) => (u.data() as Map)['role'] == 'admin').length;

            final delivered = orders.where((o) => (o.data() as Map)['status'] == 'delivered').length;
            final active    = orders.where((o) => !['delivered','cancelled'].contains((o.data() as Map)['status'])).length;
            final cancelled = orders.where((o) => (o.data() as Map)['status'] == 'cancelled').length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const _SectionTitle('Platform Overview'),
                const SizedBox(height: 12),
                Row(children: [
                  _StatTile('Total Users',   '${users.length}',   Icons.people,         Colors.blue),
                  const SizedBox(width: 12),
                  _StatTile('Total Orders',  '${orders.length}',  Icons.receipt_long,   Colors.green),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _StatTile('Patients',   '$patients',   Icons.person,           AppColors.patientRole),
                  const SizedBox(width: 12),
                  _StatTile('Pharmacies', '$pharmacies', Icons.local_pharmacy,   AppColors.pharmacyRole),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _StatTile('Agents',  '$agents', Icons.delivery_dining, AppColors.deliveryRole),
                  const SizedBox(width: 12),
                  _StatTile('Admins',  '$admins', Icons.admin_panel_settings, Colors.deepPurple),
                ]),
                const SizedBox(height: 24),
                const _SectionTitle('Order Breakdown'),
                const SizedBox(height: 12),
                Row(children: [
                  _StatTile('Active',    '$active',    Icons.pending,       Colors.orange),
                  const SizedBox(width: 12),
                  _StatTile('Delivered', '$delivered', Icons.check_circle,  Colors.green),
                ]),
                const SizedBox(height: 12),
                _StatTile('Cancelled', '$cancelled', Icons.cancel, AppColors.error),
              ],
            );
          },
        );
      },
    );
  }
}

// ── Users Tab ─────────────────────────────────────────────────────────────────
class _UsersTab extends StatefulWidget {
  const _UsersTab();
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  String _roleFilter = 'all';
  String _query = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Colors.deepPurple));
        }

        var docs = snap.data?.docs ?? [];
        if (_roleFilter != 'all') {
          docs = docs.where((d) => (d.data() as Map)['role'] == _roleFilter).toList();
        }
        if (_query.isNotEmpty) {
          final q = _query.toLowerCase();
          docs = docs.where((d) {
            final data = d.data() as Map<String, dynamic>;
            return (data['name'] as String? ?? '').toLowerCase().contains(q) ||
                   (data['email'] as String? ?? '').toLowerCase().contains(q);
          }).toList();
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  hintText: 'Search by name or email...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () { _searchCtrl.clear(); setState(() => _query = ''); },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(children: [
                for (final r in ['all', 'patient', 'pharmacy', 'agent', 'admin'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(r == 'all' ? 'All' : r[0].toUpperCase() + r.substring(1)),
                      selected: _roleFilter == r,
                      onSelected: (_) => setState(() => _roleFilter = r),
                      selectedColor: Colors.deepPurple.withOpacity(0.15),
                      checkmarkColor: Colors.deepPurple,
                      labelStyle: TextStyle(
                        color: _roleFilter == r ? Colors.deepPurple : AppColors.textSecondary,
                        fontWeight: _roleFilter == r ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: docs.isEmpty
                  ? const Center(child: Text('No users found', style: TextStyle(color: AppColors.textSecondary)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      itemCount: docs.length,
                      itemBuilder: (ctx, i) {
                        final data = docs[i].data() as Map<String, dynamic>;
                        final role = data['role'] as String? ?? '';
                        return _UserTile(uid: docs[i].id, data: data, role: role);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _UserTile extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> data;
  final String role;
  const _UserTile({required this.uid, required this.data, required this.role});

  Color get _roleColor {
    switch (role) {
      case 'patient':  return AppColors.patientRole;
      case 'pharmacy': return AppColors.pharmacyRole;
      case 'agent':    return AppColors.deliveryRole;
      case 'admin':    return Colors.deepPurple;
      default:         return Colors.grey;
    }
  }

  IconData get _roleIcon {
    switch (role) {
      case 'patient':  return Icons.person;
      case 'pharmacy': return Icons.local_pharmacy;
      case 'agent':    return Icons.delivery_dining;
      case 'admin':    return Icons.admin_panel_settings;
      default:         return Icons.person_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6)],
      ),
      child: Row(children: [
        Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: _roleColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(_roleIcon, color: _roleColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(data['name'] as String? ?? 'Unknown',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          Text(data['email'] as String? ?? '',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          if (data['phone'] != null && (data['phone'] as String).isNotEmpty)
            Text(data['phone'] as String,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _roleColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(role, style: TextStyle(fontSize: 11, color: _roleColor, fontWeight: FontWeight.bold)),
        ),
      ]),
    );
  }
}

// ── Orders Tab ────────────────────────────────────────────────────────────────
class _OrdersTab extends StatefulWidget {
  const _OrdersTab();
  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  String _statusFilter = 'all';

  static const _statuses = [
    'all','pending','processing','awaitingPatientConfirmation',
    'confirmed','rejectedByPatient','readyForDelivery','outForDelivery',
    'awaitingPatientReceipt','delivered','cancelled',
  ];

  static const _labels = {
    'all': 'All',
    'pending': 'Pending',
    'processing': 'Processing',
    'awaitingPatientConfirmation': 'Awaiting',
    'confirmed': 'Confirmed',
    'rejectedByPatient': 'Rejected',
    'readyForDelivery': 'Ready',
    'outForDelivery': 'On the Way',
    'awaitingPatientReceipt': 'Confirm Receipt',
    'delivered': 'Delivered',
    'cancelled': 'Cancelled',
  };

  @override
  Widget build(BuildContext context) {
    Query query = FirebaseFirestore.instance
        .collection('orders')
        .orderBy('createdAt', descending: true);

    if (_statusFilter != 'all') {
      query = query.where('status', isEqualTo: _statusFilter);
    }

    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Colors.deepPurple));
        }
        final docs = snap.data?.docs ?? [];

        return Column(
          children: [
            SizedBox(
              height: 50,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                itemCount: _statuses.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (ctx, i) {
                  final s = _statuses[i];
                  final sel = _statusFilter == s;
                  return GestureDetector(
                    onTap: () => setState(() => _statusFilter = s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: sel ? Colors.deepPurple : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: sel ? Colors.deepPurple : Colors.grey.shade300),
                      ),
                      child: Text(_labels[s] ?? s,
                          style: TextStyle(
                            fontSize: 12,
                            color: sel ? Colors.white : AppColors.textSecondary,
                            fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                          )),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: docs.isEmpty
                  ? const Center(child: Text('No orders found', style: TextStyle(color: AppColors.textSecondary)))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: docs.length,
                      itemBuilder: (ctx, i) {
                        final order = OrderModel.fromDoc(docs[i]);
                        return _AdminOrderTile(order: order);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _AdminOrderTile extends StatelessWidget {
  final OrderModel order;
  const _AdminOrderTile({required this.order});

  Color get _statusColor {
    switch (order.status) {
      case OrderStatus.pending:                     return Colors.orange;
      case OrderStatus.processing:                  return Colors.blue;
      case OrderStatus.awaitingPatientConfirmation: return Colors.orange.shade700;
      case OrderStatus.confirmed:                   return Colors.green;
      case OrderStatus.rejectedByPatient:           return Colors.red;
      case OrderStatus.readyForDelivery:            return Colors.teal;
      case OrderStatus.outForDelivery:              return AppColors.deliveryRole;
      case OrderStatus.awaitingPatientReceipt:      return Colors.blue;
      case OrderStatus.delivered:                   return Colors.grey;
      case OrderStatus.cancelled:                   return AppColors.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('#${order.id.substring(0, 8).toUpperCase()}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _statusColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(order.statusLabel,
                style: TextStyle(fontSize: 11, color: _statusColor, fontWeight: FontWeight.bold)),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          const Icon(Icons.person_outline, size: 14, color: AppColors.textSecondary),
          const SizedBox(width: 4),
          Text(order.patientName, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(width: 12),
          const Icon(Icons.local_pharmacy_outlined, size: 14, color: AppColors.textSecondary),
          const SizedBox(width: 4),
          Expanded(child: Text(order.pharmacyName,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              overflow: TextOverflow.ellipsis)),
        ]),
        if (order.totalAmount != null) ...[
          const SizedBox(height: 4),
          Text('LKR ${order.totalAmount!.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
        ],
        if (order.deliveryAgentName != null) ...[
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.delivery_dining, size: 14, color: AppColors.deliveryRole),
            const SizedBox(width: 4),
            Text(order.deliveryAgentName!,
                style: const TextStyle(fontSize: 12, color: AppColors.deliveryRole)),
          ]),
        ],
      ]),
    );
  }
}

// ── Shared widgets ────────────────────────────────────────────────────────────
class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold));
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _StatTile(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6)],
          ),
          child: Column(children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 6),
            Text(value,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            Text(label,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                textAlign: TextAlign.center),
          ]),
        ),
      );
}

// Admin: user management panel, order oversight, agent assignment to readyForDelivery orders
// Admin: user management panel, order oversight, agent assignment
