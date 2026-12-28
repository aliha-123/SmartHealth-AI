import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_clips.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../result/result_screen.dart';

/// Voice-only sugar check-up for people who cannot read: Dr. Sehat asks each yes/no question aloud,
/// listens for "haan" / "nahi" (or the user taps the big buttons), then runs the diabetes check.
/// Some phones need internet the first time for speech recognition; the buttons always work.
class VoiceCheckupScreen extends StatefulWidget {
  const VoiceCheckupScreen({super.key});
  static const questions = _questions;
  @override
  State<VoiceCheckupScreen> createState() => _VoiceCheckupScreenState();
}

const _questions = ['thirst', 'urination', 'weight_loss', 'blurred_vision', 'slow_healing', 'tired', 'tingling'];

/// Understands yes/no in English, Roman Urdu and Urdu script.
bool? parseYesNo(String words) {
  final w = ' ${words.toLowerCase().trim()} ';
  const yes = [' haan ', ' han ', ' haa ', ' ha ', ' ji ', ' jee ', ' yes ', ' yeah ', ' bilkul ', ' ہاں ', ' ہا ', ' جی ', ' بالکل '];
  const no = [' nahi ', ' nahin ', ' nai ', ' na ', ' no ', ' nope ', ' نہیں ', ' نہ ', ' نئیں '];
  // "ji nahi" means no, so check no first
  if (no.any(w.contains)) return false;
  if (yes.any(w.contains)) return true;
  return null;
}

class _VoiceCheckupScreenState extends State<VoiceCheckupScreen> {
  final _stt = SpeechToText();
  bool _sttReady = false;
  bool _listening = false;
  int _i = -1; // -1 = intro
  final _answers = <String>{};
  String _heard = '';
  bool _closed = false;

  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _initStt();
  }

  Future<void> _initStt() async {
    try {
      final ok = await _stt.initialize();
      if (mounted) setState(() => _sttReady = ok);
    } catch (_) {}
  }

  /// Started by a tap: browsers only allow sound after the user touches the page.
  bool _warming = false;

  Future<void> _start() async {
    setState(() {
      _started = true;
      _warming = true;
    });
    // load and connect the browser's voice first, or the first questions are silent
    await TtsService.instance.warmUp(context.lang);
    if (!mounted) return;
    setState(() => _warming = false);
    if (!kIsWeb && !_sttReady) {
      try {
        _sttReady = await _stt.initialize();
      } catch (_) {
        _sttReady = false;
      }
    }
    if (!mounted) return;
    await VoiceClips.instance.say('vc_intro', context.tr('vc_intro'), context.lang);
    if (!mounted || _closed) return;
    setState(() => _i = 0);
    _ask();
  }

  Future<void> _ask() async {
    if (_i >= _questions.length) return _finish();
    setState(() => _heard = '');
    final k = 'vc_q_${_questions[_i]}';
    await VoiceClips.instance.say(k, context.tr(k), context.lang);
    if (!mounted || _closed) return;
    _listen();
  }

  Future<void> _listen() async {
    if (!_sttReady) return;
    setState(() => _listening = true);
    final askedFor = _i;
    try {
      await _stt.listen(
        localeId: context.lang == 'en' ? 'en_US' : 'ur_PK',
        listenFor: const Duration(seconds: 6),
        onResult: (r) {
          if (!mounted || askedFor != _i) return;
          setState(() => _heard = r.recognizedWords);
          if (r.finalResult) {
            setState(() => _listening = false);
            final v = parseYesNo(r.recognizedWords);
            if (v == null) {
              VoiceClips.instance.say('vc_say_again', context.tr('vc_say_again'), context.lang);
            } else {
              _answer(v);
            }
          }
        },
      );
    } catch (_) {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _answer(bool yes) async {
    if (_i < 0 || _i >= _questions.length) return;
    await _stt.stop();
    if (yes) _answers.add(_questions[_i]);
    setState(() {
      _listening = false;
      _i++;
    });
    _ask();
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    final p = s.activeProfile;
    if (p == null) return;
    final r = assessDiabetes(DiabetesInput(profile: p, symptoms: {..._answers}));
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  void dispose() {
    _closed = true;
    _stt.stop();
    VoiceClips.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _i >= 0 && _i < _questions.length ? _questions[_i] : null;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('vc_title'))),
      body: SafeArea(
        child: PageBody(maxWidth: 560, children: [
          if (q != null) ...[
            Text(context.tr('step_of', {'n': _i + 1, 't': _questions.length}), style: context.tt.labelLarge, textAlign: TextAlign.center),
            gap8,
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: (_i + 1) / _questions.length, minHeight: 8),
            ),
          ],
          gap24,
          Center(child: AnimatedDrSehat(size: 150, aiEffects: _listening)),
          gap16,
          Text(q == null ? context.tr('vc_intro') : context.tr('vc_q_$q'), style: context.tt.headlineSmall, textAlign: TextAlign.center),
          if (_warming) ...[
            gap12,
            const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3))),
            gap8,
            Text(context.lang == 'en' ? "Getting Dr. Sehat's voice ready..." : 'ڈاکٹر صحت کی آواز تیار ہو رہی ہے...', textAlign: TextAlign.center, style: context.tt.bodyMedium),
          ],
          gap12,
          if (q != null)
            Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(_listening ? Icons.mic_rounded : Icons.mic_none_rounded, color: _listening ? AppColors.red : context.cs.onSurfaceVariant),
                gap8,
                Flexible(
                  child: Text(
                    _listening ? (_heard.isEmpty ? context.tr('vc_listening') : '"$_heard"') : (_sttReady ? context.tr('vc_tap_mic') : context.tr('vc_buttons_only')),
                    style: context.tt.bodyMedium,
                  ),
                ),
              ]),
            ),
          gap24,
          if (!_started) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(80), textStyle: context.tt.headlineSmall),
              onPressed: _start,
              icon: const Icon(Icons.play_arrow_rounded, size: 36),
              label: Text(context.tr('vc_start')),
            ),
            gap8,
            Text(context.tr('vc_start_hint'), textAlign: TextAlign.center, style: context.tt.bodyMedium),
          ],
          if (q != null) ...[
            Row(children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size.fromHeight(80), textStyle: context.tt.headlineSmall),
                  onPressed: () => _answer(true),
                  child: Text(context.tr('vc_yes')),
                ),
              ),
              gap16,
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(80), textStyle: context.tt.headlineSmall),
                  onPressed: () => _answer(false),
                  child: Text(context.tr('vc_no')),
                ),
              ),
            ]),
            gap12,
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              TextButton.icon(onPressed: _ask, icon: const Icon(Icons.replay_rounded), label: Text(context.tr('vc_repeat'))),
              if (_sttReady && !_listening) TextButton.icon(onPressed: _listen, icon: const Icon(Icons.mic_rounded), label: Text(context.tr('vc_speak'))),
            ]),
          ],
          gap16,
          InfoBanner(text: context.tr('vc_note'), icon: Icons.info_outline_rounded),
        ]),
      ),
    );
  }
}
