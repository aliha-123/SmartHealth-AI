import 'dart:math' as math;

import '../../core/data/models.dart';

/// Finds health problems in what a person says or types, offline. Understands English, Roman Urdu,
/// Urdu script and common Hindko words. It only suggests: the person confirms every problem.
class SymptomFinder {
  /// Problem -> words that mean it. A word ending in a space must match a whole word.
  static const Map<String, List<String>> words = {
    'thirst': ['thirst', 'pyas', 'pyaas', 'piyas', 'piyaas', 'pias', 'treh', 'trey', 'پیاس', 'تریہہ', 'ترہ'],
    'urination': ['urinat', 'pee a lot', 'peeing', 'peshab', 'pishab', 'peshaab', 'pishaab', 'washroom', 'bathroom', 'toilet', 'پیشاب', 'باتھ روم', 'واش روم'],
    'weight_loss': ['weight loss', 'losing weight', 'lost weight', 'lose weight', 'weight kam', 'wazan kam', 'wazn kam', 'wazan ghat', 'kamzor ho', 'patla ho', 'وزن کم', 'وزن گھٹ', 'دبلا'],
    'blurred_vision': ['blur', 'vision', 'cannot see', "can't see", 'cant see', 'eyesight', 'nazar kam', 'nazar kamzor', 'nazar dhund', 'dhundla', 'dhundhla', 'dhundli', 'saaf nazar nahi', 'نظر کمزور', 'نظر کم', 'دھندلا', 'دھندلی'],
    'slow_healing': ['wound', 'slow heal', 'not heal', 'zakham', 'zakhm', 'zakham theek', 'phoda', 'زخم'],
    'tired': ['tired', 'fatigue', 'weak ', 'weakness', 'no energy', 'thakan', 'thakawat', 'thakaawat', 'thak ', 'thaka', 'thaki', 'kamzori', 'kamzoori', 'susti', 'thakkya', 'تھکن', 'تھکاوٹ', 'تھک', 'کمزوری', 'سستی'],
    'tingling': ['tingl', 'numb', 'pins and needles', 'burning feet', 'feet burn', 'sunn ', 'sun ho', 'jhunjhun', 'pairon mein jalan', 'pairon me jalan', 'paon mein jalan', 'جھنجھناہٹ', 'سن ہو', 'پاؤں میں جلن', 'پیروں میں جلن'],
    'headache': ['headache', 'head ache', 'head pain', 'head hurts', 'sar dard', 'sir dard', 'sardard', 'sirdard', 'sar me dard', 'sar mein dard', 'sir peed', 'sir pir', 'migraine', 'سر درد', 'سر میں درد', 'سر پیڑ'],
    'chest_pain': ['chest pain', 'chest hurt', 'chest tight', 'pain in chest', 'pain in my chest', 'seene', 'seena', 'sine mein', 'sine me', 'chhati', 'chaati', 'سینے', 'سینہ', 'چھاتی'],
    'breathless': ['breath', 'short of breath', 'saans', 'sans ', 'saas ', 'saah', 'hanp', 'haanp', 'dam ghut', 'dam phool', 'سانس', 'ہانپ', 'دم گھٹ', 'دم پھول', 'ساہ'],
    'weakness_one_side': ['one side', 'one arm', 'one leg', 'face droop', 'mouth droop', 'paralys', 'stroke', 'ek taraf', 'aik taraf', 'ek side', 'falij', 'faalij', 'munh tedha', 'munh terha', 'ایک طرف', 'فالج', 'منہ ٹیڑھا'],
    'confusion': ['confus', 'disorient', 'not making sense', 'hosh kho', 'hosh nahi', 'ulti seedhi baat', 'bhool jata', 'pehchan nahi', 'ہوش نہیں', 'الٹی سیدھی باتیں', 'بے ربط'],
    'nosebleed': ['nose bleed', 'nosebleed', 'bleeding nose', 'naak se khoon', 'nak se khoon', 'naksir', 'nakseer', 'نکسیر', 'ناک سے خون'],
    'dizzy': ['dizz', 'giddy', 'spinning', 'chakkar', 'chakar', 'sar ghoom', 'sir ghoom', 'ghumeri', 'ghumer', 'چکر', 'سر گھوم', 'گھمیری'],
    'pale': ['pale', 'rang ura', 'rang urr', 'rang zard', 'رنگ اڑ', 'رنگ زرد'],
    'cold_hands': ['cold hand', 'cold feet', 'hands are cold', 'thande haath', 'haath thande', 'haath pair thande', 'ٹھنڈے ہاتھ', 'ہاتھ ٹھنڈے'],
    'palpitations': ['palpitat', 'heart racing', 'heart beat fast', 'heartbeat fast', 'heart pounding', 'dhadkan', 'dil tez', 'dil ghabra', 'ghabrahat', 'دھڑکن', 'دل تیز', 'گھبراہٹ'],
    'fainting': ['faint', 'passed out', 'blacked out', 'fell down', 'behosh', 'be hosh', 'bayhosh', 'gir gaya', 'gir gayi', 'بے ہوش', 'بیہوش'],
    'cough': ['cough', 'khansi', 'khaansi', 'khasi', 'khang', 'khaang', 'کھانسی', 'کھنگ'],
    'fever': ['fever', 'temperature', 'bukhar', 'bukhaar', 'bokhar', 'taap', 'jism garam', 'بخار', 'تاپ'],
    'wheeze': ['wheez', 'whistl', 'seeti', 'saans mein awaz', 'saans me awaz', 'سیٹی'],
    'blood_sputum': ['coughing blood', 'cough blood', 'cough up blood', 'blood in cough', 'blood in sputum', 'blood in phlegm', 'balgam mein khoon', 'balgam me khoon', 'khansi mein khoon', 'khansi me khoon', 'khoon thook', 'thook mein khoon', 'بلغم میں خون', 'کھانسی میں خون', 'تھوک میں خون'],
    'night_sweats': ['night sweat', 'sweating at night', 'sweat at night', 'raat ko paseena', 'raat ko pasina', 'raat ko pasena', 'رات کو پسینہ'],
    'blue_lips': ['blue lips', 'lips blue', 'lips are blue', 'lips turning blue', 'honth neele', 'neele honth', 'hont neele', 'نیلے ہونٹ', 'ہونٹ نیلے'],
    'cant_speak': ["can't speak", 'cannot speak', 'cant speak', "can't talk", 'cannot talk', 'trouble speaking', 'slurred', 'bol nahi', 'bol nai', 'baat nahi kar', 'zaban lark', 'بول نہیں', 'زبان لڑکھڑا'],
    'smoke_exposure': ['smok', 'cigarette', 'sigret', 'cigret', 'hukka', 'huqqa', 'hookah', 'chulha', 'chula ', 'dhuan', 'dhuwan', 'سگریٹ', 'حقہ', 'چولہا', 'دھواں'],
    'yellow_eyes': ['yellow', 'jaundice', 'peeli aankh', 'aankhen peeli', 'ankhen peeli', 'ankhain peeli', 'aankhain peeli', 'peeli ankh', 'rang peela', 'peela pan', 'yarqan', 'yirqan', 'پیلی آنکھ', 'آنکھیں پیلی', 'یرقان', 'پیلا پن', 'رنگ پیلا'],
    'itching': ['itch', 'kharish', 'khaarish', 'khujli', 'خارش', 'کھجلی'],
    'belly_pain': ['stomach pain', 'stomach ache', 'stomachache', 'belly pain', 'abdominal pain', 'tummy', 'pet dard', 'pait dard', 'pet mein dard', 'pait mein dard', 'pet me dard', 'pait me dard', 'dhid peed', 'dhidh', 'پیٹ درد', 'پیٹ میں درد'],
    'swelling': ['swell', 'swollen', 'sojan', 'soojan', 'soj gay', 'sooj', 'سوجن', 'سوج'],
    'vomit_blood': ['vomit blood', 'vomiting blood', 'blood in vomit', 'khoon ki ulti', 'ulti mein khoon', 'ulti me khoon', 'خون کی الٹی', 'الٹی میں خون'],
    'dark_urine': ['dark urine', 'dark pee', 'brown urine', 'yellow urine', 'peela peshab', 'peshab peela', 'gehra peshab', 'peshab ka rang', 'پیشاب پیلا', 'پیلا پیشاب', 'گہرا پیشاب'],
    'pale_stool': ['pale stool', 'white stool', 'clay stool', 'safed pakhana', 'pakhana safed', 'سفید پاخانہ'],
    'heavy_periods': ['heavy period', 'heavy bleeding', 'mahwari zyada', 'periods zyada', 'zyada mahwari', 'ماہواری زیادہ', 'زیادہ ماہواری'],
    'pregnant': ['pregnan', 'expecting a baby', 'hamla', 'haamla', 'umeed se', 'حاملہ', 'امید سے'],
  };

  /// Problems where a "no" next to the word is part of the problem itself ("wound does not heal").
  static const _keepWithNo = {'slow_healing', 'cant_speak', 'confusion', 'blurred_vision', 'weight_loss'};

  /// Words that make a problem worse: "very bad headache", "breathless even sitting".
  static const _severe = ['severe', 'worst', 'very bad', 'unbearable', 'bohat tez', 'bahut tez', 'boht tez', 'shadeed', 'shadid', 'شدید', 'بہت تیز', 'bohat zyada', 'bahut zyada'];
  static const _atRest = ['at rest', 'resting', 'sitting', 'lying', 'even when', 'baithe', 'baithay', 'lete', 'letay', 'aaram', 'بیٹھے', 'لیٹے', 'آرام'];

  /// Problems that need a hospital now.
  static const redFlags = {'chest_pain', 'breathless_rest', 'blue_lips', 'cant_speak', 'weakness_one_side', 'confusion', 'vomit_blood', 'blood_sputum', 'fainting'};

  /// Label key for each problem (the same labels the checks use).
  static String label(String k) => switch (k) {
        'yellow_eyes' || 'itching' || 'belly_pain' || 'swelling' || 'vomit_blood' || 'dark_urine' || 'pale_stool' => 'sign_$k',
        'heavy_periods' || 'pregnant' => 'risk_$k',
        'headache_severe' => 'tc_sym_headache_severe',
        _ => 'sym_$k',
      };

  /// All problems a person can add by hand, in a sensible order.
  static const all = [
    'thirst', 'urination', 'weight_loss', 'tired', 'blurred_vision', 'slow_healing', 'tingling',
    'headache', 'headache_severe', 'dizzy', 'chest_pain', 'palpitations', 'nosebleed', 'weakness_one_side', 'confusion', 'fainting',
    'breathless', 'breathless_rest', 'cough', 'fever', 'wheeze', 'blood_sputum', 'night_sweats', 'blue_lips', 'cant_speak', 'smoke_exposure',
    'pale', 'cold_hands', 'heavy_periods', 'pregnant',
    'yellow_eyes', 'itching', 'belly_pain', 'swelling', 'dark_urine', 'pale_stool', 'vomit_blood',
  ];

  static String _norm(String s) {
    var t = s.toLowerCase();
    const map = {'ي': 'ی', 'ى': 'ی', 'ك': 'ک', 'ه': 'ہ', 'ة': 'ہ', '’': "'", '‘': "'"};
    map.forEach((a, b) => t = t.replaceAll(a, b));
    t = t.replaceAll(RegExp('[\u064B-\u065F\u0670]'), ''); // Urdu diacritics
    t = t.replaceAll(RegExp(r"[^\p{L}\p{N}' ]", unicode: true), ' ');
    return ' ${t.replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  }

  static bool _negated(String t, int at, int end) {
    final before = t.substring(math.max(0, at - 10), at);
    final after = t.substring(end, math.min(t.length, end + 14));
    final b = RegExp(r"(\bno|\bnot|\bwithout|\bnever|don't|dont|do not|koi nahi)\s*$");
    final a = RegExp(r"^\s?\S*\s?(nahi|nahin|nai |nahee|na |نہیں|نئیں|نہ )");
    return b.hasMatch(before) || a.hasMatch(after);
  }

  static bool _any(String t, List<String> list) => list.any((w) => t.contains(w));

  /// Finds the problems in the text.
  static Set<String> find(String text) {
    final t = _norm(text);
    final out = <String>{};
    words.forEach((key, list) {
      for (final w in list) {
        final needle = w.endsWith(' ') ? ' $w' : (RegExp(r'^[a-z]').hasMatch(w) ? ' $w' : w);
        var i = t.indexOf(needle);
        while (i >= 0) {
          if (_keepWithNo.contains(key) || !_negated(t, i, i + needle.length)) {
            out.add(key);
            return;
          }
          i = t.indexOf(needle, i + 1);
        }
      }
    });
    // "blood in cough" is its own problem, not just a cough
    if (out.contains('blood_sputum')) out.add('cough');
    if (out.contains('dark_urine')) out.remove('urination');
    if (out.contains('headache') && _any(t, _severe)) {
      out
        ..remove('headache')
        ..add('headache_severe');
    }
    if (out.contains('breathless') && _any(t, _atRest)) {
      out
        ..remove('breathless')
        ..add('breathless_rest');
    }
    return out;
  }

  /// (check, problem, the key that check uses).
  static const _map = <(Module, String, String)>[
    (Module.diabetes, 'thirst', 'thirst'), (Module.diabetes, 'urination', 'urination'), (Module.diabetes, 'weight_loss', 'weight_loss'),
    (Module.diabetes, 'blurred_vision', 'blurred_vision'), (Module.diabetes, 'slow_healing', 'slow_healing'), (Module.diabetes, 'tired', 'tired'),
    (Module.diabetes, 'tingling', 'tingling'),
    (Module.bp, 'headache_severe', 'headache_severe'), (Module.bp, 'chest_pain', 'chest_pain'), (Module.bp, 'breathless', 'breathless'),
    (Module.bp, 'breathless_rest', 'breathless'), (Module.bp, 'weakness_one_side', 'weakness_one_side'), (Module.bp, 'blurred_vision', 'vision'),
    (Module.bp, 'confusion', 'confusion'), (Module.bp, 'nosebleed', 'nosebleed'), (Module.bp, 'dizzy', 'dizzy'),
    (Module.anemia, 'tired', 'tired'), (Module.anemia, 'dizzy', 'dizzy'), (Module.anemia, 'pale', 'pale'), (Module.anemia, 'cold_hands', 'cold_hands'),
    (Module.anemia, 'palpitations', 'palpitations'), (Module.anemia, 'chest_pain', 'chest_pain'), (Module.anemia, 'fainting', 'fainting'),
    (Module.anemia, 'heavy_periods', 'heavy_periods'), (Module.anemia, 'pregnant', 'pregnant'), (Module.anemia, 'headache', 'headache'),
    (Module.anemia, 'headache_severe', 'headache'), (Module.anemia, 'breathless', 'breathless_effort'),
    (Module.respiratory, 'cough', 'cough'), (Module.respiratory, 'fever', 'fever'), (Module.respiratory, 'wheeze', 'wheeze'),
    (Module.respiratory, 'chest_pain', 'chest_pain'), (Module.respiratory, 'blood_sputum', 'blood_sputum'), (Module.respiratory, 'night_sweats', 'night_sweats'),
    (Module.respiratory, 'weight_loss', 'weight_loss'), (Module.respiratory, 'blue_lips', 'blue_lips'), (Module.respiratory, 'cant_speak', 'cant_speak'),
    (Module.respiratory, 'smoke_exposure', 'smoke_exposure'), (Module.respiratory, 'breathless_rest', 'breathless_rest'),
    (Module.respiratory, 'breathless', 'breathless_walk'),
    (Module.jaundice, 'yellow_eyes', 'yellow_eyes'), (Module.jaundice, 'itching', 'itching'), (Module.jaundice, 'belly_pain', 'belly_pain'),
    (Module.jaundice, 'swelling', 'swelling'), (Module.jaundice, 'confusion', 'confusion'), (Module.jaundice, 'vomit_blood', 'vomit_blood'),
    (Module.jaundice, 'dark_urine', 'dark_urine'), (Module.jaundice, 'pale_stool', 'pale_stool'), (Module.jaundice, 'fever', 'fever'),
  ];

  /// The keys a check uses for the problems found.
  static Set<String> forModule(Module m, Set<String> found) => {
        for (final e in _map)
          if (e.$1 == m && found.contains(e.$2)) e.$3,
      };

  /// The check that fits best. A problem that points to only one check counts double.
  static Module? bestModule(Set<String> found) {
    final checks = <String, int>{};
    for (final e in _map) {
      if (found.contains(e.$2)) checks[e.$2] = (checks[e.$2] ?? 0) + 1;
    }
    Module? best;
    var bestScore = 0;
    // the order breaks ties: the most common problems first
    for (final mod in [Module.diabetes, Module.bp, Module.respiratory, Module.anemia, Module.jaundice]) {
      var score = 0;
      for (final e in _map) {
        if (e.$1 == mod && found.contains(e.$2)) score += checks[e.$2] == 1 ? 2 : 1;
      }
      if (score > bestScore) {
        bestScore = score;
        best = mod;
      }
    }
    return best;
  }
}
