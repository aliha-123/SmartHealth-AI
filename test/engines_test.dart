import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smarthealth_ai/core/ai/engines.dart';
import 'package:smarthealth_ai/core/ai/tree_model.dart';
import 'package:smarthealth_ai/core/data/models.dart';

Profile person({int age = 50, bool male = true, double w = 78, double h = 168}) =>
    Profile(id: 'p', name: 'Test', birthYear: DateTime.now().year - age, sexMale: male, heightCm: h, weightKg: w, familyDiabetes: 1);

void main() {
  setUpAll(() {
    for (final n in ModelRegistry.names) {
      ModelRegistry.instance.register(TreeModel.fromJson(jsonDecode(File('assets/models/$n.json').readAsStringSync()) as Map<String, dynamic>));
    }
  });

  group('diabetes', () {
    test('very low sugar is always red (safety rule overrides AI)', () {
      final r = assessDiabetes(DiabetesInput(profile: person(), glucose: 45));
      expect(r.triage, Triage.red);
      expect(r.safety, contains('safe_hypo_severe'));
    });
    test('fasting 130 is in the diabetes range', () {
      final r = assessDiabetes(DiabetesInput(profile: person(), glucose: 130, glucoseType: GlucoseType.fasting));
      expect(r.headline, 'dm_head_likely');
      expect(r.score, greaterThanOrEqualTo(85));
      expect(r.triage, Triage.yellow);
    });
    test('fasting 110 is pre-diabetes', () {
      final r = assessDiabetes(DiabetesInput(profile: person(), glucose: 110, glucoseType: GlucoseType.fasting));
      expect(r.headline, 'dm_head_pre');
    });
    test('works with questions only, with low confidence', () {
      final r = assessDiabetes(DiabetesInput(profile: person()));
      expect(r.confidence, Confidence.low);
      expect(r.score, inInclusiveRange(0, 100));
      expect(r.reasons, isNotEmpty);
    });
    test('device reading gives high confidence', () {
      final r = assessDiabetes(DiabetesInput(profile: person(), glucose: 95, glucoseType: GlucoseType.fasting, glucoseFromDevice: true));
      expect(r.confidence, Confidence.high);
    });
    test('older + heavier person scores higher risk than young + lean', () {
      final a = assessDiabetes(DiabetesInput(profile: person(age: 62, w: 92)));
      final b = assessDiabetes(DiabetesInput(profile: person(age: 24, w: 58)));
      expect(a.score, greaterThan(b.score));
    });
    test('IDRS scoring', () {
      final p = person(age: 55)..waistCm = 102..activity = 0..familyDiabetes = 2;
      final s = idrs(p);
      expect(s.score, 30 + 20 + 30 + 20);
      expect(s.level, 'high');
    });
  });

  group('blood pressure', () {
    Reading bp(double s, double d) => Reading(id: newId(), profileId: 'p', type: 'bp', value: s, value2: d, time: DateTime.now());
    test('ISH categories', () {
      expect(bpCategory(118, 76), 'normal');
      expect(bpCategory(134, 82), 'high_normal');
      expect(bpCategory(145, 88), 'grade1');
      expect(bpCategory(165, 95), 'grade2');
      expect(bpCategory(185, 100), 'crisis');
    });
    test('very high BP with chest pain is an emergency', () {
      final r = assessBp(BpInput(profile: person(), readings: [bp(190, 120), bp(188, 118)], symptoms: {'chest_pain'}));
      expect(r.triage, Triage.red);
      expect(r.headline, 'bp_head_emergency');
    });
    test('no machine still gives an AI result with low confidence', () {
      final r = assessBp(BpInput(profile: person()));
      expect(r.confidence, Confidence.low);
      expect(r.headline, startsWith('bp_head_ml_'));
    });
  });

  group('anemia', () {
    test('WHO cut-offs', () {
      expect(whoHbCutoff(ageYears: 30, male: true), 13.0);
      expect(whoHbCutoff(ageYears: 30, male: false), 12.0);
      expect(whoHbCutoff(ageYears: 30, male: false, pregnant: true), 11.0);
    });
    test('Hb 7 in an adult woman is severe and red', () {
      final r = assessAnemia(AnemiaInput(profile: person(male: false), hb: 7.0, mcv: 70));
      expect(r.details['severity'], 'severe');
      expect(r.details['rbc_type'], 'micro');
      expect(r.triage, Triage.red);
    });
    test('Hb 11.5 in a man is mild', () {
      final r = assessAnemia(AnemiaInput(profile: person(), hb: 11.5));
      expect(r.details['severity'], 'mild');
    });
  });

  group('jaundice', () {
    test('newborn danger sign is red', () {
      final r = assessJaundice(JaundiceInput(profile: person(age: 0), newborn: true, signs: {'first_24h'}));
      expect(r.triage, Triage.red);
    });
    test('adult with yellow eyes needs a doctor', () {
      final r = assessJaundice(JaundiceInput(profile: person(), newborn: false, signs: {'yellow_eyes', 'dark_urine'}));
      expect(r.triage, Triage.yellow);
    });
  });

  group('breathing', () {
    test('adult breathing 32/min is red', () {
      final r = assessRespiratory(RespInput(profile: person(), breathsPerMinute: 32));
      expect(r.triage, Triage.red);
    });
    test('SpO2 90 is red', () {
      final r = assessRespiratory(RespInput(profile: person(), spo2: 90));
      expect(r.triage, Triage.red);
    });
    test('cough 3 weeks triggers TB advice', () {
      final r = assessRespiratory(RespInput(profile: person(), symptoms: {'cough', 'night_sweats'}, coughWeeks: 3));
      expect(r.advice, contains('adv_tb_test'));
      expect(r.headline, 'rs_head_tb');
    });
    test('WHO fast-breathing cut-offs', () {
      expect(fastBreathingCutoff(ageYears: 0, ageMonths: 1), 60);
      expect(fastBreathingCutoff(ageYears: 0, ageMonths: 6), 50);
      expect(fastBreathingCutoff(ageYears: 3), 40);
    });
  });

  group('reading quality AI', () {
    test('BP after walking is flagged', () {
      expect(readingQualityFlags(type: 'bp', value: 150, value2: 90, stepsLast10Min: 600), contains('flag_bp_after_walk'));
    });
    test('fasting tag right after a meal is flagged', () {
      expect(readingQualityFlags(type: 'glucose', value: 140, tag: 'fasting', lastMeal: DateTime.now().subtract(const Duration(hours: 2))),
          contains('flag_not_fasting'));
    });
    test('estimated A1c needs 14 readings', () {
      final rs = List.generate(14, (i) => Reading(id: '$i', profileId: 'p', type: 'glucose', value: 154, time: DateTime.now()));
      expect(estimatedA1c(rs.sublist(0, 13)), isNull);
      expect(estimatedA1c(rs), closeTo(7.0, 0.05));
    });
  });
}
