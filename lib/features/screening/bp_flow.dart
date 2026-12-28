import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/devices/health_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../readings/device_reader.dart';
import '../result/result_screen.dart';

/// Blood pressure screening (A2): guided rest, 2 readings one minute apart (Bluetooth cuff, typed, or photo),
/// danger symptoms, and the 7-day home protocol. Without a machine the AI estimates the risk.
class BpFlow extends StatefulWidget {
  const BpFlow({super.key, this.initial = const {}});

  /// Symptom keys already found by the Talk check-up; they start ticked.
  final Set<String> initial;
  @override
  State<BpFlow> createState() => _BpFlowState();
}

class _BpFlowState extends State<BpFlow> {
  static const color = Color(0xFFE0565B);
  int _step = 0;
  bool _noMachine = false;
  bool _fromDevice = false;
  final _s1 = TextEditingController(), _d1 = TextEditingController(), _p1 = TextEditingController();
  final _s2 = TextEditingController(), _d2 = TextEditingController();
  final Set<String> _symptoms = {};

  @override
  void initState() {
    super.initState();
    _symptoms.addAll(widget.initial);
  }
  bool _drinker = false;
  int _restLeft = 300;
  Timer? _timer;
  int _waitLeft = 0;
  int _restedMin = 0;
  List<String> _flags = [];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startRest() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        _restLeft--;
        _restedMin = (300 - _restLeft) ~/ 60;
        if (_restLeft <= 0) t.cancel();
      });
    });
    setState(() {});
  }

  void _startWait() {
    _timer?.cancel();
    setState(() => _waitLeft = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        _waitLeft--;
        if (_waitLeft <= 0) t.cancel();
      });
    });
  }

  Future<void> _ble(bool second) async {
    final r = await showDeviceReader(context, glucose: false);
    if (r == null) return;
    setState(() {
      _fromDevice = true;
      (second ? _s2 : _s1).text = r['sys']!.round().toString();
      (second ? _d2 : _d1).text = r['dia']!.round().toString();
      if (!second && r['pulse'] != null) _p1.text = r['pulse']!.round().toString();
    });
    if (!second) _startWait();
    _quality();
  }

  Future<void> _photo(bool second) async {
    final cam = await askPhotoSource(context);
    if (cam == null || !mounted) return;
    final p = await MediaService.instance.photo(camera: cam);
    if (p == null) return;
    final text = await MediaService.instance.ocr(p.file);
    final v = text == null ? null : MediaService.bpFromText(text);
    if (!mounted) return;
    if (v == null) {
      toast(context, context.tr('ocr_failed'));
      return;
    }
    setState(() {
      (second ? _s2 : _s1).text = v.sys.round().toString();
      (second ? _d2 : _d1).text = v.dia.round().toString();
      if (!second && v.pulse != null) _p1.text = v.pulse!.round().toString();
    });
    toast(context, context.tr('ocr_check_value'));
    _quality();
  }

  Future<void> _quality() async {
    final s1 = parseNum(_s1.text), d1 = parseNum(_d1.text);
    if (s1 == null || d1 == null) return;
    double? stepsRecent;
    if (context.read<AppState>().flag('watchConnected')) {
      final now = DateTime.now();
      stepsRecent = (await HealthService.instance.stepsBetween(now.subtract(const Duration(minutes: 10)), now))?.toDouble();
    }
    if (!mounted) return;
    final s = context.read<AppState>();
    final f = readingQualityFlags(type: 'bp', value: s1, value2: d1, history: s.readingsOf('bp', days: 1), stepsLast10Min: stepsRecent);
    final s2 = parseNum(_s2.text);
    if (s2 != null && (s2 - s1).abs() > 15) f.add('flag_bp_unstable');
    setState(() => _flags = f);
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    final p = s.activeProfile!;
    final now = DateTime.now();
    final readings = <Reading>[];
    String tag = now.hour < 12 ? 'morning' : 'evening';
    if (!_noMachine) {
      final s1 = parseNum(_s1.text), d1 = parseNum(_d1.text);
      if (s1 != null && d1 != null) {
        readings.add(Reading(id: newId(), profileId: p.id, type: 'bp', value: s1, value2: d1, time: now, tag: tag,
            source: _fromDevice ? DataSource.device : DataSource.manual, flags: _flags));
      }
      final s2 = parseNum(_s2.text), d2 = parseNum(_d2.text);
      if (s2 != null && d2 != null) {
        readings.add(Reading(id: newId(), profileId: p.id, type: 'bp', value: s2, value2: d2, time: now.add(const Duration(minutes: 1)), tag: tag,
            source: _fromDevice ? DataSource.device : DataSource.manual, flags: _flags));
      }
      final pulse = parseNum(_p1.text);
      if (pulse != null) await s.addReading(Reading(id: newId(), profileId: p.id, type: 'pulse', value: pulse, time: now));
    }
    final fasting = s.readingsOf('glucose', days: 30).where((r) => r.tag == 'fasting').toList();
    final r = assessBp(BpInput(
      profile: p,
      readings: readings,
      homeReadings: [...s.readingsOf('bp', days: 7), ...readings],
      fromDevice: _fromDevice,
      symptoms: _symptoms,
      fastingGlucose: fasting.isEmpty ? null : fasting.last.value,
      drinker: _drinker,
      restedMinutes: _restLeft == 300 ? null : _restedMin,
      readingFlags: _flags,
    ));
    for (final rd in readings) {
      await s.addReading(rd);
    }
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  Widget build(BuildContext context) {
    final steps = [_prepare(), _readingsStep(), _symptomsStep()];
    final readingsOk = _noMachine || (parseNum(_s1.text) != null && parseNum(_d1.text) != null);
    return StepFlow(
      title: context.tr('mod_bp'),
      helpKey: const ['bp_prep', 'bp_read', 'bp_signs'][_step.clamp(0, 2)],
      color: color,
      step: _step,
      total: steps.length,
      onBack: () => setState(() => _step--),
      nextEnabled: _step != 1 || readingsOk,
      nextLabel: _step == steps.length - 1 ? context.tr('see_result') : null,
      onNext: () {
        if (_step == steps.length - 1) {
          _finish();
        } else {
          _timer?.cancel();
          setState(() => _step++);
        }
      },
      child: steps[_step],
    );
  }

  Widget _prepare() {
    final tips = [
      (Icons.event_seat_rounded, 'bp_tip_sit'),
      (Icons.airline_seat_legroom_normal_rounded, 'bp_tip_feet'),
      (Icons.pan_tool_alt_rounded, 'bp_tip_arm'),
      (Icons.voice_over_off_rounded, 'bp_tip_talk'),
      (Icons.no_drinks_rounded, 'bp_tip_tea'),
      (Icons.wc_rounded, 'bp_tip_toilet'),
    ];
    final running = _timer?.isActive == true && _restLeft > 0 && _restLeft < 300;
    final mm = (_restLeft ~/ 60).toString(), ss = (_restLeft % 60).toString().padLeft(2, '0');
    return PageBody(maxWidth: 760, children: [
      StepHeader(title: context.tr('bp_prep_title'), body: context.tr('bp_prep_body'), icon: Icons.self_improvement_rounded, color: color),
      OptionGrid(minTile: 170, children: [
        for (final (icon, k) in tips)
          AppCard(padding: const EdgeInsets.all(12), child: Column(children: [IconBubble(icon, color: color), gap8, Text(context.tr(k), textAlign: TextAlign.center, style: context.tt.bodyMedium)])),
      ]),
      gap16,
      AppCard(
        child: Row(children: [
          SizedBox(
            width: 70,
            height: 70,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: 1 - _restLeft / 300, strokeWidth: 6, color: color, backgroundColor: context.cs.surfaceContainerHigh),
              Text('$mm:$ss', style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700)),
            ]),
          ),
          gap16,
          Expanded(child: Text(context.tr(_restLeft <= 0 ? 'rest_done' : 'rest_timer'), style: context.tt.titleSmall)),
          if (!running && _restLeft > 0) FilledButton(style: FilledButton.styleFrom(backgroundColor: color), onPressed: _startRest, child: Text(context.tr('start'))),
        ]),
      ),
      gap12,
      Text(context.tr('can_skip_rest'), style: context.tt.bodySmall, textAlign: TextAlign.center),
    ]);
  }

  Widget _readingRow(String title, TextEditingController s, TextEditingController d, {TextEditingController? pulse, required bool second}) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(title, style: context.tt.titleMedium)),
            IconButton.filledTonal(tooltip: context.tr('read_from_cuff'), onPressed: () => _ble(second), icon: const Icon(Icons.bluetooth_rounded)),
            gap4,
            IconButton.filledTonal(tooltip: context.tr('photo_of_screen'), onPressed: () => _photo(second), icon: const Icon(Icons.photo_camera_rounded)),
          ]),
          gap12,
          Row(children: [
            Expanded(child: NumberField(label: context.tr('upper_sys'), controller: s, decimal: false, onChanged: (_) => _quality())),
            gap8,
            Expanded(child: NumberField(label: context.tr('lower_dia'), controller: d, decimal: false, onChanged: (_) => _quality())),
            if (pulse != null) ...[gap8, Expanded(child: NumberField(label: context.tr('pulse'), controller: pulse, decimal: false))],
          ]),
        ]),
      );

  Widget _readingsStep() => PageBody(maxWidth: 760, children: [
        StepHeader(title: context.tr('bp_read_title'), body: context.tr('bp_read_body'), icon: Icons.speed_rounded, color: color),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _noMachine,
          onChanged: (v) => setState(() => _noMachine = v),
          title: Text(context.tr('no_bp_machine')),
          subtitle: Text(context.tr('no_bp_machine_sub')),
          secondary: const Icon(Icons.psychology_rounded),
        ),
        gap8,
        if (!_noMachine) ...[
          _readingRow(context.tr('reading_1'), _s1, _d1, pulse: _p1, second: false),
          gap12,
          if (_waitLeft > 0)
            InfoBanner(text: context.tr('wait_one_minute', {'s': _waitLeft}), icon: Icons.timer_rounded)
          else if (parseNum(_s1.text) != null && parseNum(_s2.text) == null)
            OutlinedButton.icon(onPressed: _startWait, icon: const Icon(Icons.timer_outlined), label: Text(context.tr('start_1min_timer'))),
          gap12,
          _readingRow(context.tr('reading_2'), _s2, _d2, second: true),
          for (final f in _flags) ...[gap12, InfoBanner(text: context.tr(f), icon: Icons.report_problem_outlined, color: AppColors.amber)],
          gap16,
          _HomeProtocolCard(),
        ] else ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _drinker,
            onChanged: (v) => setState(() => _drinker = v),
            title: Text(context.tr('drinker_q')),
          ),
          InfoBanner(text: context.tr('ai_without_machine')),
        ],
      ]);

  Widget _symptomsStep() {
    final items = [
      ('headache_severe', Icons.sick_rounded),
      ('chest_pain', Icons.heart_broken_rounded),
      ('breathless', Icons.air_rounded),
      ('weakness_one_side', Icons.accessibility_rounded),
      ('vision', Icons.visibility_off_rounded),
      ('confusion', Icons.psychology_alt_rounded),
      ('nosebleed', Icons.water_drop_outlined),
      ('dizzy', Icons.rotate_right_rounded),
    ];
    return PageBody(maxWidth: 760, children: [
      StepHeader(title: context.tr('danger_signs_title'), body: context.tr('danger_signs_body'), icon: Icons.warning_amber_rounded, color: color),
      OptionGrid(children: [
        for (final (k, icon) in items)
          PictureOption(
              icon: icon,
              label: context.tr('sym_$k'),
              color: color,
              selected: _symptoms.contains(k),
              onTap: () => setState(() => _symptoms.contains(k) ? _symptoms.remove(k) : _symptoms.add(k))),
      ]),
    ]);
  }
}

/// 7-day home BP protocol: 2 readings morning and evening, day 1 discarded, home average.
class _HomeProtocolCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final week = s.readingsOf('bp', days: 7);
    final days = week.map((r) => '${r.time.year}${r.time.month}${r.time.day}').toSet().length;
    final active = s.flag('bpProtocol');
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBubble(Icons.calendar_month_rounded, color: Color(0xFFE0565B)),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('home_protocol'), style: context.tt.titleSmall),
              Text(context.tr('home_protocol_sub'), style: context.tt.bodySmall),
            ]),
          ),
        ]),
        gap12,
        Row(children: [
          for (var d = 0; d < 7; d++)
            Expanded(
              child: Container(
                height: 10,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: d < days ? AppColors.green : context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(5)),
              ),
            ),
        ]),
        gap8,
        Text(context.tr('protocol_days', {'n': days}), style: context.tt.bodySmall),
        if (!active) ...[
          gap8,
          OutlinedButton(
            onPressed: () async {
              s.setFlag('bpProtocol', true);
              final t = context.tr('mod_bp');
              final b = context.tr('protocol_reminder');
              await NotificationService.instance.daily(201, t, b, 7, 30);
              await NotificationService.instance.daily(202, t, b, 20, 0);
              if (context.mounted) toast(context, context.tr('protocol_started'));
            },
            child: Text(context.tr('start_protocol')),
          ),
        ],
      ]),
    );
  }
}
