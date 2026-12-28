import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import 'medicine_screen.dart';

/// Common medicines in Pakistan: words that may appear on the box -> what it is for.
/// Purpose only. The app never tells anyone how much to take.
const medicineWords = <String, List<String>>{
  'mb_sugar': ['metformin', 'glucophage', 'glimepiride', 'amaryl', 'gliclazide', 'diamicron', 'sitagliptin', 'januvia', 'vildagliptin', 'galvus', 'empagliflozin', 'jardiance', 'dapagliflozin', 'forxiga', 'insulin', 'mixtard', 'lantus'],
  'mb_bp': ['amlodipine', 'norvasc', 'losartan', 'cozaar', 'valsartan', 'diovan', 'atenolol', 'tenormin', 'bisoprolol', 'concor', 'lisinopril', 'captopril', 'enalapril', 'nifedipine', 'hydrochlorothiazide', 'indapamide', 'natrilix'],
  'mb_blood_thinner': ['aspirin', 'disprin', 'loprin', 'clopidogrel', 'plavix'],
  'mb_cholesterol': ['atorvastatin', 'lipitor', 'rosuvastatin', 'crestor', 'simvastatin'],
  'mb_iron': ['ferrous', 'iron', 'fefol', 'sangobion', 'folic', 'irofol'],
  'mb_pain': ['paracetamol', 'panadol', 'calpol', 'ibuprofen', 'brufen', 'diclofenac', 'voltral'],
  'mb_stomach': ['omeprazole', 'risek', 'esomeprazole', 'nexum', 'pantoprazole', 'ranitidine'],
  'mb_breathing': ['salbutamol', 'ventolin', 'seretide', 'symbicort', 'montelukast', 'montika', 'theophylline'],
  'mb_tb': ['rifampicin', 'isoniazid', 'myrin', 'ethambutol', 'pyrazinamide'],
  'mb_diarrhea': ['ors', 'oral rehydration', 'zinc'],
};

/// Finds the medicine group (and the word) in text read from a box. Null if not known.
({String group, String word})? identifyMedicine(String text) {
  final t = text.toLowerCase();
  for (final e in medicineWords.entries) {
    for (final w in e.value) {
      if (RegExp('\\b${RegExp.escape(w)}').hasMatch(t)) return (group: e.key, word: w);
    }
  }
  return null;
}

/// The four compartments of the box.
const slots = ['morning', 'afternoon', 'evening', 'night'];
String slotOf(String hhmm) {
  final h = int.tryParse(hhmm.split(':').first) ?? 8;
  if (h < 11) return 'morning';
  if (h < 16) return 'afternoon';
  if (h < 20) return 'evening';
  return 'night';
}

String _prayerSlot(String p) => switch (p) { 'fajr' => 'morning', 'zuhr' => 'afternoon', 'asr' => 'evening', 'maghrib' => 'evening', _ => 'night' };

/// Talking medicine box: a pill box with Morning / Afternoon / Evening / Night compartments.
/// Tap a compartment and Dr. Sehat says what to take; tap "Taken" to tick it off. "Scan a box"
/// reads a medicine box with the camera and says what that medicine is for.
class MedicineBoxScreen extends StatelessWidget {
  const MedicineBoxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final pid = s.activeProfileId;
    final meds = s.medicines.where((m) => m.active && m.profileId == pid).toList();
    final now = slotOf('${TimeOfDay.now().hour}:00');
    final takenToday = s.diaryOf('dose', profileId: pid, days: 1).where((d) => DateUtils.isSameDay(d.time, DateTime.now())).map((d) => '${d.data['med']}|${d.data['slot']}').toSet();

    Map<String, List<Medicine>> bySlot() {
      final out = {for (final k in slots) k: <Medicine>[]};
      for (final m in meds) {
        final ss = <String>{
          ...m.times.map(slotOf),
          if (m.prayerLinked != null) _prayerSlot(m.prayerLinked!),
        };
        if (ss.isEmpty) ss.add('morning');
        for (final x in ss) {
          out[x]!.add(m);
        }
      }
      return out;
    }

    final box = bySlot();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('mb_title'))),
      body: PageBody(maxWidth: 720, children: [
        Text(context.tr('mb_sub'), style: context.tt.bodyMedium),
        gap16,
        if (meds.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.medication_rounded,
              title: context.tr('mb_empty'),
              action: context.tr('mb_add'),
              onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicineScreen())),
            ),
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.95,
            children: [
              for (final k in slots)
                _Compartment(slot: k, meds: box[k]!, isNow: k == now, taken: takenToday),
            ],
          ),
        gap16,
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: () => _scan(context),
          icon: const Icon(Icons.document_scanner_rounded),
          label: Text(context.tr('mb_scan')),
        ),
        gap12,
        InfoBanner(text: context.tr('mb_safety'), icon: Icons.health_and_safety_rounded),
      ]),
    );
  }

  Future<void> _scan(BuildContext context) async {
    final ph = await MediaService.instance.photo(camera: true);
    if (ph == null || !context.mounted) return;
    final text = await MediaService.instance.ocr(ph.file);
    if (!context.mounted) return;
    final id = text == null ? null : identifyMedicine(text);
    final msg = id == null ? context.tr('mb_scan_unknown') : context.tr('mb_scan_found', {'name': id.word, 'what': context.tr(id.group)});
    TtsService.instance.speak(msg, context.lang);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(id == null ? Icons.help_outline_rounded : Icons.medication_rounded, size: 40),
        content: Text(msg, style: c.tt.titleMedium, textAlign: TextAlign.center),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('ok')))],
      ),
    );
  }
}

class _Compartment extends StatelessWidget {
  const _Compartment({required this.slot, required this.meds, required this.isNow, required this.taken});
  final String slot;
  final List<Medicine> meds;
  final bool isNow;
  final Set<String> taken;

  static const _icons = {'morning': Icons.wb_sunny_rounded, 'afternoon': Icons.light_mode_rounded, 'evening': Icons.wb_twilight_rounded, 'night': Icons.nightlight_round};
  static const _colors = {'morning': Color(0xFFF6A821), 'afternoon': Color(0xFF2B7BB9), 'evening': Color(0xFFE07B39), 'night': Color(0xFF5A4FCF)};

  @override
  Widget build(BuildContext context) {
    final col = _colors[slot]!;
    final allTaken = meds.isNotEmpty && meds.every((m) => taken.contains('${m.id}|$slot'));
    return Material(
      color: allTaken ? AppColors.greenBg : col.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: isNow ? col : Colors.transparent, width: 3)),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: meds.isEmpty ? null : () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(_icons[slot], color: col, size: 30),
              const Spacer(),
              if (allTaken) const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 28),
              if (isNow && !allTaken) Text(context.tr('mb_now'), style: context.tt.labelMedium?.copyWith(color: col, fontWeight: FontWeight.w800)),
            ]),
            gap8,
            Text(context.tr('mb_slot_$slot'), style: context.tt.titleMedium),
            gap4,
            Expanded(
              child: meds.isEmpty
                  ? Text(context.tr('mb_nothing'), style: context.tt.bodySmall)
                  : Wrap(spacing: 4, runSpacing: 4, children: [
                      for (final m in meds)
                        Icon(Icons.medication_rounded, size: 26, color: taken.contains('${m.id}|$slot') ? AppColors.green : col),
                    ]),
            ),
            Text(context.tr('mb_count', {'n': meds.length}), style: context.tt.labelMedium),
          ]),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    final names = meds.map((m) => [m.name, m.dose].where((e) => e.isNotEmpty).join(' ')).join(', ');
    TtsService.instance.speak(context.tr('mb_say', {'slot': context.tr('mb_slot_$slot'), 'list': names}), context.lang);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => Consumer<AppState>(
        builder: (c, s, _) {
          final takenNow = s.diaryOf('dose', profileId: s.activeProfileId, days: 1)
              .where((d) => DateUtils.isSameDay(d.time, DateTime.now()))
              .map((d) => '${d.data['med']}|${d.data['slot']}')
              .toSet();
          return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            Text(c.tr('mb_slot_$slot'), style: c.tt.titleLarge),
            gap12,
            for (final m in meds)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Row(children: [
                    const IconBubble(Icons.medication_rounded),
                    gap12,
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.name, style: c.tt.titleMedium),
                        if (m.dose.isNotEmpty) Text(m.dose, style: c.tt.bodyMedium),
                      ]),
                    ),
                    SpeakButton('${m.name}. ${m.dose}', small: true),
                    gap8,
                    takenNow.contains('${m.id}|$slot')
                        ? const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 34)
                        : FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size(88, 48)),
                            onPressed: () async {
                              await s.addDiary(DiaryEntry(id: newId(), profileId: m.profileId, time: DateTime.now(), kind: 'dose', data: {'med': m.id, 'slot': slot}));
                              m.stock = (m.stock - 1).clamp(0, 99999);
                              await s.saveMedicine(m);
                            },
                            child: Text(c.tr('mb_taken')),
                          ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
