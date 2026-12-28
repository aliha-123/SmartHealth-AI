import 'dart:math' as math;

import '../data/models.dart';
import 'tree_model.dart';

/// Clinical screening engines. Each one combines:
///   1. safety rules (dangerous readings always override the AI, B3),
///   2. published clinical cut-offs (WHO, ADA, ISH 2020, WHO IMCI),
///   3. the on-device AI models trained on the Asian datasets,
/// and returns a [ScreeningResult] with a 0-100 score, green/yellow/red triage, a confidence level,
/// the top reasons (explainable AI) and advice keys.

/// Maps model feature names to the reason labels shown to the user.
const Map<String, String> reasonKeyOf = {
  'age': 'f_age',
  'sex_male': 'f_sex',
  'bmi': 'f_bmi',
  'sbp': 'f_bp',
  'dbp': 'f_bp',
  'fasting_glucose': 'f_glucose',
  'random_glucose': 'f_glucose',
  'family_history_diabetes': 'f_family_dm',
  'family_history_hypertension': 'f_family_htn',
  'smoker': 'f_smoker',
  'drinker': 'f_drinker',
  'pulse': 'f_pulse',
  'hb_g_dl': 'f_hb',
  'age_days': 'f_age_days',
  'gestational_age_weeks': 'f_ga',
  'birth_weight_g': 'f_bw',
  'age_years': 'f_age',
};

List<Reason> reasonsFromModel(ModelOutput out, {Map<String, String> values = const {}, String fallbackKey = 'f_other'}) {
  final agg = <String, double>{};
  out.contributions.forEach((f, v) {
    final k = reasonKeyOf[f] ?? fallbackKey;
    agg[k] = (agg[k] ?? 0) + v;
  });
  final list = agg.entries.where((e) => e.value.abs() > 0.01).toList()
    ..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
  return list.map((e) => Reason(e.key, e.value.abs(), value: values[e.key], increases: e.value > 0)).toList();
}

Triage maxTriage(Triage a, Triage b) => a.index >= b.index ? a : b;

int clampScore(num v) => v.round().clamp(0, 100).toInt();

/// Turns a model probability into a 0-100 risk score that matches the model's own risk bands:
/// 0-39 = low (below the 'moderate' threshold), 40-69 = some risk, 70-100 = high.
/// (Earlier versions used the population percentile, which could show 73 for a low risk.)
double riskScore(ModelOutput o) {
  final p = o.value;
  final mod = o.model.thresholds['moderate'] ?? 0.1;
  final high = o.model.thresholds['high'] ?? 0.3;
  final top = o.model.quantiles.isNotEmpty ? math.max(o.model.quantiles.last, high * 1.5) : math.min(1.0, high * 3);
  if (p < mod) return 39 * (p / mod).clamp(0.0, 1.0);
  if (p < high) return 40 + 29 * ((p - mod) / (high - mod)).clamp(0.0, 1.0);
  return 70 + 30 * ((p - high) / (top - high)).clamp(0.0, 1.0);
}

/// Score band shared by every screen: 'low' (<40), 'some' (40-69), 'high' (70+).
String scoreBand(int score) => score >= 70 ? 'high' : (score >= 40 ? 'some' : 'low');

String fmt(double v, [int digits = 0]) => v.toStringAsFixed(digits);

// ============================================================================================
// Diabetes (A1)
// ============================================================================================

enum GlucoseType { fasting, random, afterMeal }

class DiabetesInput {
  DiabetesInput({
    required this.profile,
    this.glucose,
    this.glucoseType = GlucoseType.random,
    this.glucoseFromDevice = false,
    this.hba1c,
    this.sbp,
    this.dbp,
    this.pulse,
    this.symptoms = const {},
    this.stepsPerDay,
    this.sleepHours,
    this.readingFlags = const [],
  });
  final Profile profile;
  final double? glucose;
  final GlucoseType glucoseType;
  final bool glucoseFromDevice;
  final double? hba1c;
  final double? sbp;
  final double? dbp;
  final double? pulse;

  /// thirst | urination | weight_loss | blurred_vision | slow_healing | tired | tingling
  final Set<String> symptoms;
  final double? stepsPerDay;
  final double? sleepHours;
  final List<String> readingFlags;
}

/// Indian Diabetes Risk Score (Mohan et al. 2005) - a validated South Asian questionnaire, used as the
/// transparent baseline next to the AI (J7 / B15).
({int score, String level}) idrs(Profile p, {double? waist}) {
  var s = 0;
  final a = p.age;
  s += a < 35 ? 0 : (a < 50 ? 20 : 30);
  final w = waist ?? p.waistCm;
  if (w != null) {
    if (p.sexMale) {
      s += w < 90 ? 0 : (w < 100 ? 10 : 20);
    } else {
      s += w < 80 ? 0 : (w < 90 ? 10 : 20);
    }
  }
  s += p.activity >= 2 ? 0 : (p.activity == 1 ? 20 : 30);
  s += p.familyDiabetes >= 2 ? 20 : (p.familyDiabetes == 1 ? 10 : 0);
  return (score: s, level: s >= 60 ? 'high' : (s >= 30 ? 'moderate' : 'low'));
}

ScreeningResult assessDiabetes(DiabetesInput i, {DateTime? now}) {
  final m = ModelRegistry.instance;
  final p = i.profile;
  final safety = <String>[];
  final advice = <String>[];
  final reasons = <Reason>[];
  var triage = Triage.green;
  var headline = 'dm_head_low';
  int? floor;

  final g = i.glucose;
  // ---- safety rules ----
  if (g != null) {
    if (g < 54) {
      safety.add('safe_hypo_severe');
      triage = Triage.red;
      advice.add('adv_hypo_now');
    } else if (g < 70) {
      safety.add('safe_hypo');
      triage = Triage.yellow;
      advice.add('adv_hypo_now');
    } else if (g >= 300 || (g >= 250 && i.symptoms.length >= 2)) {
      safety.add('safe_hyper_severe');
      triage = Triage.red;
      advice.add('adv_hyper_now');
    }
  }

  // ---- clinical cut-offs (ADA) ----
  String rule = 'none';
  if (i.hba1c != null) {
    if (i.hba1c! >= 6.5) {
      rule = 'diabetes';
    } else if (i.hba1c! >= 5.7) {
      rule = 'pre';
    }
  }
  if (g != null && g >= 70) {
    if (i.glucoseType == GlucoseType.fasting) {
      if (g >= 126) {
        rule = 'diabetes';
      } else if (g >= 100 && rule != 'diabetes') {
        rule = 'pre';
      }
    } else {
      if (g >= 200) {
        rule = 'diabetes';
      } else if (g >= 140 && rule == 'none') {
        rule = 'check';
      }
    }
  }
  if (rule == 'diabetes') {
    headline = 'dm_head_likely';
    floor = 85;
    triage = maxTriage(triage, Triage.yellow);
    advice.addAll(['adv_dm_confirm_lab', 'adv_dm_clinic_week']);
    reasons.add(Reason('f_glucose', 3.0, value: g != null ? '${fmt(g)} mg/dL' : 'HbA1c ${i.hba1c}%'));
  } else if (rule == 'pre') {
    headline = 'dm_head_pre';
    floor = 60;
    triage = maxTriage(triage, Triage.yellow);
    advice.addAll(['adv_pre_reverse', 'adv_walk_after_meal']);
    reasons.add(Reason('f_glucose', 2.0, value: g != null ? '${fmt(g)} mg/dL' : 'HbA1c ${i.hba1c}%'));
  } else if (rule == 'check') {
    advice.add('adv_check_fasting');
  }

  // ---- AI models ----
  final bmi = p.bmi;
  final fut = m['diabetes_future'].predict({
    'age': p.age.toDouble(),
    'sex_male': p.sexMale ? 1 : 0,
    'bmi': bmi,
    'sbp': i.sbp,
    'dbp': i.dbp,
    'fasting_glucose': (i.glucoseType == GlucoseType.fasting && g != null && g < 126) ? g : null,
    'family_history_diabetes': p.familyDiabetes > 0 ? 1 : 0,
    'smoker': p.smoker ? 1 : 0,
  });
  final nowM = m['diabetes_now'].predict({
    'age': p.age.toDouble(),
    'sex_male': p.sexMale ? 1 : 0,
    'bmi': bmi,
    'sbp': i.sbp,
    'dbp': i.dbp,
    'pulse': i.pulse,
    'random_glucose': g,
    'family_history_diabetes': p.familyDiabetes > 0 ? 1 : 0,
    'family_history_hypertension': p.familyHypertension ? 1 : 0,
  });
  var score = 0.6 * riskScore(fut) + 0.4 * riskScore(nowM);

  // symptoms (classic diabetes symptoms raise concern)
  final classic = i.symptoms.intersection({'thirst', 'urination', 'weight_loss', 'blurred_vision', 'slow_healing'});
  if (classic.isNotEmpty) {
    score += 6.0 * classic.length;
    reasons.add(Reason('f_symptoms', 0.4 * classic.length, value: '${classic.length}'));
    if (classic.length >= 2 && g == null) advice.add('adv_test_sugar_soon');
  }
  // lifestyle from smartwatch (A6)
  if (i.stepsPerDay != null) {
    if (i.stepsPerDay! < 4000) {
      score += 4;
      reasons.add(Reason('f_low_steps', 0.3, value: fmt(i.stepsPerDay!)));
      advice.add('adv_more_steps');
    } else if (i.stepsPerDay! > 8000) {
      score -= 3;
      reasons.add(Reason('f_low_steps', 0.2, value: fmt(i.stepsPerDay!), increases: false));
    }
  }
  if (i.sleepHours != null && (i.sleepHours! < 6 || i.sleepHours! > 9.5)) {
    score += 2;
    reasons.add(Reason('f_sleep', 0.15, value: fmt(i.sleepHours!, 1)));
  }
  if (floor != null) score = math.max(score, floor.toDouble());
  final s = clampScore(score);

  if (rule == 'none' || rule == 'check') {
    if (fut.value >= fut.model.thresholds['high']! || s >= 70) {
      headline = 'dm_head_high_risk';
      triage = maxTriage(triage, Triage.yellow);
      advice.addAll(['adv_test_sugar_soon', 'adv_walk_after_meal']);
    } else if (s >= 40) {
      headline = 'dm_head_moderate';
      advice.add('adv_walk_after_meal');
    } else {
      advice.add('adv_keep_healthy');
    }
  }
  if (safety.isNotEmpty) headline = safety.first.replaceFirst('safe_', 'dm_head_');

  reasons.addAll(reasonsFromModel(fut, values: {
    'f_age': '${p.age}',
    'f_bmi': bmi == null ? '-' : fmt(bmi, 1),
    'f_bp': i.sbp == null ? '-' : '${fmt(i.sbp!)}/${fmt(i.dbp ?? 0)}',
    'f_glucose': g == null ? '-' : '${fmt(g)} mg/dL',
  }));
  final merged = _mergeReasons(reasons);

  var conf = Confidence.low;
  if (i.hba1c != null || (g != null && i.glucoseFromDevice)) {
    conf = Confidence.high;
  } else if (g != null || i.sbp != null) {
    conf = Confidence.medium;
  }
  if (i.readingFlags.isNotEmpty && conf == Confidence.high) conf = Confidence.medium;
  if (conf == Confidence.low) advice.add('adv_add_reading_for_confidence');

  final base = idrs(p);
  return ScreeningResult(
    id: newId(),
    profileId: p.id,
    module: Module.diabetes,
    time: now ?? DateTime.now(),
    score: s,
    triage: triage,
    confidence: conf,
    headline: headline,
    reasons: merged,
    advice: advice.toSet().toList(),
    safety: safety,
    sources: [
      if (g != null) i.glucoseFromDevice ? DataSource.device : DataSource.manual,
      DataSource.questions,
    ],
    inputs: {
      'glucose': g,
      'glucoseType': i.glucoseType.name,
      'hba1c': i.hba1c,
      'sbp': i.sbp,
      'dbp': i.dbp,
      'symptoms': i.symptoms.toList(),
      'steps': i.stepsPerDay,
      'bmi': bmi,
    },
    details: {
      'p_future_3y': fut.value,
      'p_now': nowM.value,
      'pct_future': fut.percentile,
      'pct_now': nowM.percentile,
      'rule': rule,
      'idrs': base.score,
      'idrs_level': base.level,
      'flags': i.readingFlags,
    },
  );
}

List<Reason> _mergeReasons(List<Reason> rs) {
  final byKey = <String, Reason>{};
  for (final r in rs) {
    final old = byKey[r.key];
    if (old == null || r.impact > old.impact) {
      byKey[r.key] = Reason(r.key, math.max(r.impact, old?.impact ?? 0), value: r.value ?? old?.value, increases: r.increases);
    }
  }
  final out = byKey.values.toList()..sort((a, b) => b.impact.compareTo(a.impact));
  return out;
}

// ============================================================================================
// Blood pressure (A2) - ISH 2020 categories, 7-day home protocol
// ============================================================================================

String bpCategory(double sys, double dia) {
  if (sys >= 180 || dia >= 110) return 'crisis';
  if (sys >= 160 || dia >= 100) return 'grade2';
  if (sys >= 140 || dia >= 90) return 'grade1';
  if (sys >= 130 || dia >= 85) return 'high_normal';
  if (sys < 90 || dia < 60) return 'low';
  return 'normal';
}

/// Home BP protocol: day 1 is discarded, then the average of all remaining readings (ESH method).
({double sys, double dia, int days, int n})? homeAverage(List<Reading> bp) {
  if (bp.isEmpty) return null;
  final sorted = [...bp]..sort((a, b) => a.time.compareTo(b.time));
  final firstDay = DateTime(sorted.first.time.year, sorted.first.time.month, sorted.first.time.day);
  final days = sorted.map((r) => DateTime(r.time.year, r.time.month, r.time.day)).toSet();
  final use = days.length >= 3 ? sorted.where((r) => r.time.isAfter(firstDay.add(const Duration(days: 1)))).toList() : sorted;
  if (use.isEmpty) return null;
  final sys = use.map((r) => r.value).reduce((a, b) => a + b) / use.length;
  final dia = use.map((r) => r.value2 ?? 0).reduce((a, b) => a + b) / use.length;
  return (sys: sys, dia: dia, days: days.length, n: use.length);
}

class BpInput {
  BpInput({required this.profile, this.readings = const [], this.homeReadings = const [], this.fromDevice = false,
      this.symptoms = const {}, this.fastingGlucose, this.drinker = false, this.restedMinutes, this.readingFlags = const []});
  final Profile profile;

  /// Today's readings (usually 2, one minute apart).
  final List<Reading> readings;

  /// Readings of the last 7 days for the home protocol.
  final List<Reading> homeReadings;
  final bool fromDevice;

  /// headache_severe | chest_pain | breathless | weakness_one_side | vision | confusion | nosebleed
  final Set<String> symptoms;
  final double? fastingGlucose;
  final bool drinker;
  final int? restedMinutes;
  final List<String> readingFlags;
}

ScreeningResult assessBp(BpInput i, {DateTime? now}) {
  final p = i.profile;
  final safety = <String>[];
  final advice = <String>[];
  final reasons = <Reason>[];
  final flags = [...i.readingFlags];
  var triage = Triage.green;
  String headline;
  double score;
  final details = <String, dynamic>{};

  final organ = i.symptoms.intersection({'chest_pain', 'breathless', 'weakness_one_side', 'vision', 'confusion'});
  final ml = ModelRegistry.instance['hypertension'].predict({
    'age': p.age.toDouble(),
    'sex_male': p.sexMale ? 1 : 0,
    'bmi': p.bmi,
    'fasting_glucose': i.fastingGlucose,
    'family_history_diabetes': p.familyDiabetes > 0 ? 1 : 0,
    'smoker': p.smoker ? 1 : 0,
    'drinker': i.drinker ? 1 : 0,
  });
  details['p_ml'] = ml.value;
  details['pct_ml'] = ml.percentile;

  if (i.readings.isNotEmpty) {
    final sys = i.readings.map((r) => r.value).reduce((a, b) => a + b) / i.readings.length;
    final dia = i.readings.map((r) => r.value2 ?? 0).reduce((a, b) => a + b) / i.readings.length;
    final cat = bpCategory(sys, dia);
    details.addAll({'sys': sys, 'dia': dia, 'category': cat});
    headline = 'bp_head_$cat';
    score = const {'low': 30, 'normal': 12, 'high_normal': 40, 'grade1': 66, 'grade2': 84, 'crisis': 97}[cat]!.toDouble();
    reasons.add(Reason('f_bp', 3, value: '${fmt(sys)}/${fmt(dia)}'));
    switch (cat) {
      case 'crisis':
        if (organ.isNotEmpty) {
          safety.add('safe_bp_emergency');
          triage = Triage.red;
          advice.add('adv_bp_emergency');
        } else {
          safety.add('safe_bp_very_high');
          triage = Triage.red;
          advice.addAll(['adv_bp_rest_recheck', 'adv_bp_clinic_today']);
        }
      case 'grade2':
        triage = Triage.yellow;
        advice.addAll(['adv_bp_clinic_week', 'adv_less_salt']);
      case 'grade1':
        triage = Triage.yellow;
        advice.addAll(['adv_bp_home_protocol', 'adv_less_salt', 'adv_bp_clinic_week']);
      case 'high_normal':
        advice.addAll(['adv_less_salt', 'adv_more_steps']);
      case 'low':
        if (i.symptoms.contains('dizzy') || i.symptoms.contains('faint')) {
          triage = Triage.yellow;
          advice.add('adv_low_bp');
        }
      default:
        advice.add('adv_keep_healthy');
    }
    if (i.readings.length >= 2) {
      final diff = (i.readings[0].value - i.readings[1].value).abs();
      if (diff > 15) flags.add('flag_bp_unstable');
    }
  } else {
    // no BP machine: AI risk only
    headline = ml.value >= ml.model.thresholds['high']! ? 'bp_head_ml_high' : (ml.value >= ml.model.thresholds['moderate']! ? 'bp_head_ml_moderate' : 'bp_head_ml_low');
    score = riskScore(ml);
    // keep the number inside the band the headline names
    if (headline == 'bp_head_ml_high') score = math.max(score, 70.0);
    if (headline == 'bp_head_ml_moderate') score = score.clamp(40, 69).toDouble();
    if (headline == 'bp_head_ml_low') score = math.min(score, 39.0);
    if (headline == 'bp_head_ml_high') triage = Triage.yellow;
    advice.addAll(['adv_measure_bp', 'adv_less_salt']);
    reasons.addAll(reasonsFromModel(ml, values: {'f_age': '${p.age}', 'f_bmi': p.bmi == null ? '-' : fmt(p.bmi!, 1)}));
  }

  if (organ.isNotEmpty && triage != Triage.red && (details['sys'] as double? ?? 0) >= 160) {
    safety.add('safe_bp_emergency');
    triage = Triage.red;
    advice.add('adv_bp_emergency');
  }

  final home = homeAverage(i.homeReadings);
  if (home != null && home.n >= 4) {
    details.addAll({'home_sys': home.sys, 'home_dia': home.dia, 'home_days': home.days, 'home_n': home.n});
    final homeHigh = home.sys >= 135 || home.dia >= 85;
    details['home_high'] = homeHigh;
    if (homeHigh) {
      triage = maxTriage(triage, Triage.yellow);
      advice.add('adv_bp_home_high');
      score = math.max(score, 70.0);
    }
  }
  if (safety.isNotEmpty) headline = safety.first.replaceFirst('safe_bp_', 'bp_head_');
  if (i.readings.isNotEmpty) {
    reasons.addAll(reasonsFromModel(ml, values: {'f_age': '${p.age}', 'f_bmi': p.bmi == null ? '-' : fmt(p.bmi!, 1)}).take(2));
  }

  final conf = i.readings.isEmpty
      ? Confidence.low
      : (home != null && home.n >= 8
          ? Confidence.high
          : (i.fromDevice && i.readings.length >= 2 && flags.isEmpty ? Confidence.high : Confidence.medium));
  if (i.restedMinutes != null && i.restedMinutes! < 5 && i.readings.isNotEmpty) advice.add('adv_bp_rest_first');

  return ScreeningResult(
    id: newId(),
    profileId: p.id,
    module: Module.bp,
    time: now ?? DateTime.now(),
    score: clampScore(score),
    triage: triage,
    confidence: conf,
    headline: headline,
    reasons: _mergeReasons(reasons),
    advice: advice.toSet().toList(),
    safety: safety,
    sources: [if (i.readings.isNotEmpty) i.fromDevice ? DataSource.device : DataSource.manual, DataSource.questions],
    inputs: {
      'readings': i.readings.map((r) => [r.value, r.value2]).toList(),
      'symptoms': i.symptoms.toList(),
    },
    details: details..['flags'] = flags,
  );
}

// ============================================================================================
// Anemia (A3) - WHO Hb cut-offs, CBC model, eyelid photo model (beta), symptom checklist
// ============================================================================================

double whoHbCutoff({required int ageYears, required bool male, bool pregnant = false, double? ageMonths}) {
  if (ageMonths != null && ageMonths < 24) return 10.5; // WHO 2024, 6-23 months
  if (ageYears < 5) return 11.0;
  if (pregnant) return 11.0;
  if (ageYears < 12) return 11.5;
  if (ageYears < 15) return 12.0;
  return male ? 13.0 : 12.0;
}

String hbSeverity(double hb, double cutoff, {bool child = false, bool pregnant = false}) {
  if (hb >= cutoff) return 'none';
  final severe = (child || pregnant) ? 7.0 : 8.0;
  final moderateTop = (child || pregnant) ? 10.0 : 11.0;
  if (hb < severe) return 'severe';
  if (hb < moderateTop) return 'moderate';
  return 'mild';
}

class AnemiaInput {
  AnemiaInput({required this.profile, this.hb, this.rbc, this.pcv, this.mcv, this.mch, this.mchc, this.eyelidFeatures,
      this.symptoms = const {}, this.riskFactors = const {}});
  final Profile profile;
  final double? hb, rbc, pcv, mcv, mch, mchc;
  final Map<String, double>? eyelidFeatures;

  /// tired | breathless_effort | dizzy | pale | headache | cold_hands | palpitations | chest_pain | fainting
  final Set<String> symptoms;

  /// heavy_periods | pregnant | low_iron_diet | tea_with_meals | worms | recent_bleeding | many_pregnancies | child_6_23
  final Set<String> riskFactors;
}

ScreeningResult assessAnemia(AnemiaInput i, {DateTime? now}) {
  final p = i.profile;
  final reg = ModelRegistry.instance;
  final advice = <String>[];
  final safety = <String>[];
  final reasons = <Reason>[];
  final details = <String, dynamic>{};
  var triage = Triage.green;
  String headline;
  double score;
  Confidence conf;

  final symScore = i.symptoms.length * 6 + i.riskFactors.length * 5;
  if (i.symptoms.isNotEmpty) reasons.add(Reason('f_symptoms', 0.3 * i.symptoms.length, value: '${i.symptoms.length}'));
  if (i.riskFactors.isNotEmpty) reasons.add(Reason('f_risk_factors', 0.25 * i.riskFactors.length, value: '${i.riskFactors.length}'));

  if (i.hb != null) {
    final cut = whoHbCutoff(ageYears: p.age, male: p.sexMale, pregnant: p.pregnant || i.riskFactors.contains('pregnant'));
    final sev = hbSeverity(i.hb!, cut, child: p.age < 5, pregnant: p.pregnant || i.riskFactors.contains('pregnant'));
    details.addAll({'hb': i.hb, 'cutoff': cut, 'severity': sev});
    reasons.add(Reason('f_hb', 3, value: '${fmt(i.hb!, 1)} g/dL', increases: i.hb! < cut));
    if (i.mcv != null) {
      final type = i.mcv! < 80 ? 'micro' : (i.mcv! > 100 ? 'macro' : 'normo');
      details['rbc_type'] = type;
      if (sev != 'none') {
        advice.add(type == 'micro' ? 'adv_an_iron_type' : (type == 'macro' ? 'adv_an_b12_type' : 'adv_an_normo_type'));
        reasons.add(Reason('f_mcv', 1.2, value: '${fmt(i.mcv!)} fL'));
      }
    }
    final cbc = reg['anemia_cbc'].predict({
      'age_years': p.age.toDouble(),
      'sex_male': p.sexMale ? 1 : 0,
      'hb_g_dl': i.hb,
      'rbc_million_per_ul': i.rbc,
      'pcv_percent': i.pcv,
      'mcv_fl': i.mcv,
      'mch_pg': i.mch,
      'mchc_g_dl': i.mchc,
    });
    details['p_cbc'] = cbc.value;
    details['model_agrees'] = (cbc.value >= 0.5) == (sev != 'none');
    headline = 'an_head_$sev';
    score = const {'none': 15, 'mild': 55, 'moderate': 75, 'severe': 95}[sev]!.toDouble();
    conf = Confidence.high;
    switch (sev) {
      case 'severe':
        safety.add('safe_hb_severe');
        triage = Triage.red;
        advice.add('adv_an_severe_now');
      case 'moderate':
        triage = Triage.yellow;
        advice.addAll(['adv_an_clinic_week', 'adv_iron_food']);
      case 'mild':
        triage = Triage.yellow;
        advice.addAll(['adv_iron_food', 'adv_no_tea_meals']);
      default:
        advice.add('adv_keep_healthy');
    }
  } else {
    double? pEye;
    if (i.eyelidFeatures != null) {
      final eye = reg['anemia_eyelid'].predict(i.eyelidFeatures!);
      pEye = eye.value;
      details['p_eyelid'] = pEye;
      reasons.add(Reason('f_eyelid_colour', (pEye - 0.5).abs() * 4, value: '${(pEye * 100).round()}%', increases: pEye >= 0.5));
    }
    final symPart = math.min(60, symScore).toDouble();
    score = pEye == null ? 10 + symPart : 0.55 * (pEye * 100) + 0.45 * (10 + symPart);
    conf = pEye != null && i.symptoms.isNotEmpty ? Confidence.medium : Confidence.low;
    if (score >= 60) {
      headline = 'an_head_possible';
      triage = Triage.yellow;
      advice.addAll(['adv_an_get_hb', 'adv_iron_food']);
    } else if (score >= 35) {
      headline = 'an_head_some_signs';
      advice.addAll(['adv_an_get_hb', 'adv_iron_food']);
    } else {
      headline = 'an_head_unlikely';
      advice.add('adv_iron_food');
    }
    advice.add('adv_an_photo_beta');
  }
  if (i.symptoms.contains('chest_pain') || i.symptoms.contains('fainting')) {
    safety.add('safe_an_symptoms');
    triage = Triage.red;
    advice.add('adv_an_severe_now');
  }
  if (i.riskFactors.contains('pregnant')) advice.add('adv_an_pregnant');
  if (safety.isNotEmpty && i.hb == null) headline = 'an_head_danger';

  return ScreeningResult(
    id: newId(),
    profileId: p.id,
    module: Module.anemia,
    time: now ?? DateTime.now(),
    score: clampScore(score),
    triage: triage,
    confidence: conf,
    headline: headline,
    reasons: _mergeReasons(reasons),
    advice: advice.toSet().toList(),
    safety: safety,
    sources: [
      if (i.hb != null) DataSource.manual,
      if (i.eyelidFeatures != null) DataSource.photo,
      DataSource.questions,
    ],
    inputs: {'hb': i.hb, 'mcv': i.mcv, 'symptoms': i.symptoms.toList(), 'risk': i.riskFactors.toList()},
    details: details,
  );
}

// ============================================================================================
// Jaundice (A4) - newborn photo model + danger signs; adult questions
// ============================================================================================

class JaundiceInput {
  JaundiceInput({required this.profile, required this.newborn, this.ageDays, this.gestationWeeks, this.birthWeightG,
      this.photoFeatures, this.signs = const {}});
  final Profile profile;
  final bool newborn;
  final double? ageDays;
  final double? gestationWeeks;
  final double? birthWeightG;
  final Map<String, double>? photoFeatures;

  /// newborn: first_24h | poor_feeding | very_sleepy | palms_soles_yellow | fever | dark_urine | pale_stool | high_cry
  /// adult  : yellow_eyes | dark_urine | pale_stool | itching | belly_pain | fever | confusion | vomit_blood | swelling
  final Set<String> signs;
}

ScreeningResult assessJaundice(JaundiceInput i, {DateTime? now}) {
  final reg = ModelRegistry.instance;
  final safety = <String>[];
  final advice = <String>[];
  final reasons = <Reason>[];
  final details = <String, dynamic>{};
  var triage = Triage.green;
  String headline;
  double score;
  var conf = Confidence.low;

  if (i.newborn) {
    final danger = i.signs.intersection({'first_24h', 'poor_feeding', 'very_sleepy', 'palms_soles_yellow', 'fever', 'high_cry', 'pale_stool'});
    if (danger.isNotEmpty) {
      safety.add('safe_nb_danger');
      triage = Triage.red;
      advice.add('adv_nb_hospital_now');
      reasons.add(Reason('f_danger_signs', 3, value: '${danger.length}'));
    }
    if (i.photoFeatures != null) {
      final inputs = {
        ...i.photoFeatures!,
        'age_days': i.ageDays,
        'gestational_age_weeks': i.gestationWeeks,
        'birth_weight_g': i.birthWeightG,
      };
      final bili = reg['jaundice_bili'].predict(inputs);
      final treat = reg['jaundice_treat'].predict(inputs);
      final est = bili.value.clamp(0.0, 30.0);
      details.addAll({'bili_est': est, 'p_treat': treat.value});
      // preterm babies are treated at lower levels
      final preterm = (i.gestationWeeks ?? 40) < 37;
      final highCut = preterm ? 12.0 : 15.0, veryHighCut = preterm ? 15.0 : 18.0;
      score = math.max(est / 20 * 100, treat.value * 100);
      conf = Confidence.medium;
      if (est >= veryHighCut || treat.value >= 0.75) {
        headline = 'jx_head_nb_high';
        triage = Triage.red;
        advice.add('adv_nb_hospital_today');
      } else if (est >= highCut || treat.value >= 0.5) {
        headline = 'jx_head_nb_moderate';
        triage = maxTriage(triage, Triage.yellow);
        advice.add('adv_nb_doctor_test');
      } else {
        headline = 'jx_head_nb_low';
        advice.addAll(['adv_nb_feed_often', 'adv_nb_recheck']);
      }
      reasons.addAll(reasonsFromModel(treat, values: {
        'f_age_days': i.ageDays == null ? '-' : fmt(i.ageDays!, 1),
        'f_ga': i.gestationWeeks == null ? '-' : fmt(i.gestationWeeks!),
        'f_bw': i.birthWeightG == null ? '-' : '${fmt(i.birthWeightG!)} g',
      }, fallbackKey: 'f_skin_yellow'));
      advice.add('adv_nb_photo_beta');
    } else {
      score = danger.isNotEmpty ? 90 : 25 + 10.0 * i.signs.length;
      headline = danger.isNotEmpty ? 'jx_head_nb_danger' : 'jx_head_nb_need_photo';
      advice.add('adv_nb_take_photo');
    }
    if (danger.isNotEmpty) headline = 'jx_head_nb_danger';
  } else {
    final red = i.signs.intersection({'confusion', 'vomit_blood'});
    final liver = i.signs.intersection({'yellow_eyes', 'dark_urine', 'pale_stool', 'itching', 'belly_pain', 'fever', 'swelling'});
    score = 10 + 13.0 * liver.length;
    if (red.isNotEmpty) {
      safety.add('safe_adult_liver_danger');
      triage = Triage.red;
      headline = 'jx_head_adult_danger';
      advice.add('adv_hospital_now');
      score = 95;
    } else if (i.signs.contains('yellow_eyes') || liver.length >= 2) {
      headline = 'jx_head_adult_possible';
      triage = Triage.yellow;
      advice.addAll(['adv_jx_lft', 'adv_jx_hepatitis_test', 'adv_jx_clean_water']);
    } else {
      headline = 'jx_head_adult_unlikely';
      advice.add('adv_jx_clean_water');
    }
    if (liver.isNotEmpty) reasons.add(Reason('f_liver_signs', 0.4 * liver.length, value: '${liver.length}'));
    conf = Confidence.low;
    // beta eye-white colour check (adults): a yellow eye white raises concern like the "yellow eyes" sign
    final eye = i.photoFeatures?['eye_yellow'];
    if (eye != null) {
      details['eye_yellow'] = eye;
      if (eye >= 0.6) {
        reasons.add(Reason('f_eye_photo_yellow', 1.2, value: '${(eye * 100).round()}%'));
        score = math.max(score, 60.0);
        if (triage == Triage.green) {
          triage = Triage.yellow;
          headline = 'jx_head_adult_possible';
          advice.addAll(['adv_jx_lft', 'adv_jx_hepatitis_test']);
        }
      } else if (eye >= 0.35) {
        reasons.add(Reason('f_eye_photo_yellow', 0.5, value: '${(eye * 100).round()}%'));
        score = math.max(score, 40.0);
      } else {
        reasons.add(Reason('f_eye_photo_yellow', 0.2, value: '${(eye * 100).round()}%', increases: false));
      }
      advice.add('adv_eye_photo_beta');
    }
  }

  return ScreeningResult(
    id: newId(),
    profileId: i.profile.id,
    module: Module.jaundice,
    time: now ?? DateTime.now(),
    score: clampScore(score),
    triage: triage,
    confidence: conf,
    headline: headline,
    reasons: _mergeReasons(reasons),
    advice: advice.toSet().toList(),
    safety: safety,
    sources: [if (i.photoFeatures != null) DataSource.photo, DataSource.questions],
    inputs: {'newborn': i.newborn, 'ageDays': i.ageDays, 'ga': i.gestationWeeks, 'bw': i.birthWeightG, 'signs': i.signs.toList()},
    details: details,
  );
}

// ============================================================================================
// Breathing (A5) - WHO breathing-rate cut-offs, SpO2, TB symptoms, cough / breath / lung sound models
// ============================================================================================

/// WHO IMCI fast-breathing cut-offs (breaths per minute).
int fastBreathingCutoff({required int ageYears, double? ageMonths}) {
  final months = ageMonths ?? ageYears * 12.0;
  if (months < 2) return 60;
  if (months < 12) return 50;
  if (months < 60) return 40;
  if (ageYears < 12) return 30;
  return 25;
}

class RespInput {
  RespInput({required this.profile, this.breathsPerMinute, this.spo2, this.pulse, this.coughFeatures, this.breathFeatures,
      this.lungFeatures, this.symptoms = const {}, this.coughWeeks});
  final Profile profile;
  final double? breathsPerMinute;
  final double? spo2;
  final double? pulse;
  final Map<String, double>? coughFeatures;
  final Map<String, double>? breathFeatures;
  final Map<String, double>? lungFeatures;

  /// cough | fever | breathless_rest | breathless_walk | wheeze | chest_pain | blood_sputum | night_sweats |
  /// weight_loss | blue_lips | chest_indrawing | cant_speak | smoke_exposure
  final Set<String> symptoms;
  final double? coughWeeks;
}

ScreeningResult assessRespiratory(RespInput i, {DateTime? now}) {
  final reg = ModelRegistry.instance;
  final p = i.profile;
  final safety = <String>[];
  final advice = <String>[];
  final reasons = <Reason>[];
  final details = <String, dynamic>{};
  var triage = Triage.green;
  var score = 10.0;
  var conf = Confidence.low;

  final red = i.symptoms.intersection({'breathless_rest', 'blue_lips', 'chest_indrawing', 'cant_speak'});
  if (red.isNotEmpty) {
    safety.add('safe_resp_danger');
    triage = Triage.red;
    advice.add('adv_resp_emergency');
    score = 95;
    reasons.add(Reason('f_danger_signs', 3, value: '${red.length}'));
  }
  if (i.spo2 != null) {
    details['spo2'] = i.spo2;
    reasons.add(Reason('f_spo2', i.spo2! < 95 ? 2.5 : 0.5, value: '${fmt(i.spo2!)}%', increases: i.spo2! < 95));
    conf = Confidence.high;
    if (i.spo2! < 92) {
      safety.add('safe_spo2_low');
      triage = Triage.red;
      advice.add('adv_resp_emergency');
      score = math.max(score, 92);
    } else if (i.spo2! < 95) {
      triage = maxTriage(triage, Triage.yellow);
      score = math.max(score, 65);
      advice.add('adv_resp_clinic_today');
    }
  }
  if (i.breathsPerMinute != null) {
    final cut = fastBreathingCutoff(ageYears: p.age);
    final rr = i.breathsPerMinute!;
    details.addAll({'rr': rr, 'rr_cutoff': cut});
    final fast = rr >= cut;
    reasons.add(Reason('f_resp_rate', fast ? 2.2 : 0.4, value: '${fmt(rr)}/min', increases: fast));
    if (conf == Confidence.low) conf = Confidence.medium;
    if (p.age >= 12 && rr >= 30) {
      safety.add('safe_rr_very_fast');
      triage = Triage.red;
      advice.add('adv_resp_emergency');
      score = math.max(score, 90);
    } else if (fast) {
      triage = maxTriage(triage, Triage.yellow);
      score = math.max(score, 70.0);
      advice.add('adv_resp_clinic_today');
    }
  }

  final probs = <double>[];
  if (i.coughFeatures != null) {
    final c = reg['resp_cough'].predict(i.coughFeatures!);
    details['p_cough'] = c.value;
    probs.add(c.value);
    reasons.add(Reason('f_cough_sound', (c.value - 0.4).abs() * 3, value: '${(c.value * 100).round()}%', increases: c.value >= 0.45));
  }
  if (i.breathFeatures != null) {
    final b = reg['resp_breath'].predict(i.breathFeatures!);
    details['p_breath'] = b.value;
    probs.add(b.value);
    reasons.add(Reason('f_breath_sound', (b.value - 0.4).abs() * 3, value: '${(b.value * 100).round()}%', increases: b.value >= 0.45));
  }
  if (i.lungFeatures != null) {
    final l = reg['resp_lung'].predict(i.lungFeatures!);
    details['p_lung'] = l.value;
    probs.add(l.value);
    reasons.add(Reason('f_lung_sound', (l.value - 0.3).abs() * 3, value: '${(l.value * 100).round()}%', increases: l.value >= 0.4));
  }
  final soundScore = probs.isEmpty ? null : probs.reduce((a, b) => a + b) / probs.length * 100;

  final tb = i.symptoms.intersection({'blood_sputum', 'night_sweats', 'weight_loss', 'fever'});
  final longCough = (i.coughWeeks ?? 0) >= 2;
  var symScore = 8.0 * i.symptoms.difference(red).length + (longCough ? 15 : 0);
  if (longCough || i.symptoms.contains('blood_sputum')) {
    advice.add('adv_tb_test');
    triage = maxTriage(triage, Triage.yellow);
    reasons.add(Reason('f_long_cough', 1.5, value: '${fmt(i.coughWeeks ?? 0)} wk'));
    details['tb_screen_positive'] = longCough && tb.isNotEmpty || i.symptoms.contains('blood_sputum');
  }
  if (i.symptoms.contains('wheeze')) advice.add('adv_asthma_check');
  if (i.symptoms.contains('smoke_exposure')) advice.add('adv_smoke');

  final combined = soundScore == null ? 10 + symScore : 0.5 * soundScore + 0.5 * (10 + symScore);
  score = math.max(score, combined);
  if (triage == Triage.green && score >= 55) triage = Triage.yellow;
  if (soundScore != null && conf == Confidence.low) conf = Confidence.medium;

  String headline;
  if (safety.isNotEmpty) {
    headline = 'rs_head_danger';
  } else if (triage == Triage.yellow) {
    headline = details['tb_screen_positive'] == true ? 'rs_head_tb' : 'rs_head_concern';
    advice.add('adv_resp_clinic_week');
  } else {
    headline = 'rs_head_ok';
    advice.add('adv_resp_home_care');
  }
  if (probs.isNotEmpty) advice.add('adv_sound_beta');

  return ScreeningResult(
    id: newId(),
    profileId: p.id,
    module: Module.respiratory,
    time: now ?? DateTime.now(),
    score: clampScore(score),
    triage: triage,
    confidence: conf,
    headline: headline,
    reasons: _mergeReasons(reasons),
    advice: advice.toSet().toList(),
    safety: safety,
    sources: [if (probs.isNotEmpty) DataSource.audio, if (i.spo2 != null) DataSource.device, DataSource.questions],
    inputs: {'rr': i.breathsPerMinute, 'spo2': i.spo2, 'symptoms': i.symptoms.toList(), 'coughWeeks': i.coughWeeks},
    details: details,
  );
}

// ============================================================================================
// Combined heart risk (B5), Reading Quality AI (I2), personal baseline (B10)
// ============================================================================================

/// Sugar and BP together: both raised -> one heart-risk warning.
({bool warn, int score})? combinedHeartRisk(ScreeningResult? dm, ScreeningResult? bp) {
  if (dm == null || bp == null) return null;
  final s = ((dm.score + bp.score) / 2 + (dm.score >= 50 && bp.score >= 50 ? 10 : 0)).round().clamp(0, 100);
  return (warn: dm.triage != Triage.green && bp.triage != Triage.green, score: s);
}

/// Flags readings that don't make sense (main innovation, I2).
List<String> readingQualityFlags({
  required String type,
  required double value,
  double? value2,
  String? tag,
  DateTime? time,
  List<Reading> history = const [],
  DateTime? lastMeal,
  double? stepsLast10Min,
  double? restingHr,
}) {
  final flags = <String>[];
  final t = time ?? DateTime.now();
  if (type == 'bp') {
    if (stepsLast10Min != null && stepsLast10Min > 200) flags.add('flag_bp_after_walk');
    if (value2 != null && value - value2 < 15) flags.add('flag_bp_narrow');
    if (value < 70 || value > 260 || (value2 ?? 80) < 40 || (value2 ?? 80) > 160) flags.add('flag_impossible');
    final recent = history.where((r) => r.type == 'bp' && t.difference(r.time).inMinutes.abs() <= 10).toList();
    if (recent.isNotEmpty && (recent.last.value - value).abs() > 15) flags.add('flag_bp_unstable');
  }
  if (type == 'glucose') {
    if (value < 20 || value > 600) flags.add('flag_impossible');
    if (tag == 'fasting' && lastMeal != null && t.difference(lastMeal).inHours < 8) flags.add('flag_not_fasting');
    final same = history.where((r) => r.type == 'glucose').toList();
    if (same.length >= 5) {
      final avg = same.map((r) => r.value).reduce((a, b) => a + b) / same.length;
      final lastHour = same.where((r) => t.difference(r.time).inMinutes.abs() < 90).toList();
      if (value > avg + 150 && tag != 'after_meal') flags.add('flag_glucose_spike_wash_hands');
      if (lastHour.isNotEmpty && (lastHour.last.value - value).abs() > 80) flags.add('flag_glucose_jump');
    }
  }
  if (type == 'pulse' && value > 120 && (restingHr ?? 0) < 100) flags.add('flag_pulse_high_rest');
  if (type == 'spo2' && value < 80) flags.add('flag_spo2_check_finger');
  return flags;
}

/// Alerts when a reading is unusual FOR THIS PERSON (B10): more than 2 standard deviations from their last 14 readings.
({bool unusual, double mean, double sd})? personalBaseline(List<Reading> history, double value) {
  if (history.length < 7) return null;
  final last = history.length > 14 ? history.sublist(history.length - 14) : history;
  final mean = last.map((r) => r.value).reduce((a, b) => a + b) / last.length;
  final sd = math.sqrt(last.map((r) => math.pow(r.value - mean, 2)).reduce((a, b) => a + b) / last.length);
  final unusual = sd > 0 && (value - mean).abs() > math.max(2 * sd, mean * 0.12);
  return (unusual: unusual, mean: mean, sd: sd);
}

/// Estimated 3-month average glucose -> HbA1c (ADAG formula, Nathan 2008). Only with >= 14 readings (C3).
double? estimatedA1c(List<Reading> glucose) {
  if (glucose.length < 14) return null;
  final avg = glucose.map((r) => r.value).reduce((a, b) => a + b) / glucose.length;
  return (avg + 46.7) / 28.7;
}

/// "If nothing changes" trend projection (B13): simple linear regression over the last readings.
List<double>? projectTrend(List<Reading> readings, {int daysAhead = 30}) {
  if (readings.length < 5) return null;
  final t0 = readings.first.time;
  final xs = readings.map((r) => r.time.difference(t0).inHours / 24.0).toList();
  final ys = readings.map((r) => r.value).toList();
  final n = xs.length;
  final mx = xs.reduce((a, b) => a + b) / n, my = ys.reduce((a, b) => a + b) / n;
  var numer = 0.0, den = 0.0;
  for (var k = 0; k < n; k++) {
    numer += (xs[k] - mx) * (ys[k] - my);
    den += (xs[k] - mx) * (xs[k] - mx);
  }
  final slope = den == 0 ? 0.0 : numer / den;
  final lastX = xs.last;
  return [for (var d = 0; d <= daysAhead; d += 5) my + slope * (lastX + d - mx)];
}
