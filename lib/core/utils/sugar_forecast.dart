import 'dart:math' as math;

import '../data/app_state.dart';

/// Tomorrow's fasting sugar forecast (idea 5): a small personal ridge regression learned only from
/// this person's own data. Each row is one day: the habits of day d predict the fasting sugar on
/// the morning of day d+1. It needs at least [minDays] such pairs.
class SugarForecast {
  SugarForecast({required this.value, required this.low, required this.high, required this.days, required this.topFactor, required this.topEffect});
  final double value;
  final double low;
  final double high;
  final int days;

  /// 'steps' | 'sleep' | 'sweet' | 'walk' | 'late_meal' - the habit with the biggest effect today.
  final String? topFactor;

  /// mg/dL change that habit made to the forecast.
  final double topEffect;
}

const minDays = 10;
const _names = ['steps', 'sleep', 'sweet', 'walk', 'late_meal'];

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Features of one day: steps in thousands, sleep hours, sweet meals, walk minutes / 10, meal after 21:00.
List<double> _features(AppState s, String pid, DateTime day, Map<String, double> fill) {
  bool same(DateTime t) => _day(t) == day;
  final steps = s.readingsOf('steps', profileId: pid).where((r) => same(r.time)).map((r) => r.value);
  final sleep = s.readingsOf('sleep', profileId: pid).where((r) => same(r.time)).map((r) => r.value);
  final meals = s.diary.where((d) => d.profileId == pid && d.kind == 'meal' && same(d.time));
  final walks = s.diary.where((d) => d.profileId == pid && d.kind == 'walk' && same(d.time));
  return [
    steps.isEmpty ? fill['steps']! : steps.reduce(math.max) / 1000,
    sleep.isEmpty ? fill['sleep']! : sleep.last,
    meals.where((m) => m.data['sweet'] == true).length.toDouble(),
    walks.fold<double>(0, (a, w) => a + ((w.data['minutes'] as num?)?.toDouble() ?? 0)) / 10,
    meals.any((m) => m.time.hour >= 21) ? 1 : 0,
  ];
}

SugarForecast? forecastTomorrow(AppState s, String pid) {
  final fasting = s.readingsOf('glucose', profileId: pid, days: 120).where((r) => r.tag == 'fasting').toList();
  if (fasting.length < minDays) return null;
  final byDay = <DateTime, double>{};
  for (final r in fasting) {
    byDay.putIfAbsent(_day(r.time), () => r.value);
  }
  // typical values to fill missing days, so a day without a watch is not treated as zero steps
  final allSteps = s.readingsOf('steps', profileId: pid, days: 120).map((r) => r.value / 1000).toList();
  final allSleep = s.readingsOf('sleep', profileId: pid, days: 120).map((r) => r.value).toList();
  double mean(List<double> v, double d) => v.isEmpty ? d : v.reduce((a, b) => a + b) / v.length;
  final fill = {'steps': mean(allSteps, 4), 'sleep': mean(allSleep, 7)};

  final xs = <List<double>>[];
  final ys = <double>[];
  for (final e in byDay.entries) {
    final prev = e.key.subtract(const Duration(days: 1));
    xs.add(_features(s, pid, prev, fill));
    ys.add(e.value);
  }
  if (xs.length < minDays) return null;

  // standardise, then ridge: (X'X + λI) w = X'y
  const k = 5;
  final mu = List.generate(k, (j) => xs.map((r) => r[j]).reduce((a, b) => a + b) / xs.length);
  final sd = List.generate(k, (j) {
    final v = xs.map((r) => math.pow(r[j] - mu[j], 2)).reduce((a, b) => a + b) / xs.length;
    return v < 1e-9 ? 1.0 : math.sqrt(v);
  });
  final yMean = ys.reduce((a, b) => a + b) / ys.length;
  final z = [for (final r in xs) List.generate(k, (j) => (r[j] - mu[j]) / sd[j])];
  final a = List.generate(k, (i) => List.generate(k, (j) => z.fold<double>(0, (acc, r) => acc + r[i] * r[j]) + (i == j ? 3.0 : 0)));
  final b = List.generate(k, (i) {
    var acc = 0.0;
    for (var n = 0; n < z.length; n++) {
      acc += z[n][i] * (ys[n] - yMean);
    }
    return acc;
  });
  final w = _solve(a, b);

  // residual spread for an honest range
  var sse = 0.0;
  for (var n = 0; n < z.length; n++) {
    var p = yMean;
    for (var j = 0; j < k; j++) {
      p += w[j] * z[n][j];
    }
    sse += math.pow(ys[n] - p, 2);
  }
  final rmse = math.sqrt(sse / z.length);

  final today = _features(s, pid, _day(DateTime.now()), fill);
  var pred = yMean;
  String? top;
  var topEffect = 0.0;
  for (var j = 0; j < k; j++) {
    final eff = w[j] * (today[j] - mu[j]) / sd[j];
    pred += eff;
    if (eff.abs() > topEffect.abs() && eff.abs() >= 2) {
      top = _names[j];
      topEffect = eff;
    }
  }
  pred = pred.clamp(60.0, 400.0);
  final band = math.max(8.0, rmse);
  return SugarForecast(value: pred, low: pred - band, high: pred + band, days: z.length, topFactor: top, topEffect: topEffect);
}

/// Gaussian elimination with partial pivoting (small k x k system).
List<double> _solve(List<List<double>> a, List<double> b) {
  final n = b.length;
  final m = [for (var i = 0; i < n; i++) [...a[i], b[i]]];
  for (var c = 0; c < n; c++) {
    var p = c;
    for (var r = c + 1; r < n; r++) {
      if (m[r][c].abs() > m[p][c].abs()) p = r;
    }
    final t = m[c];
    m[c] = m[p];
    m[p] = t;
    if (m[c][c].abs() < 1e-12) continue;
    for (var r = 0; r < n; r++) {
      if (r == c) continue;
      final f = m[r][c] / m[c][c];
      for (var j = c; j <= n; j++) {
        m[r][j] -= f * m[c][j];
      }
    }
  }
  return [for (var i = 0; i < n; i++) m[i][i].abs() < 1e-12 ? 0.0 : m[i][n] / m[i][i]];
}
