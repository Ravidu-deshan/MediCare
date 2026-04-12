import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      Navigator.pushReplacementNamed(context, AppRoutes.roleSelection);
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    // Try Firestore first (fast path with timeout)
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 8));

      final role = doc.data()?['role'] as String? ?? '';
      if (role.isNotEmpty) {
        await prefs.setString('cached_role_${user.uid}', role);
        _goToRole(role);
        return;
      }
    } catch (_) {}

    // Fall back to cached role (works offline / slow network)
    final cachedRole = prefs.getString('cached_role_${user.uid}');
    if (cachedRole != null && cachedRole.isNotEmpty) {
      _goToRole(cachedRole);
      return;
    }

    // No cached role → must log in again
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRoutes.roleSelection);
  }

  void _goToRole(String role) {
    if (!mounted) return;
    switch (role) {
      case 'pharmacy':
        Navigator.pushReplacementNamed(context, AppRoutes.pharmacyDashboard);
        break;
      case 'agent':
        Navigator.pushReplacementNamed(context, AppRoutes.deliveryDashboard);
        break;
      case 'admin':
        Navigator.pushReplacementNamed(context, AppRoutes.adminDashboard);
        break;
      default:
        Navigator.pushReplacementNamed(context, AppRoutes.patientDashboard);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(Icons.medical_services,
                  color: AppColors.primary, size: 56),
            ),
            const SizedBox(height: 24),
            const Text('MediCare',
                style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 1.2)),
            const SizedBox(height: 8),
            const Text('Medicine Reminder & Delivery',
                style: TextStyle(fontSize: 15, color: Colors.white70)),
            const SizedBox(height: 48),
            const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
          ],
        ),
      ),
    );
  }
}

// Fix: added missing admin case in _goToRole() for correct splash routing
// Fix: added missing admin case in _goToRole() for correct splash routing
