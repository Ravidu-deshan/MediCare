import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'core/constants/app_colors.dart';
import 'core/constants/app_routes.dart';
import 'providers/auth_provider.dart' as ap;
import 'providers/medication_provider.dart';
import 'providers/order_provider.dart';
import 'screens/common/splash_screen.dart';
import 'screens/common/role_selection_screen.dart';
import 'screens/common/notification_settings_screen.dart';
import 'screens/common/language_settings_screen.dart';
import 'screens/patient/patient_login_screen.dart';
import 'screens/patient/patient_dashboard_screen.dart';
import 'screens/patient/add_medication_screen.dart';
import 'screens/patient/nearby_pharmacies_screen.dart';
import 'screens/pharmacy/pharmacy_login_screen.dart';
import 'screens/pharmacy/pharmacy_dashboard_screen.dart';
import 'screens/delivery/delivery_login_screen.dart';
import 'screens/delivery/delivery_dashboard_screen.dart';
import 'screens/admin/admin_login_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'services/notification_service.dart';
import 'services/fcm_service.dart';
import 'services/app_localizations.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Unhandled error: $error');
    return true;
  };

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AppLocalizations.load();

  if (!kIsWeb) {
    try { await NotificationService.init(); } catch (_) {}
    try { await FcmService.init(); } catch (_) {}
  }

  runApp(const MediCareApp());
}

class MediCareApp extends StatelessWidget {
  const MediCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ap.AuthProvider()),
        ChangeNotifierProvider(create: (_) => MedicationProvider()),
        ChangeNotifierProvider(create: (_) => OrderProvider()),
      ],
      child: MaterialApp(
        title: 'MediCare',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            brightness: Brightness.light,
          ),
          useMaterial3: true,
          appBarTheme: const AppBarTheme(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
        initialRoute: AppRoutes.splash,
        routes: {
          AppRoutes.splash:               (_) => const SplashScreen(),
          AppRoutes.roleSelection:        (_) => const RoleSelectionScreen(),
          AppRoutes.patientLogin:         (_) => const PatientLoginScreen(),
          AppRoutes.patientRegister:      (_) => const PatientRegisterScreen(),
          AppRoutes.patientDashboard:     (_) => const PatientDashboardScreen(),
          AppRoutes.addMedication:        (_) => const AddMedicationScreen(),
          AppRoutes.pharmacyMap:          (_) => const NearbyPharmaciesScreen(),
          AppRoutes.pharmacyLogin:        (_) => const PharmacyLoginScreen(),
          AppRoutes.pharmacyDashboard:    (_) => const PharmacyDashboardScreen(),
          AppRoutes.deliveryLogin:        (_) => const DeliveryLoginScreen(),
          AppRoutes.deliveryDashboard:    (_) => const DeliveryDashboardScreen(),
          AppRoutes.notificationSettings: (_) => const NotificationSettingsScreen(),
          AppRoutes.languageSettings:     (_) => const LanguageSettingsScreen(),
          AppRoutes.adminLogin:           (_) => const AdminLoginScreen(),
          AppRoutes.adminDashboard:       (_) => const AdminDashboardScreen(),
        },
      ),
    );
  }
}
