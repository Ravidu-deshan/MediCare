class AppRoutes {
  AppRoutes._();

  // ── Named routes (registered in MaterialApp.routes) ──────────────────────
  static const String splash                = '/';
  static const String roleSelection         = '/role-selection';
  static const String patientLogin          = '/patient/login';
  static const String patientRegister       = '/patient/register';
  static const String patientDashboard      = '/patient/dashboard';
  static const String addMedication         = '/patient/add-medication';
  static const String progressRewards       = '/patient/progress-rewards';
  static const String pharmacyMap           = '/patient/pharmacy-map';
  static const String pharmacyLogin         = '/pharmacy/login';
  static const String pharmacyDashboard     = '/pharmacy/dashboard';
  static const String deliveryLogin         = '/delivery/login';
  static const String deliveryDashboard     = '/delivery/dashboard';
  static const String notificationSettings  = '/settings/notifications';
  static const String languageSettings      = '/settings/language';
  static const String adminLogin            = '/admin/login';
  static const String adminDashboard        = '/admin/dashboard';

  // ── Opened via MaterialPageRoute push (not in MaterialApp.routes) ────────
  // medicationList     — rendered as a tab inside PatientDashboardScreen
  // deliveryTracking   — DeliveryTrackingScreen(order: order)
  // prescriptionReview — PrescriptionReviewScreen(order: order)
  // pharmacyProfile    — PharmacyProfileScreen()
  // deliveryProfile    — DeliveryProfileScreen()
  // orderChat          — OrderChatScreen(orderId, ...)
}
