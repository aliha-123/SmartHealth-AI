import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smarthealth_ai/core/ai/audio_features.dart';
import 'package:smarthealth_ai/core/ai/color_features.dart';
import 'package:smarthealth_ai/core/ai/tree_model.dart';

/// The app must give the SAME answers as the Python training code. Fixtures come from ml/make_fixtures.py.
void main() {
  final fx = jsonDecode(File('test/fixtures/fixtures.json').readAsStringSync()) as Map<String, dynamic>;

  group('tree models match xgboost', () {
    (fx['models'] as Map<String, dynamic>).forEach((name, cases) {
      test(name, () {
        final m = TreeModel.fromJson(jsonDecode(File('assets/models/$name.json').readAsStringSync()) as Map<String, dynamic>);
        for (final c in (cases as List).cast<Map<String, dynamic>>()) {
          final input = (c['input'] as Map).map((k, v) => MapEntry(k as String, (v as num?)?.toDouble()));
          final out = m.predict(input);
          expect(out.value, closeTo((c['value'] as num).toDouble(), 1e-4), reason: '$name value');
          (c['contrib'] as Map).forEach((f, v) => expect(out.contributions[f], closeTo((v as num).toDouble(), 1e-3), reason: '$name $f'));
        }
      });
    });
  });

  void compare(Map<String, double>? got, Map<String, dynamic> want, String what) {
    expect(got, isNotNull, reason: what);
    want.forEach((k, v) {
      final w = (v as num).toDouble();
      expect(got![k], closeTo(w, 1e-3 + w.abs() * 1e-3), reason: '$what $k');
    });
  }

  test('eyelid colour features match Python', () {
    for (final e in (fx['eyelid'] as List).cast<Map<String, dynamic>>()) {
      final im = img.decodePng(File('test/fixtures/${e['file']}').readAsBytesSync())!;
      compare(ColorFeatures.eyelid(im), e['features'] as Map<String, dynamic>, e['file'] as String);
    }
  });

  test('jaundice colour features match Python', () {
    for (final e in (fx['jaundice'] as List).cast<Map<String, dynamic>>()) {
      final im = img.decodePng(File('test/fixtures/${e['file']}').readAsBytesSync())!;
      compare(ColorFeatures.jaundice(im), e['features'] as Map<String, dynamic>, e['file'] as String);
    }
  });

  test('audio features match Python', () {
    for (final e in (fx['audio'] as List).cast<Map<String, dynamic>>()) {
      final samples = AudioFeatures.decodeWav(Uint8List.fromList(File('test/fixtures/${e['file']}').readAsBytesSync()))!;
      final got = AudioFeatures.compute(samples);
      final want = e['features'] as Map<String, dynamic>;
      want.forEach((k, v) {
        final w = (v as num).toDouble();
        expect(got![k], closeTo(w, 1e-2 + w.abs() * 1e-3), reason: 'audio $k');
      });
    }
  });
}
