import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'web/web_tts_stub.dart' if (dart.library.js_interop) 'web/web_tts_web.dart';

/// Reads text aloud (voice-first support for low literacy). Uses the phone's own offline voices:
/// Urdu (ur-PK) for Urdu and Hindko, English otherwise. Hindko has no system voice, so Urdu is used.
/// In the browser it uses its own small speech engine (web/index.html) because the plugin's
/// start/end signals are unreliable there.
class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  String? _lang;
  bool _handlers = false;
  int _gen = 0; // changes with every new sentence, so an old sentence never ends a new one

  /// True while the app is speaking - Dr. Sehat moves his mouth.
  final ValueNotifier<bool> speaking = ValueNotifier(false);

  bool get _web => kIsWeb && webTtsAvailable;
  static String _code(String lang) => lang == 'en' ? 'en-US' : 'ur-PK';

  void _setHandlers() {
    if (_handlers) return;
    _handlers = true;
    try {
      _tts.setStartHandler(() => speaking.value = true);
      _tts.setCompletionHandler(() => speaking.value = false);
      _tts.setCancelHandler(() => speaking.value = false);
      _tts.setErrorHandler((_) => speaking.value = false);
    } catch (_) {}
  }

  Future<void> _init(String lang) async {
    _setHandlers();
    final code = _code(lang);
    if (_ready && _lang == code) return;
    try {
      await _tts.setLanguage(code);
      await _tts.setSpeechRate(kIsWeb ? 0.9 : 0.45);
      await _tts.setPitch(1.0);
      _ready = true;
      _lang = code;
    } catch (_) {
      _ready = false;
    }
  }

  /// Starts reading and returns at once.
  Future<void> speak(String text, String lang) async {
    if (_web) {
      _speakWeb(text, lang);
      return;
    }
    _gen++;
    await _init(lang);
    try {
      await _tts.stop();
      speaking.value = false;
      await _tts.speak(text);
    } catch (_) {}
  }

  /// Reads the sentence and waits until it is finished (voice check-up).
  Future<void> speakAndWait(String text, String lang) async {
    if (_web) return _speakWeb(text, lang);
    final mine = ++_gen;
    await _init(lang);
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
    try {
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
    if (_gen == mine) speaking.value = false;
  }

  Future<void> _speakWeb(String text, String lang) async {
    final mine = ++_gen;
    speaking.value = true;
    await webTtsSpeak(text, _code(lang), 0.95);
    if (_gen == mine) speaking.value = false;
  }

  /// Gets the browser's voices ready before a spoken flow (no-op on phones).
  Future<void> warmUp(String lang) async {
    if (_web) await webTtsReady();
  }

  Future<void> stop() async {
    _gen++;
    speaking.value = false;
    if (_web) {
      webTtsStop();
      return;
    }
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Saves the spoken text as an audio file (Urdu voice-note report, I6). Android/iOS only.
  Future<bool> synthesizeToFile(String text, String lang, String fileName) async {
    await _init(lang);
    try {
      final r = await _tts.synthesizeToFile(text, fileName, true);
      return r == 1;
    } catch (_) {
      return false;
    }
  }
}
