import 'dart:math' as math;

String newId() {
  final r = math.Random();
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) + r.nextInt(0x3fffffff).toRadixString(36);
}

enum Triage { green, yellow, red }

enum Confidence { low, medium, high }

enum Module { diabetes, bp, anemia, jaundice, respiratory, checkin }

enum DataSource { device, manual, questions, photo, audio }

T _enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// One family member using the app (G1).
class Profile {
  Profile({
    required this.id,
    required this.name,
    required this.birthYear,
    required this.sexMale,
    this.heightCm,
    this.weightKg,
    this.waistCm,
    this.relation = 'self',
    this.bloodGroup,
    this.allergies = '',
    this.conditions = const [],
    this.medicinesNote = '',
    this.pregnant = false,
    this.smoker = false,
    this.familyDiabetes = 0,
    this.familyHypertension = false,
    this.activity = 1,
    this.avatarColor = 0,
    this.isBaby = false,
    this.birthDate,
    this.gestationWeeks,
    this.birthWeightG,
  });

  final String id;
  String name;
  int birthYear;
  bool sexMale;
  double? heightCm;
  double? weightKg;
  double? waistCm;
  String relation;
  String? bloodGroup;
  String allergies;
  List<String> conditions;
  String medicinesNote;
  bool pregnant;
  bool smoker;

  /// 0 = no parent with diabetes, 1 = one parent, 2 = both parents (IDRS).
  int familyDiabetes;
  bool familyHypertension;

  /// 0 = sedentary, 1 = some activity, 2 = regular exercise or hard physical work.
  int activity;
  int avatarColor;
  bool isBaby;
  DateTime? birthDate;
  double? gestationWeeks;
  double? birthWeightG;

  int get age => DateTime.now().year - birthYear;
  double? get bmi => (heightCm != null && weightKg != null && heightCm! > 50)
      ? weightKg! / math.pow(heightCm! / 100, 2)
      : null;

  /// WHO Asian BMI groups (23 / 27.5).
  String get bmiGroup {
    final b = bmi;
    if (b == null) return 'unknown';
    if (b < 18.5) return 'underweight';
    if (b < 23) return 'normal';
    if (b < 27.5) return 'increased';
    return 'high';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'birthYear': birthYear,
        'sexMale': sexMale,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'waistCm': waistCm,
        'relation': relation,
        'bloodGroup': bloodGroup,
        'allergies': allergies,
        'conditions': conditions,
        'medicinesNote': medicinesNote,
        'pregnant': pregnant,
        'smoker': smoker,
        'familyDiabetes': familyDiabetes,
        'familyHypertension': familyHypertension,
        'activity': activity,
        'avatarColor': avatarColor,
        'isBaby': isBaby,
        'birthDate': birthDate?.toIso8601String(),
        'gestationWeeks': gestationWeeks,
        'birthWeightG': birthWeightG,
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        name: j['name'] as String,
        birthYear: (j['birthYear'] as num).toInt(),
        sexMale: j['sexMale'] as bool,
        heightCm: (j['heightCm'] as num?)?.toDouble(),
        weightKg: (j['weightKg'] as num?)?.toDouble(),
        waistCm: (j['waistCm'] as num?)?.toDouble(),
        relation: (j['relation'] ?? 'self') as String,
        bloodGroup: j['bloodGroup'] as String?,
        allergies: (j['allergies'] ?? '') as String,
        conditions: ((j['conditions'] as List?) ?? const []).cast<String>(),
        medicinesNote: (j['medicinesNote'] ?? '') as String,
        pregnant: (j['pregnant'] ?? false) as bool,
        smoker: (j['smoker'] ?? false) as bool,
        familyDiabetes: (j['familyDiabetes'] as num? ?? 0).toInt(),
        familyHypertension: (j['familyHypertension'] ?? false) as bool,
        activity: (j['activity'] as num? ?? 1).toInt(),
        avatarColor: (j['avatarColor'] as num? ?? 0).toInt(),
        isBaby: (j['isBaby'] ?? false) as bool,
        birthDate: j['birthDate'] == null ? null : DateTime.tryParse(j['birthDate'] as String),
        gestationWeeks: (j['gestationWeeks'] as num?)?.toDouble(),
        birthWeightG: (j['birthWeightG'] as num?)?.toDouble(),
      );
}

/// A single measured value: glucose, BP, pulse, SpO2, weight, hemoglobin, steps, sleep...
class Reading {
  Reading({
    required this.id,
    required this.profileId,
    required this.type,
    required this.value,
    this.value2,
    required this.time,
    this.source = DataSource.manual,
    this.tag,
    this.note,
    this.flags = const [],
  });

  final String id;
  final String profileId;

  /// glucose | bp | pulse | spo2 | weight | hb | steps | sleep | resp_rate | temp | hr_recovery | sit_stand
  final String type;
  final double value;

  /// Diastolic BP for type bp.
  final double? value2;
  final DateTime time;
  final DataSource source;

  /// glucose: fasting | random | after_meal | before_meal; bp: morning | evening
  final String? tag;
  final String? note;

  /// Reading Quality AI flags (I2).
  final List<String> flags;

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileId': profileId,
        'type': type,
        'value': value,
        'value2': value2,
        'time': time.toIso8601String(),
        'source': source.name,
        'tag': tag,
        'note': note,
        'flags': flags,
      };

  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
        id: j['id'] as String,
        profileId: j['profileId'] as String,
        type: j['type'] as String,
        value: (j['value'] as num).toDouble(),
        value2: (j['value2'] as num?)?.toDouble(),
        time: DateTime.parse(j['time'] as String),
        source: _enumByName(DataSource.values, j['source'] as String?, DataSource.manual),
        tag: j['tag'] as String?,
        note: j['note'] as String?,
        flags: ((j['flags'] as List?) ?? const []).cast<String>(),
      );
}

/// One reason behind a result (explainable AI, B2).
class Reason {
  Reason(this.key, this.impact, {this.value, this.increases = true});

  /// Localisation key of the reason label, e.g. `f_age`, `f_glucose`.
  final String key;

  /// Size of the effect (model contribution or rule weight). Used for sorting and bar length.
  final double impact;

  /// The person's value shown next to the reason, e.g. "52 years".
  final String? value;
  final bool increases;

  Map<String, dynamic> toJson() => {'key': key, 'impact': impact, 'value': value, 'inc': increases};
  factory Reason.fromJson(Map<String, dynamic> j) => Reason(j['key'] as String, (j['impact'] as num).toDouble(),
      value: j['value'] as String?, increases: (j['inc'] ?? true) as bool);
}

/// Result of one screening.
class ScreeningResult {
  ScreeningResult({
    required this.id,
    required this.profileId,
    required this.module,
    required this.time,
    required this.score,
    required this.triage,
    required this.confidence,
    required this.headline,
    this.reasons = const [],
    this.advice = const [],
    this.inputs = const {},
    this.details = const {},
    this.safety = const [],
    this.sources = const [],
    this.followUpAsked = false,
    this.followUpAnswer,
  });

  final String id;
  final String profileId;
  final Module module;
  final DateTime time;

  /// 0..100 (higher = more risk).
  final int score;
  final Triage triage;
  final Confidence confidence;

  /// Localisation key of the main message, e.g. `dm_head_pre`.
  final String headline;
  final List<Reason> reasons;

  /// Localisation keys of advice lines.
  final List<String> advice;
  final Map<String, dynamic> inputs;

  /// Extra numbers: probabilities, category, estimated values.
  final Map<String, dynamic> details;

  /// Safety rule keys that fired (dangerous readings override the AI, B3).
  final List<String> safety;
  final List<DataSource> sources;
  bool followUpAsked;
  String? followUpAnswer;

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileId': profileId,
        'module': module.name,
        'time': time.toIso8601String(),
        'score': score,
        'triage': triage.name,
        'confidence': confidence.name,
        'headline': headline,
        'reasons': reasons.map((e) => e.toJson()).toList(),
        'advice': advice,
        'inputs': inputs,
        'details': details,
        'safety': safety,
        'sources': sources.map((e) => e.name).toList(),
        'followUpAsked': followUpAsked,
        'followUpAnswer': followUpAnswer,
      };

  factory ScreeningResult.fromJson(Map<String, dynamic> j) => ScreeningResult(
        id: j['id'] as String,
        profileId: j['profileId'] as String,
        module: _enumByName(Module.values, j['module'] as String?, Module.diabetes),
        time: DateTime.parse(j['time'] as String),
        score: (j['score'] as num).toInt(),
        triage: _enumByName(Triage.values, j['triage'] as String?, Triage.green),
        confidence: _enumByName(Confidence.values, j['confidence'] as String?, Confidence.low),
        headline: j['headline'] as String,
        reasons: ((j['reasons'] as List?) ?? const []).map((e) => Reason.fromJson((e as Map).cast<String, dynamic>())).toList(),
        advice: ((j['advice'] as List?) ?? const []).cast<String>(),
        inputs: ((j['inputs'] as Map?) ?? const {}).cast<String, dynamic>(),
        details: ((j['details'] as Map?) ?? const {}).cast<String, dynamic>(),
        safety: ((j['safety'] as List?) ?? const []).cast<String>(),
        sources: ((j['sources'] as List?) ?? const [])
            .map((e) => _enumByName(DataSource.values, e as String?, DataSource.manual))
            .toList(),
        followUpAsked: (j['followUpAsked'] ?? false) as bool,
        followUpAnswer: j['followUpAnswer'] as String?,
      );
}

class Medicine {
  Medicine({
    required this.id,
    required this.profileId,
    required this.name,
    this.genericName = '',
    this.dose = '',
    this.times = const [],
    this.stock = 0,
    this.perDay = 1,
    this.prayerLinked,
    this.active = true,
  });
  final String id;
  final String profileId;
  String name;
  String genericName;
  String dose;

  /// "HH:mm" times.
  List<String> times;
  int stock;
  int perDay;

  /// fajr | zuhr | asr | maghrib | isha (D3) when linked to prayer time instead of clock.
  String? prayerLinked;
  bool active;

  int get daysLeft => perDay <= 0 ? 999 : stock ~/ perDay;

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileId': profileId,
        'name': name,
        'genericName': genericName,
        'dose': dose,
        'times': times,
        'stock': stock,
        'perDay': perDay,
        'prayerLinked': prayerLinked,
        'active': active,
      };
  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
        id: j['id'] as String,
        profileId: j['profileId'] as String,
        name: j['name'] as String,
        genericName: (j['genericName'] ?? '') as String,
        dose: (j['dose'] ?? '') as String,
        times: ((j['times'] as List?) ?? const []).cast<String>(),
        stock: (j['stock'] as num? ?? 0).toInt(),
        perDay: (j['perDay'] as num? ?? 1).toInt(),
        prayerLinked: j['prayerLinked'] as String?,
        active: (j['active'] ?? true) as bool,
      );
}

/// Strips, lancets etc. (D10).
class Supply {
  Supply({required this.id, required this.kind, required this.count, this.perDay = 1, this.expiry});
  final String id;
  final String kind;
  int count;
  double perDay;
  DateTime? expiry;
  int get daysLeft => perDay <= 0 ? 999 : (count / perDay).floor();
  Map<String, dynamic> toJson() =>
      {'id': id, 'kind': kind, 'count': count, 'perDay': perDay, 'expiry': expiry?.toIso8601String()};
  factory Supply.fromJson(Map<String, dynamic> j) => Supply(
      id: j['id'] as String,
      kind: j['kind'] as String,
      count: (j['count'] as num).toInt(),
      perDay: (j['perDay'] as num? ?? 1).toDouble(),
      expiry: j['expiry'] == null ? null : DateTime.tryParse(j['expiry'] as String));
}

/// 30-second daily check-in (D6) and meal / walk logs.
class DiaryEntry {
  DiaryEntry({required this.id, required this.profileId, required this.time, required this.kind, this.data = const {}});
  final String id;
  final String profileId;
  final DateTime time;

  /// checkin | meal | walk | voice | symptom | clinic_visit
  final String kind;
  final Map<String, dynamic> data;
  Map<String, dynamic> toJson() =>
      {'id': id, 'profileId': profileId, 'time': time.toIso8601String(), 'kind': kind, 'data': data};
  factory DiaryEntry.fromJson(Map<String, dynamic> j) => DiaryEntry(
      id: j['id'] as String,
      profileId: j['profileId'] as String,
      time: DateTime.parse(j['time'] as String),
      kind: j['kind'] as String,
      data: ((j['data'] as Map?) ?? const {}).cast<String, dynamic>());
}

class Contact {
  Contact({required this.id, required this.name, required this.phone, this.relation = '', this.guardian = true});
  final String id;
  String name;
  String phone;
  String relation;

  /// Receives danger alerts and "hasn't checked in" alerts (G2).
  bool guardian;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'relation': relation, 'guardian': guardian};
  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
      id: j['id'] as String,
      name: j['name'] as String,
      phone: j['phone'] as String,
      relation: (j['relation'] ?? '') as String,
      guardian: (j['guardian'] ?? true) as bool);
}

/// Family care task (G3).
class CareTask {
  CareTask({required this.id, required this.title, this.assignee = '', this.due, this.done = false});
  final String id;
  String title;
  String assignee;
  DateTime? due;
  bool done;
  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'assignee': assignee, 'due': due?.toIso8601String(), 'done': done};
  factory CareTask.fromJson(Map<String, dynamic> j) => CareTask(
      id: j['id'] as String,
      title: j['title'] as String,
      assignee: (j['assignee'] ?? '') as String,
      due: j['due'] == null ? null : DateTime.tryParse(j['due'] as String),
      done: (j['done'] ?? false) as bool);
}

/// Household screened in Lady Health Worker mode (G4).
class Household {
  Household({required this.id, required this.headName, this.village = '', this.phone = '', this.memberIds = const [], required this.created});
  final String id;
  String headName;
  String village;
  String phone;
  List<String> memberIds;
  final DateTime created;
  Map<String, dynamic> toJson() => {
        'id': id,
        'headName': headName,
        'village': village,
        'phone': phone,
        'memberIds': memberIds,
        'created': created.toIso8601String()
      };
  factory Household.fromJson(Map<String, dynamic> j) => Household(
      id: j['id'] as String,
      headName: j['headName'] as String,
      village: (j['village'] ?? '') as String,
      phone: (j['phone'] ?? '') as String,
      memberIds: ((j['memberIds'] as List?) ?? const []).cast<String>(),
      created: DateTime.parse(j['created'] as String));
}
