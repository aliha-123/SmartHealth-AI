import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smarthealth_ai/core/devices/ble_service.dart';
import 'package:smarthealth_ai/core/services/media_service.dart';
import 'package:smarthealth_ai/core/services/prayer_times.dart';
import 'package:smarthealth_ai/features/chat/knowledge_base.dart';
import 'package:smarthealth_ai/features/food/food_screen.dart';

void main() {
  test('SFLOAT decoding', () {
    expect(BleService.sfloat(0x0078), 120); // mantissa 120, exponent 0
    expect(BleService.sfloat(0xF04B), closeTo(7.5, 1e-9)); // 75 x 10^-1
  });

  test('Glucose Measurement packet (mg/dL in kg/L units)', () {
    // flags=0x02 (concentration present, kg/L), seq=1, 2026-12-25 08:30:00, conc = 110 mg/dL = 0.00110 kg/L -> mantissa 110, exp -5
    final conc = ((-5 & 0x0F) << 12) | 110;
    final p = Uint8List.fromList([0x02, 0x01, 0x00, 0xEA, 0x07, 12, 25, 8, 30, 0, conc & 0xFF, conc >> 8, 0x11]);
    final r = BleService.parseGlucose(p)!;
    expect(r.mgdl, closeTo(110, 1e-6));
    expect(r.time, DateTime(2026, 12, 25, 8, 30));
  });

  test('Blood Pressure Measurement packet (mmHg)', () {
    final p = Uint8List.fromList([0x04, 132, 0x00, 84, 0x00, 100, 0x00, 72, 0x00]);
    final r = BleService.parseBp(p)!;
    expect(r.sys, 132);
    expect(r.dia, 84);
    expect(r.pulse, 72);
  });

  test('OCR text parsers', () {
    expect(MediaService.glucoseFromText('mg/dL\n142\n08:31'), 142);
    final bp = MediaService.bpFromText('SYS 138\nDIA 88\nPUL 76')!;
    expect(bp.sys, 138);
    expect(bp.dia, 88);
    final cbc = MediaService.cbcFromText('Haemoglobin 9.8 g/dl\nMCV 68.2 fl\nRBC 4.1\nMCHC 29.5');
    expect(cbc['hb'], 9.8);
    expect(cbc['mcv'], 68.2);
  });

  test('talk-to-log meal parser', () {
    final r = parseMeal('I ate two rotis and daal');
    expect(r.first.$1, 'roti_whole');
    expect(r.first.$2, 2);
    expect(r.any((e) => e.$1 == 'daal'), isTrue);
    expect(parseMeal('do roti aur chana').first.$2, 2);
  });

  test('prayer times are in a sensible order (Haripur)', () {
    final t = PrayerTimes(lat: 33.99, lng: 72.91, tz: 5).forDate(DateTime(2026, 6, 21));
    expect(t['fajr']!.isBefore(t['sunrise']!), isTrue);
    expect(t['sunrise']!.isBefore(t['zuhr']!), isTrue);
    expect(t['zuhr']!.isBefore(t['asr']!), isTrue);
    expect(t['asr']!.isBefore(t['maghrib']!), isTrue);
    expect(t['maghrib']!.isBefore(t['isha']!), isTrue);
    expect(t['maghrib']!.hour, inInclusiveRange(18, 20));
  });

  test('chatbot: danger words, dose questions and myths', () {
    expect(answerFor('my father has chest pain').danger, isTrue);
    expect(answerFor('kitni goli leni hai metformin').dose, isTrue);
    expect(answerFor('does karela cure diabetes?').entry?.id, 'myth_karela');
    expect(answerFor('normal sugar kitni hoti hai').entry?.id, 'normal_sugar');
  });
}
