import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../models/order_model.dart';
import '../../services/app_localizations.dart';
import '../../services/firestore_service.dart';
import 'delivery_tracking_screen.dart';
import '../common/order_chat_screen.dart';

enum _OrderFilter { all, active, delivered, cancelled }

class PatientOrdersScreen extends StatefulWidget {
  const PatientOrdersScreen({super.key});
  @override
  State<PatientOrdersScreen> createState() => _PatientOrdersScreenState();
}

class _PatientOrdersScreenState extends State<PatientOrdersScreen> {
  _OrderFilter _filter = _OrderFilter.all;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<OrderModel> _applyFilter(List<OrderModel> orders) {
    var result = orders;
    switch (_filter) {
      case _OrderFilter.active:
        result = result.where((o) => ![
          OrderStatus.delivered,
          OrderStatus.cancelled,
        ].contains(o.status)).toList();
        break;
      case _OrderFilter.delivered:
        result = result
            .where((o) => o.status == OrderStatus.delivered)
            .toList();
        break;
      case _OrderFilter.cancelled:
        result = result
            .where((o) =>
                o.status == OrderStatus.cancelled ||
                o.status == OrderStatus.rejectedByPatient)
            .toList();
        break;
      case _OrderFilter.all:
        break;
    }

    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      result = result
          .where((o) =>
              o.pharmacyName.toLowerCase().contains(q) ||
              o.id.toLowerCase().contains(q))
          .toList();
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return Scaffold(
      backgroundColor: AppColors.background,
      body: StreamBuilder<List<OrderModel>>(
        stream: FirestoreService.getOrdersForPatient(uid),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(
                    color: AppColors.primary));
          }
          final allOrders = snap.data ?? [];
          final filtered  = _applyFilter(allOrders);

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _NewOrderBanner()),
              // Search
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) =>
                        setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      hintText:
                          AppLocalizations.t('order_search_hint'),
                      prefixIcon: const Icon(Icons.search,
                          color: AppColors.textSecondary),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ),
              // Filter chips
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(children: [
                    _chip(AppLocalizations.t('order_filter_all'),
                        _OrderFilter.all),
                    const SizedBox(width: 8),
                    _chip(
                        AppLocalizations.t(
                            'order_filter_active'),
                        _OrderFilter.active),
                    const SizedBox(width: 8),
                    _chip(
                        AppLocalizations.t(
                            'order_filter_delivered'),
                        _OrderFilter.delivered),
                    const SizedBox(width: 8),
                    _chip(
                        AppLocalizations.t(
                            'order_filter_cancelled'),
                        _OrderFilter.cancelled),
                  ]),
                ),
              ),
              // List
              if (allOrders.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                        mainAxisAlignment:
                            MainAxisAlignment.center,
                        children: [
                      Icon(Icons.receipt_long_outlined,
                          size: 72,
                          color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      Text(
                          AppLocalizations.t(
                              'order_no_orders'),
                          style: const TextStyle(
                              fontSize: 16,
                              color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      Text(
                          AppLocalizations.t(
                              'order_no_orders_sub'),
                          style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary)),
                    ]),
                  ),
                )
              else if (filtered.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                        mainAxisAlignment:
                            MainAxisAlignment.center,
                        children: [
                      Icon(Icons.search_off,
                          size: 56,
                          color: Colors.grey.shade300),
                      const SizedBox(height: 12),
                      const Text('No orders match your filter',
                          style: TextStyle(
                              color: AppColors.textSecondary)),
                    ]),
                  ),
                )
              else
                SliverPadding(
                  padding:
                      const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) =>
                          _OrderCard(order: filtered[i]),
                      childCount: filtered.length,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, _OrderFilter value) {
    final selected = _filter == value;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      selectedColor: AppColors.primary.withValues(alpha: 0.15),
      checkmarkColor: AppColors.primary,
      labelStyle: TextStyle(
        color: selected
            ? AppColors.primary
            : AppColors.textSecondary,
        fontWeight:
            selected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      side: BorderSide(
          color: selected
              ? AppColors.primary
              : Colors.grey.shade300),
      backgroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}

// ── Prominent "New Order" banner ──────────────────────────────────────────────
class _NewOrderBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.pharmacyRole, Color(0xFF1565C0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: AppColors.pharmacyRole.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () =>
              Navigator.pushNamed(context, AppRoutes.pharmacyMap),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: 20, vertical: 16),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                    Icons.add_shopping_cart_rounded,
                    color: Colors.white,
                    size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                  Text(AppLocalizations.t('order_new'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(AppLocalizations.t('order_new_sub'),
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12)),
                ]),
              ),
              const Icon(Icons.arrow_forward_ios_rounded,
                  color: Colors.white70, size: 18),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── Order card ────────────────────────────────────────────────────────────────
class _OrderCard extends StatefulWidget {
  final OrderModel order;
  const _OrderCard({required this.order});
  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  bool _busy = false;

  // ── Computed state ──────────────────────────────────────────────────────────
  bool get _needsConfirmation =>
      widget.order.status ==
      OrderStatus.awaitingPatientConfirmation;

  bool get _needsReceipt =>
      widget.order.status == OrderStatus.awaitingPatientReceipt;

  bool get _isRejected =>
      widget.order.status == OrderStatus.rejectedByPatient;

  bool get _canCancel => ![
    OrderStatus.delivered,
    OrderStatus.cancelled,
    OrderStatus.rejectedByPatient,
    OrderStatus.outForDelivery,
    OrderStatus.readyForDelivery,
    OrderStatus.awaitingPatientReceipt,
  ].contains(widget.order.status);

  // ── Review medicine list (new flow) ────────────────────────────────────────
  Future<void> _reviewMedicineList() async {
    final order = widget.order;

    if (order.medicineList.isEmpty) {
      // Legacy order without medicine list → simple confirm dialog
      await _simpleConfirmOrder();
      return;
    }

    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => _MedicineConfirmationPage(order: order),
        fullscreenDialog: true,
      ),
    );

    if (result == 'confirmed') {
      setState(() => _busy = true);
      try {
        await FirestoreService.updateOrderStatus(
            order.id, 'confirmed');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
            content:
                Text('Order confirmed! Pharmacy will pack it now.'),
            backgroundColor: AppColors.success,
          ));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('Error: $e'),
                backgroundColor: AppColors.error));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    } else if (result == 'rejected') {
      setState(() => _busy = true);
      try {
        await FirestoreService.rejectOrder(order.id);
        if (mounted) _showTryAnotherPharmacyDialog();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('Error: $e'),
                backgroundColor: AppColors.error));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  // Legacy confirm (no medicine list)
  Future<void> _simpleConfirmOrder() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Order?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Pharmacy: ${widget.order.pharmacyName}'),
          const SizedBox(height: 8),
          if (widget.order.totalAmount != null)
            Text(
              'Total: LKR ${widget.order.totalAmount!.toStringAsFixed(2)}',
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary),
            ),
          if (widget.order.notes != null &&
              widget.order.notes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Notes: ${widget.order.notes}',
                style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13)),
          ],
          const SizedBox(height: 12),
          const Text('Do you accept this order?',
              style: TextStyle(fontWeight: FontWeight.w500)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not Now')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary),
            child: const Text('Confirm Order'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await FirestoreService.updateOrderStatus(
          widget.order.id, 'confirmed');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Order confirmed! Pharmacy will pack it now.'),
          backgroundColor: AppColors.success,
        ));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Try another pharmacy ───────────────────────────────────────────────────
  void _showTryAnotherPharmacyDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18)),
        title: const Row(children: [
          Icon(Icons.info_outline, color: Colors.orange),
          SizedBox(width: 10),
          Text('Order Rejected'),
        ]),
        content: const Text(
          'Your order was rejected. Would you like to try another '
          'pharmacy for the same medicines?',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Maybe Later'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.store_rounded),
            label: const Text('Try Another Pharmacy'),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(
                  context, AppRoutes.pharmacyMap);
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary),
          ),
        ],
      ),
    );
  }

  // ── Patient confirms receipt ───────────────────────────────────────────────
  Future<void> _confirmReceipt() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18)),
        title: const Row(children: [
          Icon(Icons.verified_rounded, color: Colors.green),
          SizedBox(width: 10),
          Text('Confirm Receipt'),
        ]),
        content: const Text(
          'Did you receive your medicines?\n\n'
          'Confirming will close this order.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not Yet')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green),
            child: const Text('Yes, I Received It ✓'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await FirestoreService.confirmReceipt(widget.order.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Receipt confirmed! Thank you. 🎉'),
          backgroundColor: AppColors.success,
        ));
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted) _showRatingSheet();
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Show rating sheet ──────────────────────────────────────────────────────
  Future<void> _showRatingSheet() async {
    final already = await FirestoreService.hasRating(widget.order.id);
    if (!mounted || already) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _RatingSheet(order: widget.order),
    );
  }

  // ── Cancel order ───────────────────────────────────────────────────────────
  Future<void> _cancelOrder() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order?'),
        content: const Text(
            'Are you sure you want to cancel this order?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await FirestoreService.cancelOrder(widget.order.id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final color = _statusColor(order.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: _needsConfirmation
            ? Border.all(color: Colors.orange, width: 2)
            : _needsReceipt
                ? Border.all(color: Colors.blue, width: 2)
                : null,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8)
        ],
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
        // ── Header ─────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.local_pharmacy,
                  color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                Text(order.pharmacyName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                Text(
                    '#${order.id.substring(0, 8).toUpperCase()}',
                    style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(order.statusLabel,
                  style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.bold)),
            ),
          ]),
        ),

        // ── Amount ─────────────────────────────────────────────
        if (order.totalAmount != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(children: [
              const Icon(Icons.payments_outlined,
                  size: 16, color: AppColors.textSecondary),
              const SizedBox(width: 6),
              Text(
                  'LKR ${order.totalAmount!.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15)),
            ]),
          ),

        // ── Delivery agent ──────────────────────────────────────
        if (order.deliveryAgentName != null &&
            order.deliveryAgentName!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Row(children: [
              const Icon(Icons.delivery_dining,
                  size: 16, color: AppColors.deliveryRole),
              const SizedBox(width: 6),
              Text(order.deliveryAgentName!,
                  style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.deliveryRole)),
            ]),
          ),

        // ── Status banners ──────────────────────────────────────
        if (_needsConfirmation)
          _inlineBanner(
            Icons.medication_outlined,
            Colors.orange,
            'Pharmacy sent you a medicine list to review!',
          ),

        if (_needsReceipt)
          _inlineBanner(
            Icons.door_front_door_rounded,
            Colors.blue,
            'Your medicines have arrived! Please confirm receipt.',
          ),

        if (_isRejected)
          _inlineBanner(
            Icons.cancel,
            Colors.red,
            'You rejected this medicine list.',
          ),

        // ── Order timeline ──────────────────────────────────────
        _OrderTimeline(status: order.status),

        // ── Messages button ─────────────────────────────────────
        if (order.status != OrderStatus.delivered &&
            order.status != OrderStatus.cancelled &&
            order.status != OrderStatus.rejectedByPatient)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('orders')
                  .doc(order.id)
                  .collection('messages')
                  .orderBy('createdAt', descending: true)
                  .limit(1)
                  .snapshots(),
              builder: (ctx, msgSnap) {
                final hasNew = msgSnap.hasData &&
                    (msgSnap.data?.docs.isNotEmpty ?? false);
                return OutlinedButton.icon(
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.chat_bubble_outline),
                      if (hasNew)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                  color: Colors.red,
                                  shape: BoxShape.circle)),
                        ),
                    ],
                  ),
                  label: const Text('Notes / Messages'),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                        color: AppColors.primary
                            .withValues(alpha: 0.5)),
                    minimumSize:
                        const Size(double.infinity, 40),
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OrderChatScreen(
                        orderId: order.id,
                        otherPartyName: order.pharmacyName,
                        themeColor: AppColors.primary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

        // ── Track live delivery button ───────────────────────────
        if (order.status == OrderStatus.outForDelivery)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.gps_fixed),
                label: const Text('Track Live Delivery'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deliveryRole,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            DeliveryTrackingScreen(
                                order: order))),
              ),
            ),
          ),

        // ── Action buttons ──────────────────────────────────────
        if (_needsConfirmation ||
            _needsReceipt ||
            _isRejected ||
            _canCancel)
          Padding(
            padding:
                const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: _busy
                ? const Center(
                    child: CircularProgressIndicator())
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                    // Review medicine list
                    if (_needsConfirmation) ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: const Icon(
                              Icons.medication_outlined),
                          label: const Text(
                              'Review Medicine List'),
                          onPressed: _reviewMedicineList,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            minimumSize:
                                const Size(0, 48),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    // Confirm receipt
                    if (_needsReceipt) ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: const Icon(
                              Icons.verified_rounded),
                          label: const Text(
                              'Confirm Receipt ✓'),
                          onPressed: _confirmReceipt,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            minimumSize:
                                const Size(0, 48),
                          ),
                        ),
                      ),
                    ],
                    // Try another pharmacy
                    if (_isRejected) ...[
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(
                              Icons.store_rounded,
                              color: AppColors.primary),
                          label: const Text(
                              'Try Another Pharmacy',
                              style: TextStyle(
                                  color:
                                      AppColors.primary)),
                          onPressed: () =>
                              Navigator.pushNamed(context,
                                  AppRoutes.pharmacyMap),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                                color: AppColors.primary),
                            minimumSize:
                                const Size(0, 48),
                          ),
                        ),
                      ),
                    ],
                    // Cancel
                    if (_canCancel) ...[
                      if (_needsConfirmation)
                        const SizedBox(height: 0),
                      OutlinedButton(
                        onPressed: _cancelOrder,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                              color: AppColors.error),
                          foregroundColor: AppColors.error,
                          minimumSize:
                              const Size(double.infinity, 44),
                        ),
                        child: const Text('Cancel Order'),
                      ),
                    ],
                  ]),
          )
        else
          const SizedBox(height: 14),
      ]),
    );
  }

  Widget _inlineBanner(
      IconData icon, Color color, String text) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }

  Color _statusColor(OrderStatus s) {
    switch (s) {
      case OrderStatus.pending:
        return Colors.orange;
      case OrderStatus.processing:
        return Colors.blue;
      case OrderStatus.awaitingPatientConfirmation:
        return Colors.orange.shade700;
      case OrderStatus.confirmed:
        return Colors.green;
      case OrderStatus.rejectedByPatient:
        return Colors.red;
      case OrderStatus.readyForDelivery:
        return Colors.teal;
      case OrderStatus.outForDelivery:
        return AppColors.deliveryRole;
      case OrderStatus.awaitingPatientReceipt:
        return Colors.blue;
      case OrderStatus.delivered:
        return Colors.grey;
      case OrderStatus.cancelled:
        return AppColors.error;
    }
  }
}

// ── Order Status Timeline ─────────────────────────────────────────────────────
class _OrderTimeline extends StatelessWidget {
  final OrderStatus status;
  const _OrderTimeline({required this.status});

  static const _steps = [
    (Icons.shopping_bag_outlined, 'Placed'),
    (Icons.search_outlined,       'Review'),
    (Icons.list_alt_outlined,     'List Sent'),
    (Icons.check_outlined,        'Confirmed'),
    (Icons.inventory_2_outlined,  'Packed'),
    (Icons.delivery_dining_outlined, 'On Way'),
    (Icons.door_front_door_outlined, 'Arrived'),
    (Icons.done_all_outlined,     'Done'),
  ];

  int get _stepIndex {
    switch (status) {
      case OrderStatus.pending:                    return 0;
      case OrderStatus.processing:                 return 1;
      case OrderStatus.awaitingPatientConfirmation: return 2;
      case OrderStatus.confirmed:                  return 3;
      case OrderStatus.rejectedByPatient:          return 2;
      case OrderStatus.readyForDelivery:           return 4;
      case OrderStatus.outForDelivery:             return 5;
      case OrderStatus.awaitingPatientReceipt:     return 6;
      case OrderStatus.delivered:                  return 7;
      case OrderStatus.cancelled:                  return 0;
    }
  }

  bool get _isBad => status == OrderStatus.rejectedByPatient || status == OrderStatus.cancelled;

  @override
  Widget build(BuildContext context) {
    final idx = _stepIndex;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Row(children: List.generate(_steps.length, (i) {
        final bool done    = !_isBad && i <= idx;
        final bool isCur   = i == idx;
        final bool isBadCur = _isBad && i == idx;
        final Color col    = isBadCur ? Colors.red : done ? AppColors.primary : Colors.grey.shade300;

        return Row(mainAxisSize: MainAxisSize.min, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 26, height: 26,
              decoration: BoxDecoration(
                color: (done || isBadCur) ? col : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(color: col, width: 1.5),
              ),
              child: Icon(isBadCur ? Icons.close : _steps[i].$1,
                  size: 13, color: (done || isBadCur) ? Colors.white : col),
            ),
            const SizedBox(height: 3),
            Text(_steps[i].$2,
                style: TextStyle(
                  fontSize: 8,
                  color: (done || isBadCur) ? col : Colors.grey.shade400,
                  fontWeight: isCur ? FontWeight.bold : FontWeight.normal,
                )),
          ]),
          if (i < _steps.length - 1)
            Container(
              width: 18, height: 1.5,
              margin: const EdgeInsets.only(bottom: 16),
              color: (!_isBad && i < idx) ? AppColors.primary : Colors.grey.shade300,
            ),
        ]);
      })),
    );
  }
}

// ── Rating Sheet ──────────────────────────────────────────────────────────────
class _RatingSheet extends StatefulWidget {
  final OrderModel order;
  const _RatingSheet({required this.order});

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  int _pharmacyStars = 0;
  int _agentStars = 0;
  bool _submitting = false;

  Widget _starRow(int count, ValueChanged<int> onTap) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (i) => GestureDetector(
        onTap: () => onTap(i + 1),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(i < count ? Icons.star_rounded : Icons.star_outline_rounded,
              color: Colors.amber, size: 36),
        ),
      )),
    );
  }

  Future<void> _submit() async {
    if (_pharmacyStars == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please rate the pharmacy')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await FirestoreService.submitRating(
        orderId: widget.order.id,
        patientId: widget.order.patientId,
        pharmacyId: widget.order.pharmacyId,
        agentId: widget.order.deliveryAgentId,
        pharmacyRating: _pharmacyStars,
        agentRating: _agentStars > 0 ? _agentStars : null,
      );
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Thank you for your rating! ⭐'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) setState(() => _submitting = false);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final hasAgent = order.deliveryAgentName != null &&
        order.deliveryAgentName!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Title
          const Text(
            'Rate Your Order 🌟',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Your feedback helps improve the service',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 24),

          // Pharmacy section
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Pharmacy',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ),
          const SizedBox(height: 8),
          _starRow(_pharmacyStars, (v) => setState(() => _pharmacyStars = v)),
          const SizedBox(height: 6),
          Text(order.pharmacyName,
              style: const TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(height: 20),

          // Agent section (conditional)
          if (hasAgent) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Delivery Agent',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            ),
            const SizedBox(height: 8),
            _starRow(_agentStars, (v) => setState(() => _agentStars = v)),
            const SizedBox(height: 6),
            Text(order.deliveryAgentName!,
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 20),
          ],

          // Buttons
          Row(children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Skip'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: const Size(0, 48),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Submit Rating'),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MEDICINE CONFIRMATION PAGE (patient reviews pharmacy's medicine list)
// ─────────────────────────────────────────────────────────────────────────────

class _MedicineConfirmationPage extends StatelessWidget {
  final OrderModel order;
  const _MedicineConfirmationPage({required this.order});

  @override
  Widget build(BuildContext context) {
    final meds        = order.medicineList;
    final available   = meds.where((m) => m.available).toList();
    final unavailable = meds.where((m) => !m.available).toList();
    final double total = order.totalAmount ??
        meds.where((m) => m.available)
            .fold<double>(0.0, (acc, m) => acc + m.price);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Review Medicine List'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ── Pharmacy header ────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color:
                      AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: AppColors.primary
                          .withValues(alpha: 0.2)),
                ),
                child: Row(children: [
                  const Icon(Icons.local_pharmacy,
                      color: AppColors.primary, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                      Text(order.pharmacyName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16)),
                      const Text(
                          'sent you a medicine list to review',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 20),

              // ── Available medicines ────────────────────────────
              if (available.isNotEmpty) ...[
                Row(children: [
                  const Icon(Icons.check_circle,
                      color: Colors.green, size: 18),
                  const SizedBox(width: 6),
                  Text('Available (${available.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.green,
                          fontSize: 14)),
                ]),
                const SizedBox(height: 8),
                for (final med in available)
                  _medTile(med),
                const SizedBox(height: 16),
              ],

              // ── Unavailable medicines ──────────────────────────
              if (unavailable.isNotEmpty) ...[
                Row(children: [
                  const Icon(Icons.cancel,
                      color: Colors.red, size: 18),
                  const SizedBox(width: 6),
                  Text(
                      'Not Available (${unavailable.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.red,
                          fontSize: 14)),
                ]),
                const SizedBox(height: 8),
                for (final med in unavailable)
                  _medTile(med),
                const SizedBox(height: 16),
              ],

              // ── Pharmacy notes ─────────────────────────────────
              if (order.notes != null &&
                  order.notes!.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: Colors.amber.shade200),
                  ),
                  child: Row(children: [
                    const Icon(Icons.notes,
                        color: Colors.amber, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(order.notes!,
                            style: const TextStyle(
                                fontSize: 13))),
                  ]),
                ),
                const SizedBox(height: 16),
              ],

              // ── Total ──────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8)
                  ],
                ),
                child: Row(children: [
                  const Icon(Icons.payments_outlined,
                      color: AppColors.primary),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('Total Amount',
                        style: TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 15)),
                  ),
                  Text('LKR ${total.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary)),
                ]),
              ),
              const SizedBox(height: 8),
              if (unavailable.isNotEmpty)
                Text(
                  '${unavailable.length} item(s) not available '
                  'at this pharmacy.',
                  style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),

        // ── Sticky action buttons ──────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, -4))
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min,
              children: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.check_circle),
                label: const Text('Confirm Order'),
                onPressed: () =>
                    Navigator.pop(context, 'confirmed'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.cancel_outlined,
                    color: AppColors.error),
                label: const Text(
                    'Reject — Try Another Pharmacy',
                    style: TextStyle(color: AppColors.error)),
                onPressed: () =>
                    Navigator.pop(context, 'rejected'),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(
                      color: AppColors.error),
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

  Widget _medTile(MedicineItem med) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: med.available
            ? Colors.green.shade50
            : Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: med.available
              ? Colors.green.shade200
              : Colors.red.shade200,
        ),
      ),
      child: Row(children: [
        Icon(
          med.available ? Icons.check_circle : Icons.cancel,
          color: med.available ? Colors.green : Colors.red,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(med.name,
                style: const TextStyle(
                    fontWeight: FontWeight.w500, fontSize: 14)),
            if (!med.available && med.alternative.isNotEmpty)
              Text(
                'Alt: ${med.alternative}',
                style: TextStyle(
                    fontSize: 12,
                    color: Colors.orange.shade700,
                    fontStyle: FontStyle.italic),
              ),
          ]),
        ),
        if (med.available && med.price > 0)
          Text(
            'LKR ${med.price.toStringAsFixed(2)}',
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.green,
                fontSize: 14),
          ),
      ]),
    );
  }
}
