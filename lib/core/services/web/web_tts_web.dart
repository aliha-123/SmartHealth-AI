import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Browser speech through window.shTts (a small script in web/index.html). It keeps every sentence
/// alive until it has finished, prefers the computer's built-in voices, retries a sentence that
/// never starts and always finishes within a time limit, so Dr. Sehat never skips or gets stuck.
JSObject? get _tts => globalContext.has('shTts') ? globalContext['shTts'] as JSObject? : null;

bool get webTtsAvailable => _tts != null;

Future<bool> webTtsReady() async {
  final t = _tts;
  if (t == null) return false;
  try {
    final r = await t.callMethod<JSPromise<JSBoolean>>('ready'.toJS).toDart;
    return r.toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> webTtsSpeak(String text, String lang, double rate) async {
  final t = _tts;
  if (t == null) return false;
  try {
    final r = await t.callMethod<JSPromise<JSBoolean>>('speak'.toJS, text.toJS, lang.toJS, rate.toJS).toDart;
    return r.toDart;
  } catch (_) {
    return false;
  }
}

void webTtsStop() {
  try {
    _tts?.callMethod<JSAny?>('stop'.toJS);
  } catch (_) {}
}

/// Plays a bundled audio clip through the page's single reusable audio element.
Future<bool> webPlayAudio(String url) async {
  final t = _tts;
  if (t == null || !t.has('play')) return false;
  try {
    final r = await t.callMethod<JSPromise<JSBoolean>>('play'.toJS, url.toJS).toDart;
    return r.toDart;
  } catch (_) {
    return false;
  }
}
