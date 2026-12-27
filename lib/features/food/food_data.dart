/// Rule-based Pakistani food table (E1-E3). Portions use household measures people know:
/// roti (one chapati), katori (small bowl), chamcha (tablespoon), glass, piece.
/// Tags: dm+ good for sugar, dm- limit for sugar, bp+ good for BP, bp- salty, iron iron-rich,
/// vitc helps iron absorption, budget cheap, sweet.
class Food {
  const Food(this.id, this.portion, this.tags, {this.words = const []});
  final String id;
  final String portion;
  final Set<String> tags;

  /// Words people say for it (English, Roman Urdu, Urdu) - used by talk-to-log (E4).
  final List<String> words;
}

const foods = <Food>[
  Food('roti_whole', 'p_roti', {'dm+', 'budget'}, words: ['roti', 'chapati', 'روٹی', 'چپاتی']),
  Food('paratha', 'p_piece', {'dm-', 'bp-'}, words: ['paratha', 'پراٹھا']),
  Food('naan', 'p_piece', {'dm-'}, words: ['naan', 'نان']),
  Food('rice_white', 'p_katori', {'dm-'}, words: ['rice', 'chawal', 'چاول']),
  Food('daal', 'p_katori', {'dm+', 'bp+', 'iron', 'budget'}, words: ['daal', 'dal', 'دال']),
  Food('chana', 'p_katori', {'dm+', 'bp+', 'iron', 'budget'}, words: ['chana', 'chole', 'چنے', 'چنا']),
  Food('lobia', 'p_katori', {'dm+', 'bp+', 'iron', 'budget'}, words: ['lobia', 'لوبیا']),
  Food('palak', 'p_katori', {'dm+', 'bp+', 'iron', 'budget'}, words: ['palak', 'saag', 'پالک', 'ساگ']),
  Food('mixed_sabzi', 'p_katori', {'dm+', 'bp+', 'budget'}, words: ['sabzi', 'سبزی']),
  Food('bhindi', 'p_katori', {'dm+', 'bp+', 'budget'}, words: ['bhindi', 'بھنڈی']),
  Food('karela', 'p_katori', {'dm+', 'bp+', 'budget'}, words: ['karela', 'کریلا']),
  Food('egg', 'p_piece', {'dm+', 'iron', 'budget'}, words: ['egg', 'anda', 'انڈا', 'انڈے']),
  Food('chicken_curry', 'p_katori', {'dm+', 'iron'}, words: ['chicken', 'murgi', 'مرغی', 'چکن']),
  Food('fish', 'p_piece', {'dm+', 'bp+', 'iron'}, words: ['fish', 'machli', 'مچھلی']),
  Food('kaleji', 'p_katori', {'iron'}, words: ['kaleji', 'liver', 'کلیجی']),
  Food('beef_qeema', 'p_katori', {'iron'}, words: ['qeema', 'keema', 'قیمہ']),
  Food('yogurt', 'p_katori', {'dm+', 'bp+', 'budget'}, words: ['dahi', 'yogurt', 'دہی']),
  Food('raita', 'p_katori', {'dm+', 'bp+'}, words: ['raita', 'رائتہ']),
  Food('salad', 'p_plate', {'dm+', 'bp+', 'vitc', 'budget'}, words: ['salad', 'سلاد']),
  Food('guava', 'p_piece', {'dm+', 'vitc', 'budget'}, words: ['guava', 'amrood', 'امرود']),
  Food('orange', 'p_piece', {'vitc', 'bp+'}, words: ['orange', 'malta', 'کینو', 'مالٹا']),
  Food('apple', 'p_piece', {'dm+', 'bp+'}, words: ['apple', 'saib', 'سیب']),
  Food('banana', 'p_piece', {'bp+', 'budget'}, words: ['banana', 'kela', 'کیلا']),
  Food('mango', 'p_piece', {'dm-', 'sweet'}, words: ['mango', 'aam', 'آم']),
  Food('dates', 'p_piece', {'iron', 'dm-'}, words: ['dates', 'khajoor', 'کھجور']),
  Food('nuts', 'p_handful', {'dm+', 'bp+'}, words: ['nuts', 'badam', 'بادام', 'اخروٹ']),
  Food('milk_tea', 'p_cup', {'dm-'}, words: ['chai', 'tea', 'چائے']),
  Food('lassi_plain', 'p_glass', {'dm+'}, words: ['lassi', 'لسی']),
  Food('soft_drink', 'p_glass', {'dm-', 'sweet'}, words: ['cola', 'pepsi', 'coke', 'بوتل']),
  Food('mithai', 'p_piece', {'dm-', 'sweet'}, words: ['mithai', 'sweet', 'مٹھائی', 'گلاب جامن', 'jalebi']),
  Food('samosa_pakora', 'p_piece', {'dm-', 'bp-'}, words: ['samosa', 'pakora', 'سموسہ', 'پکوڑا']),
  Food('achar', 'p_chamcha', {'bp-'}, words: ['achar', 'pickle', 'اچار']),
  Food('biryani', 'p_plate', {'dm-', 'bp-'}, words: ['biryani', 'بریانی']),
  Food('oats_daliya', 'p_katori', {'dm+', 'bp+', 'budget'}, words: ['daliya', 'oats', 'دلیہ']),
];

Food? foodById(String id) => foods.firstWhere((f) => f.id == id, orElse: () => foods.first);

/// Day plans. Each slot lists food ids; the screen rotates them by weekday.
const planTemplates = {
  'diabetes': {
    'breakfast': [['roti_whole', 'egg', 'salad'], ['oats_daliya', 'nuts'], ['roti_whole', 'yogurt']],
    'lunch': [['roti_whole', 'daal', 'salad'], ['roti_whole', 'mixed_sabzi', 'raita'], ['roti_whole', 'chana', 'salad']],
    'snack': [['guava'], ['apple'], ['nuts']],
    'dinner': [['roti_whole', 'chicken_curry', 'salad'], ['roti_whole', 'bhindi', 'yogurt'], ['roti_whole', 'fish', 'salad']],
  },
  'bp': {
    'breakfast': [['oats_daliya', 'banana'], ['roti_whole', 'egg'], ['yogurt', 'apple']],
    'lunch': [['roti_whole', 'daal', 'salad'], ['roti_whole', 'palak', 'raita'], ['roti_whole', 'lobia', 'salad']],
    'snack': [['banana'], ['nuts'], ['orange']],
    'dinner': [['roti_whole', 'fish', 'salad'], ['roti_whole', 'mixed_sabzi', 'yogurt'], ['roti_whole', 'chicken_curry', 'salad']],
  },
  'anemia': {
    'breakfast': [['roti_whole', 'egg', 'orange'], ['oats_daliya', 'dates'], ['roti_whole', 'egg', 'guava']],
    'lunch': [['roti_whole', 'palak', 'salad'], ['roti_whole', 'daal', 'salad'], ['roti_whole', 'chana', 'guava']],
    'snack': [['dates', 'nuts'], ['guava'], ['orange']],
    'dinner': [['roti_whole', 'kaleji', 'salad'], ['roti_whole', 'beef_qeema', 'salad'], ['roti_whole', 'chicken_curry', 'salad']],
  },
};

/// Cheap swaps for budget mode (E3).
const budgetSwaps = {'chicken_curry': 'daal', 'fish': 'egg', 'beef_qeema': 'chana', 'nuts': 'guava', 'apple': 'guava', 'orange': 'guava', 'kaleji': 'egg'};

/// Urdu / Roman Urdu number words for talk-to-log.
const numberWords = {
  'one': 1, 'ek': 1, 'ایک': 1, 'two': 2, 'do': 2, 'دو': 2, 'three': 3, 'teen': 3, 'تین': 3,
  'four': 4, 'char': 4, 'چار': 4, 'half': 0.5, 'adha': 0.5, 'آدھا': 0.5, 'آدھی': 0.5,
};
