import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Hospital-style opening: an ECG heartbeat line draws across the screen and turns into the
/// SmartHealth AI logo, a medical cross pulses behind it, faint medical icons float in the
/// background and a real loading line shows while the 10 AI models load.
///
/// [full] = the long version for the first launch (~3 s); later launches use a short version (<1 s).
/// The screen itself never waits: [onDone] is called when both the animation and loading are finished
/// (or the user taps to skip after loading).
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.full, required this.loaded, required this.onDone, this.tagline, this.loadingText});
  final bool full;
  final bool loaded;
  final VoidCallback onDone;
  final String? tagline;
  final String? loadingText;
  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with TickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(milliseconds: widget.full ? 3000 : 900))..forward();
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _maybeDone();
    });
  }

  @override
  void didUpdateWidget(covariant IntroScreen old) {
    super.didUpdateWidget(old);
    if (widget.loaded && !old.loaded) _maybeDone();
  }

  void _maybeDone() {
    if (_finished || !widget.loaded || _c.status != AnimationStatus.completed) return;
    _finished = true;
    widget.onDone();
  }

  void _skip() {
    if (!widget.loaded) return;
    _c.value = 1;
    _maybeDone();
  }

  @override
  void dispose() {
    _c.dispose();
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final bg = dark ? const [Color(0xFF071A2E), Color(0xFF0B2545)] : const [Color(0xFF0E7C86), Color(0xFF125E8A)];
    return GestureDetector(
      onTap: _skip,
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: bg)),
          child: AnimatedBuilder(
            animation: Listenable.merge([_c, _float]),
            builder: (context, _) {
              final t = _c.value;
              // phases (full): 0-0.4 ECG draws, 0.35-0.6 logo appears, 0.55-0.8 name + tagline
              final ecg = widget.full ? (t / 0.4).clamp(0.0, 1.0) : (t / 0.35).clamp(0.0, 1.0);
              final logo = widget.full ? ((t - 0.35) / 0.25).clamp(0.0, 1.0) : ((t - 0.25) / 0.4).clamp(0.0, 1.0);
              final name = widget.full ? ((t - 0.55) / 0.2).clamp(0.0, 1.0) : ((t - 0.5) / 0.4).clamp(0.0, 1.0);
              final pulse = 1 + 0.06 * math.sin(_float.value * 2 * math.pi * 6);
              return Stack(children: [
                // faint floating medical icons
                Positioned.fill(child: CustomPaint(painter: _FloatingIcons(_float.value))),
                Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(
                      width: 260,
                      height: 150,
                      child: Stack(alignment: Alignment.center, children: [
                        // ECG line that fades as the logo takes over
                        Opacity(
                          opacity: (1 - logo * 0.85).clamp(0.0, 1.0),
                          child: CustomPaint(size: const Size(260, 150), painter: _EcgPainter(ecg)),
                        ),
                        // pulsing medical cross behind the logo
                        Opacity(
                          opacity: logo * 0.25,
                          child: Transform.scale(scale: 1.6 * pulse, child: const Icon(Icons.add_rounded, size: 120, color: Colors.white)),
                        ),
                        Transform.scale(
                          scale: Curves.elasticOut.transform(logo) * (logo == 1 ? pulse : 1),
                          child: Container(
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(26),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 8))],
                            ),
                            child: const Icon(Icons.monitor_heart_rounded, size: 56, color: AppColors.teal),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Opacity(
                      opacity: name,
                      child: Transform.translate(
                        offset: Offset(0, 12 * (1 - name)),
                        child: const Text('SmartHealth AI',
                            style: TextStyle(fontFamily: 'Poppins', fontSize: 30, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 0.5)),
                      ),
                    ),
                    if (widget.tagline != null) ...[
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: name,
                        child: Text(widget.tagline!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.6)),
                      ),
                    ],
                  ]),
                ),
                // real loading line: the AI models load while the intro plays
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 48,
                  child: Opacity(
                    opacity: widget.loaded ? 0.0 : 0.9,
                    child: Column(children: [
                      SizedBox(
                        width: 160,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: const LinearProgressIndicator(minHeight: 4, color: Colors.white, backgroundColor: Colors.white24),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(widget.loadingText ?? '10 AI models loading...', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    ]),
                  ),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

/// A heartbeat trace drawn from left to right with a glowing dot at the tip.
class _EcgPainter extends CustomPainter {
  _EcgPainter(this.p);
  final double p;

  static List<Offset> _points(Size s) {
    final y = s.height / 2;
    final w = s.width;
    // flat - small bump - big spike - dip - flat - bump - flat
    final shape = <(double, double)>[
      (0, 0), (0.22, 0), (0.27, -0.12), (0.32, 0), (0.38, 0), (0.42, 0.18), (0.47, -0.9), (0.52, 0.55), (0.56, 0),
      (0.66, 0), (0.72, -0.22), (0.78, 0), (1, 0),
    ];
    return [for (final e in shape) Offset(e.$1 * w, y + e.$2 * s.height * 0.42)];
  }

  @override
  void paint(Canvas canvas, Size s) {
    if (p <= 0) return;
    final pts = _points(s);
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final q in pts.skip(1)) {
      path.lineTo(q.dx, q.dy);
    }
    final metric = path.computeMetrics().first;
    final part = metric.extractPath(0, metric.length * p);
    canvas.drawPath(
        part,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawPath(
        part,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    final tip = metric.getTangentForOffset(metric.length * p)?.position;
    if (tip != null && p < 1) {
      canvas.drawCircle(tip, 9, Paint()..color = Colors.white.withValues(alpha: 0.35));
      canvas.drawCircle(tip, 4.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_EcgPainter o) => o.p != p;
}

/// Very faint medical icons drifting upwards in the background.
class _FloatingIcons extends CustomPainter {
  _FloatingIcons(this.t);
  final double t;
  static const _icons = [
    Icons.medical_services_rounded, Icons.favorite_rounded, Icons.water_drop_rounded, Icons.medication_rounded,
    Icons.vaccines_rounded, Icons.monitor_heart_rounded, Icons.healing_rounded, Icons.local_hospital_rounded,
  ];

  @override
  void paint(Canvas canvas, Size s) {
    final rnd = math.Random(7);
    for (var i = 0; i < 14; i++) {
      final icon = _icons[i % _icons.length];
      final x = rnd.nextDouble() * s.width;
      final speed = 0.3 + rnd.nextDouble() * 0.7;
      final y = (rnd.nextDouble() * s.height - t * s.height * speed * 0.35) % s.height;
      final size = 22 + rnd.nextDouble() * 26;
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(fontSize: size, fontFamily: icon.fontFamily, package: icon.fontPackage, color: Colors.white.withValues(alpha: 0.07)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x, y));
    }
  }

  @override
  bool shouldRepaint(_FloatingIcons o) => o.t != t;
}
