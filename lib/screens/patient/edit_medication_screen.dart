import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../services/firestore_service.dart';

class EditMedicationScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> data;
  const EditMedicationScreen({super.key, required this.docId, required this.data});
  @override
  State<EditMedicationScreen> createState() => _EditMedicationScreenState();
}

class _EditMedicationScreenState extends State<EditMedicationScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _dosageCtrl;
  late TextEditingController _notesCtrl;
  late String _frequency;
  late TimeOfDay _time;
  late List<String> _days;
  bool _loading = false;

  static const _freqOptions = ['Once daily','Twice daily','Three times daily','Weekly','As needed'];
  static const _allDays     = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];

  @override
  void initState() {
    super.initState();
    _nameCtrl   = TextEditingController(text: widget.data['medicineName'] ?? '');
    _dosageCtrl = TextEditingController(text: widget.data['dosage'] ?? '');
    _notesCtrl  = TextEditingController(text: widget.data['notes'] ?? '');
    _frequency  = widget.data['frequency'] ?? 'Once daily';
    _days       = List<String>.from(widget.data['days'] ?? []);
    final parts = (widget.data['time'] ?? '08:00').split(':');
    _time = TimeOfDay(hour: int.tryParse(parts[0]) ?? 8, minute: int.tryParse(parts[1]) ?? 0);
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _dosageCtrl.dispose(); _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final timeStr = '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
      await FirestoreService.updateMedication(widget.docId, {
        'medicineName': _nameCtrl.text.trim(),
        'dosage':       _dosageCtrl.text.trim(),
        'frequency':    _frequency,
        'time':         timeStr,
        'days':         _days,
        'notes':        _notesCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Medication updated!'), backgroundColor: AppColors.success));
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Medication')),
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(children: [
            _card([
              _lbl('Medicine Name'),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(hintText: 'e.g. Panadol'),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              _lbl('Dosage'),
              TextFormField(
                controller: _dosageCtrl,
                decoration: const InputDecoration(hintText: 'e.g. 500mg'),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
            ]),
            const SizedBox(height: 12),
            _card([
              _lbl('Frequency'),
              DropdownButtonFormField<String>(
                value: _freqOptions.contains(_frequency) ? _frequency : _freqOptions[0],
                items: _freqOptions.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                onChanged: (v) => setState(() => _frequency = v!),
                decoration: const InputDecoration(),
              ),
              const SizedBox(height: 16),
              _lbl('Reminder Time'),
              GestureDetector(
                onTap: () async {
                  final p = await showTimePicker(context: context, initialTime: _time);
                  if (p != null) setState(() => _time = p);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(children: [
                    const Icon(Icons.access_time, color: AppColors.textSecondary),
                    const SizedBox(width: 12),
                    Text(_time.format(context), style: const TextStyle(fontSize: 16)),
                    const Spacer(),
                    const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            _card([
              _lbl('Days'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: _allDays.map((day) {
                final sel = _days.contains(day);
                return FilterChip(
                  label: Text(day), selected: sel,
                  selectedColor: AppColors.primary.withOpacity(0.2),
                  checkmarkColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: sel ? AppColors.primary : AppColors.textSecondary,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.normal),
                  onSelected: (v) => setState(() => v ? _days.add(day) : _days.remove(day)),
                );
              }).toList()),
            ]),
            const SizedBox(height: 12),
            _card([
              _lbl('Notes (optional)'),
              TextFormField(
                controller: _notesCtrl, maxLines: 3,
                decoration: const InputDecoration(hintText: 'e.g. Take after food'),
              ),
            ]),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _loading ? null : _save,
              child: _loading
                  ? const SizedBox(height: 20, width: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Update Medication', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }

  Widget _card(List<Widget> ch) => Container(
    width: double.infinity, padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: ch),
  );

  Widget _lbl(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w500)),
  );
}
