import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../emergency/sos_screen.dart';
import 'knowledge_base.dart';

/// Sehat Saathi (F4): offline health assistant with myth buster (F5), voice input (F6) and read-aloud answers.
/// Danger words open SOS. It never gives medicine doses.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _Msg {
  _Msg(this.text, this.me, {this.danger = false, this.myth = false});
  final String text;
  final bool me;
  final bool danger;
  final bool myth;
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _msgs = [];
  final _stt = SpeechToText();
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => setState(() => _msgs.add(_Msg(context.tr('chat_hello'), false))));
  }

  void _send(String q) {
    if (q.trim().isEmpty) return;
    final a = answerFor(q);
    String reply;
    var myth = false;
    if (a.danger) {
      reply = context.tr('chat_danger');
    } else if (a.dose) {
      reply = context.tr('chat_no_dose');
    } else if (a.entry != null) {
      reply = context.tr('kb_${a.entry!.id}');
      myth = a.entry!.myth;
    } else {
      reply = context.tr('chat_unknown');
    }
    setState(() {
      _msgs.add(_Msg(q, true));
      _msgs.add(_Msg(reply, false, danger: a.danger, myth: myth));
      _ctrl.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut));
  }

  Future<void> _mic() async {
    if (kIsWeb) return;
    if (_listening) {
      await _stt.stop();
      setState(() => _listening = false);
      return;
    }
    if (!await _stt.initialize()) {
      if (mounted) toast(context, context.tr('mic_failed'));
      return;
    }
    setState(() => _listening = true);
    await _stt.listen(
      localeId: context.lang == 'en' ? 'en_US' : 'ur_PK',
      onResult: (r) {
        _ctrl.text = r.recognizedWords;
        if (r.finalResult) {
          setState(() => _listening = false);
          _send(r.recognizedWords);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = ['chat_s1', 'chat_s2', 'chat_s3', 'chat_s4', 'chat_s5', 'chat_s6'];
    return Scaffold(
      appBar: AppBar(title: Row(children: [const DrSehat(size: 36), gap12, Text(context.tr('chat_title'))])),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(children: [
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: _msgs.length,
                  itemBuilder: (c, i) => _bubble(_msgs[i]),
                ),
              ),
              SizedBox(
                height: 46,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (final s in suggestions) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ActionChip(label: Text(context.tr(s)), onPressed: () => _send(context.tr(s)))),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(children: [
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(backgroundColor: _listening ? AppColors.red : null),
                    onPressed: _mic,
                    icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, color: _listening ? Colors.white : null),
                  ),
                  gap8,
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(hintText: context.tr('chat_hint')),
                    ),
                  ),
                  gap8,
                  IconButton.filled(onPressed: () => _send(_ctrl.text), icon: const Icon(Icons.send_rounded)),
                ]),
              ),
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(context.tr('chat_disclaimer'), style: context.tt.labelSmall)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bubble(_Msg m) {
    final align = m.me ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart;
    final bg = m.me ? context.cs.primary : (m.danger ? AppColors.triageBg(Triage.red, context.theme.brightness) : context.cs.surface);
    return Align(
      alignment: align,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: context.width * 0.78 > 600 ? 600 : context.width * 0.78),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: m.me ? null : Border.all(color: m.danger ? AppColors.red : context.cs.outline),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (m.myth) ...[
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.fact_check_rounded, size: 18, color: AppColors.amber),
              gap4,
              Text(context.tr('myth_buster'), style: context.tt.labelMedium?.copyWith(color: AppColors.amber, fontWeight: FontWeight.w700)),
            ]),
            gap4,
          ],
          Text(m.text, style: context.tt.bodyLarge?.copyWith(color: m.me ? Colors.white : null)),
          if (!m.me) ...[
            gap4,
            Row(mainAxisSize: MainAxisSize.min, children: [
              InkWell(onTap: () => TtsService.instance.speak(m.text, context.lang), child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.volume_up_rounded, size: 20, color: context.cs.primary))),
              if (m.danger)
                TextButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen())),
                  icon: const Icon(Icons.sos_rounded, color: AppColors.red),
                  label: Text(context.tr('open_sos'), style: const TextStyle(color: AppColors.red)),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
