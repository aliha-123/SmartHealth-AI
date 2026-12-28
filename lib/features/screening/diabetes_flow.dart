import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../readings/device_reader.dart';
import '../result/result_screen.dart';

/// Diabetes screening (A1): Bluetooth glucometer, typed reading, meter photo (OCR), or questions only.
class DiabetesFlow extends StatefulWidget {
  const DiabetesFlow({super.key, this.initial = const {}});

  /// Symptom keys already found by the Talk check-up; they start ticked.
  final Set<String> initial;
  @override
  State<DiabetesFlow> createState() => _DiabetesFlowState();
}

class _DiabetesFlowState extends State<DiabetesFlow> {
  int _step = 0;
  String _method = 'type';
  final _glucose = TextEditingController();
  final _hba1c = TextEditingController();
  final _weight = TextEditingController();
  final _sbp = TextEditingController();
  final _dbp = TextEditingController();
  GlucoseType _type = GlucoseType.fasting;
  bool _mmol = false;
  bool _fromDevice = false;
  final Set<String> _symptoms = {};
  List<String> _flags = [];
  static const color = Color(0xFF6C4CD8);

  @override
  void initState() {
    super.initState();
    _symptoms.addAll(widget.initial);
    final s = context.read<AppState>();
    final p = s.activeProfile!;
    _weight.text = p.weightKg?.toStringAsFixed(0) ?? '';
    final bp = s.lastReading('bp');
    if (bp != null && DateTime.now().difference(bp.time).inDays <= 7) {
      _sbp.text = bp.value.round().toString();
      _dbp.text = bp.value2?.round().toString() ?? '';
    }
  }

  double? get _g {
    final v = parseNum(_glucose.text);
    if (v == null) return null;
    return _mmol ? v * 18.0 : v;
  }

  void _checkQuality() {
    final g = _g;
    if (g == null) {
      setState(() => _flags = []);
      return;
    }
    final s = context.read<AppState>();
    final meals = s.diaryOf('meal', days: 1);
    setState(() => _flags = readingQualityFlags(
        type: 'glucose',
        value: g,
        tag: _type == GlucoseType.fasting ? 'fasting' : (_type == GlucoseType.afterMeal ? 'after_meal' : 'random'),
        history: s.readingsOf('glucose', days: 30),
        lastMeal: meals.isEmpty ? null : meals.last.time));
  }

  Future<void> _fromBle() async {
    final r = await showDeviceReader(context, glucose: true);
    if (r != null && r['glucose'] != null) {
      setState(() {
        _mmol = false;
        _glucose.text = r['glucose']!.round().toString();
        _fromDevice = true;
      });
      _checkQuality();
    }
  }

  Future<void> _fromPhoto() async {
    final cam = await askPhotoSource(context);
    if (cam == null || !mounted) return;
    final p = await MediaService.instance.photo(camera: cam);
    if (p == null) return;
    final text = await MediaService.instance.ocr(p.file);
    final v = text == null ? null : MediaService.glucoseFromText(text);
    if (!mounted) return;
    if (v == null) {
      toast(context, context.tr('ocr_failed'));
    } else {
      setState(() {
        _mmol = false;
        _glucose.text = v.round().toString();
      });
      toast(context, context.tr('ocr_check_value'));
      _checkQuality();
    }
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    var p = s.activeProfile!;
    final w = parseNum(_weight.text);
    if (w != null && w != p.weightKg) {
      p.weightKg = w;
      await s.saveProfile(p);
    }
    final g = _method == 'none' || _g == null ? null : _g! * s.calibFactor('glucose');
    final steps = s.readingsOf('steps', days: 7);
    final sleep = s.readingsOf('sleep', days: 7);
    double? avg(List<Reading> l) => l.isEmpty ? null : l.map((e) => e.value).reduce((a, b) => a + b) / l.length;
    final input = DiabetesInput(
      profile: p,
      glucose: g,
      glucoseType: _type,
      glucoseFromDevice: _fromDevice,
      hba1c: parseNum(_hba1c.text),
      sbp: parseNum(_sbp.text),
      dbp: parseNum(_dbp.text),
      symptoms: _symptoms,
      stepsPerDay: avg(steps),
      sleepHours: avg(sleep),
      readingFlags: _flags,
    );
    final r = assessDiabetes(input);
    if (g != null) {
      await s.addReading(Reading(
          id: newId(),
          profileId: p.id,
          type: 'glucose',
          value: g,
          time: DateTime.now(),
          source: _fromDevice ? DataSource.device : DataSource.manual,
          tag: _type == GlucoseType.fasting ? 'fasting' : (_type == GlucoseType.afterMeal ? 'after_meal' : 'random'),
          flags: _flags));
    }
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  Widget build(BuildContext context) {
    final steps = [_methodStep(), _readingStep(), _symptomStep(), _bodyStep()];
    final skipReading = _method == 'none';
    return StepFlow(
      title: context.tr('mod_diabetes'),
      helpKey: const ['dm_method', 'dm_reading', 'dm_symptoms', 'dm_body'][_step.clamp(0, 3)],
      color: color,
      step: _step,
      total: steps.length,
      onBack: () => setState(() => _step = (_step == 2 && skipReading) ? 0 : _step - 1),
      nextLabel: _step == steps.length - 1 ? context.tr('see_result') : null,
      nextEnabled: _step != 1 || _g != null || parseNum(_hba1c.text) != null,
      onNext: () {
        if (_step == steps.length - 1) {
          _finish();
        } else {
          setState(() => _step = (_step == 0 && skipReading) ? 2 : _step + 1);
        }
      },
      child: steps[_step],
    );
  }

  Widget _methodStep() {
    final opts = [
      ('device', Icons.bluetooth_rounded, 'dm_m_device', 'dm_m_device_sub'),
      ('type', Icons.keyboard_rounded, 'dm_m_type', 'dm_m_type_sub'),
      ('none', Icons.quiz_rounded, 'dm_m_none', 'dm_m_none_sub'),
    ];
    return PageBody(maxWidth: 700, children: [
      StepHeader(title: context.tr('dm_how_title'), body: context.tr('dm_how_body'), icon: Icons.water_drop_rounded, color: color),
      for (final (id, icon, t, sub) in opts)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            border: _method == id ? color : null,
            color: _method == id ? color.withValues(alpha: 0.06) : null,
            onTap: () => setState(() => _method = id),
            child: Row(children: [
              IconBubble(icon, color: color, size: 52),
              gap16,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr(t), style: context.tt.titleMedium),
                  Text(context.tr(sub), style: context.tt.bodySmall),
                ]),
              ),
              Icon(_method == id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: _method == id ? color : null),
            ]),
          ),
        ),
      gap8,
      InfoBanner(text: context.tr('confidence_explain'), icon: Icons.signal_cellular_alt_rounded),
    ]);
  }

  Widget _readingStep() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('dm_reading_title'), body: context.tr('dm_reading_body'), icon: Icons.bloodtype_rounded, color: color),
        if (_method == 'device') ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: _fromBle,
            icon: const Icon(Icons.bluetooth_searching_rounded),
            label: Text(context.tr('read_from_meter')),
          ),
          gap16,
        ],
        Row(children: [
          Expanded(
            child: NumberField(
              label: context.tr('sugar_reading'),
              controller: _glucose,
              unit: _mmol ? 'mmol/L' : 'mg/dL',
              onChanged: (_) {
                _fromDevice = false;
                _checkQuality();
              },
            ),
          ),
          gap8,
          IconButton.filledTonal(tooltip: context.tr('photo_of_meter'), onPressed: _fromPhoto, icon: const Icon(Icons.photo_camera_rounded)),
        ]),
        gap8,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Segmented<bool>(
            values: const [false, true],
            labels: const ['mg/dL', 'mmol/L'],
            value: _mmol,
            onChanged: (v) => setState(() => _mmol = v),
          ),
        ),
        gap16,
        Text(context.tr('when_measured'), style: context.tt.titleSmall),
        gap8,
        OptionGrid(minTile: 140, children: [
          PictureOption(icon: Icons.free_breakfast_outlined, label: context.tr('tag_fasting'), sub: context.tr('tag_fasting_sub'), selected: _type == GlucoseType.fasting, color: color, onTap: () {
            setState(() => _type = GlucoseType.fasting);
            _checkQuality();
          }),
          PictureOption(icon: Icons.restaurant_rounded, label: context.tr('tag_after_meal'), sub: context.tr('tag_after_meal_sub'), selected: _type == GlucoseType.afterMeal, color: color, onTap: () {
            setState(() => _type = GlucoseType.afterMeal);
            _checkQuality();
          }),
          PictureOption(icon: Icons.schedule_rounded, label: context.tr('tag_random'), sub: context.tr('tag_random_sub'), selected: _type == GlucoseType.random, color: color, onTap: () {
            setState(() => _type = GlucoseType.random);
            _checkQuality();
          }),
        ]),
        for (final f in _flags) ...[gap12, InfoBanner(text: context.tr(f), icon: Icons.report_problem_outlined, color: AppColors.amber)],
        gap16,
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(context.tr('have_hba1c'), style: context.tt.titleSmall),
          children: [NumberField(label: 'HbA1c', controller: _hba1c, unit: '%')],
        ),
      ]);

  Widget _symptomStep() {
    final items = [
      ('thirst', Icons.local_drink_rounded),
      ('urination', Icons.wc_rounded),
      ('weight_loss', Icons.monitor_weight_outlined),
      ('blurred_vision', Icons.visibility_off_rounded),
      ('slow_healing', Icons.healing_rounded),
      ('tired', Icons.battery_1_bar_rounded),
      ('tingling', Icons.back_hand_outlined),
    ];
    return PageBody(maxWidth: 760, children: [
      StepHeader(title: context.tr('symptoms_title'), body: context.tr('symptoms_body'), icon: Icons.checklist_rounded, color: color),
      OptionGrid(children: [
        for (final (k, icon) in items)
          PictureOption(
            icon: icon,
            label: context.tr('sym_$k'),
            color: color,
            selected: _symptoms.contains(k),
            onTap: () => setState(() => _symptoms.contains(k) ? _symptoms.remove(k) : _symptoms.add(k)),
          ),
      ]),
      gap12,
      Text(context.tr('none_of_these_ok'), style: context.tt.bodySmall, textAlign: TextAlign.center),
    ]);
  }

  Widget _bodyStep() {
    final p = context.watch<AppState>().activeProfile!;
    return PageBody(maxWidth: 700, children: [
      StepHeader(title: context.tr('body_title'), body: context.tr('body_body'), icon: Icons.accessibility_new_rounded, color: color),
      NumberField(label: context.tr('weight'), controller: _weight, unit: 'kg'),
      gap12,
      if (p.heightCm == null) InfoBanner(text: context.tr('add_height_hint'), color: AppColors.amber),
      if (p.bmi != null)
        AppCard(
          child: Row(children: [
            const IconBubble(Icons.straighten_rounded),
            gap12,
            Expanded(child: Text('${context.tr('bmi')}: ${p.bmi!.toStringAsFixed(1)} — ${context.tr('bmi_${p.bmiGroup}')}', style: context.tt.titleSmall)),
          ]),
        ),
      gap16,
      Text(context.tr('bp_optional'), style: context.tt.titleSmall),
      gap8,
      Row(children: [
        Expanded(child: NumberField(label: context.tr('upper_sys'), controller: _sbp, decimal: false)),
        gap12,
        Expanded(child: NumberField(label: context.tr('lower_dia'), controller: _dbp, decimal: false)),
      ]),
      gap16,
      InfoBanner(text: context.tr('profile_used_note', {'family': context.tr(['fam_none', 'fam_one', 'fam_both'][p.familyDiabetes])})),
    ]);
  }
}
