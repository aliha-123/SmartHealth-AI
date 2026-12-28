import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// "AI is checking..." moment shown before a fresh result: Dr. Sehat with the AI scan ring and
/// three steps ticking off (answers, AI model, safety rules). Calls [onDone] after about 2.2 s.
class RevealView extends StatefulWidget {
  const RevealView({super.key, required this.color, required this.onDone});
  final Color color;
  final VoidCallback onDone;
  @override
  State<RevealView> createState() => _RevealViewState();
}

class _RevealViewState extends State<RevealView> {
  int _ticks = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 550), (t) {
      if (!mounted) return;
      if (_ticks >= 3) {
        t.cancel();
        widget.onDone();
      } else {
        setState(() => _ticks++);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const steps = ['reveal_answers', 'reveal_model', 'reveal_safety'];
    return GestureDetector(
      onTap: widget.onDone,
      child: Container(
        color: context.cs.surface,
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const AnimatedDrSehat(size: 120, aiEffects: true, mood: DrMood.neutral),
          gap16,
          Text(context.tr('reveal_title'), style: context.tt.titleLarge),
          gap16,
          for (var i = 0; i < steps.length; i++)
            AnimatedOpacity(
              opacity: _ticks > i ? 1 : 0.35,
              duration: const Duration(milliseconds: 250),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: _ticks > i
                        ? Icon(Icons.check_circle_rounded, key: const ValueKey(1), color: widget.color)
                        : SizedBox(key: const ValueKey(0), width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: widget.color)),
                  ),
                  gap12,
                  Text(context.tr(steps[i]), style: context.tt.bodyLarge),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Falling confetti for a good (green, low-risk) result. Ignores taps and removes itself.
class ConfettiOverlay extends StatefulWidget {
  const ConfettiOverlay({super.key});
  @override
  State<ConfettiOverlay> createState() => _ConfettiOverlayState();
}

class _ConfettiOverlayState extends State<ConfettiOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => _c.isCompleted ? const SizedBox.shrink() : CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_c.value)),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;
  static const _colors = [AppColors.teal, AppColors.green, Color(0xFFF6C344), Color(0xFF7C5CD6), Color(0xFFE0565B), Color(0xFF2B7BB9)];

  @override
  void paint(Canvas canvas, Size s) {
    final rnd = math.Random(3);
    final fade = t > 0.75 ? (1 - t) / 0.25 : 1.0;
    for (var i = 0; i < 90; i++) {
      final x0 = rnd.nextDouble() * s.width;
      final delay = rnd.nextDouble() * 0.3;
      final speed = 0.7 + rnd.nextDouble() * 0.6;
      final p = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final y = -20 + p * speed * (s.height + 40);
      final x = x0 + math.sin(p * 10 + i) * 24;
      final angle = p * 12 + i;
      final paint = Paint()..color = _colors[i % _colors.length].withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      if (i.isEven) {
        canvas.drawRect(const Rect.fromLTWH(-4, -2.5, 8, 5), paint);
      } else {
        canvas.drawCircle(Offset.zero, 3.2, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.t != t;
}

/// Dr. Sehat's face for a result: happy (green, low score), neutral (keep watch), concerned (see doctor / urgent).
DrMood moodFor(Triage t, int score) => switch (t) {
      Triage.red || Triage.yellow => DrMood.concerned,
      Triage.green => score >= 40 ? DrMood.neutral : DrMood.happy,
    };
