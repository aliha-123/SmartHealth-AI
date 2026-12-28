import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../screening/screening_hub.dart';

/// An organ on the body: position in body space (x -1..1 left-right, y 0..1 top-bottom, z depth
/// -1..1 back-front) and the module it explains.
class Organ {
  const Organ(this.id, this.module, this.x, this.y, this.z, this.r, this.color);
  final String id;
  final Module module;
  final double x, y, z, r;
  final Color color;
}

const organs = [
  Organ('heart', Module.bp, -0.12, 0.33, 0.35, 0.09, Color(0xFFE0565B)),
  Organ('lungs', Module.respiratory, 0.0, 0.31, 0.1, 0.20, Color(0xFF64B5F6)),
  Organ('liver', Module.jaundice, 0.16, 0.45, 0.3, 0.12, Color(0xFF8D5A3B)),
  Organ('pancreas', Module.diabetes, -0.05, 0.50, 0.0, 0.08, Color(0xFFF6A821)),
  Organ('blood', Module.anemia, -0.45, 0.48, 0.0, 0.07, Color(0xFFC62828)),
];

/// "3D" body explainer: a body you can turn with your finger. Organs move in depth as it turns;
/// tap an organ to hear what goes wrong in that disease and how the app checks it.
class BodyExplainerScreen extends StatefulWidget {
  const BodyExplainerScreen({super.key, this.focus});
  final Module? focus;
  @override
  State<BodyExplainerScreen> createState() => _BodyExplainerScreenState();
}

class _BodyExplainerScreenState extends State<BodyExplainerScreen> with SingleTickerProviderStateMixin {
  double _angle = 0.3;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
  bool _auto = true;
  Organ? _sel;

  @override
  void initState() {
    super.initState();
    if (widget.focus != null) _sel = organs.firstWhere((o) => o.module == widget.focus, orElse: () => organs.first);
    _spin.addListener(() {
      if (_auto) setState(() => _angle += 0.006);
    });
  }

  @override
  void dispose() {
    _spin.dispose();
    TtsService.instance.stop();
    super.dispose();
  }

  void _select(Organ o) {
    setState(() {
      _sel = o;
      _auto = false;
    });
    TtsService.instance.speak('${context.tr('body_${o.id}')}. ${context.tr('body_${o.id}_what')}', context.lang);
  }

  @override
  Widget build(BuildContext context) {
    final sel = _sel;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('body_title'))),
      body: PageBody(maxWidth: 720, children: [
        Text(context.tr('body_sub'), style: context.tt.bodyMedium, textAlign: TextAlign.center),
        gap8,
        LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, 380);
          return GestureDetector(
            onHorizontalDragStart: (_) => setState(() => _auto = false),
            onHorizontalDragUpdate: (d) => setState(() => _angle += d.delta.dx / 90),
            onTapUp: (d) {
              final hit = _BodyPainter.hitTest(d.localPosition, size, _angle);
              if (hit != null) _select(hit);
            },
            child: CustomPaint(size: size, painter: _BodyPainter(angle: _angle, selected: sel)),
          );
        }),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          for (final o in organs)
            ChoiceChip(
              avatar: CircleAvatar(backgroundColor: o.color, radius: 7),
              label: Text(context.tr('body_${o.id}')),
              selected: sel == o,
              onSelected: (_) => _select(o),
            ),
        ]),
        gap12,
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: sel == null
              ? Text(context.tr('body_tap'), key: const ValueKey('none'), textAlign: TextAlign.center, style: context.tt.titleSmall)
              : AppCard(
                  key: ValueKey(sel.id),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      CircleAvatar(backgroundColor: sel.color, radius: 10),
                      gap12,
                      Expanded(child: Text(context.tr('body_${sel.id}'), style: context.tt.titleLarge)),
                      SpeakButton('${context.tr('body_${sel.id}')}. ${context.tr('body_${sel.id}_what')}', small: true),
                    ]),
                    gap8,
                    Text(context.tr('body_${sel.id}_what'), style: context.tt.bodyLarge),
                    gap8,
                    Text(context.tr('body_${sel.id}_check'), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                    gap12,
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: () => openScreening(context, sel.module),
                      icon: const Icon(Icons.health_and_safety_rounded),
                      label: Text(context.tr('body_check_now')),
                    ),
                  ]),
                ),
        ),
      ]),
    );
  }
}

class _BodyPainter extends CustomPainter {
  _BodyPainter({required this.angle, this.selected});
  final double angle;
  final Organ? selected;

  static const _h = 360.0;

  /// Projects a body-space point to the screen: rotation round the vertical axis plus a little perspective.
  static ({Offset p, double depth, double scale}) project(double x, double y, double z, Size s, double angle) {
    final w = 92.0;
    final rx = x * math.cos(angle) + z * math.sin(angle);
    final rz = -x * math.sin(angle) + z * math.cos(angle);
    final persp = 1 + rz * 0.12;
    return (p: Offset(s.width / 2 + rx * w * persp, 10 + y * _h), depth: rz, scale: persp);
  }

  static Organ? hitTest(Offset at, Size s, double angle) {
    Organ? best;
    var bestD = double.infinity;
    for (final o in organs) {
      final pr = project(o.x, o.y, o.z, s, angle);
      final d = (pr.p - at).distance;
      final r = o.r * 92 * pr.scale + 14;
      if (d < r && d < bestD) {
        best = o;
        bestD = d;
      }
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size s) {
    final cx = s.width / 2;
    final turn = math.cos(angle).abs(); // 1 = facing, 0 = side view
    final bodyW = 0.55 + 0.45 * turn;
    final skin = Paint()..color = const Color(0xFF0E7C86).withValues(alpha: 0.10);
    final edge = Paint()
      ..color = const Color(0xFF0E7C86).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // floor shadow
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, 10 + _h * 0.99), width: 130 * bodyW, height: 14), Paint()..color = Colors.black12);
    // body as a glassy outline
    final body = Path()
      ..addOval(Rect.fromCenter(center: Offset(cx, 10 + _h * 0.08), width: 62 * (0.8 + 0.2 * turn), height: 70))
      ..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, 10 + _h * 0.42), width: 150 * bodyW, height: _h * 0.5), const Radius.circular(46)))
      ..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx - 30 * bodyW, 10 + _h * 0.83), width: 40 * bodyW, height: _h * 0.3), const Radius.circular(20)))
      ..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx + 30 * bodyW, 10 + _h * 0.83), width: 40 * bodyW, height: _h * 0.3), const Radius.circular(20)));
    canvas.drawPath(body, skin);
    canvas.drawPath(body, edge);
    // arms (hidden behind the body from the side)
    if (turn > 0.3) {
      final arm = Paint()
        ..color = const Color(0xFF0E7C86).withValues(alpha: 0.12 * turn)
        ..strokeWidth = 30 * turn
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx - 88 * bodyW, 10 + _h * 0.22), Offset(cx - 104 * bodyW, 10 + _h * 0.55), arm);
      canvas.drawLine(Offset(cx + 88 * bodyW, 10 + _h * 0.22), Offset(cx + 104 * bodyW, 10 + _h * 0.55), arm);
    }
    // scan line for a "3D scanner" feel
    final scanY = 10 + _h * ((angle * 0.35) % 1.0);
    canvas.drawRect(Rect.fromLTWH(cx - 110, scanY, 220, 2), Paint()..color = const Color(0xFF00BFA5).withValues(alpha: 0.35));

    // organs, far ones first
    final sorted = [...organs]..sort((a, b) => project(a.x, a.y, a.z, s, angle).depth.compareTo(project(b.x, b.y, b.z, s, angle).depth));
    for (final o in sorted) {
      final pr = project(o.x, o.y, o.z, s, angle);
      final r = o.r * 92 * pr.scale;
      final front = pr.depth > -0.2;
      final isSel = selected == o;
      final paint = Paint()
        ..shader = RadialGradient(colors: [Color.lerp(o.color, Colors.white, 0.45)!, o.color])
            .createShader(Rect.fromCircle(center: pr.p - Offset(r * 0.3, r * 0.3), radius: r * 1.4));
      canvas.saveLayer(Rect.fromCircle(center: pr.p, radius: r * 2), Paint()..color = Colors.white.withValues(alpha: front ? 1 : 0.4));
      if (o.id == 'lungs') {
        // two lobes
        canvas.drawOval(Rect.fromCenter(center: pr.p + Offset(-r * 0.45 * turn.clamp(0.3, 1.0), 0), width: r * 0.8, height: r * 1.3), paint);
        canvas.drawOval(Rect.fromCenter(center: pr.p + Offset(r * 0.45 * turn.clamp(0.3, 1.0), 0), width: r * 0.8, height: r * 1.3), paint);
      } else if (o.id == 'blood') {
        // a blood drop on the arm
        final drop = Path()
          ..moveTo(pr.p.dx, pr.p.dy - r * 1.3)
          ..quadraticBezierTo(pr.p.dx + r, pr.p.dy, pr.p.dx, pr.p.dy + r * 0.8)
          ..quadraticBezierTo(pr.p.dx - r, pr.p.dy, pr.p.dx, pr.p.dy - r * 1.3);
        canvas.drawPath(drop, paint);
      } else {
        canvas.drawOval(Rect.fromCenter(center: pr.p, width: r * 2 * (o.id == 'pancreas' ? 1.6 : 1), height: r * 2 * (o.id == 'pancreas' ? 0.6 : 1)), paint);
      }
      if (isSel) {
        canvas.drawCircle(pr.p, r + 8, Paint()
          ..color = o.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _BodyPainter o) => o.angle != angle || o.selected != selected;
}
