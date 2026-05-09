import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../common/notification_settings_screen.dart';
import '../common/language_settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _name = '', _email = '', _phone = '', _address = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    if (mounted) {
      setState(() {
        _name    = doc.data()?['name']        ?? '';
        _email   = doc.data()?['email']       ?? '';
        _phone   = doc.data()?['phone']       ?? '';
        _address = doc.data()?['homeAddress'] ?? '';
        _loading = false;
      });
    }
  }

  Future<void> _editField(String label, String current, String field) async {
    final ctrl = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit $label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: field == 'phone' ? TextInputType.phone : TextInputType.name,
          textCapitalization: field == 'name' ? TextCapitalization.words : TextCapitalization.none,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == null || result.isEmpty || result == current) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({field: result}, SetOptions(merge: true));
      if (mounted) {
        setState(() {
          if (field == 'name')        _name    = result;
          if (field == 'phone')       _phone   = result;
          if (field == 'homeAddress') _address = result;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Updated successfully'),
            backgroundColor: AppColors.success));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error));
    }
  }

  Future<void> _signOut() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cached_role_$uid');
    }
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.roleSelection);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 16),
        Center(child: Column(children: [
          CircleAvatar(
            radius: 48,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            child: Text(
              _name.isNotEmpty ? _name[0].toUpperCase() : 'P',
              style: const TextStyle(
                  fontSize: 36, fontWeight: FontWeight.bold, color: AppColors.primary),
            ),
          ),
          const SizedBox(height: 12),
          Text(_name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Text('Patient', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w500)),
        ])),
        const SizedBox(height: 28),

        // Editable info card
        _card([
          _infoRow(Icons.person_outline, 'Full Name', _name,
              onEdit: () => _editField('Full Name', _name, 'name')),
          const Divider(height: 1),
          _infoRow(Icons.email_outlined, 'Email', _email),
          const Divider(height: 1),
          _infoRow(Icons.phone_outlined, 'Phone', _phone.isNotEmpty ? _phone : 'Tap to add',
              onEdit: () => _editField('Phone', _phone, 'phone')),
          const Divider(height: 1),
          _infoRow(Icons.home_outlined, 'Home Address',
              _address.isNotEmpty ? _address : 'Tap to add',
              onEdit: () => _editField('Home Address', _address, 'homeAddress')),
        ]),
        const SizedBox(height: 16),

        // Settings card
        _card([
          _actionRow(Icons.notifications_outlined, 'Notification Settings',
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()))),
          const Divider(height: 1),
          _actionRow(Icons.language_outlined, 'Language',
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const LanguageSettingsScreen()))),
          const Divider(height: 1),
          _actionRow(Icons.info_outline, 'About MediCare',
              () => showAboutDialog(
                  context: context,
                  applicationName: 'MediCare',
                  applicationVersion: '1.0.0',
                  applicationLegalese: 'PUSL3190 — University of Plymouth')),
        ]),
        const SizedBox(height: 24),

        OutlinedButton.icon(
          icon: const Icon(Icons.logout, color: AppColors.error),
          label: const Text('Sign Out', style: TextStyle(color: AppColors.error, fontSize: 16)),
          onPressed: _signOut,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.error),
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _card(List<Widget> ch) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Column(children: ch),
      );

  Widget _infoRow(IconData icon, String label, String value, {VoidCallback? onEdit}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
          ])),
          if (onEdit != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
              onPressed: onEdit,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ]),
      );

  Widget _actionRow(IconData icon, String label, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
            const Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ]),
        ),
      );
}
