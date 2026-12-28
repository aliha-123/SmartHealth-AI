import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/ai/audio_features.dart';
import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_screen.dart';

/// Breathing check (A5): tap-to-count breaths, optional pulse oximeter, cough + breathing recordings
/// (on-device sound AI, quality gate), and symptoms including TB screening questions.
class RespiratoryFlow extends StatefulWidget {
  const RespiratoryFlow({super.key, this.initial = const {}});

  /// Symptom keys already found by the Talk check-up; they start ticked.
  final Set<String> initial;
  @override
  State<RespiratoryFlow> createState() => _RespiratoryFlowState();
}

class _RespiratoryFlowState extends State<RespiratoryFlow> {
  static const color = Color(0xFF2B7FD6);
  int _step = 0;
  int _taps = 0;
  int _left = 30;
  Timer? _timer;
  double? _rr;
  final _rrManual = TextEditingController(), _spo2 = TextEditingController(), _pulse = TextEditingController();
  final _weeks = TextEditingController();
  Map<String, double>? _cough, _breath, _lung;
  String? _recording;
  double _level = 0;
  String? _audioIssue;
  final Set<String> _symptoms = {};

  @override
  void initState() {
    super.initState();
    _symptoms.addAll(widget.initial);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.lightImpact();
    if (_timer == null || !_timer!.isActive) {
      _taps = 0;
      _left = 30;
      _rr = null;
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() {
          _left--;
          if (_left <= 0) {
            t.cancel();
            _rr = _taps * 2.0;
            SystemSound.play(SystemSoundType.alert);
          }
        });
      });
    }
    setState(() => _taps++);
  }

  Future<void> _record(String what) async {
    setState(() {
      _recording = what;
      _audioIssue = null;
    });
    final secs = what == 'cough' ? 6 : 10;
    final bytes = await MediaService.instance.recordWav(secs, onLevel: (l) {
      if (mounted) setState(() => _level = l);
    });
    if (!mounted) return;
    setState(() => _recording = null);
    if (bytes == null) {
      setState(() => _audioIssue = 'mic_failed');
      return;
    }
    final samples = AudioFeatures.decodeWav(bytes);
    if (samples == null) {
      setState(() => _audioIssue = 'mic_failed');
      return;
    }
    final q = AudioFeatures.quality(samples);
    if (q.tooQuiet) {
      setState(() => _audioIssue = 'audio_too_quiet');
      return;
    }
    if (q.clipped) setState(() => _audioIssue = 'audio_too_loud');
    final f = await compute(AudioFeatures.compute, samples);
    setState(() {
      if (what == 'cough') _cough = f;
      if (what == 'breath') _breath = f;
      if (what == 'lung') _lung = f;
    });
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    final p = s.activeProfile!;
    final rr = _rr ?? parseNum(_rrManual.text);
    final spo2 = parseNum(_spo2.text);
    final r = assessRespiratory(RespInput(
      profile: p,
      breathsPerMinute: rr,
      spo2: spo2,
      pulse: parseNum(_pulse.text),
      coughFeatures: _cough,
      breathFeatures: _breath,
      lungFeatures: _lung,
      symptoms: _symptoms,
      coughWeeks: parseNum(_weeks.text),
    ));
    final now = DateTime.now();
    if (rr != null) await s.addReading(Reading(id: newId(), profileId: p.id, type: 'resp_rate', value: rr, time: now));
    if (spo2 != null) await s.addReading(Reading(id: newId(), profileId: p.id, type: 'spo2', value: spo2, time: now));
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  Widget build(BuildContext context) {
    final steps = [_breathCount(), _oxygen(), _sounds(), _symptomsStep()];
    return StepFlow(
      title: context.tr('mod_respiratory'),
      helpKey: const ['re_count', 're_oxygen', 're_sounds', 're_signs'][_step.clamp(0, 3)],
      color: color,
      step: _step,
      total: steps.length,
      onBack: () => setState(() => _step--),
      nextEnabled: _recording == null,
      nextLabel: _step == steps.length - 1 ? context.tr('see_result') : (_step == 1 || _step == 2 ? context.tr('next_or_skip') : null),
      onNext: () => _step == steps.length - 1 ? _finish() : setState(() => _step++),
      child: steps[_step],
    );
  }

  Widget _breathCount() {
    final running = _timer?.isActive == true;
    final cut = fastBreathingCutoff(ageYears: context.read<AppState>().activeProfile!.age);
    return PageBody(maxWidth: 700, children: [
      StepHeader(title: context.tr('rs_count_title'), body: context.tr('rs_count_body'), icon: Icons.air_rounded, color: color),
      Center(
        child: GestureDetector(
          onTap: _tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [color.withValues(alpha: 0.85), color]),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: running ? 40 : 20, spreadRadius: running ? 6 : 0)],
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(running || _rr != null ? '$_taps' : context.tr('tap'), style: const TextStyle(fontFamily: 'Poppins', color: Colors.white, fontSize: 52, fontWeight: FontWeight.w700)),
              Text(running ? '${context.tr('seconds_left')}: $_left' : context.tr('tap_each_breath'), style: const TextStyle(color: Colors.white, fontSize: 14), textAlign: TextAlign.center),
            ]),
          ),
        ),
      ),
      gap16,
      if (_rr != null)
        AppCard(
          color: AppColors.triageBg(_rr! >= cut ? Triage.yellow : Triage.green, context.theme.brightness),
          child: Row(children: [
            Icon(_rr! >= cut ? Icons.warning_amber_rounded : Icons.check_circle_rounded, color: _rr! >= cut ? AppColors.amber : AppColors.green),
            gap12,
            Expanded(child: Text(context.tr('rr_result', {'n': _rr!.round(), 'cut': cut}), style: context.tt.titleSmall)),
          ]),
        ),
      gap16,
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(context.tr('enter_rr_manually')),
        children: [NumberField(label: context.tr('breaths_per_min'), controller: _rrManual, decimal: false)],
      ),
    ]);
  }

  Widget _oxygen() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('rs_oxygen_title'), body: context.tr('rs_oxygen_body'), icon: Icons.bloodtype_outlined, color: color),
        Row(children: [
          Expanded(child: NumberField(label: 'SpO₂', controller: _spo2, unit: '%', decimal: false)),
          gap12,
          Expanded(child: NumberField(label: context.tr('pulse'), controller: _pulse, unit: 'bpm', decimal: false)),
        ]),
        gap12,
        InfoBanner(text: context.tr('oximeter_tip')),
      ]);

  Widget _recordCard(String what, IconData icon, String title, String sub, Map<String, double>? done) => AppCard(
        child: Row(children: [
          IconBubble(icon, color: color, size: 50),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr(title), style: context.tt.titleSmall),
              Text(context.tr(sub), style: context.tt.bodySmall),
              if (_recording == what) ...[
                gap8,
                LinearProgressIndicator(value: _level, color: color, minHeight: 6),
              ],
            ]),
          ),
          gap8,
          if (done != null && _recording != what)
            const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 30)
          else
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size(90, 44)),
              onPressed: _recording == null ? () => _record(what) : null,
              child: Text(context.tr(_recording == what ? 'recording' : 'record')),
            ),
        ]),
      );

  Widget _sounds() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('rs_sound_title'), body: context.tr('rs_sound_body'), icon: Icons.mic_rounded, color: color),
        _recordCard('cough', Icons.record_voice_over_rounded, 'rec_cough', 'rec_cough_sub', _cough),
        gap12,
        _recordCard('breath', Icons.air_rounded, 'rec_breath', 'rec_breath_sub', _breath),
        gap12,
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(context.tr('rec_lung_title')),
          subtitle: Text(context.tr('rec_lung_sub')),
          children: [_recordCard('lung', Icons.hearing_rounded, 'rec_lung', 'rec_lung_hint', _lung)],
        ),
        if (_audioIssue != null) ...[gap12, InfoBanner(text: context.tr(_audioIssue!), icon: Icons.report_problem_outlined, color: AppColors.amber)],
        gap12,
        InfoBanner(text: context.tr('audio_private'), icon: Icons.lock_outline_rounded),
      ]);

  Widget _symptomsStep() {
    final items = [
      ('cough', Icons.coronavirus_outlined),
      ('fever', Icons.thermostat_rounded),
      ('breathless_walk', Icons.directions_walk_rounded),
      ('breathless_rest', Icons.airline_seat_recline_normal_rounded),
      ('wheeze', Icons.graphic_eq_rounded),
      ('chest_pain', Icons.heart_broken_rounded),
      ('blood_sputum', Icons.bloodtype_rounded),
      ('night_sweats', Icons.nights_stay_rounded),
      ('weight_loss', Icons.monitor_weight_outlined),
      ('blue_lips', Icons.face_rounded),
      ('chest_indrawing', Icons.child_care_rounded),
      ('cant_speak', Icons.voice_over_off_rounded),
      ('smoke_exposure', Icons.local_fire_department_rounded),
    ];
    return PageBody(maxWidth: 760, children: [
      StepHeader(title: context.tr('symptoms_title'), body: context.tr('symptoms_body'), icon: Icons.checklist_rounded, color: color),
      OptionGrid(children: [
        for (final (k, icon) in items)
          PictureOption(icon: icon, label: context.tr('sym_$k'), color: color, selected: _symptoms.contains(k), onTap: () => setState(() => _symptoms.contains(k) ? _symptoms.remove(k) : _symptoms.add(k))),
      ]),
      if (_symptoms.contains('cough')) ...[gap16, NumberField(label: context.tr('cough_weeks'), controller: _weeks, unit: context.tr('weeks'))],
    ]);
  }
}
