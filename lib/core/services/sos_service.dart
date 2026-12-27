import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';

/// SOS (H1): one-tap call to Rescue 1122 and an SMS to family with location and the last result.
/// Uses the phone's own dialer and SMS app, so it works without internet (SMS needs mobile signal).
class SosService {
  static const rescue = '1122';
  static const edhi = '115';

  static Future<bool> call(String number) async {
    final uri = Uri(scheme: 'tel', path: number);
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }

  static Future<Position?> location() async {
    if (kIsWeb) return null;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)));
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  static String buildMessage({required String intro, required String name, Position? pos, ScreeningResult? last, String? lastText}) {
    final b = StringBuffer('$intro\n$name');
    if (pos != null) b.write('\nhttps://maps.google.com/?q=${pos.latitude.toStringAsFixed(5)},${pos.longitude.toStringAsFixed(5)}');
    if (lastText != null) b.write('\n$lastText');
    return b.toString();
  }

  /// Opens the SMS app with all guardians as recipients and the message filled in.
  static Future<bool> sms(List<String> numbers, String body) async {
    if (numbers.isEmpty) return false;
    final sep = defaultTargetPlatform == TargetPlatform.iOS ? ',' : ';';
    final uri = Uri(scheme: 'sms', path: numbers.join(sep), queryParameters: {'body': body});
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }
}
