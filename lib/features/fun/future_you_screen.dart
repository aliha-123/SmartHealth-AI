import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/ai/tree_model.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../family/family_screen.dart';

/// Risk of sugar and BP problems for a given set of habits, using the same two AI models as the checks.
({double sugar, double bp}) futureRisks(Profile p, {required int age, double? bmi, required bool smoker, double? sbp, double? dbp, double? fasting}) {
  final m = ModelRegistry.instance;
  final dm = m['diabetes_future'].predict({
    'age': age.toDouble(),
    'sex_male': p.sexMale ? 1 : 0,
    'bmi': bmi,
    'sbp': sbp,
    'dbp': dbp,
    'fasting_glucose': fasting,
    'family_history_diabetes': p.familyDiabetes > 0 ? 1 : 0,
    'smoker': smoker ? 1 : 0,
  });
  final bp = m['hypertension'].predict({
    'age': age.toDouble(),
    'sex_male': p.sexMale ? 1 : 0,
    'bmi': bmi,
    'fasting_glucose': fasting,
    'family_history_diabetes': p.familyDiabetes > 0 ? 1 : 0,
    'smoker': smoker ? 1 : 0,
    'drinker': 0,
  });
  return (sugar: riskScore(dm), bp: riskScore(bp));
}

/// Future You: two pictures of the person at 60 - if nothing changes, and with the healthy habits
/// they choose. Moving the switches changes the second picture straight away.
class FutureYouScreen extends StatefulWidget {
  const FutureYouScreen({super.key});
  @override
  State<FutureYouScreen> createState() => _FutureYouScreenState();
}

class _FutureYouScreenState extends State<FutureYouScreen> {
  double _loseKg = 5;
  bool _quitSmoking = true;
  bool _lessSalt = true;
  bool _walk = true;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.activeProfile;
    if (p == null || p.isBaby) {
      return Scaffold(appBar: AppBar(title: Text(context.tr('fy_title'))), body: Center(child: Text(context.tr('fy_adult_only'))));
    }
    final targetAge = math.max(60, p.age + 10);
    final bp = s.readingsOf('bp', profileId: p.id, days: 30);
    final glu = s.readingsOf('glucose', profileId: p.id, days: 60).where((r) => r.tag == 'fasting').toList();
    double? avg(Iterable<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    final sbp = avg(bp.map((r) => r.value));
    final dbp = avg(bp.map((r) => r.value2 ?? 0).where((v) => v > 0));
    final fasting = avg(glu.map((r) => r.value));
    final hasHeight = p.heightCm != null && p.weightKg != null;
    final bmi = p.bmi;

    // "nothing changes": people usually gain about 0.3 kg a year in middle age
    final years = targetAge - p.age;
    double? bmiAt(double kgChange) =>
        hasHeight ? (p.weightKg! + kgChange) / math.pow(p.heightCm! / 100, 2) : null;
    final same = futureRisks(p, age: targetAge, bmi: bmiAt(math.min(8, years * 0.3)), smoker: p.smoker, sbp: sbp, dbp: dbp, fasting: fasting);

    // healthy habits: weight loss, no smoking, less salt (about -5 mmHg), walking (about -4 mmHg, better sugar)
    final healthyBmi = hasHeight ? bmiAt(-_loseKg) : bmi;
    final sbpDrop = (_lessSalt ? 5 : 0) + (_walk ? 4 : 0) + (hasHeight ? _loseKg : 0);
    final better = futureRisks(p,
        age: targetAge,
        bmi: healthyBmi == null ? null : math.max(18.5, healthyBmi),
        smoker: p.smoker && !_quitSmoking,
        sbp: sbp == null ? null : sbp - sbpDrop,
        dbp: dbp == null ? null : dbp - sbpDrop * 0.6,
        fasting: fasting == null ? null : fasting - (_walk ? 4 : 0) - (hasHeight ? _loseKg * 0.8 : 0));
    // walking helps even where the models cannot see it; give a small, honest extra credit
    final betterSugar = math.max(0.0, better.sugar - (_walk ? 4 : 0));
    final betterBp = math.max(0.0, better.bp - (_lessSalt ? 3 : 0));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('fy_title'))),
      body: PageBody(maxWidth: 820, children: [
        Text(context.tr('fy_intro', {'age': targetAge}), style: context.tt.bodyLarge),
        gap12,
        if (!hasHeight)
          AppCard(
            color: AppColors.amberBg,
            onTap: () => editProfile(context, p),
            child: Row(children: [
              const Icon(Icons.height_rounded, color: AppColors.amber),
              gap12,
              Expanded(child: Text(context.tr('fy_need_height'))),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        gap12,
        Builder(builder: (context) {
          final cards = [
            _FutureCard(title: context.tr('fy_same'), sugar: same.sugar, bp: same.bp, bmi: bmiAt(math.min(8, years * 0.3)) ?? bmi, smoker: p.smoker, sexMale: p.sexMale),
            _FutureCard(title: context.tr('fy_better'), sugar: betterSugar, bp: betterBp, bmi: healthyBmi ?? bmi, smoker: p.smoker && !_quitSmoking, sexMale: p.sexMale, good: true),
          ];
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: cards[0]), gap12, Expanded(child: cards[1])]);
        }),
        gap16,
        SectionHeader(context.tr('fy_choose')),
        if (hasHeight) ...[
          Text(context.tr('fy_lose', {'kg': _loseKg.round()}), style: context.tt.titleSmall),
          Slider(value: _loseKg, min: 0, max: 15, divisions: 15, label: '${_loseKg.round()} kg', onChanged: (v) => setState(() => _loseKg = v)),
        ],
        if (p.smoker)
          SwitchListTile(value: _quitSmoking, onChanged: (v) => setState(() => _quitSmoking = v), title: Text(context.tr('fy_quit'))),
        SwitchListTile(value: _lessSalt, onChanged: (v) => setState(() => _lessSalt = v), title: Text(context.tr('fy_salt'))),
        SwitchListTile(value: _walk, onChanged: (v) => setState(() => _walk = v), title: Text(context.tr('fy_walk'))),
        gap12,
        InfoBanner(text: context.tr('fy_disclaimer'), icon: Icons.info_outline_rounded),
      ]),
    );
  }
}

class _FutureCard extends StatelessWidget {
  const _FutureCard({required this.title, required this.sugar, required this.bp, required this.bmi, required this.smoker, required this.sexMale, this.good = false});
  final String title;
  final double sugar;
  final double bp;
  final double? bmi;
  final bool smoker;
  final bool sexMale;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final worst = math.max(sugar, bp);
    final col = worst >= 70 ? AppColors.red : (worst >= 40 ? AppColors.amber : AppColors.green);
    return AppCard(
      color: good ? AppColors.greenBg : null,
      child: Column(children: [
        Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
        gap8,
        TweenAnimationBuilder<double>(
          tween: Tween(end: worst),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (_, w, __) => CustomPaint(
            size: const Size(120, 170),
            painter: _OldPersonPainter(risk: w, bmi: bmi ?? 24, smoker: smoker, sexMale: sexMale),
          ),
        ),
        gap8,
        _RiskRow(label: context.tr('fy_sugar'), v: sugar),
        gap4,
        _RiskRow(label: context.tr('fy_bp'), v: bp),
        gap8,
        Text(context.tr(scoreBand(worst.round()) == 'high' ? 'fy_word_high' : (scoreBand(worst.round()) == 'some' ? 'fy_word_some' : 'fy_word_low')),
            style: context.tt.labelLarge?.copyWith(color: col)),
      ]),
    );
  }
}

class _RiskRow extends StatelessWidget {
  const _RiskRow({required this.label, required this.v});
  final String label;
  final double v;
  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 56, child: Text(label, style: context.tt.labelMedium)),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: v / 100),
            duration: const Duration(milliseconds: 600),
            builder: (_, x, __) => ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: x.clamp(0.0, 1.0), minHeight: 10, color: v >= 70 ? AppColors.red : (v >= 40 ? AppColors.amber : AppColors.green), backgroundColor: context.cs.surfaceContainerHigh),
            ),
          ),
        ),
        SizedBox(width: 34, child: Text(' ${v.round()}', style: context.tt.labelMedium)),
      ]);
}

/// A simple older person: grey hair, posture bends and belly grows with risk and weight;
/// a walking stick appears at high risk.
class _OldPersonPainter extends CustomPainter {
  _OldPersonPainter({required this.risk, required this.bmi, required this.smoker, required this.sexMale});
  final double risk;
  final double bmi;
  final bool smoker;
  final bool sexMale;

  @override
  void paint(Canvas canvas, Size s) {
    final bend = (risk / 100) * 0.25; // radians of stoop
    final belly = ((bmi - 22) / 12).clamp(0.0, 1.0);
    final skin = Paint()..color = const Color(0xFFD9A982);
    final cloth = Paint()..color = sexMale ? const Color(0xFF5B8DB8) : const Color(0xFFB86B8E);
    final dark = Paint()
      ..color = const Color(0xFF55606E)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final cx = s.width / 2;
    // ground shadow
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, s.height - 4), width: 70, height: 8), Paint()..color = Colors.black12);
    // legs
    canvas.drawLine(Offset(cx - 9, s.height - 70), Offset(cx - 11, s.height - 8), dark);
    canvas.drawLine(Offset(cx + 9, s.height - 70), Offset(cx + 11, s.height - 8), dark);
    canvas.save();
    canvas.translate(cx, s.height - 70);
    canvas.rotate(bend);
    // body
    final w = 34 + belly * 22;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, -28), width: w, height: 60), const Radius.circular(16)), cloth);
    // arms
    final arm = Paint()
      ..color = const Color(0xFFD9A982)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(-w / 2 + 2, -46), Offset(-w / 2 - 6, -6), arm);
    canvas.drawLine(Offset(w / 2 - 2, -46), Offset(w / 2 + 8, -8), arm);
    // head
    canvas.drawCircle(const Offset(0, -72), 15, skin);
    canvas.drawArc(Rect.fromCircle(center: const Offset(0, -74), radius: 16), math.pi, math.pi, true, Paint()..color = const Color(0xFFD6D6D6));
    // face: smile at low risk, flat at high
    final mouth = Paint()
      ..color = const Color(0xFF6B3E2E)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(const Offset(-5, -73), 1.6, Paint()..color = const Color(0xFF333333));
    canvas.drawCircle(const Offset(5, -73), 1.6, Paint()..color = const Color(0xFF333333));
    final curve = 5 * (1 - risk / 60).clamp(-0.6, 1.0);
    final path = Path()
      ..moveTo(-5, -66)
      ..quadraticBezierTo(0, -66 + curve, 5, -66);
    canvas.drawPath(path, mouth);
    canvas.restore();
    // walking stick at high risk
    if (risk >= 70) {
      canvas.drawLine(Offset(cx + 30, s.height - 72), Offset(cx + 36, s.height - 6),
          Paint()
            ..color = const Color(0xFF8B5A2B)
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round);
    }
    if (smoker) {
      final tp = TextPainter(text: const TextSpan(text: '🚬', style: TextStyle(fontSize: 16)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(cx + 16, s.height - 150));
    }
  }

  @override
  bool shouldRepaint(covariant _OldPersonPainter o) => o.risk != risk || o.bmi != bmi || o.smoker != smoker;
}
