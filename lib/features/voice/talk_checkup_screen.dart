import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/sos_service.dart';
import '../../core/services/voice_clips.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/dr_sehat.dart';
import '../../widgets/ui.dart';
import '../result/result_screen.dart';
import '../screening/anemia_flow.dart';
import '../screening/bp_flow.dart';
import '../screening/jaundice_flow.dart';
import '../screening/respiratory_flow.dart';
import 'symptom_finder.dart';
import 'voice_checkup_screen.dart';

/// Talk check-up: the person tells Dr. Sehat their problem in their own words (speaking or typing,
/// in Urdu, English or Hindko). The app finds the problems offline, the person confirms them, danger
/// signs go straight to "go to hospital now", and Dr. Sehat asks only what is still missing.
class TalkCheckupScreen extends StatefulWidget {
  const TalkCheckupScreen({super.key});
  @override
  State<TalkCheckupScreen> createState() => _TalkCheckupScreenState();
}

enum _Stage { tell, confirm, urgent, questions }

class _TalkCheckupScreenState extends State<TalkCheckupScreen> {
  final _stt = SpeechToText();
  bool _sttReady = false, _sttTried = false, _listening = false;
  final _text = TextEditingController();
  String _base = '';

  _Stage _stage = _Stage.tell;
  Set<String> _found = {};
  bool _introDone = false, _noneFound = false, _urgentSeen = false, _closed = false, _busy = false;

  // missing sugar questions
  List<String> _ask = [];
  int _qi = 0;
  final _yes = <String>{};
  String _heard = '';

  String get _sttLocale => context.lang == 'en' ? (kIsWeb ? 'en-US' : 'en_US') : (kIsWeb ? 'ur-PK' : 'ur_PK');

  Future<void> _say(String key) async {
    if (_closed) return;
    await VoiceClips.instance.say(key, context.tr(key), context.lang);
  }

  Future<void> _initStt() async {
    if (_sttTried) return;
    _sttTried = true;
    try {
      _sttReady = await _stt.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted && _listening) setState(() => _listening = false);
        },
        onError: (SpeechRecognitionError e) {
          if (mounted) setState(() => _listening = false);
        },
      );
    } catch (_) {
      _sttReady = false;
    }
    if (mounted) setState(() {});
  }

  /// Mic button: the first time Dr. Sehat explains, then he listens.
  Future<void> _speakPressed() async {
    if (_listening) {
      await _stt.stop();
      setState(() => _listening = false);
      return;
    }
    if (!_introDone) {
      _introDone = true;
      setState(() => _busy = true);
      await _say('tc_intro');
      if (!mounted || _closed) return;
      setState(() => _busy = false);
    }
    await _initStt();
    if (!mounted) return;
    if (!_sttReady) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('tc_no_mic'))));
      return;
    }
    await VoiceClips.instance.stop();
    _base = _text.text.trim();
    setState(() {
      _listening = true;
      _noneFound = false;
    });
    try {
      await _stt.listen(
        localeId: _sttLocale,
        listenFor: const Duration(seconds: 40),
        pauseFor: const Duration(seconds: 4),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.dictation),
        onResult: (r) {
          if (!mounted) return;
          final said = r.recognizedWords.trim();
          setState(() => _text.text = [if (_base.isNotEmpty) _base, if (said.isNotEmpty) said].join(' '));
          if (r.finalResult) {
            setState(() => _listening = false);
            if (_text.text.trim().isNotEmpty) _analyze();
          }
        },
      );
    } catch (_) {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _analyze() async {
    FocusScope.of(context).unfocus();
    if (_listening) {
      await _stt.stop();
      _listening = false;
    }
    final found = SymptomFinder.find(_text.text);
    if (found.isEmpty) {
      setState(() => _noneFound = true);
      await _say('tc_none');
      return;
    }
    setState(() {
      _found = found;
      _noneFound = false;
      _stage = _Stage.confirm;
    });
    await _say('tc_confirm');
  }

  Future<void> _addProblems() async {
    await VoiceClips.instance.stop();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(c).size.height * 0.75,
            child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
              Text(context.tr('tc_pick_title'), style: context.tt.titleLarge),
              gap16,
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in SymptomFinder.all)
                  FilterChip(
                    label: Text(context.tr(SymptomFinder.label(k))),
                    selected: _found.contains(k),
                    onSelected: (v) {
                      set(() {});
                      setState(() => v ? _found.add(k) : _found.remove(k));
                    },
                  ),
              ]),
              gap24,
              FilledButton(onPressed: () => Navigator.pop(c), child: Text(context.tr('tc_continue'))),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _continue() async {
    await VoiceClips.instance.stop();
    if (_found.isEmpty) {
      setState(() => _stage = _Stage.tell);
      return;
    }
    if (!_urgentSeen && _found.any(SymptomFinder.redFlags.contains)) {
      setState(() => _stage = _Stage.urgent);
      await _say('tc_urgent');
      return;
    }
    await _route();
  }

  Future<void> _route() async {
    final mod = SymptomFinder.bestModule(_found) ?? Module.diabetes;
    final keys = SymptomFinder.forModule(mod, _found);
    if (mod == Module.diabetes) {
      _yes
        ..clear()
        ..addAll(keys);
      _ask = VoiceCheckupScreen.questions.where((q) => !keys.contains(q)).toList();
      _qi = 0;
      if (_ask.isEmpty) return _finishDiabetes();
      setState(() => _stage = _Stage.questions);
      await _say('tc_more_q');
      if (!mounted || _closed) return;
      return _askQ();
    }
    final Widget page = switch (mod) {
      Module.bp => BpFlow(initial: keys),
      Module.anemia => AnemiaFlow(initial: keys),
      Module.respiratory => RespiratoryFlow(initial: keys),
      _ => JaundiceFlow(initial: keys),
    };
    setState(() => _busy = true);
    await _say('tc_go_${mod.name}');
    if (!mounted || _closed) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => page));
  }

  Future<void> _askQ() async {
    if (_qi >= _ask.length) return _finishDiabetes();
    setState(() => _heard = '');
    await _say('vc_q_${_ask[_qi]}');
    if (!mounted || _closed) return;
    _listenYesNo();
  }

  Future<void> _listenYesNo() async {
    await _initStt();
    if (!_sttReady || !mounted) return;
    final askedFor = _qi;
    setState(() => _listening = true);
    try {
      await _stt.listen(
        localeId: _sttLocale,
        listenFor: const Duration(seconds: 6),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true),
        onResult: (r) {
          if (!mounted || askedFor != _qi || _stage != _Stage.questions) return;
          setState(() => _heard = r.recognizedWords);
          if (r.finalResult) {
            setState(() => _listening = false);
            final v = parseYesNo(r.recognizedWords);
            if (v == null) {
              _say('vc_say_again');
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
    if (_qi >= _ask.length) return;
    try {
      await _stt.stop();
    } catch (_) {}
    if (yes) _yes.add(_ask[_qi]);
    setState(() {
      _listening = false;
      _qi++;
    });
    _askQ();
  }

  Future<void> _finishDiabetes() async {
    final s = context.read<AppState>();
    final p = s.activeProfile;
    if (p == null) return;
    final r = assessDiabetes(DiabetesInput(profile: p, symptoms: {..._yes}));
    await s.addResult(r);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(result: r)));
  }

  @override
  void dispose() {
    _closed = true;
    try {
      _stt.stop();
    } catch (_) {}
    VoiceClips.instance.stop();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('vc_title'))),
      body: SafeArea(
        child: PageBody(maxWidth: 600, children: switch (_stage) {
          _Stage.tell => _tell(context),
          _Stage.confirm => _confirm(context),
          _Stage.urgent => _urgent(context),
          _Stage.questions => _questions(context),
        }),
      ),
    );
  }

  List<Widget> _tell(BuildContext context) => [
        gap8,
        Center(child: AnimatedDrSehat(size: 140, aiEffects: _listening, wave: !_introDone)),
        gap12,
        Text(context.tr('tc_ask'), style: context.tt.headlineSmall, textAlign: TextAlign.center),
        gap4,
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton.icon(
            onPressed: _busy ? null : () => _say('tc_intro').then((_) => _introDone = true),
            icon: const Icon(Icons.volume_up_rounded),
            label: Text(context.tr('vc_repeat')),
          ),
        ]),
        gap12,
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _listening ? AppColors.red : null,
            minimumSize: const Size.fromHeight(76),
            textStyle: context.tt.headlineSmall,
          ),
          onPressed: _busy ? null : _speakPressed,
          icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, size: 34),
          label: Text(context.tr(_listening ? 'tc_stop_listen' : 'tc_speak')),
        ),
        if (_listening) ...[
          gap8,
          Text(context.tr('tc_listening'), textAlign: TextAlign.center, style: context.tt.bodyMedium?.copyWith(color: AppColors.red)),
        ],
        gap16,
        TextField(
          controller: _text,
          minLines: 3,
          maxLines: 6,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _analyze(),
          decoration: InputDecoration(hintText: context.tr('tc_type_hint'), border: const OutlineInputBorder()),
        ),
        gap12,
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _busy ? null : () => _text.text.trim().isEmpty ? null : _analyze(),
          icon: const Icon(Icons.search_rounded),
          label: Text(context.tr('tc_check')),
        ),
        if (_noneFound) ...[
          gap12,
          InfoBanner(text: context.tr('tc_none'), icon: Icons.help_outline_rounded, color: AppColors.amber),
        ],
        gap24,
        AppCard(
          onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const VoiceCheckupScreen())),
          child: Row(children: [
            const IconBubble(Icons.quiz_rounded, color: Color(0xFF6C4CD8)),
            gap12,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('tc_simple'), style: context.tt.titleSmall),
                Text(context.tr('tc_simple_sub'), style: context.tt.bodySmall),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
        gap16,
        InfoBanner(text: context.tr('tc_note')),
      ];

  List<Widget> _confirm(BuildContext context) => [
        gap8,
        Row(children: [
          const AnimatedDrSehat(size: 72),
          gap12,
          Expanded(child: Text(context.tr('tc_found_title'), style: context.tt.titleLarge)),
        ]),
        if (_text.text.trim().isNotEmpty) ...[
          gap12,
          Text('${context.tr('tc_heard')}: "${_text.text.trim()}"', style: context.tt.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
        ],
        gap16,
        Text(context.tr('tc_tap_remove'), style: context.tt.bodySmall),
        gap8,
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in _found)
            InputChip(
              label: Text(context.tr(SymptomFinder.label(k))),
              avatar: SymptomFinder.redFlags.contains(k) ? const Icon(Icons.warning_rounded, color: AppColors.red, size: 18) : null,
              onDeleted: () => setState(() => _found.remove(k)),
              onPressed: () => setState(() => _found.remove(k)),
            ),
        ]),
        gap12,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(onPressed: _addProblems, icon: const Icon(Icons.add_circle_outline_rounded), label: Text(context.tr('tc_add_more'))),
        ),
        gap16,
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64), textStyle: context.tt.titleLarge),
          onPressed: _busy ? null : _continue,
          child: Text(context.tr('tc_continue')),
        ),
        gap8,
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () {
            VoiceClips.instance.stop();
            setState(() => _stage = _Stage.tell);
          },
          icon: const Icon(Icons.replay_rounded),
          label: Text(context.tr('tc_redo')),
        ),
      ];

  List<Widget> _urgent(BuildContext context) => [
        gap8,
        AppCard(
          color: AppColors.redBg,
          border: AppColors.red,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.local_hospital_rounded, color: AppColors.red, size: 56),
            gap8,
            Text(context.tr('tc_urgent_title'), textAlign: TextAlign.center, style: context.tt.headlineSmall?.copyWith(color: AppColors.red)),
            gap8,
            Text(context.tr('tc_urgent'), textAlign: TextAlign.center, style: context.tt.titleMedium?.copyWith(color: AppColors.ink)),
            gap12,
            for (final k in _found.where(SymptomFinder.redFlags.contains))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  const Icon(Icons.warning_rounded, color: AppColors.red, size: 20),
                  gap8,
                  Expanded(child: Text(context.tr(SymptomFinder.label(k)), style: context.tt.bodyLarge?.copyWith(color: AppColors.ink))),
                ]),
              ),
          ]),
        ),
        gap16,
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(72), textStyle: context.tt.titleLarge),
          onPressed: () => SosService.call(SosService.rescue),
          icon: const Icon(Icons.call_rounded, size: 30),
          label: Text(context.tr('tc_call')),
        ),
        gap12,
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: () {
            _urgentSeen = true;
            VoiceClips.instance.stop();
            _route();
          },
          child: Text(context.tr('tc_continue_anyway')),
        ),
      ];

  List<Widget> _questions(BuildContext context) {
    final q = _qi < _ask.length ? _ask[_qi] : null;
    return [
      Text(context.tr('step_of', {'n': (_qi + 1).clamp(1, _ask.length), 't': _ask.length}), style: context.tt.labelLarge, textAlign: TextAlign.center),
      gap8,
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: _ask.isEmpty ? 1 : (_qi + 1) / _ask.length, minHeight: 8),
      ),
      gap24,
      Center(child: AnimatedDrSehat(size: 140, aiEffects: _listening)),
      gap16,
      if (q != null) Text(context.tr('vc_q_$q'), style: context.tt.headlineSmall, textAlign: TextAlign.center),
      if (_listening || _heard.isNotEmpty) ...[
        gap8,
        Text(_heard.isEmpty ? context.tr('vc_listening') : '"$_heard"', textAlign: TextAlign.center, style: context.tt.bodyMedium),
      ],
      gap24,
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
          TextButton.icon(onPressed: _askQ, icon: const Icon(Icons.replay_rounded), label: Text(context.tr('vc_repeat'))),
          if (_sttReady && !_listening) TextButton.icon(onPressed: _listenYesNo, icon: const Icon(Icons.mic_rounded), label: Text(context.tr('vc_speak'))),
        ]),
      ],
    ];
  }
}
