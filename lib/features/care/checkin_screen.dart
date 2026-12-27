import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// 30-second daily check-in (D6): mood, sleep, water, symptoms and medicines in a few taps.
class CheckinScreen extends StatefulWidget {
  const CheckinScreen({super.key});
  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends State<CheckinScreen> {
  int _mood = 2, _sleep = 2, _water = 6;
  bool _missedMed = false;
  final Set<String> _sym = {};

  Future<void> _save() async {
    final s = context.read<AppState>();
    await s.addDiary(DiaryEntry(id: newId(), profileId: s.activeProfileId!, time: DateTime.now(), kind: 'checkin', data: {
      'mood': _mood,
      'sleep': _sleep,
      'water': _water,
      'symptoms': _sym.toList(),
      'missed_medicine': _missedMed,
    }));
    if (!mounted) return;
    toast(context, context.tr('checkin_saved'));
    Navigator.pop(context);
  }

  Widget _faces(String title, int value, ValueChanged<int> set, List<(IconData, String)> opts) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.tr(title), style: context.tt.titleMedium),
        gap8,
        Row(children: [
          for (var i = 0; i < opts.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: PictureOption(icon: opts[i].$1, label: context.tr(opts[i].$2), selected: value == i, onTap: () => setState(() => set(i))),
              ),
            ),
        ]),
        gap16,
      ]);

  @override
  Widget build(BuildContext context) {
    final syms = [('headache', Icons.sick_outlined), ('dizzy', Icons.rotate_right_rounded), ('tired', Icons.battery_1_bar_rounded), ('cough', Icons.coronavirus_outlined), ('fever', Icons.thermostat_rounded), ('pain', Icons.healing_rounded)];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('daily_checkin'))),
      body: PageBody(maxWidth: 720, children: [
        GuideBubble(text: context.tr('checkin_guide')),
        gap16,
        _faces('checkin_mood', _mood, (v) => _mood = v, [
          (Icons.sentiment_very_dissatisfied_rounded, 'mood_bad'),
          (Icons.sentiment_neutral_rounded, 'mood_ok'),
          (Icons.sentiment_very_satisfied_rounded, 'mood_good'),
        ]),
        _faces('checkin_sleep', _sleep, (v) => _sleep = v, [
          (Icons.bedtime_off_rounded, 'sleep_bad'),
          (Icons.bedtime_rounded, 'sleep_ok'),
          (Icons.hotel_rounded, 'sleep_good'),
        ]),
        Text(context.tr('checkin_water'), style: context.tt.titleMedium),
        gap8,
        Wrap(spacing: 6, children: [
          for (var i = 1; i <= 10; i++)
            IconButton(
              onPressed: () => setState(() => _water = i),
              icon: Icon(i <= _water ? Icons.local_drink_rounded : Icons.local_drink_outlined, color: i <= _water ? const Color(0xFF2B7FD6) : context.cs.outline, size: 30),
            ),
        ]),
        Text(context.tr('glasses', {'n': _water}), style: context.tt.bodySmall),
        gap16,
        Text(context.tr('checkin_symptoms'), style: context.tt.titleMedium),
        gap8,
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, icon) in syms)
            FilterChip(avatar: Icon(icon, size: 18), label: Text(context.tr('sym_$k')), selected: _sym.contains(k), onSelected: (v) => setState(() => v ? _sym.add(k) : _sym.remove(k))),
        ]),
        gap12,
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _missedMed, onChanged: (v) => setState(() => _missedMed = v), title: Text(context.tr('missed_medicine_q'))),
        gap16,
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(context.tr('save'))),
        gap8,
        Text(context.tr('checkin_30s'), style: context.tt.bodySmall?.copyWith(color: AppColors.green), textAlign: TextAlign.center),
      ]),
    );
  }
}
