import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Quick logbook entry for any reading (with Reading Quality AI checks, I2, and personal baseline, B10).
Future<void> showAddReading(BuildContext context, {String type = 'glucose'}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddReading(initialType: type),
    );

class _AddReading extends StatefulWidget {
  const _AddReading({required this.initialType});
  final String initialType;
  @override
  State<_AddReading> createState() => _AddReadingState();
}

class _AddReadingState extends State<_AddReading> {
  late String _type = widget.initialType;
  final _v = TextEditingController(), _v2 = TextEditingController();
  String _tag = 'fasting';
  List<String> _flags = [];
  String? _baseline;

  static const types = [
    ('glucose', Icons.water_drop_rounded, 'mg/dL'),
    ('bp', Icons.favorite_rounded, 'mmHg'),
    ('pulse', Icons.monitor_heart_rounded, 'bpm'),
    ('weight', Icons.monitor_weight_rounded, 'kg'),
    ('spo2', Icons.air_rounded, '%'),
    ('hb', Icons.bloodtype_rounded, 'g/dL'),
    ('temp', Icons.thermostat_rounded, '°F'),
  ];

  void _check() {
    final s = context.read<AppState>();
    final v = parseNum(_v.text);
    if (v == null) return;
    final hist = s.readingsOf(_type, days: 60);
    final meals = s.diaryOf('meal', days: 1);
    final f = readingQualityFlags(type: _type, value: v, value2: parseNum(_v2.text), tag: _type == 'glucose' ? _tag : null, history: hist, lastMeal: meals.isEmpty ? null : meals.last.time);
    final b = personalBaseline(hist, v);
    setState(() {
      _flags = f;
      _baseline = b != null && b.unusual ? context.tr('unusual_for_you', {'v': v.round(), 'm': b.mean.round()}) : null;
    });
  }

  Future<void> _save() async {
    final v = parseNum(_v.text);
    if (v == null) return;
    final s = context.read<AppState>();
    await s.addReading(Reading(
      id: newId(),
      profileId: s.activeProfileId!,
      type: _type,
      value: v * s.calibFactor(_type),
      value2: _type == 'bp' ? parseNum(_v2.text) : null,
      time: DateTime.now(),
      tag: _type == 'glucose' ? _tag : null,
      flags: _flags,
    ));
    if (mounted) {
      Navigator.pop(context);
      toast(context, context.tr('reading_saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = types.firstWhere((t) => t.$1 == _type).$3;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('log_reading'), style: context.tt.titleLarge),
        gap12,
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (t, icon, _) in types)
            ChoiceChip(avatar: Icon(icon, size: 18), label: Text(context.tr('rtype_$t')), selected: _type == t, onSelected: (_) => setState(() {
                  _type = t;
                  _flags = [];
                })),
        ]),
        gap16,
        if (_type == 'bp')
          Row(children: [
            Expanded(child: NumberField(label: context.tr('upper_sys'), controller: _v, decimal: false, onChanged: (_) => _check())),
            gap12,
            Expanded(child: NumberField(label: context.tr('lower_dia'), controller: _v2, decimal: false, onChanged: (_) => _check())),
          ])
        else
          NumberField(label: context.tr('rtype_$_type'), controller: _v, unit: unit, onChanged: (_) => _check()),
        if (_type == 'glucose') ...[
          gap12,
          Wrap(spacing: 8, children: [
            for (final t in ['fasting', 'before_meal', 'after_meal', 'random'])
              ChoiceChip(label: Text(context.tr('tag_$t')), selected: _tag == t, onSelected: (_) => setState(() {
                    _tag = t;
                    _check();
                  })),
          ]),
        ],
        for (final f in _flags) ...[gap8, InfoBanner(text: context.tr(f), icon: Icons.report_problem_outlined, color: AppColors.amber)],
        if (_baseline != null) ...[gap8, InfoBanner(text: _baseline!, icon: Icons.person_search_rounded, color: AppColors.amber)],
        gap16,
        FilledButton(onPressed: _save, child: Text(context.tr('save'))),
      ]),
    );
  }
}
