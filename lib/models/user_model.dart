import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole { patient, pharmacy, agent, unknown }

class UserModel {
  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final String? fcmToken;
  final bool isOnline;
  final double? lat;
  final double? lng;
  final String? address;
  final DateTime? createdAt;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.fcmToken,
    this.isOnline = false,
    this.lat,
    this.lng,
    this.address,
    this.createdAt,
  });

  String get roleLabel {
    switch (role) {
      case UserRole.patient:  return 'Patient';
      case UserRole.pharmacy: return 'Pharmacy';
      case UserRole.agent:    return 'Delivery Agent';
      case UserRole.unknown:  return 'Unknown';
    }
  }

  factory UserModel.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return UserModel(
      id:        doc.id,
      name:      data['name']     as String? ?? '',
      email:     data['email']    as String? ?? '',
      phone:     data['phone']    as String? ?? '',
      role:      _parseRole(data['role'] as String? ?? ''),
      fcmToken:  data['fcmToken'] as String?,
      isOnline:  data['isOnline'] as bool?   ?? false,
      lat:       (data['lat']     as num?)?.toDouble(),
      lng:       (data['lng']     as num?)?.toDouble(),
      address:   data['address']  as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  static UserRole _parseRole(String s) {
    switch (s) {
      case 'patient':  return UserRole.patient;
      case 'pharmacy': return UserRole.pharmacy;
      case 'agent':    return UserRole.agent;
      default:         return UserRole.unknown;
    }
  }

  Map<String, dynamic> toMap() => {
    'name':      name,
    'email':     email,
    'phone':     phone,
    'role':      role.name,
    'isOnline':  isOnline,
    if (lat != null)     'lat':      lat,
    if (lng != null)     'lng':      lng,
    if (address != null) 'address':  address,
    if (fcmToken != null) 'fcmToken': fcmToken,
  };
}
