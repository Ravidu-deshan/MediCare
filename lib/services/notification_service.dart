import 'dart:typed_data';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;

final _plugin = FlutterLocalNotificationsPlugin();

// ── Ringtone options ────────────────────────────────────────────────────────
class RingtoneOption {
  final String id;          // channel ID
  final String label;       // shown in UI
  final String description;
  final AndroidNotificationSound? sound;

  const RingtoneOption({
    required this.id,
    required this.label,
    required this.description,
    this.sound,
  });
}

class NotificationService {
  static bool _initialized = false;

  // Each option gets its OWN channel so the sound is permanently bound at
  // first creation time (Android 8+ channel limitation).
  static const _chanAlarm  = 'medi_alarm_system_alarm';   // device alarm tone
  static const _chanNotif  = 'medi_alarm_system_notif';   // notification tone
  static const _chanRing   = 'medi_alarm_system_ring';    // ringtone
  static const _chanSilent = 'medi_alarm_silent';         // no sound

  static const _generalChannelId = 'medicare_channel';
  static const _prefKeyRingtone  = 'alarm_ringtone_channel';

  /// All selectable ringtone options exposed to the Settings screen.
  static const List<RingtoneOption> ringtoneOptions = [
    RingtoneOption(
      id: _chanAlarm,
      label: '🔔  System Alarm',
      description: 'Uses your phone\'s default alarm ringtone',
      sound: UriAndroidNotificationSound('content://settings/system/alarm_alert'),
    ),
    RingtoneOption(
      id: _chanNotif,
      label: '🎵  Notification Tone',
      description: 'Uses your phone\'s notification sound',
      sound: UriAndroidNotificationSound('content://settings/system/notification_sound'),
    ),
    RingtoneOption(
      id: _chanRing,
      label: '📱  Ringtone',
      description: 'Uses your phone\'s call ringtone',
      sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
    ),
    RingtoneOption(
      id: _chanSilent,
      label: '🔕  Silent (vibrate only)',
      description: 'No sound — vibration only',
      sound: null,
    ),
  ];

  // ── Initialise ────────────────────────────────────────────────────────────

  static Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    final String tz0 = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(tz0));

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
      onDidReceiveNotificationResponse: (details) {
        _plugin.cancel(details.id ?? 0);
      },
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();

    _initialized = true;
  }

  // ── Permissions ───────────────────────────────────────────────────────────

  static Future<bool> canScheduleExactAlarms() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? false;
  }

  static Future<void> openAlarmPermissionSettings() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestExactAlarmsPermission();
  }

  // ── Ringtone preference ───────────────────────────────────────────────────

  static Future<String> getAlarmChannelId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKeyRingtone) ?? _chanAlarm;
  }

  static Future<void> setAlarmChannelId(String channelId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyRingtone, channelId);
  }

  static RingtoneOption getOptionById(String id) =>
      ringtoneOptions.firstWhere((o) => o.id == id,
          orElse: () => ringtoneOptions.first);

  // ── Schedule medication alarm ─────────────────────────────────────────────

  static Future<void> scheduleMedicationAlarm({
    required int id,
    required String medicineName,
    required String timeString,
  }) async {
    if (!_initialized) await init();

    final channelId = await getAlarmChannelId();
    final option    = getOptionById(channelId);
    final scheduled = _nextInstanceOfTime(timeString);
    final vibPat    = Int64List.fromList([0, 1000, 500, 1000, 500, 1000]);

    await _plugin.zonedSchedule(
      id,
      '⏰  Medication Reminder',
      'Time to take: $medicineName',
      scheduled,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          'Medication Alarms',
          channelDescription: 'Daily medication reminder alarms',
          importance: Importance.max,
          priority: Priority.max,
          icon: '@mipmap/ic_launcher',
          sound: option.sound,
          playSound: option.sound != null,
          enableVibration: true,
          vibrationPattern: vibPat,
          fullScreenIntent: true,
          channelShowBadge: true,
          ongoing: true,
          autoCancel: false,
          enableLights: true,
          ledColor: const Color(0xFF2E7D32),
          ledOnMs: 1000,
          ledOffMs: 500,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          ticker: 'Medication reminder: $medicineName',
          styleInformation: BigTextStyleInformation(
            'It\'s time to take $medicineName.\n\nTap this notification to open MediCare and dismiss the alarm.',
            summaryText: 'MediCare',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.alarmClock,
      matchDateTimeComponents: DateTimeComponents.time,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Test alarm ─────────────────────────────────────────────────────────────

  static Future<void> scheduleTestAlarm({int seconds = 10}) async {
    if (!_initialized) await init();

    final channelId = await getAlarmChannelId();
    final option    = getOptionById(channelId);
    final fireAt    = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    final vibPat    = Int64List.fromList([0, 1000, 500, 1000, 500, 1000]);

    await _plugin.zonedSchedule(
      88888,
      '⏰  TEST Alarm — MediCare',
      'Your alarm is working! Tap to dismiss.',
      fireAt,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          'Medication Alarms',
          channelDescription: 'Daily medication reminder alarms',
          importance: Importance.max,
          priority: Priority.max,
          icon: '@mipmap/ic_launcher',
          sound: option.sound,
          playSound: option.sound != null,
          enableVibration: true,
          vibrationPattern: vibPat,
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: false,
          enableLights: true,
          ledColor: const Color(0xFF2E7D32),
          ledOnMs: 1000,
          ledOffMs: 500,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          styleInformation: const BigTextStyleInformation(
            'This is a test. If you can see and hear this notification, '
            'your medication alarms are configured correctly!\n\nTap to dismiss.',
          ),
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.alarmClock,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Cancel ────────────────────────────────────────────────────────────────

  static Future<void> cancelMedicationAlarm(int id) => _plugin.cancel(id);
  static Future<void> cancelAll() => _plugin.cancelAll();

  // ── General notification ──────────────────────────────────────────────────

  static Future<void> showNow({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_initialized) await init();
    final vibPat = Int64List.fromList([0, 400, 200, 400]);
    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _generalChannelId,
          'MediCare Notifications',
          channelDescription: 'General app notifications',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          playSound: true,
          enableVibration: true,
          vibrationPattern: vibPat,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
  }

  // ── Reschedule all ────────────────────────────────────────────────────────

  static Future<void> rescheduleAll(List<Map<String, dynamic>> medications) async {
    await cancelAll();
    for (final med in medications) {
      final id = (med['id'] as String? ?? med['docId'] as String? ?? '')
          .hashCode.abs() % 100000;
      await scheduleMedicationAlarm(
        id: id,
        medicineName: med['medicineName'] as String? ?? 'Medicine',
        timeString:   med['time'] as String? ?? '08:00',
      );
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static tz.TZDateTime _nextInstanceOfTime(String timeStr) {
    int hour = 8, minute = 0;
    try {
      final clean = timeStr.trim().toUpperCase();
      if (clean.contains('AM') || clean.contains('PM')) {
        final isPM  = clean.contains('PM');
        final parts = clean.replaceAll(RegExp(r'[AP]M'), '').trim().split(':');
        hour   = int.parse(parts[0]);
        minute = parts.length > 1 ? int.parse(parts[1].trim()) : 0;
        if (isPM && hour != 12) hour += 12;
        if (!isPM && hour == 12) hour = 0;
      } else {
        final parts = clean.split(':');
        hour   = int.parse(parts[0]);
        minute = parts.length > 1 ? int.parse(parts[1]) : 0;
      }
    } catch (_) {}

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) scheduled = scheduled.add(const Duration(days: 1));
    return scheduled;
  }
}
