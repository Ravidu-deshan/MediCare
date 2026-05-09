import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../services/notification_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  bool   _medicationAlarms  = true;
  bool   _orderUpdates      = true;
  bool   _dailySummary      = false;
  bool   _exactAlarmGranted = false;
  bool   _loading           = true;
  String _alarmChannelId    = '';

  static const _keyMeds    = 'notif_medication_alarms';
  static const _keyOrders  = 'notif_order_updates';
  static const _keySummary = 'notif_daily_summary';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs    = await SharedPreferences.getInstance();
    final ok       = await NotificationService.canScheduleExactAlarms();
    final chanId   = await NotificationService.getAlarmChannelId();
    if (mounted) {
      setState(() {
        _medicationAlarms  = prefs.getBool(_keyMeds)    ?? true;
        _orderUpdates      = prefs.getBool(_keyOrders)  ?? true;
        _dailySummary      = prefs.getBool(_keySummary) ?? false;
        _exactAlarmGranted = ok;
        _alarmChannelId    = chanId;
        _loading           = false;
      });
    }
  }

  Future<void> _save(String key, bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, val);
  }

  Future<void> _changeRingtone(String newChannelId) async {
    await NotificationService.setAlarmChannelId(newChannelId);
    setState(() => _alarmChannelId = newChannelId);

    // Reschedule all alarms with new tone
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final snap = await FirebaseFirestore.instance
          .collection('medications')
          .where('userId', isEqualTo: uid)
          .where('isActive', isEqualTo: true)
          .get();
      final meds = snap.docs.map((d) => {...d.data(), 'id': d.id}).toList();
      await NotificationService.rescheduleAll(meds);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Alarm tone updated — all alarms rescheduled!'),
        backgroundColor: AppColors.success,
        duration: Duration(seconds: 3),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification Settings')),
      backgroundColor: AppColors.background,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                // ── Alarm permission banner ─────────────────────────────
                if (!_exactAlarmGranted)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(children: [
                      Icon(Icons.warning_amber_rounded,
                          color: Colors.orange.shade700, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Exact alarm permission not granted. '
                          'Medication alarms may not ring on time.',
                          style: TextStyle(
                              color: Colors.orange.shade800, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          await NotificationService.openAlarmPermissionSettings();
                          await _load();
                        },
                        child: const Text('Fix'),
                      ),
                    ]),
                  ),

                // ── Reminders ──────────────────────────────────────────
                _sectionTitle('Reminders'),
                _card([
                  _toggle(
                    icon: Icons.alarm_rounded,
                    iconColor: AppColors.primary,
                    title: 'Medication Alarms',
                    subtitle: 'Ring at scheduled medication times',
                    value: _medicationAlarms,
                    onChanged: (v) {
                      setState(() => _medicationAlarms = v);
                      _save(_keyMeds, v);
                    },
                  ),
                  const Divider(height: 1),
                  _toggle(
                    icon: Icons.wb_sunny_outlined,
                    iconColor: AppColors.accent,
                    title: 'Daily Summary',
                    subtitle: 'Morning recap of today\'s medications',
                    value: _dailySummary,
                    onChanged: (v) {
                      setState(() => _dailySummary = v);
                      _save(_keySummary, v);
                    },
                  ),
                ]),

                const SizedBox(height: 16),

                // ── Alarm Tone Picker ───────────────────────────────────
                _sectionTitle('Alarm Tone'),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 2))
                    ],
                  ),
                  child: Column(
                    children: NotificationService.ringtoneOptions.map((opt) {
                      final selected = _alarmChannelId == opt.id ||
                          (_alarmChannelId.isEmpty &&
                              opt == NotificationService.ringtoneOptions.first);
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => _changeRingtone(opt.id),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              child: Row(children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppColors.primary.withValues(alpha: 0.12)
                                        : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    selected
                                        ? Icons.music_note_rounded
                                        : Icons.music_note_outlined,
                                    size: 20,
                                    color: selected
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(opt.label,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                            color: selected
                                                ? AppColors.primary
                                                : AppColors.textPrimary,
                                          )),
                                      Text(opt.description,
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: AppColors.textSecondary)),
                                    ],
                                  ),
                                ),
                                Radio<String>(
                                  value: opt.id,
                                  groupValue: _alarmChannelId.isEmpty
                                      ? NotificationService.ringtoneOptions.first.id
                                      : _alarmChannelId,
                                  activeColor: AppColors.primary,
                                  onChanged: (v) => _changeRingtone(v!),
                                ),
                              ]),
                            ),
                          ),
                          if (opt != NotificationService.ringtoneOptions.last)
                            const Divider(height: 1, indent: 16),
                        ],
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Updates ────────────────────────────────────────────
                _sectionTitle('Updates'),
                _card([
                  _toggle(
                    icon: Icons.local_shipping_outlined,
                    iconColor: AppColors.secondary,
                    title: 'Order Updates',
                    subtitle: 'Status changes for your prescriptions',
                    value: _orderUpdates,
                    onChanged: (v) {
                      setState(() => _orderUpdates = v);
                      _save(_keyOrders, v);
                    },
                  ),
                ]),

                const SizedBox(height: 24),

                // ── Test alarm ─────────────────────────────────────────
                ElevatedButton.icon(
                  icon: const Icon(Icons.alarm_on_rounded),
                  label: const Text('Test Alarm (rings in 10 seconds)'),
                  onPressed: () async {
                    final canSchedule =
                        await NotificationService.canScheduleExactAlarms();
                    if (!canSchedule) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text(
                              'Exact alarm permission not granted. Tap Fix above first.'),
                          backgroundColor: AppColors.error,
                        ));
                      }
                      return;
                    }
                    await NotificationService.scheduleTestAlarm(seconds: 10);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Test alarm scheduled — your phone will ring in 10 seconds!'),
                        backgroundColor: AppColors.success,
                        duration: Duration(seconds: 8),
                      ));
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),

                const SizedBox(height: 20),

                // ── Samsung tip ────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.battery_saver_outlined,
                            color: Colors.blue, size: 20),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text('Samsung Users — Important',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue)),
                        ),
                      ]),
                      SizedBox(height: 10),
                      Text(
                        'Samsung\'s battery optimizer may prevent alarms. To fix:\n\n'
                        '1. Settings → Apps → MediCare → Battery → Unrestricted\n'
                        '2. Settings → Device Care → Battery → Background usage limits'
                        ' → Remove MediCare from sleeping apps.',
                        style: TextStyle(fontSize: 13, height: 1.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                letterSpacing: 0.5)),
      );

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        child: Column(children: children),
      );

  Widget _toggle({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w500)),
              Text(subtitle,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary,
          ),
        ]),
      );
}
