import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

import '../../core/ai/color_features.dart';
import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_screen.dart';

/// Anemia (A3): blood report (WHO rules + CBC model, lab report photo C10), eyelid photo (beta AI),
/// and a symptom / risk-factor checklist.
class AnemiaFlow extends StatefulWidget {
  const AnemiaFlow({super.key, this.initial = const {}});

  /// Symptom keys already found by the Talk check-up; they start ticked.
  final Set<String> initial;
  @override
  State<AnemiaFlow> createState() => _AnemiaFlowState();
}

class _AnemiaFlowState extends State<AnemiaFlow> {
  static const color = Color(0xFFC2185B);
  int _step = 0;
  bool _useReport = false, _usePhoto = true;
  final _hb = TextEditingController(), _rbc = TextEditingController(), _pcv = TextEditingController();
  final _mcv = TextEditingController(), _mch = TextEditingController(), _mchc = TextEditingController();
  Uint8List? _photoPreview;
  Map<String, double>? _eyeFeatures;
  String? _photoIssue;
  bool _busy = false;
  final Set<String> _symptoms = {}, _risk = {};

  @override
  void initState() {
    super.initState();
    const riskKeys = {'heavy_periods', 'pregnant', 'low_iron_diet', 'tea_with_meals', 'worms', 'recent_bleeding'};
    _risk.addAll(widget.initial.where(riskKeys.contains));
    _symptoms.addAll(widget.initial.where((k) => !riskKeys.contains(k)));
  }

  List<String> get _order => ['method', if (_useReport) 'report', if (_usePhoto) 'photo', 'symptoms'];

  Future<void> _scanReport() async {
    final cam = await askPhotoSource(context);
    if (cam == null || !mounted) return;
    final p = await MediaService.instance.photo(camera: cam);
    if (p == null) return;
    setState(() => _busy = true);
    final text = await MediaService.instance.ocr(p.file);
    setState(() => _busy = false);
    if (!mounted) return;
    if (text == null) {
      toast(context, context.tr('ocr_failed'));
      return;
    }
    final v = MediaService.cbcFromText(text);
    setState(() {
      if (v['hb'] != null) _hb.text = v['hb']!.toString();
      if (v['rbc'] != null) _rbc.text = v['rbc']!.toString();
      if (v['pcv'] != null) _pcv.text = v['pcv']!.toString();
      if (v['mcv'] != null) _mcv.text = v['mcv']!.toString();
      if (v['mch'] != null) _mch.text = v['mch']!.toString();
      if (v['mchc'] != null) _mchc.text = v['mchc']!.toString();
    });
    toast(context, context.tr(v.isEmpty ? 'ocr_failed' : 'ocr_check_value'));
  }

  Future<void> _takePhoto() async {
    final cam = await askPhotoSource(context);
    if (cam == null || !mounted) return;
    final p = await MediaService.instance.photo(camera: cam);
    if (p == null) return;
    setState(() => _busy = true);
    // the guide box on screen covers the middle band of the photo
    final crop = MediaService.cropRel(p.image, 0.1, 0.3, 0.8, 0.4);
    final q = ColorFeatures.quality(crop);
    final f = q.ok ? ColorFeatures.eyelid(crop) : null;
    setState(() {
      _busy = false;
      _photoPreview = Uint8List.fromList(img.encodeJpg(crop, quality: 80));
      _photoIssue = q.tooDark
          ? 'photo_too_dark'
          : q.tooBright
              ? 'photo_too_bright'
              : q.blurry
                  ? 'photo_blurry'
                  : (f == null ? 'photo_no_eyelid' : null);
      _eyeFeatures = f;
    });
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    final p = s.activeProfile!;
    final hb = _useReport ? parseNum(_hb.text) : null;
    final r = assessAnemia(AnemiaInput(
      profile: p,
      hb: hb,
      rbc: parseNum(_rbc.text),
      pcv: parseNum(_pcv.text),
      mcv: parseNum(_mcv.text),
      mch: parseNum(_mch.text),
      mchc: parseNum(_mchc.text),
      eyelidFeatures: _usePhoto ? _eyeFeatures : null,
      symptoms: _symptoms,
      riskFactors: _risk,
    ));
    if (hb != null) await s.addReading(Reading(id: newId(), profileId: p.id, type: 'hb', value: hb, time: DateTime.now()));
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final cur = order[_step.clamp(0, order.length - 1)];
    final Widget body = switch (cur) {
      'method' => _method(),
      'report' => _report(),
      'photo' => _photo(),
      _ => _symptomsStep(),
    };
    final ok = switch (cur) { 'report' => parseNum(_hb.text) != null, 'method' => true, _ => true };
    return StepFlow(
      title: context.tr('mod_anemia'),
      helpKey: 'an_${order[_step.clamp(0, order.length - 1)]}',
      color: color,
      step: _step,
      total: order.length,
      onBack: () => setState(() => _step--),
      nextEnabled: ok && !_busy,
      nextLabel: _step == order.length - 1 ? context.tr('see_result') : null,
      onNext: () => _step == order.length - 1 ? _finish() : setState(() => _step++),
      child: body,
    );
  }

  Widget _method() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('an_method_title'), body: context.tr('an_method_body'), icon: Icons.bloodtype_rounded, color: color),
        _toggleCard(Icons.description_rounded, 'an_m_report', 'an_m_report_sub', _useReport, (v) => setState(() => _useReport = v)),
        gap12,
        _toggleCard(Icons.remove_red_eye_rounded, 'an_m_photo', 'an_m_photo_sub', _usePhoto, (v) => setState(() => _usePhoto = v)),
        gap12,
        InfoBanner(text: context.tr('an_questions_always')),
      ]);

  Widget _toggleCard(IconData icon, String t, String sub, bool v, ValueChanged<bool> set) => AppCard(
        border: v ? color : null,
        onTap: () => set(!v),
        child: Row(children: [
          IconBubble(icon, color: color, size: 52),
          gap16,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr(t), style: context.tt.titleMedium),
              Text(context.tr(sub), style: context.tt.bodySmall),
            ]),
          ),
          Switch(value: v, onChanged: set),
        ]),
      );

  Widget _report() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('an_report_title'), body: context.tr('an_report_body'), icon: Icons.description_rounded, color: color),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: color),
          onPressed: _busy ? null : _scanReport,
          icon: const Icon(Icons.document_scanner_rounded),
          label: Text(context.tr('scan_report')),
        ),
        gap16,
        NumberField(label: '${context.tr('hb')} (Hb / HGB)', controller: _hb, unit: 'g/dL', onChanged: (_) => setState(() {})),
        gap12,
        Row(children: [
          Expanded(child: NumberField(label: 'MCV', controller: _mcv, unit: 'fL')),
          gap12,
          Expanded(child: NumberField(label: 'RBC', controller: _rbc, unit: 'M/µL')),
        ]),
        gap12,
        Row(children: [
          Expanded(child: NumberField(label: 'PCV / HCT', controller: _pcv, unit: '%')),
          gap12,
          Expanded(child: NumberField(label: 'MCH', controller: _mch, unit: 'pg')),
          gap12,
          Expanded(child: NumberField(label: 'MCHC', controller: _mchc, unit: 'g/dL')),
        ]),
        gap12,
        InfoBanner(text: context.tr('an_only_hb_needed')),
      ]);

  Widget _photo() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('an_photo_title'), body: context.tr('an_photo_body'), icon: Icons.remove_red_eye_rounded, color: color),
        AppCard(
          child: Column(children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                decoration: BoxDecoration(color: context.cs.surfaceContainer, borderRadius: BorderRadius.circular(14)),
                child: _photoPreview != null
                    ? ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_photoPreview!, fit: BoxFit.contain))
                    : Stack(alignment: Alignment.center, children: [
                        FractionallySizedBox(
                          widthFactor: 0.8,
                          heightFactor: 0.4,
                          child: Container(
                            decoration: BoxDecoration(border: Border.all(color: color, width: 3), borderRadius: BorderRadius.circular(40)),
                          ),
                        ),
                        Positioned(bottom: 10, child: Text(context.tr('an_photo_guide'), style: context.tt.bodySmall)),
                      ]),
              ),
            ),
            gap12,
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: color),
              onPressed: _busy ? null : _takePhoto,
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.photo_camera_rounded),
              label: Text(context.tr(_photoPreview == null ? 'take_photo' : 'retake_photo')),
            ),
          ]),
        ),
        gap12,
        if (_photoIssue != null) InfoBanner(text: context.tr(_photoIssue!), icon: Icons.report_problem_outlined, color: AppColors.amber),
        if (_eyeFeatures != null) InfoBanner(text: context.tr('photo_ok'), icon: Icons.check_circle_outline, color: AppColors.green),
        gap12,
        InfoBanner(text: context.tr('an_photo_beta_note'), icon: Icons.science_outlined),
      ]);

  Widget _symptomsStep() {
    final sym = [
      ('tired', Icons.battery_1_bar_rounded),
      ('breathless_effort', Icons.directions_walk_rounded),
      ('dizzy', Icons.rotate_right_rounded),
      ('pale', Icons.face_retouching_off_rounded),
      ('headache', Icons.sick_outlined),
      ('cold_hands', Icons.ac_unit_rounded),
      ('palpitations', Icons.monitor_heart_outlined),
      ('chest_pain', Icons.heart_broken_rounded),
      ('fainting', Icons.airline_seat_flat_rounded),
    ];
    final p = context.read<AppState>().activeProfile!;
    final risks = [
      if (!p.sexMale) ('heavy_periods', Icons.water_drop_rounded),
      if (!p.sexMale) ('pregnant', Icons.pregnant_woman_rounded),
      ('low_iron_diet', Icons.no_food_rounded),
      ('tea_with_meals', Icons.emoji_food_beverage_rounded),
      ('worms', Icons.bug_report_rounded),
      ('recent_bleeding', Icons.bloodtype_outlined),
    ];
    return PageBody(maxWidth: 760, children: [
      StepHeader(title: context.tr('symptoms_title'), body: context.tr('symptoms_body'), icon: Icons.checklist_rounded, color: color),
      OptionGrid(children: [
        for (final (k, icon) in sym)
          PictureOption(icon: icon, label: context.tr('sym_$k'), color: color, selected: _symptoms.contains(k), onTap: () => setState(() => _symptoms.contains(k) ? _symptoms.remove(k) : _symptoms.add(k))),
      ]),
      SectionHeader(context.tr('risk_factors')),
      OptionGrid(children: [
        for (final (k, icon) in risks)
          PictureOption(icon: icon, label: context.tr('risk_$k'), color: color, selected: _risk.contains(k), onTap: () => setState(() => _risk.contains(k) ? _risk.remove(k) : _risk.add(k))),
      ]),
    ]);
  }
}
