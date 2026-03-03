import 'package:cloud_firestore/cloud_firestore.dart';

class MedicationModel {
  final String id;
  final String userId;
  final String medicineName;
  final String dosage;
  final String frequency;
  final String time;
  final List<String> days;
  final String notes;
  final bool isActive;
  final DateTime? createdAt;

  const MedicationModel({
    required this.id,
    required this.userId,
    required this.medicineName,
    required this.dosage,
    required this.frequency,
    required this.time,
    required this.days,
    required this.notes,
    required this.isActive,
    this.createdAt,
  });

  factory MedicationModel.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return MedicationModel(
      id:           doc.id,
      userId:       data['userId']       as String? ?? '',
      medicineName: data['medicineName'] as String? ?? '',
      dosage:       data['dosage']       as String? ?? '',
      frequency:    data['frequency']    as String? ?? 'Once daily',
      time:         data['time']         as String? ?? '08:00',
      days:         List<String>.from(data['days'] as List? ?? []),
      notes:        data['notes']        as String? ?? '',
      isActive:     data['isActive']     as bool?   ?? true,
      createdAt:    (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
    'userId':       userId,
    'medicineName': medicineName,
    'dosage':       dosage,
    'frequency':    frequency,
    'time':         time,
    'days':         days,
    'notes':        notes,
    'isActive':     isActive,
    'createdAt':    createdAt != null ? Timestamp.fromDate(createdAt!) : FieldValue.serverTimestamp(),
  };
}
