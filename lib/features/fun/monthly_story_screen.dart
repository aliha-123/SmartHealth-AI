import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_reveal.dart';
import 'health_garden_screen.dart';

/// One slide of the monthly story.
class StorySlide {
  const StorySlide(this.icon, this.color, this.titleKey, this.bodyKey, [this.args = const {}, this.big]);
  final IconData icon;
  final Color color;
  final String titleKey;
  final String bodyKey;
  final Map<String, Object> args;
  final String? big;
}

double? _avg(Iterable<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

/// Builds the last 30 days into 4-7 slides from the person's own data.
List<StorySlide> buildMonthlyStory(AppState s, String pid) {
  final now = DateTime.now();
  final from = now.subtract(const Duration(days: 30));
  final prevFrom = now.subtract(const Duration(days: 60));
  bool inMonth(DateTime t) => t.isAfter(from);
  bool inPrev(DateTime t) => t.isAfter(prevFrom) && !t.isAfter(from);
  final rs = s.readings.where((r) => r.profileId == pid).toList();
  final checks = s.results.where((r) => r.profileId == pid && inMonth(r.time)).toList();
  final slides = <StorySlide>[];

  final active = gardenDays(s).where((d) => d.kind != GardenKind.none).length;
  slides.add(StorySlide(Icons.auto_stories_rounded, AppColors.teal, 'st_intro_title', 'st_intro_body', {'n': active}, '$active'));

  if (checks.isNotEmpty) {
    slides.add(StorySlide(Icons.health_and_safety_rounded, const Color(0xFF2B7BB9), 'st_checks_title', 'st_checks_body', {'n': checks.length}, '${checks.length}'));
  }

  final gNow = _avg(rs.where((r) => r.type == 'glucose' && r.tag == 'fasting' && inMonth(r.time)).map((r) => r.value));
  final gPrev = _avg(rs.where((r) => r.type == 'glucose' && r.tag == 'fasting' && inPrev(r.time)).map((r) => r.value));
  if (gNow != null) {
    final better = gPrev != null && gNow < gPrev - 2;
    final worse = gPrev != null && gNow > gPrev + 2;
    slides.add(StorySlide(Icons.water_drop_rounded, AppColors.module[Module.diabetes]!, 'st_sugar_title',
        better ? 'st_sugar_better' : (worse ? 'st_sugar_worse' : 'st_sugar_same'),
        {'v': gNow.round(), 'd': gPrev == null ? 0 : (gNow - gPrev).abs().round()}, '${gNow.round()}'));
  }

  final bpNow = rs.where((r) => r.type == 'bp' && inMonth(r.time)).toList();
  if (bpNow.isNotEmpty) {
    final sys = _avg(bpNow.map((r) => r.value))!.round();
    final dia = _avg(bpNow.map((r) => r.value2 ?? 0))!.round();
    slides.add(StorySlide(Icons.speed_rounded, AppColors.module[Module.bp]!, 'st_bp_title', sys < 130 && dia < 85 ? 'st_bp_good' : 'st_bp_watch', {'v': '$sys/$dia'}, '$sys/$dia'));
  }

  final steps = rs.where((r) => r.type == 'steps' && inMonth(r.time)).map((r) => r.value);
  final walks = s.diary.where((d) => d.profileId == pid && d.kind == 'walk' && inMonth(d.time)).length;
  if (steps.isNotEmpty || walks > 0) {
    final avg = steps.isEmpty ? null : _avg(steps)!.round();
    slides.add(StorySlide(Icons.directions_walk_rounded, AppColors.green, 'st_move_title', avg == null ? 'st_move_walks' : 'st_move_steps',
        {'n': avg ?? walks, 'w': walks}, '${avg ?? walks}'));
  }

  final best = gardenDays(s).where((d) => d.kind != GardenKind.none).length >= 20 ? 'st_badge_gold' : (active >= 10 ? 'st_badge_silver' : 'st_badge_start');
  slides.add(StorySlide(Icons.emoji_events_rounded, const Color(0xFFF6A821), 'st_badge_title', best));
  slides.add(const StorySlide(Icons.flag_rounded, Color(0xFF6C4CD8), 'st_goal_title', 'st_goal_body'));
  return slides;
}

/// Monthly health story: full-screen slides that play by themselves, like a phone "story", with
/// Dr. Sehat reading each one. Tap right for next, left for back, hold to pause.
class MonthlyStoryScreen extends StatefulWidget {
  const MonthlyStoryScreen({super.key});
  @override
  State<MonthlyStoryScreen> createState() => _MonthlyStoryScreenState();
}

class _MonthlyStoryScreenState extends State<MonthlyStoryScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _bar = AnimationController(vsync: this, duration: const Duration(seconds: 7))
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed) _go(1);
    });
  List<StorySlide> _slides = const [];
  int _i = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_slides.isEmpty) {
      final s = context.read<AppState>();
      _slides = buildMonthlyStory(s, s.activeProfileId!);
      WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    }
  }

  void _play() {
    if (!mounted) return;
    _bar.forward(from: 0);
    final sl = _slides[_i];
    if (context.read<AppState>().voiceGuide) {
      TtsService.instance.speak('${context.tr(sl.titleKey, sl.args)}. ${context.tr(sl.bodyKey, sl.args)}', context.lang);
    }
  }

  void _go(int d) {
    final n = _i + d;
    if (n >= _slides.length) {
      Navigator.maybePop(context);
      return;
    }
    if (n < 0) return;
    setState(() => _i = n);
    _play();
  }

  @override
  void dispose() {
    _bar.dispose();
    TtsService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sl = _slides[_i];
    return Scaffold(
      backgroundColor: sl.color,
      body: GestureDetector(
        onTapUp: (d) => _go(d.localPosition.dx > MediaQuery.sizeOf(context).width / 3 ? 1 : -1),
        onLongPressStart: (_) => _bar.stop(),
        onLongPressEnd: (_) => _bar.forward(),
        child: Stack(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [sl.color, Color.lerp(sl.color, Colors.black, 0.35)!]),
            ),
          ),
          if (sl.icon == Icons.emoji_events_rounded) const Positioned.fill(child: ConfettiOverlay()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              child: Column(children: [
                Row(children: [
                  for (var k = 0; k < _slides.length; k++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: AnimatedBuilder(
                            animation: _bar,
                            builder: (_, __) => LinearProgressIndicator(
                              value: k < _i ? 1 : (k == _i ? _bar.value : 0),
                              minHeight: 4,
                              color: Colors.white,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close_rounded, color: Colors.white)),
                ),
                const Spacer(),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 450),
                  transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: c)),
                  child: Column(key: ValueKey(_i), children: [
                    Icon(sl.icon, size: 72, color: Colors.white),
                    gap16,
                    if (sl.big != null)
                      Text(sl.big!, style: const TextStyle(fontFamily: 'Poppins', fontSize: 64, fontWeight: FontWeight.w800, color: Colors.white)),
                    Text(context.tr(sl.titleKey, sl.args), textAlign: TextAlign.center, style: context.tt.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                    gap12,
                    Text(context.tr(sl.bodyKey, sl.args), textAlign: TextAlign.center, style: context.tt.titleMedium?.copyWith(color: Colors.white.withValues(alpha: 0.92))),
                  ]),
                ),
                const Spacer(),
                Row(children: [
                  const DrSehat(size: 48, wave: true),
                  gap12,
                  Expanded(child: Text(context.tr('st_tap_hint'), style: const TextStyle(color: Colors.white70))),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
