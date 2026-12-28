import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

import '../../core/ai/color_features.dart';
import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_screen.dart';

/// Jaundice (A4). Newborn: skin photo on a white card with a square hole (colour calibration, B7) +
/// age, gestation and birth weight -> AI estimate of bilirubin; danger signs override. Adult: liver signs.
class JaundiceFlow extends StatefulWidget {
  const JaundiceFlow({super.key, this.initial = const {}});

  /// Symptom keys already found by the Talk check-up; they start ticked.
  final Set<String> initial;
  @override
  State<JaundiceFlow> createState() => _JaundiceFlowState();
}

class _JaundiceFlowState extends State<JaundiceFlow> {
  static const color = Color(0xFFD69E2E);
  int _step = 0;
  late bool _newborn;
  final _ageDays = TextEditingController(), _ga = TextEditingController(text: '39'), _bw = TextEditingController();
  Uint8List? _preview;
  Map<String, double>? _features;
  String? _issue;
  bool _busy = false;
  final Set<String> _signs = {};
  // adult eye-white photo (beta, optional)
  Uint8List? _eyePreview;
  Map<String, double>? _eyeFeatures;
  String? _eyeIssue;

  @override
  void initState() {
    super.initState();
    _signs.addAll(widget.initial);
    final p = context.read<AppState>().activeProfile!;
    _newborn = p.isBaby;
    if (p.isBaby) {
      if (p.birthDate != null) _ageDays.text = (DateTime.now().difference(p.birthDate!).inHours / 24).toStringAsFixed(1);
      if (p.gestationWeeks != null) _ga.text = p.gestationWeeks!.round().toString();
      if (p.birthWeightG != null) _bw.text = p.birthWeightG!.round().toString();
    }
  }

  List<String> get _order => _newborn ? ['who', 'baby', 'photo', 'signs'] : ['who', 'eye', 'signs'];

  Future<void> _takePhoto() async {
    final cam = await askPhotoSource(context);
    if (cam == null || !mounted) return;
    final p = await MediaService.instance.photo(camera: cam);
    if (p == null) return;
    setState(() => _busy = true);
    // square crop from the centre = the card inside the on-screen frame
    final side = p.image.width < p.image.height ? p.image.width : p.image.height;
    final sq = img.copyCrop(p.image, x: (p.image.width - side) ~/ 2, y: (p.image.height - side) ~/ 2, width: side, height: side);
    final q = ColorFeatures.quality(sq);
    final f = ColorFeatures.jaundice(sq);
    setState(() {
      _busy = false;
      _preview = Uint8List.fromList(img.encodeJpg(img.copyResize(sq, width: 500), quality: 85));
      _issue = q.tooDark ? 'photo_too_dark' : (q.tooBright ? 'photo_too_bright' : (q.blurry ? 'photo_blurry' : (f['ref_found'] == 0 ? 'photo_no_card' : null)));
      _features = _issue == null || _issue == 'photo_no_card' ? f : null;
    });
  }

  Future<void> _takeEyePhoto() async {
    final cam = await askPhotoSource(context);
    if (cam == null || !mounted) return;
    final p = await MediaService.instance.photo(camera: cam);
    if (p == null) return;
    setState(() => _busy = true);
    final side = p.image.width < p.image.height ? p.image.width : p.image.height;
    final sq = img.copyCrop(p.image, x: (p.image.width - side) ~/ 2, y: (p.image.height - side) ~/ 2, width: side, height: side);
    final q = ColorFeatures.quality(sq);
    final f = q.tooDark || q.blurry ? null : ColorFeatures.eyeWhite(sq);
    setState(() {
      _busy = false;
      _eyePreview = Uint8List.fromList(img.encodeJpg(img.copyResize(sq, width: 500), quality: 85));
      _eyeIssue = q.tooDark ? 'photo_too_dark' : (q.blurry ? 'photo_blurry' : (f == null ? 'eye_not_found' : null));
      _eyeFeatures = f;
    });
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    final r = assessJaundice(JaundiceInput(
      profile: s.activeProfile!,
      newborn: _newborn,
      ageDays: parseNum(_ageDays.text),
      gestationWeeks: parseNum(_ga.text),
      birthWeightG: parseNum(_bw.text),
      photoFeatures: _newborn ? _features : _eyeFeatures,
      signs: _signs,
    ));
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final cur = order[_step.clamp(0, order.length - 1)];
    final Widget body = switch (cur) { 'who' => _who(), 'baby' => _baby(), 'photo' => _photo(), 'eye' => _eye(), _ => _signsStep() };
    return StepFlow(
      title: context.tr('mod_jaundice'),
      helpKey: 'jx_$cur',
      color: color,
      step: _step,
      total: order.length,
      onBack: () => setState(() => _step--),
      nextEnabled: !_busy && (cur != 'baby' || parseNum(_ageDays.text) != null),
      nextLabel: _step == order.length - 1 ? context.tr('see_result') : null,
      onNext: () => _step == order.length - 1 ? _finish() : setState(() => _step++),
      child: body,
    );
  }

  Widget _who() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('jx_who_title'), icon: Icons.wb_sunny_rounded, color: color),
        OptionGrid(minTile: 200, children: [
          PictureOption(icon: Icons.child_friendly_rounded, label: context.tr('jx_newborn'), sub: context.tr('jx_newborn_sub'), selected: _newborn, color: color, onTap: () => setState(() => _newborn = true)),
          PictureOption(icon: Icons.person_rounded, label: context.tr('jx_adult'), sub: context.tr('jx_adult_sub'), selected: !_newborn, color: color, onTap: () => setState(() => _newborn = false)),
        ]),
      ]);

  Widget _baby() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('jx_baby_title'), body: context.tr('jx_baby_body'), icon: Icons.child_care_rounded, color: color),
        NumberField(label: context.tr('baby_age_days'), controller: _ageDays, unit: context.tr('days'), onChanged: (_) => setState(() {})),
        gap12,
        Row(children: [
          Expanded(child: NumberField(label: context.tr('gestation_weeks'), controller: _ga, decimal: false)),
          gap12,
          Expanded(child: NumberField(label: context.tr('birth_weight_g'), controller: _bw, unit: 'g', decimal: false)),
        ]),
        gap12,
        InfoBanner(text: context.tr('jx_baby_tip')),
      ]);

  Widget _photo() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('jx_photo_title'), body: context.tr('jx_photo_body'), icon: Icons.photo_camera_rounded, color: color),
        AppCard(
          child: Column(children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: Container(
                decoration: BoxDecoration(color: context.cs.surfaceContainer, borderRadius: BorderRadius.circular(14)),
                child: _preview != null
                    ? ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_preview!, fit: BoxFit.contain))
                    : Center(child: _CardGuide(color: color)),
              ),
            ),
            gap12,
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: color),
              onPressed: _busy ? null : _takePhoto,
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(context.tr(_preview == null ? 'take_photo' : 'retake_photo')),
            ),
          ]),
        ),
        gap12,
        if (_issue != null) InfoBanner(text: context.tr(_issue!), icon: Icons.report_problem_outlined, color: AppColors.amber),
        if (_features != null && _issue == null) InfoBanner(text: context.tr('photo_ok'), icon: Icons.check_circle_outline, color: AppColors.green),
        gap12,
        InfoBanner(text: context.tr('jx_card_howto'), icon: Icons.crop_square_rounded),
        gap8,
        InfoBanner(text: context.tr('jx_photo_beta_note'), icon: Icons.science_outlined),
      ]);

  Widget _eye() => PageBody(maxWidth: 700, children: [
        StepHeader(title: context.tr('jx_eye_title'), body: context.tr('jx_eye_body'), icon: Icons.remove_red_eye_rounded, color: color),
        AppCard(
          child: Column(children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: Container(
                decoration: BoxDecoration(color: context.cs.surfaceContainer, borderRadius: BorderRadius.circular(14)),
                child: _eyePreview != null
                    ? ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_eyePreview!, fit: BoxFit.contain))
                    : Center(child: Icon(Icons.visibility_rounded, size: 72, color: color.withValues(alpha: 0.5))),
              ),
            ),
            gap12,
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: color),
              onPressed: _busy ? null : _takeEyePhoto,
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(context.tr(_eyePreview == null ? 'take_photo' : 'retake_photo')),
            ),
          ]),
        ),
        gap12,
        if (_eyeIssue != null) InfoBanner(text: context.tr(_eyeIssue!), icon: Icons.report_problem_outlined, color: AppColors.amber),
        if (_eyeFeatures != null) InfoBanner(text: context.tr('photo_ok'), icon: Icons.check_circle_outline, color: AppColors.green),
        gap12,
        InfoBanner(text: context.tr('jx_eye_beta_note'), icon: Icons.science_outlined),
        gap8,
        Text(context.tr('jx_eye_optional'), style: context.tt.bodySmall, textAlign: TextAlign.center),
      ]);

  Widget _signsStep() {
    final nb = [
      ('first_24h', Icons.timer_rounded),
      ('poor_feeding', Icons.baby_changing_station_rounded),
      ('very_sleepy', Icons.bedtime_rounded),
      ('palms_soles_yellow', Icons.back_hand_rounded),
      ('fever', Icons.thermostat_rounded),
      ('dark_urine', Icons.water_drop_rounded),
      ('pale_stool', Icons.circle_outlined),
      ('high_cry', Icons.campaign_rounded),
    ];
    final ad = [
      ('yellow_eyes', Icons.remove_red_eye_rounded),
      ('dark_urine', Icons.water_drop_rounded),
      ('pale_stool', Icons.circle_outlined),
      ('itching', Icons.pan_tool_rounded),
      ('belly_pain', Icons.sick_rounded),
      ('fever', Icons.thermostat_rounded),
      ('swelling', Icons.accessibility_new_rounded),
      ('confusion', Icons.psychology_alt_rounded),
      ('vomit_blood', Icons.bloodtype_rounded),
    ];
    final items = _newborn ? nb : ad;
    return PageBody(maxWidth: 760, children: [
      StepHeader(title: context.tr(_newborn ? 'jx_signs_nb_title' : 'jx_signs_ad_title'), body: context.tr('tap_all_that_apply'), icon: Icons.checklist_rounded, color: color),
      OptionGrid(children: [
        for (final (k, icon) in items)
          PictureOption(icon: icon, label: context.tr('sign_$k'), color: color, selected: _signs.contains(k), onTap: () => setState(() => _signs.contains(k) ? _signs.remove(k) : _signs.add(k))),
      ]),
    ]);
  }
}

/// Drawing of the white calibration card with a square window, placed on the baby's chest or forehead.
class _CardGuide extends StatelessWidget {
  const _CardGuide({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => FractionallySizedBox(
        widthFactor: 0.62,
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: color, width: 3), borderRadius: BorderRadius.circular(10)),
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.4,
                heightFactor: 0.4,
                child: Container(decoration: BoxDecoration(color: const Color(0xFFE9C49A), border: Border.all(color: Colors.black26))),
              ),
            ),
          ),
        ),
      );
}
