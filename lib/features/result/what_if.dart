import 'package:flutter/material.dart';

import '../../core/ai/engines.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// What-if simulator (B4): move the sliders and the same AI model recalculates the risk live
/// ("if I lose 5 kg and walk daily, my score drops from 58 to 49").
class WhatIfSimulator extends StatefulWidget {
  const WhatIfSimulator({super.key, required this.result, required this.profile});
  final ScreeningResult result;
  final Profile profile;
  @override
  State<WhatIfSimulator> createState() => _WhatIfSimulatorState();
}

class _WhatIfSimulatorState extends State<WhatIfSimulator> {
  late double _weight = widget.profile.weightKg ?? 70;
  late double _steps = ((widget.result.inputs['steps'] as num?)?.toDouble() ?? 4000).clamp(1000, 15000);
  late bool _smoker = widget.profile.smoker;
  late double _sys = ((widget.result.inputs['sbp'] as num?)?.toDouble() ?? (widget.result.details['sys'] as num?)?.toDouble() ?? 130).clamp(90, 200);

  Profile _copy() => Profile.fromJson(widget.profile.toJson())
    ..weightKg = _weight
    ..smoker = _smoker;

  int _score() {
    final r = widget.result;
    final p = _copy();
    if (r.module == Module.diabetes) {
      return assessDiabetes(DiabetesInput(
        profile: p,
        glucose: (r.inputs['glucose'] as num?)?.toDouble(),
        glucoseType: GlucoseType.values.firstWhere((e) => e.name == r.inputs['glucoseType'], orElse: () => GlucoseType.random),
        hba1c: (r.inputs['hba1c'] as num?)?.toDouble(),
        sbp: r.inputs['sbp'] == null ? null : _sys,
        dbp: (r.inputs['dbp'] as num?)?.toDouble(),
        symptoms: ((r.inputs['symptoms'] as List?) ?? const []).cast<String>().toSet(),
        stepsPerDay: _steps,
      )).score;
    }
    // BP: when a reading exists the category decides; the model part shows the lifestyle effect.
    final ml = assessBp(BpInput(profile: p, readings: const []));
    return ml.score;
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.result.module == Module.diabetes ? widget.result.score : _baseBp();
    final now = _score();
    final diff = now - base;
    final c = diff < 0 ? AppColors.green : (diff > 0 ? AppColors.red : context.cs.onSurfaceVariant);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('now'), style: context.tt.labelMedium),
              Text('$base', style: const TextStyle(fontFamily: 'Poppins', fontSize: 30, fontWeight: FontWeight.w700)),
            ]),
          ),
          Icon(Icons.arrow_forward_rounded, color: c),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(context.tr('if_you_change'), style: context.tt.labelMedium),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text('$now', key: ValueKey(now), style: TextStyle(fontFamily: 'Poppins', fontSize: 30, fontWeight: FontWeight.w700, color: c)),
              ),
            ]),
          ),
        ]),
        gap8,
        // weight only changes the AI through BMI, which needs height
        if (widget.profile.heightCm != null)
          _slider(context.tr('weight'), '${_weight.round()} kg', _weight, 35, 140, (v) => setState(() => _weight = v))
        else
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(context.tr('whatif_need_height'), style: context.tt.bodySmall)),
        if (widget.result.module == Module.diabetes) ...[
          _slider(context.tr('daily_steps'), '${_steps.round()}', _steps, 1000, 15000, (v) => setState(() => _steps = v)),
          if (widget.result.inputs['sbp'] != null) _slider(context.tr('upper_sys'), '${_sys.round()}', _sys, 90, 200, (v) => setState(() => _sys = v)),
        ],
        SwitchListTile(contentPadding: EdgeInsets.zero, value: !_smoker, onChanged: (v) => setState(() => _smoker = !v), title: Text(context.tr('no_smoking'))),
        Text(context.tr('what_if_note'), style: context.tt.bodySmall),
      ]),
    );
  }

  int _baseBp() => assessBp(BpInput(profile: widget.profile, readings: const [])).score;

  Widget _slider(String label, String value, double v, double min, double max, ValueChanged<double> set) => Column(children: [
        Row(children: [Expanded(child: Text(label, style: context.tt.titleSmall)), Text(value, style: context.tt.labelLarge)]),
        Slider(value: v.clamp(min, max), min: min, max: max, onChanged: set),
      ]);
}
