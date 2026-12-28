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
  int _gen = 0; // changes with every new sentence, so an old retry never talks over a new one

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
    _gen++;
    await _init(lang);
    try {
      await _tts.stop();
      // Chrome and Edge silently drop a sentence that starts right after a stop; a short pause fixes it
      // and lets the old "cancelled" event arrive before the new sentence starts
      if (kIsWeb) await Future<void>.delayed(const Duration(milliseconds: 180));
      speaking.value = false;
      await _tts.speak(text);
    } catch (_) {}
  }

  bool _warm = false;

  /// Browsers (especially Edge with its online Urdu voices) load voices in the background after
  /// the page opens and stay silent until they have. Call this before a spoken flow: it waits for
  /// the voice list, then says one silent word so the chosen voice is connected and ready.
  Future<void> warmUp(String lang) async {
    if (!kIsWeb || _warm) return;
    try {
      final sw = Stopwatch()..start();
      while (sw.elapsedMilliseconds < 5000) {
        final dynamic v = await _tts.getVoices;
        if (v is List && v.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      _ready = false; // pick the voice again now that the list is loaded
      await _init(lang);
      await _tts.setVolume(0.0);
      await _tts.speak('.');
      final w = Stopwatch()..start();
      while (!speaking.value && w.elapsedMilliseconds < 8000) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      final started = speaking.value;
      while (speaking.value && w.elapsedMilliseconds < 12000) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      _warm = started; // the voice answered, so later sentences will be heard
    } catch (_) {}
    try {
      await _tts.stop();
      await _tts.setVolume(1.0);
    } catch (_) {}
    speaking.value = false;
  }

  Future<void> stop() async {
    _gen++;
    speaking.value = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Speaks and waits until the sentence is finished (voice-only check-up). Works the same on phones
  /// and in browsers: waits for the voice to start, then to stop, with a time limit from the text length
  /// (some browsers never report the end).
  Future<void> speakAndWait(String text, String lang) async {
    Future<bool> waitFor(bool Function() ok, int ms) async {
      final sw = Stopwatch()..start();
      while (!ok() && sw.elapsedMilliseconds < ms) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      return ok();
    }

    // try twice: if the browser dropped the sentence, say it again
    for (var attempt = 0; attempt < 1; attempt++) {
      final said = speak(text, lang); // speak() bumps _gen before its first await
      final mine = _gen;
      await said;
      if (await waitFor(() => speaking.value || _gen != mine, 8000)) {
        if (_gen != mine) return; // something newer is being said
        await waitFor(() => !speaking.value || _gen != mine, 2500 + text.length * 95);
        if (_gen == mine) speaking.value = false;
        return;
      }
    }
    // no voice available: give the reader a short pause instead
    await Future<void>.delayed(Duration(milliseconds: 600 + text.length * 20));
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
