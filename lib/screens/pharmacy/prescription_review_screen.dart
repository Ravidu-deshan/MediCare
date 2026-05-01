import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../models/order_model.dart';
import '../../services/firestore_service.dart';
import '../common/order_chat_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PHARMACY: Order details + medicine list builder
// ─────────────────────────────────────────────────────────────────────────────

class PrescriptionReviewScreen extends StatefulWidget {
  final OrderModel order;
  const PrescriptionReviewScreen({super.key, required this.order});
  @override
  State<PrescriptionReviewScreen> createState() => _PrescriptionReviewScreenState();
}

class _PrescriptionReviewScreenState extends State<PrescriptionReviewScreen> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // Auto-advance pending → processing so the patient sees "Pharmacy is reviewing"
    if (widget.order.status == OrderStatus.pending) {
      FirestoreService.updateOrderStatus(widget.order.id, 'processing')
          .catchError((_) {}); // best-effort, ignore failures
    }
  }

  // Push medicine list builder — on success pop this screen too.
  Future<void> _openMedicineListBuilder({bool revise = false}) async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _MedicineListBuilderScreen(order: widget.order),
      ),
    );
    if (sent == true && mounted && !revise) Navigator.pop(context);
  }

  // Patient confirmed → pharmacy packs & marks ready for delivery.
  Future<void> _markReadyForDelivery() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ready to Pack?'),
        content: const Text(
            'Mark this order as packed and ready for a delivery agent?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Yes, Ready for Delivery'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      await FirestoreService.updateOrderStatus(
          widget.order.id, 'readyForDelivery');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Order is now visible to delivery agents!'),
        backgroundColor: AppColors.success,
      ));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _declineOrder() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Decline Order?'),
        content: const Text('This will cancel the order permanently.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style:
                ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Decline'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      await FirestoreService.updateOrderStatus(
          widget.order.id, 'cancelled');
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order  = widget.order;
    final status = order.status;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Details'),
        backgroundColor: AppColors.pharmacyRole,
        foregroundColor: Colors.white,
      ),
      backgroundColor: AppColors.background,
      body: _loading
          ? const Center(
              child:
                  CircularProgressIndicator(color: AppColors.pharmacyRole))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                _statusBanner(order),
                const SizedBox(height: 16),

                // ── Order info card ─────────────────────────────────────
                _card([
                  _row('Patient', order.patientName,
                      Icons.person_outline),
                  const Divider(height: 1),
                  _row('Order ID',
                      '#${order.id.substring(0, 8).toUpperCase()}',
                      Icons.receipt_long_outlined),
                  const Divider(height: 1),
                  _row('Placed', _timeAgo(order.createdAt),
                      Icons.access_time_outlined),
                  if (order.totalAmount != null) ...[
                    const Divider(height: 1),
                    _row(
                      'Total',
                      'LKR ${order.totalAmount!.toStringAsFixed(2)}',
                      Icons.payments_outlined,
                      valueColor: Colors.green.shade700,
                    ),
                  ],
                  if (order.notes != null &&
                      order.notes!.isNotEmpty) ...[
                    const Divider(height: 1),
                    _row('Notes', order.notes!, Icons.notes_outlined),
                  ],
                ]),

                // ── Medicine list (once sent) ────────────────────────────
                if (order.medicineList.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('Medicine List Sent',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  _card(order.medicineList.map((m) {
                    return Column(children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        child: Row(children: [
                          Icon(
                            m.available
                                ? Icons.check_circle
                                : Icons.cancel,
                            color: m.available
                                ? Colors.green
                                : Colors.red,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(m.name,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight:
                                            FontWeight.w500)),
                                if (!m.available &&
                                    m.alternative.isNotEmpty)
                                  Text(
                                    'Alt: ${m.alternative}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color:
                                            Colors.orange.shade700,
                                        fontStyle:
                                            FontStyle.italic),
                                  ),
                              ],
                            ),
                          ),
                          if (m.available)
                            Text(
                              'LKR ${m.price.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                  fontSize: 13),
                            ),
                        ]),
                      ),
                      if (m != order.medicineList.last)
                        const Divider(height: 1),
                    ]);
                  }).toList()),
                ],

                const SizedBox(height: 16),

                // ── Prescription images (always shown) ───────────────────
                if (order.prescriptionUrls.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.pharmacyRole.withOpacity(0.3)),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6)],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.image_rounded, color: AppColors.pharmacyRole, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Prescription Image${order.prescriptionUrls.length > 1 ? "s  (${order.prescriptionUrls.length})" : ""}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.pharmacyRole),
                        ),
                        const Spacer(),
                        Text('Tap to enlarge', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                      ]),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: List.generate(order.prescriptionUrls.length, (i) {
                            final url = order.prescriptionUrls[i];
                            Widget thumb;
                            if (url.startsWith('data:image')) {
                              try {
                                final bytes = base64Decode(url.split(',').last);
                                thumb = Image.memory(bytes, fit: BoxFit.cover);
                              } catch (_) {
                                thumb = const Icon(Icons.broken_image_outlined, color: Colors.grey, size: 32);
                              }
                            } else if (url.isNotEmpty) {
                              thumb = CachedNetworkImage(
                                imageUrl: url,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                errorWidget: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.grey, size: 32),
                              );
                            } else {
                              thumb = const Icon(Icons.broken_image_outlined, color: Colors.grey, size: 32);
                            }
                            return GestureDetector(
                              onTap: () => _viewPrescription(context, url),
                              child: Container(
                                margin: const EdgeInsets.only(right: 10),
                                width: 110, height: 110,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.pharmacyRole.withOpacity(0.35), width: 1.5),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Stack(fit: StackFit.expand, children: [
                                    thumb,
                                    Positioned(
                                      bottom: 0, left: 0, right: 0,
                                      child: Container(
                                        color: Colors.black54,
                                        padding: const EdgeInsets.symmetric(vertical: 3),
                                        child: Text(
                                          order.prescriptionUrls.length > 1 ? 'Image ${i + 1}' : 'View',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ),
                                  ]),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Delivery address & phone ──────────────────────────────
                if (order.deliveryAddress.isNotEmpty || order.patientPhone.isNotEmpty) ...[
                  _card([
                    if (order.deliveryAddress.isNotEmpty)
                      _row('Delivery Address', order.deliveryAddress, Icons.location_on_outlined),
                    if (order.deliveryAddress.isNotEmpty && order.patientPhone.isNotEmpty)
                      const Divider(height: 1),
                    if (order.patientPhone.isNotEmpty)
                      _row('Patient Phone', order.patientPhone, Icons.phone_outlined),
                  ]),
                  const SizedBox(height: 16),
                ],

                // ── Chat button ──────────────────────────────────────────
                if (status != OrderStatus.cancelled &&
                    status != OrderStatus.delivered) ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Notes / Message Patient'),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                          color:
                              AppColors.pharmacyRole.withOpacity(0.5)),
                      foregroundColor: AppColors.pharmacyRole,
                      minimumSize: const Size(double.infinity, 44),
                    ),
                    onPressed: () =>
                        Navigator.push(context, MaterialPageRoute(
                      builder: (_) => OrderChatScreen(
                        orderId: order.id,
                        otherPartyName: order.patientName,
                        themeColor: AppColors.pharmacyRole,
                      ),
                    )),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Action area ──────────────────────────────────────────

                // NEW ORDER → Build medicine list
                if (status == OrderStatus.pending ||
                    status == OrderStatus.processing) ...[
                  ElevatedButton.icon(
                    icon: const Icon(Icons.medication_outlined),
                    label: const Text('Build Medicine List'),
                    onPressed: _openMedicineListBuilder,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      minimumSize: const Size(double.infinity, 52),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.cancel_outlined,
                        color: AppColors.error),
                    label: const Text('Decline',
                        style: TextStyle(color: AppColors.error)),
                    onPressed: _declineOrder,
                    style: OutlinedButton.styleFrom(
                      side:
                          const BorderSide(color: AppColors.error),
                      minimumSize:
                          const Size(double.infinity, 52),
                    ),
                  ),
                ],

                // AWAITING PATIENT → info
                if (status ==
                    OrderStatus.awaitingPatientConfirmation)
                  _infoBadge(
                    Icons.hourglass_top_rounded,
                    Colors.orange,
                    'Medicine list sent. Waiting for patient to review and confirm.',
                  ),

                // REJECTED → revise or cancel
                if (status == OrderStatus.rejectedByPatient) ...[
                  _infoBadge(
                    Icons.thumb_down_rounded,
                    Colors.red,
                    'Patient rejected the medicine list. You can revise it or cancel the order.',
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Revise & Resend Medicine List'),
                    onPressed: () =>
                        _openMedicineListBuilder(revise: true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      minimumSize: const Size(double.infinity, 52),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.cancel_outlined,
                        color: AppColors.error),
                    label: const Text('Cancel Order',
                        style: TextStyle(color: AppColors.error)),
                    onPressed: _declineOrder,
                    style: OutlinedButton.styleFrom(
                      side:
                          const BorderSide(color: AppColors.error),
                      minimumSize: const Size(double.infinity, 52),
                    ),
                  ),
                ],

                // CONFIRMED → pack and mark ready
                if (status == OrderStatus.confirmed) ...[
                  _infoBadge(
                    Icons.check_circle,
                    Colors.green,
                    'Patient confirmed! Pack it and mark ready for delivery.',
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.inventory_2_rounded),
                    label: const Text(
                        'Mark as Packed — Ready for Delivery'),
                    onPressed: _markReadyForDelivery,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      minimumSize: const Size(double.infinity, 52),
                    ),
                  ),
                ],

                if (status == OrderStatus.readyForDelivery)
                  _infoBadge(
                    Icons.local_shipping_outlined,
                    Colors.teal,
                    'Ready for pickup. Waiting for a delivery agent.',
                  ),

                if (status == OrderStatus.outForDelivery)
                  _infoBadge(
                    Icons.delivery_dining_rounded,
                    AppColors.deliveryRole,
                    'Out for delivery by ${order.deliveryAgentName ?? "agent"}.',
                  ),

                if (status == OrderStatus.awaitingPatientReceipt)
                  _infoBadge(
                    Icons.door_front_door_rounded,
                    Colors.blue,
                    'Delivered! Waiting for patient to confirm receipt.',
                  ),

                if (status == OrderStatus.delivered)
                  _infoBadge(
                    Icons.done_all_rounded,
                    Colors.grey,
                    'Delivered and confirmed by patient.',
                  ),

                if (status == OrderStatus.cancelled)
                  _infoBadge(Icons.cancel, AppColors.error,
                      'This order was cancelled.'),

                const SizedBox(height: 20),
              ]),
            ),
    );
  }

  void _viewPrescription(BuildContext context, String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _PrescriptionImageViewer(url: url),
        fullscreenDialog: true,
      ),
    );
  }

  Widget _statusBanner(OrderModel o) {
    Color color;
    IconData icon;
    switch (o.status) {
      case OrderStatus.pending:
        color = Colors.orange;
        icon = Icons.pending_rounded;
        break;
      case OrderStatus.processing:
        color = Colors.blue;
        icon = Icons.inventory_2_rounded;
        break;
      case OrderStatus.awaitingPatientConfirmation:
        color = Colors.amber.shade700;
        icon = Icons.hourglass_top_rounded;
        break;
      case OrderStatus.confirmed:
        color = Colors.green;
        icon = Icons.check_circle_rounded;
        break;
      case OrderStatus.rejectedByPatient:
        color = Colors.red;
        icon = Icons.thumb_down_rounded;
        break;
      case OrderStatus.readyForDelivery:
        color = Colors.teal;
        icon = Icons.local_shipping_rounded;
        break;
      case OrderStatus.outForDelivery:
        color = AppColors.deliveryRole;
        icon = Icons.delivery_dining_rounded;
        break;
      case OrderStatus.awaitingPatientReceipt:
        color = Colors.blue;
        icon = Icons.door_front_door_rounded;
        break;
      case OrderStatus.delivered:
        color = Colors.grey;
        icon = Icons.done_all_rounded;
        break;
      case OrderStatus.cancelled:
        color = AppColors.error;
        icon = Icons.cancel_rounded;
        break;
    }
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Text(o.statusLabel,
            style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 15)),
      ]),
    );
  }

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8)
          ],
        ),
        child: Column(children: children),
      );

  Widget _row(String label, String value, IconData icon,
          {Color? valueColor}) =>
      Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 12),
        child: Row(children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary)),
                Text(value,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: valueColor ?? AppColors.textPrimary)),
              ])),
        ]),
      );

  Widget _infoBadge(IconData icon, Color color, String text) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text, style: TextStyle(color: color))),
        ]),
      );

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MEDICINE LIST BUILDER (pharmacy fills in per-medicine details)
// ─────────────────────────────────────────────────────────────────────────────

class _MedEntry {
  final TextEditingController nameCtrl  = TextEditingController();
  final TextEditingController priceCtrl = TextEditingController(text: '0');
  final TextEditingController altCtrl   = TextEditingController();
  bool available = true;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
    altCtrl.dispose();
  }

  bool get isValid => nameCtrl.text.trim().isNotEmpty;

  Map<String, dynamic> toMap() => {
    'name':        nameCtrl.text.trim(),
    'available':   available,
    'price':       available ? (double.tryParse(priceCtrl.text) ?? 0) : 0.0,
    'alternative': available ? '' : altCtrl.text.trim(),
  };
}

class _MedicineListBuilderScreen extends StatefulWidget {
  final OrderModel order;
  const _MedicineListBuilderScreen({required this.order});
  @override
  State<_MedicineListBuilderScreen> createState() =>
      _MedicineListBuilderScreenState();
}

class _MedicineListBuilderScreenState
    extends State<_MedicineListBuilderScreen> {
  final List<_MedEntry> _entries = [_MedEntry()];
  final _notesCtrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    for (final e in _entries) e.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double get _total => _entries
      .where((e) => e.available)
      .fold(0.0, (sum, e) => sum + (double.tryParse(e.priceCtrl.text) ?? 0));

  int get _availableCount => _entries.where((e) => e.available).length;
  int get _unavailableCount =>
      _entries.where((e) => !e.available).length;

  void _addEntry() => setState(() => _entries.add(_MedEntry()));

  void _removeEntry(int i) {
    if (_entries.length == 1) return;
    setState(() {
      _entries[i].dispose();
      _entries.removeAt(i);
    });
  }

  Future<void> _sendToPatient() async {
    for (final e in _entries) {
      if (!e.isValid) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please enter a name for every medicine.'),
          backgroundColor: AppColors.error,
        ));
        return;
      }
    }

    setState(() => _sending = true);
    try {
      final list = _entries.map((e) => e.toMap()).toList();
      await FirestoreService.sendMedicineListToPatient(
        orderId:       widget.order.id,
        medicineList:  list,
        totalAmount:   _total,
        pharmacyNotes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Medicine list sent to patient!'),
        backgroundColor: AppColors.success,
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.error));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          const Text('Build Medicine List',
              style: TextStyle(fontSize: 16)),
          Text(widget.order.patientName,
              style: const TextStyle(
                  fontSize: 12, color: Colors.white70)),
        ]),
        backgroundColor: AppColors.pharmacyRole,
        foregroundColor: Colors.white,
      ),
      backgroundColor: AppColors.background,
      body: Column(children: [
        // ── Scrollable content ───────────────────────────────────
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Medicine entries
              for (int i = 0; i < _entries.length; i++)
                _buildEntryCard(i),

              // Add medicine button
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add Another Medicine'),
                onPressed: _addEntry,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                      color:
                          AppColors.pharmacyRole.withOpacity(0.5)),
                  foregroundColor: AppColors.pharmacyRole,
                  minimumSize: const Size(double.infinity, 44),
                ),
              ),
              const SizedBox(height: 20),

              // Notes to patient
              const Text('Notes to Patient (optional)',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Any message for the patient...',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),

        // ── Sticky bottom: total + send ─────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, -4))
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Summary row
            Row(children: [
              Icon(Icons.check_circle,
                  color: Colors.green.shade600, size: 16),
              const SizedBox(width: 4),
              Text('$_availableCount available',
                  style: TextStyle(
                      color: Colors.green.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
              const SizedBox(width: 12),
              if (_unavailableCount > 0) ...[
                const Icon(Icons.cancel,
                    color: Colors.red, size: 16),
                const SizedBox(width: 4),
                Text('$_unavailableCount unavailable',
                    style: const TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
              ],
              const Spacer(),
              Text('LKR ${_total.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.pharmacyRole)),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: _sending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
                label: const Text('Send Medicine List to Patient'),
                onPressed: _sending ? null : _sendToPatient,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.pharmacyRole,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _buildEntryCard(int i) {
    final entry = _entries[i];
    return StatefulBuilder(
      builder: (ctx, setLocal) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8)
          ],
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          // Header row
          Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.pharmacyRole.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text('${i + 1}',
                    style: const TextStyle(
                        color: AppColors.pharmacyRole,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ),
            ),
            const SizedBox(width: 8),
            const Text('Medicine',
                style: TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 14)),
            const Spacer(),
            if (_entries.length > 1)
              GestureDetector(
                onTap: () => _removeEntry(i),
                child: const Icon(Icons.close,
                    color: AppColors.error, size: 20),
              ),
          ]),
          const SizedBox(height: 10),

          // Name field
          TextField(
            controller: entry.nameCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Medicine Name',
              hintText: 'e.g. Paracetamol 500mg',
              filled: true,
              fillColor: Colors.grey.shade50,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide:
                    BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide:
                    BorderSide(color: Colors.grey.shade300),
              ),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 10),
            ),
          ),
          const SizedBox(height: 10),

          // Available / Not Available toggle
          Row(children: [
            const Text('Status:',
                style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary)),
            const SizedBox(width: 8),
            Expanded(
              child: Row(children: [
                // ✓ Available
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setLocal(() => entry.available = true);
                      setState(() {});
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding:
                          const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: entry.available
                            ? Colors.green.shade600
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: entry.available
                              ? Colors.green.shade600
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.center,
                          children: [
                        Icon(Icons.check_circle,
                            size: 14,
                            color: entry.available
                                ? Colors.white
                                : Colors.grey.shade400),
                        const SizedBox(width: 4),
                        Text('Available',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: entry.available
                                    ? Colors.white
                                    : Colors.grey.shade500)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // ✗ Not Available
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setLocal(() => entry.available = false);
                      setState(() {});
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding:
                          const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: !entry.available
                            ? Colors.red.shade600
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: !entry.available
                              ? Colors.red.shade600
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.center,
                          children: [
                        Icon(Icons.cancel,
                            size: 14,
                            color: !entry.available
                                ? Colors.white
                                : Colors.grey.shade400),
                        const SizedBox(width: 4),
                        Text('Not Avail.',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: !entry.available
                                    ? Colors.white
                                    : Colors.grey.shade500)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 10),

          // Price (if available) or Alternative (if not available)
          if (entry.available)
            TextField(
              controller: entry.priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Price (LKR)',
                prefixText: 'LKR ',
                filled: true,
                fillColor: Colors.green.shade50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: Colors.green.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: Colors.green.shade200),
                ),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
              ),
            )
          else
            TextField(
              controller: entry.altCtrl,
              decoration: InputDecoration(
                labelText: 'Suggest Alternative (optional)',
                hintText: 'e.g. Paracetamol 650mg',
                prefixIcon:
                    const Icon(Icons.swap_horiz, size: 18),
                filled: true,
                fillColor: Colors.red.shade50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: Colors.red.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: Colors.red.shade200),
                ),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
              ),
            ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-screen prescription image viewer
// ─────────────────────────────────────────────────────────────────────────────

class _PrescriptionImageViewer extends StatelessWidget {
  final String url;
  const _PrescriptionImageViewer({required this.url});

  /// Handles both base64 data-URLs (new) and Firebase Storage URLs (legacy).
  Widget _buildImage() {
    if (url.startsWith('data:image')) {
      // base64 encoded prescription (Option B — no Firebase Storage needed)
      try {
        final base64Data = url.split(',').last;
        final bytes = base64Decode(base64Data);
        return Image.memory(bytes, fit: BoxFit.contain);
      } catch (_) {
        return _brokenImage();
      }
    }
    // Legacy Firebase Storage URL
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.contain,
      placeholder: (_, __) =>
          const Center(child: CircularProgressIndicator(color: Colors.white)),
      errorWidget: (_, __, ___) => _brokenImage(),
    );
  }

  Widget _brokenImage() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image_outlined,
              color: Colors.grey.shade500, size: 64),
          const SizedBox(height: 12),
          const Text('Could not load image',
              style: TextStyle(color: Colors.white70)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Prescription'),
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: url.isEmpty ? _brokenImage() : _buildImage(),
        ),
      ),
    );
  }
}

// Fix: prescription image section moved outside deliveryAddress conditional block
// Fix: prescription image section moved outside deliveryAddress conditional block
