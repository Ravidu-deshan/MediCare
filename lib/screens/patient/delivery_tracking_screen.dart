import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/constants/app_colors.dart';
import '../../models/order_model.dart';

class DeliveryTrackingScreen extends StatefulWidget {
  final OrderModel order;
  const DeliveryTrackingScreen({super.key, required this.order});
  @override
  State<DeliveryTrackingScreen> createState() => _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState extends State<DeliveryTrackingScreen> {
  final MapController _mapController = MapController();
  LatLng? _agentPos;
  LatLng? _pharmacyPos;
  LatLng? _patientPos;
  bool    _pickedUp = false;
  String  _status   = '';
  bool    _mapReady = false;

  @override
  void initState() {
    super.initState();
    // Pre-populate pins from order model
    final pLat = widget.order.pharmacyLat;
    final pLng = widget.order.pharmacyLng;
    if (pLat != null && pLng != null) _pharmacyPos = LatLng(pLat, pLng);

    final hLat = widget.order.patientLat;
    final hLng = widget.order.patientLng;
    if (hLat != null && hLng != null) _patientPos = LatLng(hLat, hLng);

    _pickedUp = widget.order.pickedUp;
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _fitMarkers() {
    if (!_mapReady) return;
    // After pickup: focus agent ↔ patient; before pickup: focus pharmacy ↔ agent
    List<LatLng> pts;
    if (_pickedUp) {
      pts = [if (_agentPos != null) _agentPos!, if (_patientPos != null) _patientPos!];
    } else {
      pts = [if (_pharmacyPos != null) _pharmacyPos!, if (_agentPos != null) _agentPos!];
    }
    if (pts.length < 2) return;
    final bounds = LatLngBounds.fromPoints(pts);
    _mapController.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(60)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Track Your Delivery'),
        backgroundColor: AppColors.deliveryRole,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .doc(widget.order.id)
            .snapshots(),
        builder: (ctx, snap) {
          if (snap.hasData && snap.data!.exists) {
            final data  = snap.data!.data() as Map<String, dynamic>;
            _status     = data['status'] as String? ?? '';
            _pickedUp   = data['pickedUp'] as bool? ?? false;

            final lat   = (data['agentLat']    as num?)?.toDouble();
            final lng   = (data['agentLng']    as num?)?.toDouble();
            final pLat  = (data['pharmacyLat'] as num?)?.toDouble();
            final pLng  = (data['pharmacyLng'] as num?)?.toDouble();
            final hLat  = (data['patientLat']  as num?)?.toDouble();
            final hLng  = (data['patientLng']  as num?)?.toDouble();

            if (pLat != null && pLng != null) _pharmacyPos = LatLng(pLat, pLng);
            if (hLat != null && hLng != null) _patientPos  = LatLng(hLat, hLng);

            if (lat != null && lng != null) {
              final newPos  = LatLng(lat, lng);
              final isFirst = _agentPos == null;
              _agentPos = newPos;
              if (_mapReady) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (isFirst) {
                    _fitMarkers();
                  } else {
                    _mapController.move(_agentPos!, 15);
                  }
                });
              }
            }
          }

          final isDelivered   = _status == 'delivered';
          final isOutForDeliv = _status == 'outForDelivery';
          final hasPos        = _agentPos != null;
          final defaultPos    = const LatLng(6.9271, 79.8612);

          // Status banner message
          String bannerText;
          if (isDelivered) {
            bannerText = 'Your order has been delivered!';
          } else if (isOutForDeliv) {
            if (_pickedUp) {
              bannerText = hasPos
                  ? 'Agent has your medicines — heading to you now 🏠'
                  : 'Agent picked up — heading to you now';
            } else {
              bannerText = hasPos
                  ? 'Agent is collecting from pharmacy — on the way soon'
                  : 'Agent accepted — waiting for GPS signal...';
            }
          } else {
            bannerText = 'Preparing your order for pickup';
          }

          return Column(children: [
            // Status banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: isDelivered
                  ? Colors.green
                  : isOutForDeliv
                      ? (_pickedUp ? Colors.green.shade700 : AppColors.deliveryRole)
                      : Colors.orange,
              child: Row(children: [
                Icon(
                  isDelivered ? Icons.check_circle
                      : (_pickedUp ? Icons.home : Icons.delivery_dining),
                  color: Colors.white, size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(bannerText,
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                if (isOutForDeliv && hasPos)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.25),
                        borderRadius: BorderRadius.circular(10)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.gps_fixed, color: Colors.white, size: 12),
                      SizedBox(width: 4),
                      Text('LIVE', style: TextStyle(color: Colors.white,
                          fontSize: 11, fontWeight: FontWeight.bold)),
                    ]),
                  ),
              ]),
            ),

            // Map
            Expanded(
              flex: 3,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: hasPos ? _agentPos! : defaultPos,
                  initialZoom: 15,
                  onMapReady: () => setState(() => _mapReady = true),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.medicare_app',
                    maxZoom: 19,
                  ),
                  MarkerLayer(markers: [
                    // Pharmacy pickup pin (green)
                    if (_pharmacyPos != null)
                      Marker(
                        point: _pharmacyPos!,
                        width: 50, height: 50,
                        child: Stack(alignment: Alignment.center, children: [
                          Icon(Icons.location_on,
                              color: Colors.green.shade700, size: 50),
                          const Positioned(
                            top: 5,
                            child: Icon(Icons.local_pharmacy,
                                color: Colors.white, size: 16),
                          ),
                        ]),
                      ),
                    // Patient home pin (red house)
                    if (_patientPos != null)
                      Marker(
                        point: _patientPos!,
                        width: 52, height: 52,
                        child: Stack(alignment: Alignment.center, children: [
                          const Icon(Icons.location_on, color: Colors.red, size: 52),
                          const Positioned(
                            top: 6,
                            child: Icon(Icons.home, color: Colors.white, size: 17),
                          ),
                        ]),
                      ),
                    // Agent marker (pulse style)
                    if (hasPos)
                      Marker(
                        point: _agentPos!,
                        width: 56, height: 56,
                        child: Stack(alignment: Alignment.center, children: [
                          Container(
                            width: 56, height: 56,
                            decoration: BoxDecoration(
                              color: AppColors.deliveryRole.withOpacity(0.2),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 40, height: 40,
                            decoration: const BoxDecoration(
                              color: AppColors.deliveryRole,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.delivery_dining,
                                color: Colors.white, size: 22),
                          ),
                        ]),
                      ),
                  ]),
                ],
              ),
            ),

            // Map legend
            if (_pharmacyPos != null || _patientPos != null || hasPos)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(children: [
                  if (_pharmacyPos != null) ...[
                    Icon(Icons.location_on, color: Colors.green.shade700, size: 16),
                    const SizedBox(width: 4),
                    Text('Pharmacy', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                    const SizedBox(width: 12),
                  ],
                  if (_patientPos != null) ...[
                    const Icon(Icons.location_on, color: Colors.red, size: 16),
                    const SizedBox(width: 4),
                    Text('Your Home', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                    const SizedBox(width: 12),
                  ],
                  if (hasPos) ...[
                    Container(
                      width: 14, height: 14,
                      decoration: const BoxDecoration(
                          color: AppColors.deliveryRole, shape: BoxShape.circle),
                      child: const Icon(Icons.delivery_dining, color: Colors.white, size: 9),
                    ),
                    const SizedBox(width: 4),
                    Text('Agent', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  ],
                ]),
              ),

            // No signal overlay
            if (!hasPos && isOutForDeliv)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2,
                          color: AppColors.deliveryRole)),
                  const SizedBox(width: 10),
                  Text('Waiting for agent location...',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                ]),
              ),

            // Info panel
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                if (widget.order.deliveryAgentName?.isNotEmpty == true)
                  _InfoRow(icon: Icons.person_pin_circle,
                      label: 'Delivery Agent',
                      value: widget.order.deliveryAgentName!,
                      iconColor: AppColors.deliveryRole),
                const SizedBox(height: 8),
                _InfoRow(
                  icon: Icons.home_outlined,
                  label: 'Delivering to',
                  value: widget.order.deliveryAddress.isNotEmpty
                      ? widget.order.deliveryAddress
                      : 'Your saved address',
                  iconColor: Colors.red,
                ),
                if (widget.order.totalAmount != null) ...[
                  const SizedBox(height: 8),
                  _InfoRow(
                    icon: Icons.payments_outlined,
                    label: 'Amount due',
                    value: 'LKR ${widget.order.totalAmount!.toStringAsFixed(2)}',
                    iconColor: Colors.green.shade700,
                  ),
                ],
                if (isDelivered) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.green.shade200)),
                    child: const Row(children: [
                      Icon(Icons.done_all, color: Colors.green),
                      SizedBox(width: 10),
                      Text('Order delivered successfully!',
                          style: TextStyle(color: Colors.green,
                              fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ],
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;
  const _InfoRow({required this.icon, required this.label,
      required this.value, required this.iconColor});

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start,
      children: [
    Icon(icon, color: iconColor, size: 20),
    const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      Text(value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
    ])),
  ]);
}

// Tracking: red house pin for patient home, map auto-focuses based on pickedUp status
// Tracking: red house pin for patient home, map auto-focuses based on pickedUp status

// Banner: dynamic message reflects pickedUp stage - pharmacy leg vs patient delivery leg
