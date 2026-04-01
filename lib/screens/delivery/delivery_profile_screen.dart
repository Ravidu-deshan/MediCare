import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';

class DeliveryProfileScreen extends StatefulWidget {
  const DeliveryProfileScreen({super.key});
  @override
  State<DeliveryProfileScreen> createState() => _DeliveryProfileScreenState();
}

class _DeliveryProfileScreenState extends State<DeliveryProfileScreen> {
  String _name  = '';
  String _email = '';
  String _phone = '';
  int    _total        = 0;
  int    _delivered    = 0;
  bool   _loading      = true;
  bool   _isAvailable  = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final name        = doc.data()?['name']        as String? ?? '';
    final email       = doc.data()?['email']       as String? ?? '';
    final phone       = doc.data()?['phone']       as String? ?? '';
    final isAvailable = doc.data()?['isAvailable'] as bool?   ?? true;

    final orders = await FirebaseFirestore.instance
        .collection('orders')
        .where('deliveryAgentId', isEqualTo: uid)
        .get();
    final total     = orders.docs.length;
    final delivered = orders.docs.where((d) => d.data()['status'] == 'delivered').length;

    if (mounted) {
      setState(() {
        _name  = name; _email = email; _phone = phone;
        _total = total; _delivered = delivered;
        _isAvailable = isAvailable; _loading = false;
      });
    }
  }

  Future<void> _toggleAvailability(bool value) async {
    setState(() => _isAvailable = value);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'isAvailable': value});
    } catch (e) {
      setState(() => _isAvailable = !value);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error));
    }
  }

  Future<void> _editField(String label, String current, String field) async {
    final ctrl = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit $label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: field == 'phone'
              ? TextInputType.phone
              : TextInputType.text,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.deliveryRole),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == null || result.isEmpty || result == current) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance.collection('users').doc(uid).update({field: result});
      setState(() {
        if (field == 'name')  _name  = result;
        if (field == 'phone') _phone = result;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Updated!'), backgroundColor: AppColors.success));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error));
    }
  }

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
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator(color: AppColors.deliveryRole)),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('My Profile'),
        backgroundColor: AppColors.deliveryRole,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 12),
          // Avatar
          Center(
            child: CircleAvatar(
              radius: 52,
              backgroundColor: AppColors.deliveryRole.withValues(alpha: 0.15),
              child: Text(
                _name.isNotEmpty ? _name[0].toUpperCase() : 'D',
                style: const TextStyle(
                    fontSize: 40, fontWeight: FontWeight.bold, color: AppColors.deliveryRole),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text(_name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          const Center(child: Text('Delivery Agent',
              style: TextStyle(color: AppColors.deliveryRole, fontWeight: FontWeight.w500))),
          const SizedBox(height: 24),

          // Stats
          Row(children: [
            _statCard('Assigned',  '$_total',     Icons.local_shipping_outlined, Colors.blue),
            const SizedBox(width: 12),
            _statCard('Delivered', '$_delivered', Icons.done_all_rounded, Colors.green),
            const SizedBox(width: 12),
            _statCard('Rate',
                _total > 0
                    ? '${((_delivered / _total) * 100).round()}%'
                    : '—',
                Icons.star_outline_rounded, AppColors.deliveryRole),
          ]),
          const SizedBox(height: 20),

          // Editable info
          _card([
            _infoRow(Icons.person_outline,  'Full Name', _name,
                onEdit: () => _editField('Full Name', _name, 'name')),
            const Divider(height: 1),
            _infoRow(Icons.email_outlined,  'Email', _email),
            const Divider(height: 1),
            _infoRow(Icons.phone_outlined,  'Phone', _phone.isNotEmpty ? _phone : '—',
                onEdit: () => _editField('Phone', _phone, 'phone')),
          ]),
          const SizedBox(height: 20),

          // Availability toggle
          _card([
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: (_isAvailable ? Colors.green : Colors.grey).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isAvailable ? Icons.directions_bike : Icons.do_not_disturb_on_outlined,
                    color: _isAvailable ? Colors.green : Colors.grey, size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    _isAvailable ? 'Available for Deliveries' : 'Not Available',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: _isAvailable ? Colors.green.shade700 : Colors.grey.shade600,
                    ),
                  ),
                  Text(
                    _isAvailable
                        ? 'Orders will be assigned to you'
                        : 'You will not receive new orders',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ])),
                Switch(
                  value: _isAvailable,
                  onChanged: _toggleAvailability,
                  activeTrackColor: Colors.green,
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 24),

          OutlinedButton.icon(
            icon: const Icon(Icons.logout, color: AppColors.error),
            label: const Text('Sign Out', style: TextStyle(color: AppColors.error, fontSize: 16)),
            onPressed: _signOut,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.error),
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6)],
          ),
          child: Column(children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            Text(label, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ]),
        ),
      );

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Column(children: children),
      );

  Widget _infoRow(IconData icon, String label, String value, {VoidCallback? onEdit}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Icon(icon, size: 20, color: AppColors.deliveryRole),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
          ])),
          if (onEdit != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
              onPressed: onEdit,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ]),
      );
}
