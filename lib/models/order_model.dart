import 'package:cloud_firestore/cloud_firestore.dart';

// ── Single medicine line sent from pharmacy → patient ─────────────────────────
class MedicineItem {
  final String name;
  final bool   available;
  final double price;
  final String alternative; // suggested if unavailable

  const MedicineItem({
    required this.name,
    required this.available,
    required this.price,
    this.alternative = '',
  });

  factory MedicineItem.fromMap(Map<String, dynamic> m) => MedicineItem(
    name:        m['name']        as String? ?? '',
    available:   m['available']   as bool?   ?? false,
    price:       (m['price']      as num?)?.toDouble() ?? 0,
    alternative: m['alternative'] as String? ?? '',
  );

  Map<String, dynamic> toMap() => {
    'name':        name,
    'available':   available,
    'price':       price,
    'alternative': alternative,
  };
}

// ── Order status enum ─────────────────────────────────────────────────────────
enum OrderStatus {
  pending,
  processing,
  awaitingPatientConfirmation,  // pharmacy sent medicine list
  confirmed,                    // patient approved medicine list
  rejectedByPatient,            // patient rejected → can try another pharmacy
  readyForDelivery,             // pharmacy packed it
  outForDelivery,               // agent accepted + GPS tracking
  awaitingPatientReceipt,       // agent marked delivered, patient must confirm
  delivered,                    // patient confirmed receipt
  cancelled,
}

// ── Order model ───────────────────────────────────────────────────────────────
class OrderModel {
  final String id;
  final String patientId;
  final String patientName;
  final String pharmacyName;
  final String pharmacyId;
  final String prescriptionUrl;
  final OrderStatus status;
  final DateTime createdAt;
  final String? deliveryAgentName;
  final String? deliveryAgentId;
  final double? totalAmount;
  final String? notes;
  final String deliveryAddress;
  final String patientPhone;
  final double? agentLat;
  final double? agentLng;
  final double? pharmacyLat;
  final double? pharmacyLng;
  final double? patientLat;
  final double? patientLng;
  /// True once the delivery agent has picked up the order from the pharmacy.
  final bool pickedUp;
  final List<MedicineItem> medicineList;
  /// All prescription images (base64 data-URLs). First entry == prescriptionUrl.
  final List<String> prescriptionUrls;
  /// True when the pharmacy archived/dismissed this order from their dashboard.
  final bool dismissedByPharmacy;

  const OrderModel({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.pharmacyName,
    required this.pharmacyId,
    required this.prescriptionUrl,
    required this.status,
    required this.createdAt,
    this.deliveryAgentName,
    this.deliveryAgentId,
    this.totalAmount,
    this.notes,
    this.deliveryAddress = '',
    this.patientPhone = '',
    this.agentLat,
    this.agentLng,
    this.pharmacyLat,
    this.pharmacyLng,
    this.patientLat,
    this.patientLng,
    this.pickedUp = false,
    this.medicineList = const [],
    this.prescriptionUrls = const [],
    this.dismissedByPharmacy = false,
  });

  String get statusLabel {
    switch (status) {
      case OrderStatus.pending:                     return 'Pending';
      case OrderStatus.processing:                  return 'Processing';
      case OrderStatus.awaitingPatientConfirmation: return 'Awaiting Confirmation';
      case OrderStatus.confirmed:                   return 'Confirmed';
      case OrderStatus.rejectedByPatient:           return 'Rejected';
      case OrderStatus.readyForDelivery:            return 'Ready for Delivery';
      case OrderStatus.outForDelivery:              return 'Out for Delivery';
      case OrderStatus.awaitingPatientReceipt:      return 'Confirm Receipt';
      case OrderStatus.delivered:                   return 'Delivered';
      case OrderStatus.cancelled:                   return 'Cancelled';
    }
  }

  factory OrderModel.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return OrderModel(
      id:               doc.id,
      patientId:        data['patientId']       ?? '',
      patientName:      data['patientName']     ?? '',
      pharmacyName:     data['pharmacyName']    ?? '',
      pharmacyId:       data['pharmacyId']      ?? '',
      prescriptionUrl:  data['prescriptionUrl'] ?? '',
      status:           _parseStatus(data['status'] ?? ''),
      createdAt:        (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      deliveryAgentName: data['deliveryAgentName'],
      deliveryAgentId:  data['deliveryAgentId'],
      totalAmount:      (data['totalAmount'] as num?)?.toDouble(),
      // pharmacyNotes is the pharmacy's message to patient; fall back to legacy 'notes'
      notes:            data['pharmacyNotes'] as String? ?? data['notes'] as String?,
      deliveryAddress:  data['deliveryAddress'] as String? ?? '',
      patientPhone:     data['patientPhone']    as String? ?? '',
      agentLat:         (data['agentLat']    as num?)?.toDouble(),
      agentLng:         (data['agentLng']    as num?)?.toDouble(),
      pharmacyLat:      (data['pharmacyLat'] as num?)?.toDouble(),
      pharmacyLng:      (data['pharmacyLng'] as num?)?.toDouble(),
      patientLat:       (data['patientLat']  as num?)?.toDouble(),
      patientLng:       (data['patientLng']  as num?)?.toDouble(),
      pickedUp:         data['pickedUp']     as bool? ?? false,
      medicineList:     ((data['medicineList'] as List<dynamic>?) ?? [])
          .map((e) => MedicineItem.fromMap(e as Map<String, dynamic>))
          .toList(),
      prescriptionUrls: (() {
        final raw = (data['prescriptionUrls'] as List<dynamic>?)
            ?.whereType<String>()
            .toList();
        if (raw != null && raw.isNotEmpty) return raw;
        final single = data['prescriptionUrl'] as String? ?? '';
        return single.isNotEmpty ? [single] : <String>[];
      })(),
      dismissedByPharmacy: data['dismissedByPharmacy'] as bool? ?? false,
    );
  }

  static OrderStatus _parseStatus(String s) {
    switch (s) {
      case 'processing':                    return OrderStatus.processing;
      case 'awaitingPatientConfirmation':   return OrderStatus.awaitingPatientConfirmation;
      case 'confirmed':                     return OrderStatus.confirmed;
      case 'rejectedByPatient':             return OrderStatus.rejectedByPatient;
      case 'readyForDelivery':              return OrderStatus.readyForDelivery;
      case 'outForDelivery':                return OrderStatus.outForDelivery;
      case 'awaitingPatientReceipt':        return OrderStatus.awaitingPatientReceipt;
      case 'delivered':                     return OrderStatus.delivered;
      case 'cancelled':                     return OrderStatus.cancelled;
      default:                              return OrderStatus.pending;
    }
  }
}

// OrderModel: added patientLat, patientLng and pickedUp fields
// OrderModel: added patientLat, patientLng and pickedUp fields

// homeAddress is optional when homeLatitude and homeLongitude are present
