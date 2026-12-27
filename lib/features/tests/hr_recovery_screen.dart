import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/devices/health_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Heart-rate recovery test (I5): 2 minutes of stair stepping, then how much the heart rate falls in 1 minute.
/// Reads the watch heart rate (HealthKit / Health Connect) or a manual pulse count. A fall of 12 bpm or less
/// after 1 minute is a known warning sign (Cole et al., NEJM 1999).
class HrRecoveryScreen extends StatefulWidget {
  const HrRecoveryScreen({super.key});
  @override
  State<HrRecoveryScreen> createState() => _HrRecoveryScreenState();
}

class _HrRecoveryScreenState extends State<HrRecoveryScreen> {
  int _phase = 0; // 0 ready, 1 exercise, 2 recovery, 3 done
  int _left = 120;
  Timer? _t;
  DateTime? _endExercise;
  final _peak = TextEditingController(), _after = TextEditingController();
  double? _drop;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _run(int secs, VoidCallback done) {
    _left = secs;
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        done();
      }
    });
  }

  void _start() {
    setState(() => _phase = 1);
    _run(120, () {
      _endExercise = DateTime.now();
      setState(() => _phase = 2);
      _run(60, () async {
        setState(() => _phase = 3);
        await _fromWatch();
      });
    });
  }

  Future<void> _fromWatch() async {
    if (_endExercise == null || !context.read<AppState>().flag('watchConnected')) return;
    final hr = await HealthService.instance.heartRate(_endExercise!.subtract(const Duration(seconds: 30)), DateTime.now());
    if (hr.length < 2) return;
    final peak = hr.where((e) => e.$1.isBefore(_endExercise!.add(const Duration(seconds: 15)))).map((e) => e.$2).fold<double>(0, (a, b) => b > a ? b : a);
    final after = hr.last.$2;
    if (peak > 0) {
      _peak.text = peak.round().toString();
      _after.text = after.round().toString();
      _calc();
    }
  }

  Future<void> _calc() async {
    final p = parseNum(_peak.text), a = parseNum(_after.text);
    if (p == null || a == null) return;
    setState(() => _drop = p - a);
    final s = context.read<AppState>();
    await s.addReading(Reading(id: newId(), profileId: s.activeProfileId!, type: 'hr_recovery', value: p - a, time: DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (_phase) { 1 => 'hr_step_now', 2 => 'hr_sit_rest', 3 => 'hr_done', _ => 'hr_ready' };
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('test_hr_recovery'))),
      body: PageBody(maxWidth: 680, children: [
        GuideBubble(text: context.tr('hr_guide')),
        gap24,
        Center(
          child: Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(shape: BoxShape.circle, color: (_phase == 1 ? AppColors.red : context.cs.primary).withValues(alpha: 0.12)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(_phase == 1 ? Icons.stairs_rounded : Icons.favorite_rounded, size: 44, color: _phase == 1 ? AppColors.red : context.cs.primary),
              if (_phase == 1 || _phase == 2) Text('$_left s', style: const TextStyle(fontFamily: 'Poppins', fontSize: 40, fontWeight: FontWeight.w700)),
              Text(context.tr(label), style: context.tt.titleSmall, textAlign: TextAlign.center),
            ]),
          ),
        ),
        gap24,
        if (_phase == 0) FilledButton.icon(onPressed: _start, icon: const Icon(Icons.play_arrow_rounded), label: Text(context.tr('start'))),
        if (_phase >= 2) ...[
          Text(context.tr('hr_enter'), style: context.tt.titleSmall),
          gap8,
          Row(children: [
            Expanded(child: NumberField(label: context.tr('hr_peak'), controller: _peak, decimal: false)),
            gap12,
            Expanded(child: NumberField(label: context.tr('hr_after_1min'), controller: _after, decimal: false)),
          ]),
          gap12,
          FilledButton(onPressed: _calc, child: Text(context.tr('calculate'))),
        ],
        if (_drop != null) ...[
          gap16,
          AppCard(
            color: AppColors.triageBg(_drop! <= 12 ? Triage.yellow : Triage.green, context.theme.brightness),
            child: Text(context.tr(_drop! <= 12 ? 'hr_low' : 'hr_ok', {'n': _drop!.round()}), style: context.tt.titleSmall),
          ),
        ],
        gap16,
        InfoBanner(text: context.tr('test_safety'), icon: Icons.health_and_safety_outlined, color: AppColors.amber),
      ]),
    );
  }
}
