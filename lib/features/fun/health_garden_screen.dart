import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// What the person did on one day, used to choose the flower.
enum GardenKind { none, sugar, bp, other, checkin, walk }

class GardenDay {
  GardenDay(this.day, this.kind, this.count);
  final DateTime day;
  final GardenKind kind;
  final int count;
}

/// The last 28 days: one plant per day. Active days grow a flower whose colour shows what was done;
/// missed days only droop (a forgiving design - plants never die).
List<GardenDay> gardenDays(AppState s, {int days = 28}) {
  final pid = s.activeProfileId;
  final today = DateTime.now();
  final start = DateTime(today.year, today.month, today.day).subtract(Duration(days: days - 1));
  final kinds = <int, Map<GardenKind, int>>{};
  void add(DateTime t, GardenKind k) {
    final d = DateTime(t.year, t.month, t.day).difference(start).inDays;
    if (d < 0 || d >= days) return;
    (kinds[d] ??= {})[k] = (kinds[d]![k] ?? 0) + 1;
  }

  for (final r in s.results.where((r) => r.profileId == pid)) {
    add(r.time, switch (r.module) { Module.diabetes => GardenKind.sugar, Module.bp => GardenKind.bp, _ => GardenKind.other });
  }
  for (final r in s.readings.where((r) => r.profileId == pid && r.source != DataSource.device)) {
    add(r.time, r.type == 'glucose' ? GardenKind.sugar : (r.type == 'bp' ? GardenKind.bp : GardenKind.other));
  }
  for (final d in s.diary.where((d) => d.profileId == pid)) {
    add(d.time, d.kind == 'walk' ? GardenKind.walk : (d.kind == 'checkin' ? GardenKind.checkin : GardenKind.other));
  }
  return [
    for (var i = 0; i < days; i++)
      () {
        final m = kinds[i];
        if (m == null || m.isEmpty) return GardenDay(start.add(Duration(days: i)), GardenKind.none, 0);
        final top = m.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
        return GardenDay(start.add(Duration(days: i)), top, m.values.reduce((a, b) => a + b));
      }(),
  ];
}

Color gardenColor(GardenKind k) => switch (k) {
      GardenKind.sugar => const Color(0xFF7C5CD6),
      GardenKind.bp => const Color(0xFFE0565B),
      GardenKind.other => const Color(0xFF2B7BB9),
      GardenKind.checkin => const Color(0xFFF6B93B),
      GardenKind.walk => const Color(0xFF2F9E5B),
      GardenKind.none => const Color(0xFF9AA5B1),
    };

/// Health garden: a plant for every day, a tree that grows with active days, gently swaying.
class HealthGardenScreen extends StatefulWidget {
  const HealthGardenScreen({super.key});
  @override
  State<HealthGardenScreen> createState() => _HealthGardenScreenState();
}

class _HealthGardenScreenState extends State<HealthGardenScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
  GardenDay? _picked;

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final days = gardenDays(s);
    final active = days.where((d) => d.kind != GardenKind.none).length;
    final stage = (active / 4).floor().clamp(0, 6);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('garden_title'))),
      body: PageBody(maxWidth: 760, children: [
        Text(context.tr('garden_sub', {'n': active}), style: context.tt.titleMedium, textAlign: TextAlign.center),
        gap12,
        AspectRatio(
          aspectRatio: 1.15,
          child: LayoutBuilder(builder: (context, box) {
            return GestureDetector(
              onTapDown: (d) {
                final i = _GardenPainter.hit(d.localPosition, box.biggest, days.length);
                setState(() => _picked = i == null ? null : days[i]);
              },
              child: AnimatedBuilder(
                animation: _sway,
                builder: (_, __) => CustomPaint(
                  size: box.biggest,
                  painter: _GardenPainter(days, stage, _sway.value, context.isDark),
                ),
              ),
            );
          }),
        ),
        gap12,
        if (_picked != null)
          AppCard(
            child: Row(children: [
              Icon(Icons.local_florist_rounded, color: gardenColor(_picked!.kind)),
              gap12,
              Expanded(
                child: Text(
                  '${fmtDate(_picked!.day)} - ${context.tr('garden_kind_${_picked!.kind.name}')}${_picked!.count > 1 ? ' (${_picked!.count})' : ''}',
                  style: context.tt.bodyLarge,
                ),
              ),
            ]),
          ),
        gap12,
        Wrap(spacing: 14, runSpacing: 8, alignment: WrapAlignment.center, children: [
          for (final k in GardenKind.values)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(k == GardenKind.none ? Icons.grass_rounded : Icons.local_florist_rounded, size: 18, color: gardenColor(k)),
              const SizedBox(width: 4),
              Text(context.tr('garden_kind_${k.name}'), style: context.tt.bodySmall),
            ]),
        ]),
        gap16,
        InfoBanner(text: context.tr('garden_tree', {'stage': stage}), icon: Icons.park_rounded, color: AppColors.green),
        gap8,
        InfoBanner(text: context.tr('garden_forgiving'), icon: Icons.favorite_outline_rounded),
      ]),
    );
  }
}

class _GardenPainter extends CustomPainter {
  _GardenPainter(this.days, this.stage, this.t, this.dark);
  final List<GardenDay> days;
  final int stage;
  final double t;
  final bool dark;

  static const cols = 7;

  static Offset _spot(int i, Size s) {
    final rows = 4;
    final r = i ~/ cols, c = i % cols;
    final x = s.width * (0.08 + 0.84 * (c + 0.5) / cols);
    final y = s.height * (0.58 + 0.38 * (r + 0.5) / rows);
    return Offset(x, y);
  }

  static int? hit(Offset p, Size s, int n) {
    for (var i = 0; i < n; i++) {
      if ((_spot(i, s) - p).distance < s.width / cols / 2) return i;
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size s) {
    // sky and sun
    final sky = Rect.fromLTWH(0, 0, s.width, s.height * 0.6);
    canvas.drawRRect(
      RRect.fromRectAndCorners(sky, topLeft: const Radius.circular(22), topRight: const Radius.circular(22)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark ? const [Color(0xFF0B2545), Color(0xFF1B3A5C)] : const [Color(0xFFBDE6F1), Color(0xFFE8F7FA)],
        ).createShader(sky),
    );
    canvas.drawCircle(Offset(s.width * 0.85, s.height * 0.12), s.width * 0.06,
        Paint()..color = dark ? const Color(0xFFE9E3C6) : const Color(0xFFF6C344));
    // ground
    final ground = Rect.fromLTWH(0, s.height * 0.55, s.width, s.height * 0.45);
    canvas.drawRRect(
      RRect.fromRectAndCorners(ground, bottomLeft: const Radius.circular(22), bottomRight: const Radius.circular(22)),
      Paint()..color = dark ? const Color(0xFF24452F) : const Color(0xFFA7D98B),
    );
    // the tree grows with active days
    _tree(canvas, Offset(s.width * 0.5, s.height * 0.56), s.height * 0.5);
    // one plant per day
    for (var i = 0; i < days.length; i++) {
      _plant(canvas, _spot(i, s), s.width / cols * 0.5, days[i], i == days.length - 1, i);
    }
  }

  void _tree(Canvas canvas, Offset base, double maxH) {
    final h = maxH * (0.25 + 0.12 * stage);
    final trunk = Paint()
      ..color = const Color(0xFF8B5E3C)
      ..strokeWidth = 6 + stage * 1.5
      ..strokeCap = StrokeCap.round;
    final sway = math.sin(t * 2 * math.pi) * 2;
    final top = base + Offset(sway, -h);
    canvas.drawLine(base, top, trunk);
    final leaves = Paint()..color = const Color(0xFF2F9E5B);
    final r = 14.0 + stage * 9;
    canvas.drawCircle(top, r, leaves);
    canvas.drawCircle(top + Offset(-r * 0.7, r * 0.35), r * 0.75, leaves);
    canvas.drawCircle(top + Offset(r * 0.7, r * 0.35), r * 0.75, leaves);
    if (stage >= 4) {
      // fruit on a well-grown tree
      final fruit = Paint()..color = const Color(0xFFE0565B);
      for (var k = 0; k < stage; k++) {
        final a = k / stage * 2 * math.pi;
        canvas.drawCircle(top + Offset(math.cos(a) * r * 0.75, math.sin(a) * r * 0.55), 4, fruit);
      }
    }
  }

  void _plant(Canvas canvas, Offset p, double size, GardenDay d, bool today, int i) {
    final swayA = math.sin(t * 2 * math.pi + i * 0.7) * 0.08;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(swayA);
    final stem = Paint()
      ..color = const Color(0xFF3B7D3B)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    if (d.kind == GardenKind.none) {
      // a small drooping sprout - it will grow again
      final path = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(0, -size * 0.45, size * 0.3, -size * 0.35);
      canvas.drawPath(path, stem..style = PaintingStyle.stroke);
      canvas.drawCircle(Offset(size * 0.32, -size * 0.33), size * 0.09, Paint()..color = const Color(0xFF7FA36B));
    } else {
      final h = size * (0.7 + math.min(d.count, 4) * 0.08);
      canvas.drawLine(Offset.zero, Offset(0, -h), stem);
      canvas.drawOval(Rect.fromCenter(center: Offset(-size * 0.15, -h * 0.45), width: size * 0.3, height: size * 0.14), Paint()..color = const Color(0xFF4CAF50));
      final c = gardenColor(d.kind);
      final petal = Paint()..color = c;
      for (var k = 0; k < 6; k++) {
        final a = k * math.pi / 3;
        canvas.drawCircle(Offset(0, -h) + Offset(math.cos(a), math.sin(a)) * size * 0.16, size * 0.13, petal);
      }
      canvas.drawCircle(Offset(0, -h), size * 0.1, Paint()..color = const Color(0xFFFFE08A));
    }
    if (today) {
      canvas.drawCircle(Offset(0, -size * 0.5), size * 0.62,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white.withValues(alpha: 0.4 + 0.4 * math.sin(t * 2 * math.pi).abs()));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GardenPainter o) => o.t != t || o.days != days || o.stage != stage || o.dark != dark;
}
