import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_reveal.dart';

/// One card: a statement and whether it is true. Myths reuse the chatbot's myth-buster answers.
class MythCard {
  const MythCard(this.id, this.isFact);
  final String id;
  final bool isFact;
  String get statementKey => 'mf_$id';
  String get explainKey => isFact ? 'mf_${id}_why' : 'kb_$id';
}

const mythCards = [
  MythCard('myth_karela', false),
  MythCard('fact_walk', true),
  MythCard('myth_honey', false),
  MythCard('fact_bp_silent', true),
  MythCard('myth_insulin', false),
  MythCard('fact_salt', true),
  MythCard('myth_bp_medicine', false),
  MythCard('fact_tea_iron', true),
  MythCard('myth_sugarfree', false),
  MythCard('fact_newborn_24h', true),
  MythCard('myth_sunlight', false),
  MythCard('myth_garlic', false),
  MythCard('fact_tb_free', true),
  MythCard('myth_cinnamon', false),
  MythCard('myth_ghee', false),
  MythCard('myth_jaundice_food', false),
  MythCard('myth_fasting', false),
];

/// Myth or Fact: swipe right for fact, left for myth (or tap the buttons). Dr. Sehat explains each answer.
class MythGameScreen extends StatefulWidget {
  const MythGameScreen({super.key});
  @override
  State<MythGameScreen> createState() => _MythGameScreenState();
}

class _MythGameScreenState extends State<MythGameScreen> {
  late final List<MythCard> _cards = [...mythCards]..shuffle(math.Random());
  int _i = 0;
  int _right = 0;
  bool? _answeredCorrect;
  Offset _drag = Offset.zero;

  MythCard get _card => _cards[_i];
  bool get _finished => _i >= _cards.length;

  void _answer(bool sayFact) {
    if (_answeredCorrect != null || _finished) return;
    final ok = sayFact == _card.isFact;
    HapticFeedback.mediumImpact();
    setState(() {
      _answeredCorrect = ok;
      _drag = Offset.zero;
      if (ok) _right++;
    });
    TtsService.instance.speak('${context.tr(ok ? 'mf_correct' : 'mf_wrong')} ${context.tr(_card.explainKey)}', context.lang);
  }

  void _next() {
    TtsService.instance.stop();
    setState(() {
      _i++;
      _answeredCorrect = null;
    });
  }

  @override
  void dispose() {
    TtsService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('mf_title'))),
      body: Stack(children: [
        PageBody(maxWidth: 560, children: _finished ? _end(context) : _play(context)),
        if (_finished && _right >= (_cards.length * 0.7)) const Positioned.fill(child: ConfettiOverlay()),
      ]),
    );
  }

  List<Widget> _play(BuildContext context) {
    final answered = _answeredCorrect != null;
    final tilt = _drag.dx / 600;
    final hint = _drag.dx.abs() > 30 ? (_drag.dx > 0 ? 'mf_fact' : 'mf_myth') : null;
    return [
      Row(children: [
        Text(context.tr('mf_progress', {'n': _i + 1, 't': _cards.length}), style: context.tt.labelLarge),
        const Spacer(),
        Icon(Icons.star_rounded, color: const Color(0xFFF6C344)),
        Text(' $_right', style: context.tt.titleMedium),
      ]),
      gap12,
      Text(context.tr('mf_how'), style: context.tt.bodySmall, textAlign: TextAlign.center),
      gap12,
      GestureDetector(
        onPanUpdate: answered ? null : (d) => setState(() => _drag += d.delta),
        onPanEnd: answered
            ? null
            : (_) {
                if (_drag.dx > 110) {
                  _answer(true);
                } else if (_drag.dx < -110) {
                  _answer(false);
                } else {
                  setState(() => _drag = Offset.zero);
                }
              },
        child: AnimatedContainer(
          duration: Duration(milliseconds: _drag == Offset.zero ? 250 : 0),
          transform: Matrix4.translationValues(_drag.dx, _drag.dy * 0.2, 0)..rotateZ(tilt),
          transformAlignment: Alignment.bottomCenter,
          child: AspectRatio(
            aspectRatio: 0.95,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: answered ? (_answeredCorrect! ? AppColors.greenBg : AppColors.amberBg) : context.cs.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: hint == 'mf_fact' ? AppColors.green : (hint == 'mf_myth' ? AppColors.red : context.cs.outline),
                  width: hint == null ? 1 : 3,
                ),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (hint != null && !answered)
                  Text(context.tr(hint), style: context.tt.headlineSmall?.copyWith(color: hint == 'mf_fact' ? AppColors.green : AppColors.red)),
                if (!answered) ...[
                  const Icon(Icons.psychology_alt_rounded, size: 54, color: AppColors.teal),
                  gap16,
                  Text(context.tr(_card.statementKey), style: context.tt.headlineSmall, textAlign: TextAlign.center),
                ] else ...[
                  AnimatedDrSehat(size: 84, mood: _answeredCorrect! ? DrMood.happy : DrMood.neutral),
                  gap8,
                  Text(context.tr(_answeredCorrect! ? 'mf_correct' : 'mf_wrong'),
                      style: context.tt.titleLarge?.copyWith(color: _answeredCorrect! ? AppColors.green : AppColors.amber)),
                  gap4,
                  Text(context.tr(_card.isFact ? 'mf_it_is_fact' : 'mf_it_is_myth'), style: context.tt.titleSmall),
                  gap12,
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(context.tr(_card.explainKey), style: context.tt.bodyLarge, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
      gap16,
      if (!answered)
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(56)),
              onPressed: () => _answer(false),
              icon: const Icon(Icons.close_rounded),
              label: Text(context.tr('mf_myth')),
            ),
          ),
          gap12,
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size.fromHeight(56)),
              onPressed: () => _answer(true),
              icon: const Icon(Icons.check_rounded),
              label: Text(context.tr('mf_fact')),
            ),
          ),
        ])
      else
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _next,
          icon: const Icon(Icons.arrow_forward_rounded),
          label: Text(context.tr(_i == _cards.length - 1 ? 'mf_see_score' : 'mf_next')),
        ),
    ];
  }

  List<Widget> _end(BuildContext context) {
    final good = _right >= _cards.length * 0.7;
    return [
      gap24,
      Center(child: AnimatedDrSehat(size: 130, wave: true, mood: good ? DrMood.happy : DrMood.neutral)),
      gap16,
      Text(context.tr('mf_score', {'n': _right, 't': _cards.length}), style: context.tt.headlineMedium, textAlign: TextAlign.center),
      gap8,
      Text(context.tr(good ? 'mf_great' : 'mf_try_again'), style: context.tt.bodyLarge, textAlign: TextAlign.center),
      gap24,
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: () => setState(() {
          _cards.shuffle(math.Random());
          _i = 0;
          _right = 0;
          _answeredCorrect = null;
        }),
        icon: const Icon(Icons.replay_rounded),
        label: Text(context.tr('mf_play_again')),
      ),
    ];
  }
}
