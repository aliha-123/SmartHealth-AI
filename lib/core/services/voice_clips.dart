import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'tts_service.dart';
import 'web/web_tts_stub.dart' if (dart.library.js_interop) 'web/web_tts_web.dart';

/// Dr. Sehat's recorded lines. The clips are made with Microsoft's neural voices when the app is
/// built (tool/make_voices.py), so Urdu and Hindko are spoken even on phones with no Urdu voice,
/// such as iPhones. Hindko plays the Urdu clips. A line with no clip falls back to the phone's voice.
class VoiceClips {
  VoiceClips._();
  static final VoiceClips instance = VoiceClips._();

  Map<String, Set<String>>? _have;
  AudioPlayer? _player;
  Completer<bool>? _waiting;
  int _gen = 0;

  static String folder(String lang) => lang == 'en' ? 'en' : 'ur';

  Future<Map<String, Set<String>>> _manifest() async {
    if (_have != null) return _have!;
    try {
      final m = jsonDecode(await rootBundle.loadString('assets/voice/manifest.json')) as Map<String, dynamic>;
      _have = {for (final e in m.entries) e.key: {...(e.value as List).cast<String>()}};
    } catch (_) {
      _have = {};
    }
    return _have!;
  }

  Future<bool> has(String key, String lang) async => (await _manifest())[folder(lang)]?.contains(key) ?? false;

  /// Says one line and waits until it has finished.
  Future<void> say(String key, String text, String lang) async {
    final mine = ++_gen;
    await _stopPlayer();
    await TtsService.instance.stop();
    if (mine != _gen) return;
    if (await has(key, lang)) {
      if (mine != _gen) return;
      final tts = TtsService.instance;
      tts.speaking.value = true;
      final ok = await _play(key, lang);
      if (mine == _gen) tts.speaking.value = false;
      if (ok || mine != _gen) return;
    }
    if (mine != _gen) return;
    await TtsService.instance.speakAndWait(text, lang);
  }

  Future<bool> _play(String key, String lang) async {
    final path = 'voice/${folder(lang)}/$key.mp3';
    if (kIsWeb) return webPlayAudio('assets/assets/$path');
    final p = _player ??= AudioPlayer();
    final c = Completer<bool>();
    _waiting = c;
    final sub = p.onPlayerComplete.listen((_) {
      if (!c.isCompleted) c.complete(true);
    });
    try {
      await p.play(AssetSource(path));
    } catch (_) {
      if (!c.isCompleted) c.complete(false);
    }
    final ok = await c.future.timeout(const Duration(seconds: 60), onTimeout: () => false);
    await sub.cancel();
    return ok;
  }

  Future<void> _stopPlayer() async {
    final w = _waiting;
    if (w != null && !w.isCompleted) w.complete(false);
    try {
      await _player?.stop();
    } catch (_) {}
  }

  /// Stops the clip or sentence being spoken.
  Future<void> stop() async {
    _gen++;
    await _stopPlayer();
    TtsService.instance.speaking.value = false;
    await TtsService.instance.stop();
  }
}
