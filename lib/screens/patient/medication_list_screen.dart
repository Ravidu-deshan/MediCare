import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../services/firestore_service.dart';
import '../../services/notification_service.dart';
import 'edit_medication_screen.dart';

class MedicationListScreen extends StatelessWidget {
  const MedicationListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return Scaffold(
      backgroundColor: AppColors.background,
      body: StreamBuilder<QuerySnapshot>(
        stream: FirestoreService.medicationsStream(uid),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) {
            return Center(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.medication_outlined, size: 64, color: AppColors.textSecondary),
                const SizedBox(height: 16),
                const Text('No medications added yet',
                    style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add Medication'),
                  onPressed: () => Navigator.pushNamed(ctx, AppRoutes.addMedication),
                  style: ElevatedButton.styleFrom(minimumSize: const Size(200, 48)),
                ),
              ]),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (ctx, i) => _MedCard(doc: docs[i]),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.primary,
        onPressed: () => Navigator.pushNamed(context, AppRoutes.addMedication),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}

class _MedCard extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  const _MedCard({required this.doc});

  Future<void> _delete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Medication'),
        content: const Text('Remove this medication and cancel its alarm?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (confirm == true) {
      // Cancel the scheduled alarm before deleting
      final alarmId = doc.id.hashCode.abs() % 100000;
      await NotificationService.cancelMedicationAlarm(alarmId);
      await FirestoreService.deleteMedication(doc.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data      = doc.data() as Map<String, dynamic>;
    final name      = data['medicineName'] ?? '';
    final dosage    = data['dosage'] ?? '';
    final time      = data['time'] ?? '';
    final frequency = data['frequency'] ?? '';
    final days      = List<String>.from(data['days'] ?? []);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.medication, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text('$dosage  •  $frequency',
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            ],
          )),
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => EditMedicationScreen(docId: doc.id, data: data))),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
            onPressed: () => _delete(context),
          ),
        ]),
        const Divider(height: 20),
        Row(children: [
          const Icon(Icons.access_time, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Text(time, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.primary)),
          const SizedBox(width: 8),
          Flexible(
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: days.map((d) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(d, style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w500)),
              )).toList(),
            ),
          ),
        ]),
      ]),
    );
  }
}
