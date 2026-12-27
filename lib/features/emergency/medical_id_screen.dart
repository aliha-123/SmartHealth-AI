import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Emergency medical ID (H3): blood group, allergies, conditions, medicines and contacts. Works offline;
/// the QR code lets a doctor read it without unlocking anything else.
class MedicalIdScreen extends StatefulWidget {
  const MedicalIdScreen({super.key});
  @override
  State<MedicalIdScreen> createState() => _MedicalIdScreenState();
}

class _MedicalIdScreenState extends State<MedicalIdScreen> {
  late final p = context.read<AppState>().activeProfile!;
  late final _allergies = TextEditingController(text: p.allergies);
  late final _meds = TextEditingController(text: p.medicinesNote);
  late final _cond = TextEditingController(text: p.conditions.join(', '));
  late String? _blood = p.bloodGroup;
  bool _edit = false;

  Future<void> _save() async {
    p
      ..allergies = _allergies.text.trim()
      ..medicinesNote = _meds.text.trim()
      ..conditions = _cond.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
      ..bloodGroup = _blood;
    await context.read<AppState>().saveProfile(p);
    setState(() => _edit = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final contacts = s.contacts.where((c) => c.guardian).toList();
    final data = 'SmartHealth AI Medical ID\n${p.name}, ${p.age}y\nBlood: ${p.bloodGroup ?? '-'}\nAllergies: ${p.allergies}\n'
        'Conditions: ${p.conditions.join(', ')}\nMedicines: ${p.medicinesNote}\n'
        '${contacts.map((c) => 'Contact: ${c.name} ${c.phone}').join('\n')}';
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('medical_id')), actions: [
        IconButton(icon: Icon(_edit ? Icons.check_rounded : Icons.edit_rounded), onPressed: _edit ? _save : () => setState(() => _edit = true)),
      ]),
      body: PageBody(maxWidth: 680, children: [
        AppCard(
          gradient: const LinearGradient(colors: [AppColors.red, Color(0xFF8E1F1F)]),
          child: Row(children: [
            const Icon(Icons.medical_information_rounded, color: Colors.white, size: 40),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: context.tt.titleLarge?.copyWith(color: Colors.white)),
                Text('${p.age} ${context.tr('years')} • ${context.tr(p.sexMale ? 'male' : 'female')}', style: const TextStyle(color: Colors.white70)),
              ]),
            ),
            Column(children: [
              Text(context.tr('blood_group'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Text(p.bloodGroup ?? '—', style: const TextStyle(fontFamily: 'Poppins', color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
            ]),
          ]),
        ),
        gap16,
        if (_edit) ...[
          DropdownButtonFormField<String>(
            initialValue: _blood,
            decoration: InputDecoration(labelText: context.tr('blood_group')),
            items: [for (final b in ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']) DropdownMenuItem(value: b, child: Text(b))],
            onChanged: (v) => setState(() => _blood = v),
          ),
          gap12,
          TextField(controller: _allergies, decoration: InputDecoration(labelText: context.tr('allergies'))),
          gap12,
          TextField(controller: _cond, decoration: InputDecoration(labelText: context.tr('conditions'), hintText: context.tr('conditions_hint'))),
          gap12,
          TextField(controller: _meds, maxLines: 3, decoration: InputDecoration(labelText: context.tr('current_medicines'))),
        ] else ...[
          _row(Icons.warning_amber_rounded, 'allergies', p.allergies),
          _row(Icons.monitor_heart_rounded, 'conditions', p.conditions.join(', ')),
          _row(Icons.medication_rounded, 'current_medicines', p.medicinesNote),
          for (final c in contacts) _row(Icons.call_rounded, 'emergency_contact', '${c.name} • ${c.phone}'),
          gap16,
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: QrImageView(data: data, size: 200, backgroundColor: Colors.white),
            ),
          ),
          gap8,
          Text(context.tr('medical_id_qr_note'), style: context.tt.bodySmall, textAlign: TextAlign.center),
        ],
      ]),
    );
  }

  Widget _row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(icon, color: context.cs.primary),
            gap12,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(label), style: context.tt.labelMedium),
                Text(value.isEmpty ? context.tr('not_added') : value, style: context.tt.titleSmall),
              ]),
            ),
          ]),
        ),
      );
}
