import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../core/constants/app_colors.dart';

class PharmacyProfileScreen extends StatefulWidget {
  const PharmacyProfileScreen({super.key});
  @override
  State<PharmacyProfileScreen> createState() => _PharmacyProfileScreenState();
}

class _PharmacyProfileScreenState extends State<PharmacyProfileScreen> {
  String _name    = '';
  String _email   = '';
  String _phone   = '';
  String _address = '';
  bool   _locationSet     = false;
  double? _pharmacyLat;
  double? _pharmacyLng;
  int    _totalOrders     = 0;
  int    _deliveredOrders = 0;
  bool   _loading         = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final userDoc = await FirebaseFirestore.instance
        .collection('users').doc(uid).get();
    final data  = userDoc.data() ?? {};
    final name   = data['name']      as String? ?? '';
    final email  = data['email']     as String? ?? '';
    final phone  = data['phone']     as String? ?? '';
    final addr   = data['address']   as String? ?? '';
    final lat    = (data['latitude']  as num?)?.toDouble();
    final lng    = (data['longitude'] as num?)?.toDouble();
    final hasLoc = lat != null;

    // Count orders for this pharmacy by pharmacyId
    final ordersSnap = await FirebaseFirestore.instance
        .collection('orders')
        .where('pharmacyId', isEqualTo: uid)
        .get();
    final total     = ordersSnap.docs.length;
    final delivered = ordersSnap.docs
        .where((d) => d.data()['status'] == 'delivered')
        .length;

    if (mounted) {
      setState(() {
        _name            = name;
        _email           = email;
        _phone           = phone;
        _address         = addr;
        _locationSet     = hasLoc;
        _pharmacyLat     = lat;
        _pharmacyLng     = lng;
        _totalOrders     = total;
        _deliveredOrders = delivered;
        _loading         = false;
      });
    }
  }

  Future<void> _pickLocationOnMap() async {
    final initial = (_pharmacyLat != null && _pharmacyLng != null)
        ? LatLng(_pharmacyLat!, _pharmacyLng!)
        : null;
    final picked = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => _LocationPickerScreen(initialPosition: initial),
      ),
    );
    if (picked == null) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'latitude':  picked.latitude,
        'longitude': picked.longitude,
      });
      setState(() {
        _locationSet = true;
        _pharmacyLat = picked.latitude;
        _pharmacyLng = picked.longitude;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Location saved! You will now appear on the patient map.'),
        backgroundColor: Colors.green,
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error saving location: $e'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  Future<void> _editName() async {
    final ctrl = TextEditingController(text: _name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Pharmacy Name'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Pharmacy Name',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.pharmacyRole),
              child: const Text('Save')),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && result != _name) {
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid == null) return;
        await FirebaseFirestore.instance
            .collection('users').doc(uid).update({'name': result});
        setState(() => _name = result);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Name updated successfully'),
            backgroundColor: AppColors.success,
          ));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.error,
          ));
        }
      }
    }
  }

  Future<void> _editPhone() async {
    final ctrl = TextEditingController(text: _phone);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Phone Number'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
              labelText: 'Phone', border: OutlineInputBorder()),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.pharmacyRole),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result != _phone) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance
          .collection('users').doc(uid).update({'phone': result});
      if (mounted) setState(() => _phone = result);
    }
  }

  Future<void> _editAddress() async {
    final ctrl = TextEditingController(text: _address);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pharmacy Address'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder()),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.pharmacyRole),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result != _address) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      try {
        await FirebaseFirestore.instance
            .collection('users').doc(uid).update({'address': result});
        if (mounted) setState(() => _address = result);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Failed to update address: $e'),
            backgroundColor: AppColors.error,
          ));
        }
      }
    }
  }

  Future<void> _setLocation() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Location permission denied'), backgroundColor: Colors.orange));
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'latitude': pos.latitude,
        'longitude': pos.longitude,
      });
      if (mounted) {
        setState(() => _locationSet = true);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Location saved! You will now appear on the map.'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error getting location: $e'), backgroundColor: AppColors.error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
            child: CircularProgressIndicator(color: AppColors.pharmacyRole)),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Pharmacy Profile'),
        backgroundColor: AppColors.pharmacyRole,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 12),
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 52,
                  backgroundColor: AppColors.pharmacyRole.withValues(alpha: 0.15),
                  child: Text(
                    _name.isNotEmpty ? _name[0].toUpperCase() : 'P',
                    style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: AppColors.pharmacyRole),
                  ),
                ),
                GestureDetector(
                  onTap: _editName,
                  child: Container(
                    width: 32, height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.pharmacyRole,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(Icons.edit, color: Colors.white, size: 16),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(_name,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold)),
          ),
          const Center(
            child: Text('Pharmacy',
                style: TextStyle(
                    color: AppColors.pharmacyRole,
                    fontWeight: FontWeight.w500)),
          ),
          const SizedBox(height: 24),

          // Stats row
          Row(children: [
            _statCard('Total Orders', '$_totalOrders', Icons.receipt_long, Colors.blue),
            const SizedBox(width: 12),
            _statCard('Delivered', '$_deliveredOrders', Icons.done_all, Colors.green),
            const SizedBox(width: 12),
            _statCard('Completion',
                _totalOrders > 0
                    ? '${((_deliveredOrders / _totalOrders) * 100).toStringAsFixed(0)}%'
                    : '0%',
                Icons.pie_chart_outline, AppColors.pharmacyRole),
          ]),

          const SizedBox(height: 20),

          // Info card
          _card([
            _infoRow(Icons.storefront_outlined, 'Pharmacy Name', _name),
            const Divider(height: 1),
            _infoRow(Icons.email_outlined, 'Email', _email),
            const Divider(height: 1),
            _infoRow(Icons.phone_outlined, 'Phone',
                _phone.isNotEmpty ? _phone : 'Not set'),
            const Divider(height: 1),
            _infoRow(Icons.location_on_outlined, 'Address',
                _address.isNotEmpty ? _address : 'Not set'),
            const Divider(height: 1),
            _infoRow(Icons.my_location_rounded, 'Map Location',
                _locationSet ? 'Set — visible on patient map' : 'Not set — tap to set'),
          ]),

          const SizedBox(height: 16),

          // Actions card
          _card([
            _actionRow(Icons.edit_outlined, 'Edit Pharmacy Name', _editName),
            const Divider(height: 1),
            _actionRow(Icons.phone_outlined, 'Edit Phone Number', _editPhone),
            const Divider(height: 1),
            _actionRow(Icons.home_work_outlined, 'Edit Address', _editAddress),
            const Divider(height: 1),
            _actionRow(
                _locationSet ? Icons.my_location : Icons.add_location_alt_outlined,
                _locationSet ? 'Update Location via GPS' : 'Set Location via GPS',
                _setLocation),
            const Divider(height: 1),
            _actionRow(
                Icons.map_outlined,
                'Pick Location on Map',
                _pickLocationOnMap),
          ]),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 6)
            ],
          ),
          child: Column(children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(value,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: color)),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textSecondary)),
          ]),
        ),
      );

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        child: Column(children: children),
      );

  Widget _infoRow(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Icon(icon, size: 20, color: AppColors.pharmacyRole),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary)),
              Text(value,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2),
            ]),
          ),
        ]),
      );

  Widget _actionRow(IconData icon, String label, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(children: [
            Icon(icon, size: 20, color: AppColors.pharmacyRole),
            const SizedBox(width: 12),
            Expanded(
                child: Text(label,
                    style: const TextStyle(fontSize: 15))),
            const Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ]),
        ),
      );
}

// ── Full-screen map for location selection ────────────────────────────────────
class _LocationPickerScreen extends StatefulWidget {
  final LatLng? initialPosition;
  const _LocationPickerScreen({this.initialPosition});
  @override
  State<_LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<_LocationPickerScreen> {
  static const _defaultCenter = LatLng(6.9271, 79.8612); // Colombo
  LatLng? _pin;

  @override
  void initState() {
    super.initState();
    _pin = widget.initialPosition;
  }

  @override
  Widget build(BuildContext context) {
    final center = _pin ?? widget.initialPosition ?? _defaultCenter;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pick Pharmacy Location'),
        backgroundColor: AppColors.pharmacyRole,
        foregroundColor: Colors.white,
      ),
      body: Stack(children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: _pin != null ? 15 : 12,
            onTap: (_, point) => setState(() => _pin = point),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.medicare_app',
              maxZoom: 19,
            ),
            if (_pin != null)
              MarkerLayer(markers: [
                Marker(
                  point: _pin!,
                  width: 50,
                  height: 50,
                  child: Stack(alignment: Alignment.center, children: [
                    Icon(Icons.location_on, color: AppColors.pharmacyRole, size: 50),
                    const Positioned(
                      top: 5,
                      child: Icon(Icons.storefront, color: Colors.white, size: 16),
                    ),
                  ]),
                ),
              ]),
          ],
        ),
        // Instruction banner
        Positioned(
          top: 12, left: 16, right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.93),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8)],
            ),
            child: Row(children: [
              const Icon(Icons.touch_app, color: AppColors.pharmacyRole, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _pin == null ? 'Tap on the map to place your pharmacy' : 'Tap to move the pin',
                  style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                ),
              ),
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.pharmacyRole),
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Cancel',
                    style: TextStyle(color: AppColors.pharmacyRole)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Confirm Location'),
                onPressed: _pin == null ? null : () => Navigator.pop(context, _pin),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.pharmacyRole,
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
