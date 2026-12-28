/// Phones use flutter_tts; this stub is used everywhere except the browser.
bool get webTtsAvailable => false;
Future<bool> webTtsReady() async => false;
Future<bool> webTtsSpeak(String text, String lang, double rate) async => false;
void webTtsStop() {}
Future<bool> webPlayAudio(String url) async => false;
