import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Reads text aloud (voice-first support for low literacy). Uses the phone's own offline voices:
/// Urdu (ur-PK) for Urdu and Hindko, English otherwise. Hindko has no system voice, so Urdu is used.
class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  String? _lang;
  bool _handlers = false;

  /// True while the app is speaking - Dr. Sehat moves his mouth.
  final ValueNotifier<bool> speaking = ValueNotifier(false);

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
    final code = lang == 'en' ? 'en-US' : 'ur-PK';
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

  Future<void> speak(String text, String lang) async {
    await _init(lang);
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    speaking.value = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Speaks and waits until the sentence is finished (voice-only check-up).
  Future<void> speakAndWait(String text, String lang) async {
    await _init(lang);
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
    try {
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
    speaking.value = false;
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
