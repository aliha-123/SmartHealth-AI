/// Offline knowledge base for the Sehat Saathi chatbot (F4) and myth buster (F5).
/// Answers come from trusted public guidance (WHO, ADA, IDF, ISH, Pakistan's national programmes) and are
/// stored as localisation keys `kb_<id>` in Urdu, English and Hindko. The bot never gives doses.
class KbEntry {
  const KbEntry(this.id, this.keywords, {this.myth = false, this.module});
  final String id;
  final List<String> keywords;
  final bool myth;
  final String? module;
}

const kb = <KbEntry>[
  KbEntry('what_diabetes', ['diabetes', 'sugar', 'شوگر', 'ذیابیطس', 'madhumeh', 'sugar kya'], module: 'diabetes'),
  KbEntry('normal_sugar', ['normal', 'range', 'level', 'نارمل', 'kitni', 'کتنی', 'fasting', 'خالی پیٹ'], module: 'diabetes'),
  KbEntry('prediabetes', ['prediabetes', 'pre', 'borderline', 'بارڈر'], module: 'diabetes'),
  KbEntry('hypo', ['low sugar', 'hypo', 'shaking', 'sweating', 'کم شوگر', 'کپکپی', 'پسینہ', 'chakkar'], module: 'diabetes'),
  KbEntry('fruit_diabetes', ['fruit', 'phal', 'پھل', 'mango', 'aam', 'آم', 'banana', 'kela'], module: 'diabetes'),
  KbEntry('rice_roti', ['rice', 'chawal', 'چاول', 'roti', 'روٹی'], module: 'diabetes'),
  KbEntry('walk_after_meal', ['walk', 'exercise', 'چہل', 'سیر', 'ورزش', 'walking'], module: 'diabetes'),
  KbEntry('normal_bp', ['blood pressure', 'bp', 'بلڈ پریشر', 'فشار', '120', '140'], module: 'bp'),
  KbEntry('salt', ['salt', 'namak', 'نمک', 'achar', 'اچار'], module: 'bp'),
  KbEntry('measure_bp', ['measure', 'how to check', 'machine', 'مشین', 'cuff', 'naapna', 'ناپنا'], module: 'bp'),
  KbEntry('anemia_food', ['anemia', 'khoon ki kami', 'خون کی کمی', 'iron', 'آئرن', 'hemoglobin', 'ہیموگلوبن'], module: 'anemia'),
  KbEntry('tea_iron', ['tea', 'chai', 'چائے'], module: 'anemia'),
  KbEntry('newborn_jaundice', ['baby yellow', 'newborn', 'yarqan', 'یرقان', 'peeliya', 'پیلیا', 'jaundice', 'بچہ پیلا'], module: 'jaundice'),
  KbEntry('hepatitis', ['hepatitis', 'ہیپاٹائٹس', 'liver', 'جگر', 'kala yarqan'], module: 'jaundice'),
  KbEntry('tb_cough', ['cough', 'khansi', 'کھانسی', 'tb', 'ٹی بی', 'tuberculosis'], module: 'respiratory'),
  KbEntry('asthma', ['asthma', 'dama', 'دمہ', 'wheeze', 'inhaler', 'سانس'], module: 'respiratory'),
  KbEntry('smoking', ['smoking', 'cigarette', 'سگریٹ', 'naswar', 'نسوار', 'huqqa', 'حقہ']),
  KbEntry('privacy', ['privacy', 'data', 'ڈیٹا', 'safe', 'محفوظ']),
  KbEntry('how_app_works', ['ai', 'how does', 'accuracy', 'کیسے کام', 'model', 'score']),
  // myths
  KbEntry('myth_karela', ['karela', 'کریلا', 'bitter gourd', 'cure', 'ilaj', 'علاج'], myth: true, module: 'diabetes'),
  KbEntry('myth_cinnamon', ['cinnamon', 'darchini', 'دارچینی', 'methi', 'میتھی'], myth: true, module: 'diabetes'),
  KbEntry('myth_honey', ['honey', 'shehad', 'شہد', 'gur', 'گڑ'], myth: true, module: 'diabetes'),
  KbEntry('myth_insulin', ['insulin', 'انسولین', 'addiction', 'aadat', 'عادت', 'last stage'], myth: true, module: 'diabetes'),
  KbEntry('myth_sugarfree', ['sugar free', 'diet', 'شوگر فری'], myth: true, module: 'diabetes'),
  KbEntry('myth_bp_medicine', ['bp medicine', 'stop', 'chhor', 'چھوڑ', 'band', 'بند', 'goli', 'گولی'], myth: true, module: 'bp'),
  KbEntry('myth_garlic', ['garlic', 'lehsan', 'لہسن', 'lemon', 'nimbu', 'لیموں'], myth: true, module: 'bp'),
  KbEntry('myth_sunlight', ['sunlight', 'dhoop', 'دھوپ', 'sun'], myth: true, module: 'jaundice'),
  KbEntry('myth_jaundice_food', ['yellow food', 'haldi', 'ہلدی', 'turmeric', 'avoid'], myth: true, module: 'jaundice'),
  KbEntry('myth_ghee', ['ghee', 'گھی', 'desi', 'دیسی', 'butter', 'makhan'], myth: true),
  KbEntry('myth_fasting', ['roza', 'روزہ', 'fasting', 'ramadan', 'رمضان'], myth: true, module: 'diabetes'),
];

/// Words that mean an emergency -> show SOS straight away.
const dangerWords = [
  'chest pain', 'سینے میں درد', 'seene', 'heart attack', 'دل کا دورہ', "can't breathe", 'cannot breathe', 'سانس نہیں',
  'saans nahi', 'unconscious', 'behosh', 'بے ہوش', 'stroke', 'فالج', 'falij', 'paralysis', 'seizure', 'جھٹکے', 'mirgi', 'مرگی',
  'bleeding', 'خون بہہ', 'poison', 'زہر', 'zeher', 'suicide', 'خودکشی', 'kill myself', 'mar jana',
];

/// Dose questions -> the bot explains it cannot give doses.
const doseWords = ['dose', 'dosage', 'خوراک', 'kitni goli', 'کتنی گولی', 'how many tablets', 'mg', 'units of insulin', 'یونٹ'];

({KbEntry? entry, bool danger, bool dose}) answerFor(String q) {
  final t = q.toLowerCase();
  if (dangerWords.any(t.contains)) return (entry: null, danger: true, dose: false);
  if (doseWords.any((w) => RegExp('(^|\\s)${RegExp.escape(w)}(\\s|\$)').hasMatch(t) || (w.length > 3 && t.contains(w)))) {
    return (entry: null, danger: false, dose: true);
  }
  KbEntry? best;
  var bestScore = 0.0;
  for (final e in kb) {
    var sc = 0.0;
    for (final k in e.keywords) {
      if (t.contains(k.toLowerCase())) sc += k.length > 5 ? 2 : 1;
    }
    if (e.myth && (t.contains('?') || t.contains('kya') || t.contains('کیا') || t.contains('does') || t.contains('cure'))) sc += 0.5;
    if (sc > bestScore) {
      bestScore = sc;
      best = e;
    }
  }
  return (entry: bestScore >= 1 ? best : null, danger: false, dose: false);
}
