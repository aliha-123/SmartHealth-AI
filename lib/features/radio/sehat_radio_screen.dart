import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/services/voice_clips.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/dr_sehat.dart';
import '../../widgets/ui.dart';

/// Sehat Radio: one short health tip from Dr. Sehat each day, in his recorded voice
/// (Microsoft neural voice clips; the phone's voice if a clip is missing). Works offline.
class SehatRadioScreen extends StatefulWidget {
  const SehatRadioScreen({super.key});
  static const episodes = 14;

  /// Today's episode, the same for everyone on the same day.
  static int today([DateTime? now]) {
    final d = now ?? DateTime.now();
    final day = d.difference(DateTime(d.year)).inDays;
    return day % episodes + 1;
  }

  @override
  State<SehatRadioScreen> createState() => _SehatRadioScreenState();
}

class _SehatRadioScreenState extends State<SehatRadioScreen> {
  int? _playing;
  late int _shown = SehatRadioScreen.today();

  Future<void> _play(int n) async {
    if (_playing == n) return _stop();
    setState(() {
      _playing = n;
      _shown = n;
    });
    final text = '${context.tr('radio_t_$n')}. ${context.tr('radio_$n')}';
    await VoiceClips.instance.say('radio_$n', text, context.lang);
    if (mounted && _playing == n) setState(() => _playing = null);
  }

  Future<void> _stop() async {
    setState(() => _playing = null);
    await VoiceClips.instance.stop();
  }

  @override
  void dispose() {
    VoiceClips.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = SehatRadioScreen.today();
    final n = _shown;
    final on = _playing == n;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('radio_title'))),
      body: SafeArea(
        child: PageBody(maxWidth: 640, children: [
          AppCard(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: context.isDark ? [const Color(0xFF1B2A4A), const Color(0xFF0E5C64)] : [const Color(0xFF3B2F7A), AppColors.teal],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.radio_rounded, color: Colors.white70),
                gap8,
                Expanded(
                  child: Text(
                    n == today ? context.tr('radio_today') : context.tr('radio_ep', {'n': n}),
                    style: context.tt.labelLarge?.copyWith(color: Colors.white70),
                  ),
                ),
                if (on) const _OnAir(),
              ]),
              gap12,
              Center(child: AnimatedDrSehat(size: 130, talking: on, aiEffects: on)),
              gap12,
              Text(context.tr('radio_t_$n'), textAlign: TextAlign.center, style: context.tt.titleLarge?.copyWith(color: Colors.white)),
              gap8,
              Text(context.tr('radio_$n'), textAlign: TextAlign.center, style: context.tt.bodyLarge?.copyWith(color: Colors.white, height: 1.5)),
              gap16,
              Center(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF3B2F7A),
                    minimumSize: const Size(200, 60),
                    textStyle: context.tt.titleMedium,
                  ),
                  onPressed: () => _play(n),
                  icon: Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 30),
                  label: Text(context.tr(on ? 'radio_stop' : 'radio_play')),
                ),
              ),
            ]),
          ),
          SectionHeader(context.tr('radio_all')),
          for (var i = 0; i < SehatRadioScreen.episodes; i++) _episode(context, (today - 1 + i) % SehatRadioScreen.episodes + 1, today),
          gap16,
          InfoBanner(text: context.tr('radio_note')),
        ]),
      ),
    );
  }

  Widget _episode(BuildContext context, int n, int today) {
    final on = _playing == n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        border: n == _shown ? context.cs.primary : null,
        onTap: () => setState(() => _shown = n),
        child: Row(children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: context.cs.primary.withValues(alpha: 0.12),
            child: Text('$n', style: context.tt.titleSmall?.copyWith(color: context.cs.primary)),
          ),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('radio_t_$n'), style: context.tt.titleSmall),
              if (n == today) Text(context.tr('radio_today'), style: context.tt.bodySmall?.copyWith(color: context.cs.primary)),
            ]),
          ),
          IconButton.filledTonal(
            onPressed: () => _play(n),
            icon: Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded),
            tooltip: context.tr(on ? 'radio_stop' : 'radio_play'),
          ),
        ]),
      ),
    );
  }
}

/// Small blinking "on air" dot while a tip plays.
class _OnAir extends StatefulWidget {
  const _OnAir();
  @override
  State<_OnAir> createState() => _OnAirState();
}

class _OnAirState extends State<_OnAir> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.3, end: 1.0).animate(_c),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(20)),
          child: const Text('ON AIR', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
        ),
      );
}

/// Home card: today's Sehat Radio tip, one tap to listen.
class SehatRadioCard extends StatelessWidget {
  const SehatRadioCard({super.key});
  @override
  Widget build(BuildContext context) {
    final n = SehatRadioScreen.today();
    return AppCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SehatRadioScreen())),
      child: Row(children: [
        const IconBubble(Icons.radio_rounded, color: Color(0xFF3B2F7A)),
        gap12,
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${context.tr('radio_title')} · ${context.tr('radio_today')}', style: context.tt.labelMedium?.copyWith(color: context.cs.primary)),
            Text(context.tr('radio_t_$n'), style: context.tt.titleSmall),
          ]),
        ),
        const Icon(Icons.play_circle_fill_rounded, size: 36, color: Color(0xFF3B2F7A)),
      ]),
    );
  }
}
