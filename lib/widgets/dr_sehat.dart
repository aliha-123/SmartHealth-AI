import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/services/tts_service.dart';
import '../core/theme/app_theme.dart';

/// Dr. Sehat's face: happy (green results), neutral, or concerned (red results).
enum DrMood { happy, neutral, concerned }

/// Animated Dr. Sehat: breathes, blinks, waves, changes mood and moves his mouth while the app speaks.
/// With [aiEffects] a glowing "AI scan" ring pulses behind him and the 5 health icons orbit around him.
class AnimatedDrSehat extends StatefulWidget {
  const AnimatedDrSehat({
    super.key,
    this.size = 88,
    this.wave = false,
    this.mood = DrMood.happy,
    this.aiEffects = false,
    this.talking,
  });
  final double size;

  /// Waves when he appears and every few seconds after.
  final bool wave;
  final DrMood mood;
  final bool aiEffects;

  /// Forces the talking mouth on/off. When null, he talks while the app is reading aloud.
  final bool? talking;

  @override
  State<AnimatedDrSehat> createState() => _AnimatedDrSehatState();
}

class _AnimatedDrSehatState extends State<AnimatedDrSehat> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  late final AnimationController _talk = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  @override
  void initState() {
    super.initState();
    TtsService.instance.speaking.addListener(_onSpeak);
    _onSpeak();
  }

  void _onSpeak() {
    final on = widget.talking ?? TtsService.instance.speaking.value;
    if (on && !_talk.isAnimating) {
      _talk.repeat(reverse: true);
    } else if (!on && _talk.isAnimating) {
      _talk.animateTo(0, duration: const Duration(milliseconds: 120));
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedDrSehat old) {
    super.didUpdateWidget(old);
    _onSpeak();
  }

  @override
  void dispose() {
    TtsService.instance.speaking.removeListener(_onSpeak);
    _loop.dispose();
    _talk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final total = widget.aiEffects ? widget.size * 1.7 : widget.size;
    return RepaintBoundary(
      child: SizedBox(
        width: total,
        height: total,
        child: AnimatedBuilder(
          animation: Listenable.merge([_loop, _talk]),
          builder: (context, _) {
            final t = reduce ? 0.0 : _loop.value;
            final secs = t * 6;
            // blink twice per loop
            double blink = 0;
            for (final b in [1.6, 4.2]) {
              final d = (secs - b).abs();
              if (d < 0.09) blink = 1 - d / 0.09;
            }
            // wave during the first 1.4 s of each loop
            final waving = widget.wave && !reduce && secs < 1.4;
            final waveAngle = waving ? math.sin(secs / 1.4 * math.pi * 4) * 0.45 : 0.0;
            final bob = reduce ? 0.0 : math.sin(t * math.pi * 4) * widget.size * 0.012;
            final doctor = Transform.translate(
              offset: Offset(0, bob),
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: CustomPaint(
                  painter: DrSehatPainter(
                    dark: dark,
                    blink: blink,
                    mouth: _talk.value,
                    mood: widget.mood,
                    waving: waving,
                    waveAngle: waveAngle,
                  ),
                ),
              ),
            );
            if (!widget.aiEffects) return doctor;
            return Stack(alignment: Alignment.center, children: [
              CustomPaint(size: Size.square(total), painter: _AiRingPainter(t)),
              ..._orbit(t, total),
              doctor,
            ]);
          },
        ),
      ),
    );
  }

  static const _icons = [
    (Icons.water_drop_rounded, Color(0xFF7C5CD6)), // sugar
    (Icons.favorite_rounded, Color(0xFFE0565B)), // BP
    (Icons.bloodtype_rounded, Color(0xFFC2185B)), // anemia
    (Icons.wb_sunny_rounded, Color(0xFFD69E2E)), // jaundice
    (Icons.air_rounded, Color(0xFF2B7BB9)), // breathing
  ];

  List<Widget> _orbit(double t, double total) {
    final r = total * 0.43;
    final iconSize = total * 0.1;
    return [
      for (var i = 0; i < _icons.length; i++)
        Builder(builder: (_) {
          final a = t * 2 * math.pi + i * 2 * math.pi / _icons.length - math.pi / 2;
          final depth = (math.sin(a) + 1) / 2; // icons "behind" look smaller and fainter
          return Transform.translate(
            offset: Offset(math.cos(a) * r, math.sin(a) * r * 0.55),
            child: Opacity(
              opacity: 0.55 + 0.45 * depth,
              child: Transform.scale(
                scale: 0.75 + 0.35 * depth,
                child: Container(
                  width: iconSize * 1.6,
                  height: iconSize * 1.6,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: _icons[i].$2.withValues(alpha: 0.35), blurRadius: 10)],
                  ),
                  child: Icon(_icons[i].$1, color: _icons[i].$2, size: iconSize),
                ),
              ),
            ),
          );
        }),
    ];
  }
}

class _AiRingPainter extends CustomPainter {
  _AiRingPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final base = s.width * 0.33;
    // soft glow
    canvas.drawCircle(
      c,
      base * 1.15,
      Paint()
        ..shader = RadialGradient(colors: [AppColors.teal.withValues(alpha: 0.28), AppColors.teal.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: base * 1.15)),
    );
    // two expanding pulse rings ("AI scan")
    for (var k = 0; k < 2; k++) {
      final p = (t * 3 + k * 0.5) % 1.0;
      canvas.drawCircle(
        c,
        base * (0.85 + p * 0.55),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = AppColors.teal.withValues(alpha: (1 - p) * 0.55),
      );
    }
    // rotating dashed scan arc
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF38B2AC);
    final rect = Rect.fromCircle(center: c, radius: base * 0.95);
    for (var k = 0; k < 3; k++) {
      canvas.drawArc(rect, t * 2 * math.pi * 2 + k * 2 * math.pi / 3, 0.7, false, arc);
    }
  }

  @override
  bool shouldRepaint(_AiRingPainter o) => o.t != t;
}

/// Draws Dr. Sehat. Kept separate so other widgets (and tests) can reuse it.
class DrSehatPainter extends CustomPainter {
  DrSehatPainter({
    required this.dark,
    this.blink = 0,
    this.mouth = 0,
    this.mood = DrMood.happy,
    this.waving = false,
    this.waveAngle = 0,
  });
  final bool dark;
  final double blink;
  final double mouth;
  final DrMood mood;
  final bool waving;
  final double waveAngle;

  static const _skin = Color(0xFFE8B98F);
  static const _ink = Color(0xFF2D2A32);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final c = Offset(w / 2, w / 2);
    canvas.drawCircle(c, w / 2, Paint()..color = AppColors.teal.withValues(alpha: dark ? 0.28 : 0.14));
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: w / 2)));
    // coat
    final coat = Path()
      ..moveTo(w * 0.18, w)
      ..quadraticBezierTo(w * 0.2, w * 0.66, w * 0.5, w * 0.64)
      ..quadraticBezierTo(w * 0.8, w * 0.66, w * 0.82, w)
      ..close();
    canvas.drawPath(coat, Paint()..color = Colors.white);
    canvas.drawPath(
        coat,
        Paint()
          ..color = AppColors.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.012);
    // stethoscope
    final st = Paint()
      ..color = AppColors.teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: Offset(w * 0.5, w * 0.72), width: w * 0.34, height: w * 0.22), 0.2, 2.7, false, st);
    canvas.drawCircle(Offset(w * 0.62, w * 0.86), w * 0.035, Paint()..color = AppColors.teal);
    // red cross badge
    final b = Offset(w * 0.33, w * 0.80);
    canvas.drawCircle(b, w * 0.06, Paint()..color = AppColors.red);
    final cr = Paint()..color = Colors.white;
    canvas.drawRect(Rect.fromCenter(center: b, width: w * 0.07, height: w * 0.022), cr);
    canvas.drawRect(Rect.fromCenter(center: b, width: w * 0.022, height: w * 0.07), cr);
    // waving hand (raised right arm)
    if (waving) {
      canvas.save();
      canvas.translate(w * 0.8, w * 0.74);
      canvas.rotate(-0.35 + waveAngle);
      final sleeve = Paint()..color = Colors.white;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-w * 0.05, -w * 0.2, w * 0.1, w * 0.22), Radius.circular(w * 0.05)), sleeve);
      canvas.drawCircle(Offset(0, -w * 0.23), w * 0.055, Paint()..color = _skin);
      canvas.restore();
    }
    canvas.restore();
    // face
    canvas.drawCircle(Offset(w * 0.5, w * 0.42), w * 0.2, Paint()..color = _skin);
    // hair
    canvas.drawArc(Rect.fromCircle(center: Offset(w * 0.5, w * 0.40), radius: w * 0.205), math.pi, math.pi, true, Paint()..color = _ink);
    // eyebrows show mood
    final brow = Paint()
      ..color = _ink
      ..strokeWidth = w * 0.014
      ..strokeCap = StrokeCap.round;
    final tilt = switch (mood) { DrMood.concerned => 0.025, DrMood.neutral => 0.0, DrMood.happy => -0.01 };
    canvas.drawLine(Offset(w * 0.40, w * 0.395 - tilt * w), Offset(w * 0.46, w * 0.395 + tilt * w), brow);
    canvas.drawLine(Offset(w * 0.54, w * 0.395 + tilt * w), Offset(w * 0.60, w * 0.395 - tilt * w), brow);
    // eyes (blink squashes them)
    final ink = Paint()..color = _ink;
    final eh = w * 0.044 * (1 - blink * 0.9);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.43, w * 0.44), width: w * 0.044, height: eh), ink);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.57, w * 0.44), width: w * 0.044, height: eh), ink);
    // cheeks when happy
    if (mood == DrMood.happy) {
      final cheek = Paint()..color = const Color(0xFFE88C7D).withValues(alpha: 0.45);
      canvas.drawCircle(Offset(w * 0.39, w * 0.48), w * 0.022, cheek);
      canvas.drawCircle(Offset(w * 0.61, w * 0.48), w * 0.022, cheek);
    }
    // mouth: talking = open oval, else a smile / straight / small frown
    final mouthPaint = Paint()
      ..color = const Color(0xFF8A3B2E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.018
      ..strokeCap = StrokeCap.round;
    if (mouth > 0.05) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(w * 0.5, w * 0.505), width: w * 0.08, height: w * (0.02 + 0.05 * mouth)),
        Paint()..color = const Color(0xFF8A3B2E),
      );
    } else {
      switch (mood) {
        case DrMood.happy:
          canvas.drawArc(Rect.fromCenter(center: Offset(w * 0.5, w * 0.49), width: w * 0.14, height: w * 0.09), 0.2, 2.7, false, mouthPaint);
        case DrMood.neutral:
          canvas.drawLine(Offset(w * 0.45, w * 0.51), Offset(w * 0.55, w * 0.51), mouthPaint);
        case DrMood.concerned:
          canvas.drawArc(Rect.fromCenter(center: Offset(w * 0.5, w * 0.535), width: w * 0.12, height: w * 0.06), math.pi + 0.3, math.pi - 0.6, false, mouthPaint);
      }
    }
  }

  @override
  bool shouldRepaint(DrSehatPainter o) =>
      o.blink != blink || o.mouth != mouth || o.mood != mood || o.waving != waving || o.waveAngle != waveAngle || o.dark != dark;
}
