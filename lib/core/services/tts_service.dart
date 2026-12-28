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

  /// Speaks and waits until the sentence is finished (voice-only check-up). Works the same on phones
  /// and in browsers: waits for the voice to start, then to stop, with a time limit from the text length
  /// (some browsers never report the end).
  Future<void> speakAndWait(String text, String lang) async {
    await speak(text, lang);
    final limit = Duration(milliseconds: 2500 + text.length * 95);
    final sw = Stopwatch()..start();
    // wait up to 1.5 s for speech to start
    while (!speaking.value && sw.elapsedMilliseconds < 1500) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    if (!speaking.value) {
      // no start event (blocked or unsupported): give the reader a short pause instead
      await Future<void>.delayed(Duration(milliseconds: 600 + text.length * 20));
      return;
    }
    while (speaking.value && sw.elapsed < limit) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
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
