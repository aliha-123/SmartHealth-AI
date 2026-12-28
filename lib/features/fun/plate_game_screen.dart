import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_reveal.dart';

/// A food in the game: group, how fast it raises sugar (rough glycaemic load per portion, 0-7)
/// and how salty it is (0-4). Educational estimates, not exact nutrition values.
class PlateFood {
  const PlateFood(this.id, this.group, this.icon, this.sugar, this.salt);
  final String id;
  final String group; // veg | protein | carb | extra
  final IconData icon;
  final double sugar;
  final double salt;
}

const plateFoods = [
  PlateFood('salad', 'veg', Icons.eco_rounded, 0.3, 0),
  PlateFood('mixed_sabzi', 'veg', Icons.grass_rounded, 0.6, 1),
  PlateFood('palak', 'veg', Icons.spa_rounded, 0.4, 1),
  PlateFood('bhindi', 'veg', Icons.energy_savings_leaf_rounded, 0.5, 1),
  PlateFood('daal', 'protein', Icons.soup_kitchen_rounded, 1.2, 1),
  PlateFood('chana', 'protein', Icons.circle_rounded, 1.3, 1),
  PlateFood('egg', 'protein', Icons.egg_rounded, 0.1, 0.5),
  PlateFood('chicken_curry', 'protein', Icons.set_meal_rounded, 0.4, 1.5),
  PlateFood('yogurt', 'protein', Icons.icecream_rounded, 0.8, 0.5),
  PlateFood('roti_whole', 'carb', Icons.bakery_dining_rounded, 2.2, 0.5),
  PlateFood('rice_white', 'carb', Icons.rice_bowl_rounded, 4.0, 0.3),
  PlateFood('naan', 'carb', Icons.breakfast_dining_rounded, 4.0, 1),
  PlateFood('paratha', 'carb', Icons.lunch_dining_rounded, 3.8, 1.5),
  PlateFood('guava', 'extra', Icons.local_grocery_store_rounded, 1.0, 0),
  PlateFood('achar', 'extra', Icons.local_dining_rounded, 0.1, 4),
  PlateFood('samosa_pakora', 'extra', Icons.fastfood_rounded, 3.5, 3),
  PlateFood('mithai', 'extra', Icons.cake_rounded, 6.0, 0.3),
  PlateFood('soft_drink', 'extra', Icons.local_drink_rounded, 7.0, 0.3),
];

/// Build your plate: tap or drag foods onto the plate; the sugar and salt meters move live and
/// Dr. Sehat says what to change, following the healthy plate (half vegetables, a quarter protein,
/// a quarter roti or rice).
class PlateGameScreen extends StatefulWidget {
  const PlateGameScreen({super.key});
  @override
  State<PlateGameScreen> createState() => _PlateGameScreenState();
}

class _PlateGameScreenState extends State<PlateGameScreen> {
  final List<PlateFood> _plate = [];
  bool _celebrated = false;

  double get _sugar => _plate.fold(0.0, (a, f) => a + f.sugar);
  double get _salt => _plate.fold(0.0, (a, f) => a + f.salt);
  int _count(String g) => _plate.where((f) => f.group == g).length;
  bool get _sweet => _plate.any((f) => f.id == 'mithai' || f.id == 'soft_drink');

  /// The first problem to fix (or 'plate_perfect').
  String get _verdict {
    if (_plate.isEmpty) return 'plate_start';
    if (_sweet) return 'plate_tip_sweet';
    if (_count('carb') > 2) return 'plate_tip_carbs';
    if (_salt >= 5) return 'plate_tip_salt';
    if (_count('veg') < 2) return 'plate_tip_veg';
    if (_count('protein') == 0) return 'plate_tip_protein';
    if (_count('carb') == 0) return 'plate_tip_need_carb';
    return 'plate_perfect';
  }

  void _add(PlateFood f) {
    if (_plate.length >= 8) return;
    setState(() => _plate.add(f));
    _afterChange();
  }

  void _remove(int i) {
    setState(() => _plate.removeAt(i));
    _afterChange();
  }

  void _afterChange() {
    final v = _verdict;
    if (v == 'plate_perfect' && !_celebrated) {
      _celebrated = true;
      TtsService.instance.speak(context.tr(v), context.lang);
    } else if (v != 'plate_perfect') {
      _celebrated = false;
    }
  }

  @override
  void dispose() {
    TtsService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _verdict;
    final perfect = v == 'plate_perfect';
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('plate_title'))),
      body: Stack(children: [
        PageBody(maxWidth: 820, children: [
          Text(context.tr('plate_how'), style: context.tt.bodyMedium, textAlign: TextAlign.center),
          gap12,
          // the plate (drop target)
          DragTarget<PlateFood>(
            onAcceptWithDetails: (d) => _add(d.data),
            builder: (context, cand, _) => Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: cand.isNotEmpty ? AppColors.teal : const Color(0xFFD9E2EC), width: cand.isNotEmpty ? 6 : 10),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 18, offset: const Offset(0, 6))],
                ),
                child: Stack(alignment: Alignment.center, children: [
                  // faint guide: half vegetables, quarter protein, quarter roti/rice
                  CustomPaint(size: const Size(250, 250), painter: _PlateGuide()),
                  for (var i = 0; i < _plate.length; i++)
                    Transform.translate(
                      offset: Offset(math.cos(i / 8 * 2 * math.pi) * 78, math.sin(i / 8 * 2 * math.pi) * 78),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.elasticOut,
                        builder: (_, s, c) => Transform.scale(scale: s, child: c),
                        child: GestureDetector(
                          onTap: () => _remove(i),
                          child: _FoodBubble(food: _plate[i], size: 46),
                        ),
                      ),
                    ),
                  if (_plate.isEmpty) Icon(Icons.restaurant_rounded, size: 46, color: context.cs.outline),
                ]),
              ),
            ),
          ),
          gap12,
          _Meter(label: context.tr('plate_sugar'), value: (_sugar / 12).clamp(0.0, 1.0), color: const Color(0xFF7C5CD6)),
          gap8,
          _Meter(label: context.tr('plate_salt'), value: (_salt / 8).clamp(0.0, 1.0), color: const Color(0xFFE0565B)),
          gap12,
          AppCard(
            color: perfect ? AppColors.greenBg : null,
            child: Row(children: [
              AnimatedDrSehat(size: 64, mood: perfect ? DrMood.happy : (_plate.isEmpty ? DrMood.happy : DrMood.neutral)),
              gap12,
              Expanded(child: Text(context.tr(v), style: context.tt.titleSmall)),
              SpeakButton(context.tr(v), small: true),
            ]),
          ),
          gap16,
          for (final g in const ['veg', 'protein', 'carb', 'extra']) ...[
            Text(context.tr('plate_group_$g'), style: context.tt.titleSmall),
            gap8,
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final f in plateFoods.where((f) => f.group == g))
                Draggable<PlateFood>(
                  data: f,
                  feedback: Material(color: Colors.transparent, child: _FoodBubble(food: f, size: 56)),
                  childWhenDragging: Opacity(opacity: 0.4, child: _FoodChip(food: f, onTap: () {})),
                  child: _FoodChip(food: f, onTap: () => _add(f)),
                ),
            ]),
            gap12,
          ],
          TextButton.icon(onPressed: () => setState(_plate.clear), icon: const Icon(Icons.restart_alt_rounded), label: Text(context.tr('plate_clear'))),
        ]),
        if (perfect) const Positioned.fill(child: ConfettiOverlay()),
      ]),
    );
  }
}

Color _groupColor(String g) => switch (g) {
      'veg' => const Color(0xFF2F9E5B),
      'protein' => const Color(0xFFB7791F),
      'carb' => const Color(0xFF2B7BB9),
      _ => const Color(0xFFC2185B),
    };

class _FoodBubble extends StatelessWidget {
  const _FoodBubble({required this.food, required this.size});
  final PlateFood food;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: _groupColor(food.group).withValues(alpha: 0.15), shape: BoxShape.circle),
        child: Icon(food.icon, color: _groupColor(food.group), size: size * 0.55),
      );
}

class _FoodChip extends StatelessWidget {
  const _FoodChip({required this.food, required this.onTap});
  final PlateFood food;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ActionChip(
        avatar: Icon(food.icon, color: _groupColor(food.group), size: 20),
        label: Text(context.tr('food_${food.id}')),
        onPressed: onTap,
      );
}

class _Meter extends StatelessWidget {
  const _Meter({required this.label, required this.value, required this.color});
  final String label;
  final double value;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 120, child: Text(label, style: context.tt.labelLarge)),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: value),
            duration: const Duration(milliseconds: 400),
            builder: (_, v, __) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: v,
                minHeight: 14,
                color: v > 0.66 ? AppColors.red : (v > 0.4 ? AppColors.amber : color),
                backgroundColor: context.cs.surfaceContainerHigh,
              ),
            ),
          ),
        ),
      ]);
}

class _PlateGuide extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(rect, math.pi / 2, math.pi, true, Paint()..color = const Color(0xFF2F9E5B).withValues(alpha: 0.08));
    canvas.drawArc(rect, -math.pi / 2, math.pi / 2, true, Paint()..color = const Color(0xFFB7791F).withValues(alpha: 0.08));
    canvas.drawArc(rect, 0, math.pi / 2, true, Paint()..color = const Color(0xFF2B7BB9).withValues(alpha: 0.08));
    final line = Paint()
      ..color = const Color(0xFFD9E2EC)
      ..strokeWidth = 1.5;
    canvas.drawLine(c + Offset(0, -r), c + Offset(0, r), line);
    canvas.drawLine(c, c + Offset(r, 0), line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
