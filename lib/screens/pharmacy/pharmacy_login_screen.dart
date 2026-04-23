import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../services/fcm_service.dart';

class PharmacyLoginScreen extends StatefulWidget {
  const PharmacyLoginScreen({super.key});
  @override
  State<PharmacyLoginScreen> createState() => _PharmacyLoginScreenState();
}

class _PharmacyLoginScreenState extends State<PharmacyLoginScreen> {
  final _formKey   = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _obscure  = true;
  bool _loading  = false;
  bool _isRegister = false;
  final _nameCtrl    = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  // Pharmacy GPS location (set via map picker)
  double? _pharmLat, _pharmLng;

  @override
  void dispose() {
    _emailCtrl.dispose(); _passCtrl.dispose();
    _nameCtrl.dispose(); _addressCtrl.dispose(); _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      if (_isRegister) {
        await _register();
      } else {
        await _login();
      }
    } on FirebaseAuthException catch (e) {
      _showError(e.message ?? 'Authentication failed');
    } catch (e) {
      _showError('Error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _login() async {
    final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: _emailCtrl.text.trim(),
      password: _passCtrl.text,
    );
    // Verify this is a pharmacy account
    final doc = await FirebaseFirestore.instance
        .collection('users').doc(cred.user!.uid).get();
    final role = doc.data()?['role'] as String? ?? '';
    if (!doc.exists || role.isEmpty) {
      await FirebaseAuth.instance.signOut();
      _showError('No pharmacy account found for this email. Please register first.');
      setState(() => _isRegister = true);
      return;
    }
    if (role != 'pharmacy') {
      await FirebaseAuth.instance.signOut();
      _showError('This email is registered as a "$role" account. Please use the correct login screen.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cached_role_${cred.user!.uid}', 'pharmacy');
    await FcmService.saveFcmToken(cred.user!.uid);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.pharmacyDashboard);
  }

  Future<void> _openMapPicker() async {
    // Try to seed the map with device GPS
    LatLng initial = const LatLng(6.9271, 79.8612); // Colombo default
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high);
        initial = LatLng(pos.latitude, pos.longitude);
      }
    } catch (_) {}

    if (!mounted) return;

    final result = await showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _MapPickerSheet(
        initialPosition: _pharmLat != null
            ? LatLng(_pharmLat!, _pharmLng!)
            : initial,
      ),
    );

    if (result != null && mounted) {
      setState(() { _pharmLat = result.latitude; _pharmLng = result.longitude; });
    }
  }

  Future<void> _register() async {
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: _emailCtrl.text.trim(),
      password: _passCtrl.text,
    );
    final uid = cred.user!.uid;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'uid':       uid,
      'name':      _nameCtrl.text.trim(),
      'email':     _emailCtrl.text.trim(),
      'phone':     _phoneCtrl.text.trim(),
      'address':   _addressCtrl.text.trim(),
      'role':      'pharmacy',
      'isOnline':  false,
      if (_pharmLat != null) 'latitude':  _pharmLat,
      if (_pharmLng != null) 'longitude': _pharmLng,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cached_role_$uid', 'pharmacy');
    await FcmService.saveFcmToken(uid);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.pharmacyDashboard);
  }

  Future<void> _forgotPassword() async {
    final emailCtrl = TextEditingController(text: _emailCtrl.text.trim());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Enter your email address to receive a password reset link.'),
          const SizedBox(height: 16),
          TextField(
            controller: emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              hintText: 'Email address',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.pharmacyRole),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send Link'),
          ),
        ],
      ),
    );
    final email = emailCtrl.text.trim();
    emailCtrl.dispose();
    if (confirmed != true) return;
    if (email.isEmpty || !email.contains('@')) {
      _showError('Enter a valid email address');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Password reset email sent. Check your inbox.'),
        backgroundColor: Colors.green,
      ));
    } on FirebaseAuthException catch (e) {
      _showError(e.message ?? 'Failed to send reset email');
    }
  }

  void _showError(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.error));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 16)],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.arrow_back, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  const Center(
                    child: Icon(Icons.local_pharmacy, size: 64, color: AppColors.pharmacyRole),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(_isRegister ? 'Register Pharmacy' : 'Pharmacy Login',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(_isRegister ? 'Create your pharmacy account' : 'Sign in to your pharmacy',
                        style: const TextStyle(color: AppColors.textSecondary)),
                  ),
                  const SizedBox(height: 28),
                  if (_isRegister) ...[
                    const Text('Pharmacy Name', style: TextStyle(fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        hintText: 'e.g. City Pharmacy',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    const Text('Phone Number', style: TextStyle(fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        hintText: 'e.g. 0771234567',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    const Text('Pharmacy Address', style: TextStyle(fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _addressCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText: 'Street address, city',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    // Map location picker
                    OutlinedButton.icon(
                      icon: Icon(
                        _pharmLat != null
                            ? Icons.location_on
                            : Icons.add_location_alt_outlined,
                        color: _pharmLat != null ? Colors.green : AppColors.pharmacyRole,
                      ),
                      label: Text(
                        _pharmLat != null
                            ? 'Location set ✓ (tap to change)'
                            : 'Pin Location on Map (recommended)',
                        style: TextStyle(
                          color: _pharmLat != null ? Colors.green : AppColors.pharmacyRole,
                          fontSize: 13,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                            color: _pharmLat != null ? Colors.green : AppColors.pharmacyRole),
                        minimumSize: const Size(double.infinity, 44),
                      ),
                      onPressed: _openMapPicker,
                    ),
                    const SizedBox(height: 16),
                  ],
                  const Text('Email', style: TextStyle(fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                        hintText: 'Enter your email',
                        prefixIcon: Icon(Icons.email_outlined)),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Email is required';
                      if (!v.contains('@')) return 'Enter a valid email';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Password', style: TextStyle(fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      hintText: 'Minimum 6 characters',
                      prefixIcon: const Icon(Icons.lock_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Password is required';
                      if (v.length < 6) return 'Minimum 6 characters';
                      return null;
                    },
                  ),
                  if (!_isRegister) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _loading ? null : _forgotPassword,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Forgot password?',
                            style: TextStyle(color: AppColors.pharmacyRole, fontSize: 13)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.pharmacyRole,
                        minimumSize: const Size(double.infinity, 52)),
                    child: _loading
                        ? const SizedBox(height: 20, width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : Text(_isRegister ? 'Create Account' : 'Login',
                            style: const TextStyle(fontSize: 16)),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: GestureDetector(
                      onTap: () => setState(() => _isRegister = !_isRegister),
                      child: Text.rich(TextSpan(
                        text: _isRegister ? 'Already have an account? ' : "Don't have an account? ",
                        style: const TextStyle(color: AppColors.textSecondary),
                        children: [
                          TextSpan(
                            text: _isRegister ? 'Login' : 'Register',
                            style: const TextStyle(
                                color: AppColors.pharmacyRole, fontWeight: FontWeight.w600),
                          ),
                        ],
                      )),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Map Picker Bottom Sheet ────────────────────────────────────────────────────
class _MapPickerSheet extends StatefulWidget {
  final LatLng initialPosition;
  const _MapPickerSheet({required this.initialPosition});
  @override
  State<_MapPickerSheet> createState() => _MapPickerSheetState();
}

class _MapPickerSheetState extends State<_MapPickerSheet> {
  late LatLng _picked;
  final MapController _ctrl = MapController();

  @override
  void initState() {
    super.initState();
    _picked = widget.initialPosition;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.74,
      child: Column(children: [
        const SizedBox(height: 12),
        Container(
          width: 40, height: 4,
          decoration: BoxDecoration(
              color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            const Icon(Icons.add_location_alt, color: AppColors.pharmacyRole),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Tap on the map to set your pharmacy location',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
          ]),
        ),
        Text(
          '📍 ${_picked.latitude.toStringAsFixed(5)}, ${_picked.longitude.toStringAsFixed(5)}',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: FlutterMap(
            mapController: _ctrl,
            options: MapOptions(
              initialCenter: _picked,
              initialZoom: 15,
              onTap: (_, latLng) => setState(() => _picked = latLng),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.medicare_app',
                maxZoom: 19,
              ),
              MarkerLayer(markers: [
                Marker(
                  point: _picked,
                  width: 52, height: 52,
                  child: Stack(alignment: Alignment.center, children: [
                    Icon(Icons.location_on, color: AppColors.pharmacyRole, size: 52),
                    const Positioned(
                      top: 6,
                      child: Icon(Icons.local_pharmacy, color: Colors.white, size: 17),
                    ),
                  ]),
                ),
              ]),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
              16, 12, 16, MediaQuery.of(context).viewInsets.bottom + 16),
          child: ElevatedButton.icon(
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Confirm This Location'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.pharmacyRole,
              minimumSize: const Size(double.infinity, 48),
            ),
            onPressed: () => Navigator.pop(context, _picked),
          ),
        ),
      ]),
    );
  }
}

// Map picker: tap OpenStreetMap to pin exact pharmacy GPS location on registration
// Map picker: tap OpenStreetMap to pin exact pharmacy GPS location on registration
