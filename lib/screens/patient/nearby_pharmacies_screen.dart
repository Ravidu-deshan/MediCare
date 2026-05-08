import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/constants/app_colors.dart';
import '../../services/firestore_service.dart';

class NearbyPharmaciesScreen extends StatefulWidget {
  const NearbyPharmaciesScreen({super.key});
  @override
  State<NearbyPharmaciesScreen> createState() => _NearbyPharmaciesScreenState();
}

class _NearbyPharmaciesScreenState extends State<NearbyPharmaciesScreen> {
  final MapController _mapController = MapController();
  LatLng _center = const LatLng(6.9271, 79.8612); // Colombo default
  LatLng? _myPos;

  String? _selectedPharmacyId;
  String? _selectedPharmacyName;
  bool    _selectedIsOnline = false;
  File?   _prescriptionImage;
  final   _notesController = TextEditingController();
  bool    _uploading = false;
  List<QueryDocumentSnapshot> _pharmacies = [];

  @override
  void initState() {
    super.initState();
    _locateMe();
  }

  @override
  void dispose() {
    _mapController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _locateMe() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high);
        final ll = LatLng(pos.latitude, pos.longitude);
        if (mounted) {
          setState(() {
            _myPos  = ll;
            _center = ll;
          });
          _mapController.move(ll, 13);
        }
      }
    } catch (_) {}
  }

  void _selectPharmacy(QueryDocumentSnapshot doc) {
    final data     = doc.data() as Map<String, dynamic>;
    final isOnline = data['isOnline'] != false;
    setState(() {
      _selectedPharmacyId   = doc.id;
      _selectedPharmacyName = data['name'] ?? 'Pharmacy';
      _selectedIsOnline     = isOnline;
    });
    // Centre map on selected pharmacy if it has coordinates
    final lat = (data['latitude']  as num?)?.toDouble();
    final lng = (data['longitude'] as num?)?.toDouble();
    if (lat != null && lng != null) {
      _mapController.move(LatLng(lat, lng), 15);
    }
    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('This pharmacy is currently offline'),
        backgroundColor: Colors.orange,
        duration: Duration(seconds: 2),
      ));
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    // maxWidth/maxHeight + quality 40 keeps Firestore base64 well under 1 MB
    final xfile = await ImagePicker().pickImage(
      source: source,
      imageQuality: 40,
      maxWidth: 900,
      maxHeight: 900,
    );
    if (xfile != null && mounted) {
      setState(() => _prescriptionImage = File(xfile.path));
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.camera_alt_rounded, color: AppColors.primary),
            title: const Text('Take a photo'),
            onTap: () { Navigator.pop(context); _pickImage(ImageSource.camera); },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded, color: AppColors.primary),
            title: const Text('Choose from gallery'),
            onTap: () { Navigator.pop(context); _pickImage(ImageSource.gallery); },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  /// Encode prescription image as a base64 data-URL and store it in Firestore.
  /// No Firebase Storage required — works on Spark (free) plan.
  Future<String?> _encodePrescription() async {
    if (_prescriptionImage == null) return null;
    final bytes = await _prescriptionImage!.readAsBytes();
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  Future<void> _placeOrder() async {
    if (_selectedPharmacyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please select a pharmacy first'),
          backgroundColor: Colors.orange));
      return;
    }
    if (!_selectedIsOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Selected pharmacy is offline. Choose an online pharmacy.'),
          backgroundColor: Colors.orange));
      return;
    }
    setState(() => _uploading = true);
    try {
      final uid  = FirebaseAuth.instance.currentUser?.uid ?? '';
      final doc  = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = doc.data() ?? {};
      final name = data['name'] ?? 'Patient';
      final addr = data['homeAddress'] as String? ?? '';
      final phone = data['phone'] as String? ?? '';

      final url     = await _encodePrescription() ?? '';
      final homeLat = (data['homeLatitude']  as num?)?.toDouble();
      final homeLng = (data['homeLongitude'] as num?)?.toDouble();

      await FirestoreService.createOrder(
        patientId:       uid,
        patientName:     name,
        pharmacyId:      _selectedPharmacyId!,
        pharmacyName:    _selectedPharmacyName!,
        prescriptionUrl: url,
        notes:           _notesController.text.trim(),
        deliveryAddress: addr,
        patientPhone:    phone,
        patientLat:      homeLat,
        patientLng:      homeLng,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Order placed! Waiting for pharmacy to respond.'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 3),
      ));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // My location marker
    if (_myPos != null) {
      markers.add(Marker(
        point: _myPos!,
        width: 44,
        height: 44,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.blue.shade600,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(Icons.person_pin, color: Colors.white, size: 22),
        ),
      ));
    }

    // Pharmacy markers
    for (final doc in _pharmacies) {
      final data     = doc.data() as Map<String, dynamic>;
      final lat      = (data['latitude']  as num?)?.toDouble();
      final lng      = (data['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      // null means field never set → treat as online; false means explicitly offline
      final isOnline  = data['isOnline'] != false;
      final isSelected = _selectedPharmacyId == doc.id;

      markers.add(Marker(
        point: LatLng(lat, lng),
        width:  isSelected ? 52 : 44,
        height: isSelected ? 52 : 44,
        child: GestureDetector(
          onTap: () => _selectPharmacy(doc),
          child: Stack(alignment: Alignment.center, children: [
            Icon(
              Icons.location_on,
              color: isSelected
                  ? AppColors.pharmacyRole
                  : isOnline ? Colors.green : Colors.grey,
              size: isSelected ? 52 : 44,
            ),
            Positioned(
              top: 4,
              child: Icon(Icons.local_pharmacy,
                  color: Colors.white, size: isSelected ? 18 : 14),
            ),
          ]),
        ),
      ));
    }
    return markers;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Panel already offsets for keyboard via viewInsets.bottom in its own
      // padding — letting Scaffold also shrink would double-count the keyboard
      // and cause a 148 px RenderFlex overflow on smaller screens.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: const Text('Find Pharmacy & Order')),
      backgroundColor: AppColors.background,
      body: StreamBuilder<QuerySnapshot>(
        stream: FirestoreService.onlinePharmaciesStream(),
        builder: (ctx, snap) {
          if (snap.hasData) _pharmacies = snap.data!.docs;

          final onlineCount = _pharmacies
              .where((d) => (d.data() as Map<String, dynamic>)['isOnline'] == true)
              .length;

          return Column(children: [
            // ── OpenStreetMap ───────────────────────────────────────────
            SizedBox(
              height: 220,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _center,
                  initialZoom: 12,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.medicare_app',
                    maxZoom: 19,
                  ),
                  MarkerLayer(markers: _buildMarkers()),
                ],
              ),
            ),

            // ── Status bar ──────────────────────────────────────────────
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                Container(width: 8, height: 8,
                    decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('$onlineCount online',
                    style: const TextStyle(fontSize: 13, color: Colors.green,
                        fontWeight: FontWeight.w600)),
                const SizedBox(width: 16),
                Text('${_pharmacies.length} registered',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                const Spacer(),
                // My location button
                GestureDetector(
                  onTap: _locateMe,
                  child: const Icon(Icons.my_location, color: AppColors.primary, size: 22),
                ),
              ]),
            ),

            // ── Pharmacy list ───────────────────────────────────────────
            Expanded(
              child: _pharmacies.isEmpty &&
                      snap.connectionState == ConnectionState.waiting
                  ? const Center(child: CircularProgressIndicator())
                  : _pharmacies.isEmpty
                      ? _emptyState()
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          itemCount: _pharmacies.length,
                          itemBuilder: (ctx, i) => _PharmacyTile(
                            doc: _pharmacies[i],
                            selected: _selectedPharmacyId == _pharmacies[i].id,
                            onTap: () => _selectPharmacy(_pharmacies[i]),
                          ),
                        ),
            ),

            // ── Order panel ─────────────────────────────────────────────
            if (_selectedPharmacyId != null)
              _BottomOrderPanel(
                pharmacyName:      _selectedPharmacyName!,
                isOnline:          _selectedIsOnline,
                prescriptionImage: _prescriptionImage,
                notesController:   _notesController,
                uploading:         _uploading,
                onPickImage:       _showImageSourceSheet,
                onPlaceOrder:      _placeOrder,
              ),
          ]);
        },
      ),
    );
  }

  Widget _emptyState() => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.local_pharmacy_outlined, size: 64, color: Colors.grey.shade400),
      const SizedBox(height: 16),
      const Text('No registered pharmacies found',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 15)),
    ]),
  );
}

// ── Pharmacy Tile ──────────────────────────────────────────────────────────────
class _PharmacyTile extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  final bool selected;
  final VoidCallback onTap;
  const _PharmacyTile({required this.doc, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final data     = doc.data() as Map<String, dynamic>;
    final name     = data['name'] ?? 'Pharmacy';
    final isOnline = data['isOnline'] != false;
    final address  = data['address'] as String? ?? '';
    final hasPin   = data['latitude'] != null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.pharmacyRole.withOpacity(0.07) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? AppColors.pharmacyRole : Colors.transparent, width: 2),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 6)],
        ),
        child: Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
              color: (isOnline ? AppColors.pharmacyRole : Colors.grey).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.local_pharmacy,
                color: isOnline ? AppColors.pharmacyRole : Colors.grey, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            if (address.isNotEmpty)
              Text(address,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Row(children: [
              Container(width: 7, height: 7,
                  decoration: BoxDecoration(
                      color: isOnline ? Colors.green : Colors.grey.shade400,
                      shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text(isOnline ? 'Online' : 'Offline',
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600,
                      color: isOnline ? Colors.green : Colors.grey.shade500)),
              if (hasPin) ...[
                const SizedBox(width: 8),
                const Icon(Icons.location_on, size: 11, color: AppColors.textSecondary),
                const Text(' On map', style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
              ],
            ]),
          ])),
          if (selected) const Icon(Icons.check_circle, color: AppColors.pharmacyRole, size: 20),
        ]),
      ),
    );
  }
}

// ── Bottom Order Panel ─────────────────────────────────────────────────────────
class _BottomOrderPanel extends StatelessWidget {
  final String pharmacyName;
  final bool isOnline;
  final File? prescriptionImage;
  final TextEditingController notesController;
  final bool uploading;
  final VoidCallback onPickImage;
  final VoidCallback onPlaceOrder;

  const _BottomOrderPanel({
    required this.pharmacyName,
    required this.isOnline,
    required this.prescriptionImage,
    required this.notesController,
    required this.uploading,
    required this.onPickImage,
    required this.onPlaceOrder,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1),
            blurRadius: 12, offset: const Offset(0, -3))],
      ),
      padding: EdgeInsets.fromLTRB(16, 16, 16,
          MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 40, height: 4,
            decoration: BoxDecoration(color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 12),

        Row(children: [
          const Icon(Icons.local_pharmacy, color: AppColors.pharmacyRole, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(pharmacyName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              overflow: TextOverflow.ellipsis)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (isOnline ? Colors.green : Colors.orange).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(isOnline ? 'Online' : 'Offline',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                    color: isOnline ? Colors.green : Colors.orange)),
          ),
        ]),
        const SizedBox(height: 14),

        // Prescription image picker
        GestureDetector(
          onTap: onPickImage,
          child: Container(
            height: 80,
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: prescriptionImage != null ? AppColors.primary : Colors.grey.shade300),
            ),
            child: prescriptionImage != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.file(prescriptionImage!, fit: BoxFit.cover,
                        width: double.infinity))
                : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.upload_file_rounded, color: Colors.grey.shade400, size: 28),
                    const SizedBox(width: 10),
                    Text('Upload Prescription (optional)',
                        style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
                  ]),
          ),
        ),
        const SizedBox(height: 10),

        // Notes
        TextField(
          controller: notesController,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: 'Notes (e.g. medicine name, allergies, special requests...)',
            hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        const SizedBox(height: 14),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            icon: uploading
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.send_rounded),
            label: Text(uploading ? 'Placing order...' : 'Send Order to Pharmacy',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: isOnline ? AppColors.pharmacyRole : Colors.grey,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: uploading || !isOnline ? null : onPlaceOrder,
          ),
        ),
      ]),
      ),
    );
  }
}

// Order placement: reads homeLatitude and homeLongitude from Firestore profile and embeds in order
// Order placement: reads homeLatitude and homeLongitude and embeds in order

// Multi-image upload: base64 data-URL encoding, no Firebase Storage needed
