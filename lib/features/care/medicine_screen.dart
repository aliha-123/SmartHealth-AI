import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/prayer_times.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import 'medicine_box_screen.dart';

/// Medicine helper (D9): reminders (clock or prayer time, D3), refill countdown, generic names.
/// It never suggests or changes doses.
class MedicineScreen extends StatelessWidget {
  const MedicineScreen({super.key});

  static const commonGenerics = {
    'Glucophage': 'Metformin',
    'Getryl': 'Glimepiride',
    'Amaryl': 'Glimepiride',
    'Januvia': 'Sitagliptin',
    'Lantus': 'Insulin glargine',
    'Norvasc': 'Amlodipine',
    'Lowplat': 'Clopidogrel',
    'Loprin': 'Aspirin',
    'Concor': 'Bisoprolol',
    'Tenormin': 'Atenolol',
    'Cozaar': 'Losartan',
    'Ferrous': 'Ferrous sulphate',
    'Folic': 'Folic acid',
  };

  static Future<void> schedule(BuildContext context, Medicine m) async {
    final s = context.read<AppState>();
    final title = context.tr('med_reminder_title', {'name': m.name});
    final body = context.tr('med_reminder_body', {'dose': m.dose});
    for (var i = 0; i < 6; i++) {
      await NotificationService.instance.cancel(_nid(m, i));
    }
    if (!m.active) return;
    if (m.prayerLinked != null) {
      final city = s.str('city') ?? 'Haripur';
      final (lat, lng) = PrayerTimes.cities[city]!;
      final t = PrayerTimes(lat: lat, lng: lng, tz: 5).forDate(DateTime.now())[m.prayerLinked]!;
      final when = t.add(const Duration(minutes: 15));
      await NotificationService.instance.daily(_nid(m, 0), title, body, when.hour, when.minute);
    } else {
      for (var i = 0; i < m.times.length; i++) {
        final parts = m.times[i].split(':');
        await NotificationService.instance.daily(_nid(m, i), title, body, int.parse(parts[0]), int.parse(parts[1]));
      }
    }
  }

  static int _nid(Medicine m, int i) => (m.id.hashCode & 0xffffff) * 8 + i;

  Future<void> _edit(BuildContext context, Medicine? m) async {
    final s = context.read<AppState>();
    final name = TextEditingController(text: m?.name), generic = TextEditingController(text: m?.genericName), dose = TextEditingController(text: m?.dose);
    final stock = TextEditingController(text: m == null ? '' : '${m.stock}'), perDay = TextEditingController(text: m == null ? '1' : '${m.perDay}');
    var times = [...?m?.times];
    String? prayer = m?.prayerLinked;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: ListView(shrinkWrap: true, children: [
            Text(c.tr(m == null ? 'add_medicine' : 'edit'), style: c.tt.titleLarge),
            gap12,
            TextField(
              controller: name,
              decoration: InputDecoration(labelText: c.tr('medicine_name')),
              onChanged: (v) {
                for (final e in commonGenerics.entries) {
                  if (v.toLowerCase().startsWith(e.key.toLowerCase()) && generic.text.isEmpty) set(() => generic.text = e.value);
                }
              },
            ),
            gap12,
            TextField(controller: generic, decoration: InputDecoration(labelText: c.tr('generic_name'), helperText: c.tr('generic_help'))),
            gap12,
            TextField(controller: dose, decoration: InputDecoration(labelText: c.tr('dose_as_prescribed'), hintText: '500 mg, 1 tablet')),
            gap12,
            Row(children: [
              Expanded(child: NumberField(label: c.tr('tablets_left'), controller: stock, decimal: false)),
              gap12,
              Expanded(child: NumberField(label: c.tr('per_day'), controller: perDay, decimal: false)),
            ]),
            gap16,
            Text(c.tr('remind_when'), style: c.tt.titleSmall),
            gap8,
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final pr in ['fajr', 'zuhr', 'asr', 'maghrib', 'isha'])
                ChoiceChip(label: Text(c.tr('prayer_$pr')), selected: prayer == pr, onSelected: (v) => set(() => prayer = v ? pr : null)),
            ]),
            gap8,
            Text(c.tr('or_clock_times'), style: c.tt.bodySmall),
            Wrap(spacing: 8, children: [
              for (final t in times) InputChip(label: Text(t), onDeleted: () => set(() => times.remove(t))),
              ActionChip(
                avatar: const Icon(Icons.add_alarm_rounded, size: 18),
                label: Text(c.tr('add_time')),
                onPressed: () async {
                  final t = await showTimePicker(context: c, initialTime: const TimeOfDay(hour: 8, minute: 0));
                  if (t != null) set(() => times.add('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'));
                },
              ),
            ]),
            gap12,
            InfoBanner(text: c.tr('med_never_change_dose'), icon: Icons.gpp_maybe_rounded, color: AppColors.amber),
            gap16,
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('save'))),
          ]),
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final med = Medicine(
        id: m?.id ?? newId(),
        profileId: s.activeProfileId!,
        name: name.text.trim(),
        genericName: generic.text.trim(),
        dose: dose.text.trim(),
        times: times,
        stock: int.tryParse(stock.text) ?? 0,
        perDay: int.tryParse(perDay.text) ?? 1,
        prayerLinked: prayer,
      );
      await s.saveMedicine(med);
      if (context.mounted) await schedule(context, med);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final meds = s.medicines.where((m) => m.profileId == s.activeProfileId).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('medicines')), actions: [
        TextButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicineBoxScreen())),
          icon: const Icon(Icons.grid_view_rounded),
          label: Text(context.tr('mb_title')),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(context, null), icon: const Icon(Icons.add), label: Text(context.tr('add_medicine'))),
      body: PageBody(maxWidth: 800, children: [
        if (meds.isEmpty) EmptyState(icon: Icons.medication_rounded, title: context.tr('no_medicines'), body: context.tr('no_medicines_body')),
        for (final m in meds) ...[
          AppCard(
            onTap: () => _edit(context, m),
            child: Row(children: [
              const IconBubble(Icons.medication_rounded, color: Color(0xFFE0565B)),
              gap12,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name, style: context.tt.titleSmall),
                  if (m.genericName.isNotEmpty) Text('${context.tr('generic')}: ${m.genericName}', style: context.tt.bodySmall),
                  Text([m.dose, if (m.prayerLinked != null) context.tr('after_prayer', {'p': context.tr('prayer_${m.prayerLinked}')}), ...m.times].where((e) => e.isNotEmpty).join(' • '), style: context.tt.bodySmall),
                ]),
              ),
              Column(children: [
                Text('${m.daysLeft}', style: TextStyle(fontFamily: 'Poppins', fontSize: 20, fontWeight: FontWeight.w700, color: m.daysLeft <= 5 ? AppColors.red : null)),
                Text(context.tr('days_left'), style: context.tt.labelSmall),
              ]),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'taken') {
                    m.stock = (m.stock - 1).clamp(0, 99999);
                    await s.saveMedicine(m);
                  } else if (v == 'refill') {
                    m.stock += 30;
                    await s.saveMedicine(m);
                  } else if (v == 'delete') {
                    m.active = false;
                    if (context.mounted) await schedule(context, m);
                    await s.deleteMedicine(m.id);
                  }
                },
                itemBuilder: (c) => [
                  PopupMenuItem(value: 'taken', child: Text(c.tr('mark_taken'))),
                  PopupMenuItem(value: 'refill', child: Text(c.tr('refill_30'))),
                  PopupMenuItem(value: 'delete', child: Text(c.tr('delete'))),
                ],
              ),
            ]),
          ),
          gap8,
        ],
      ]),
    );
  }
}
