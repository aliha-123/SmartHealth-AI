import 'package:flutter/widgets.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../l10n/l10n.dart';

String timeAgo(BuildContext context, DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return context.tr('just_now');
  if (d.inMinutes < 60) return context.tr('min_ago', {'n': d.inMinutes});
  if (d.inHours < 24) return context.tr('hours_ago', {'n': d.inHours});
  if (d.inDays < 30) return context.tr('days_ago', {'n': d.inDays});
  return '${t.day}/${t.month}/${t.year}';
}

String fmtDate(DateTime t) => '${t.day}/${t.month}/${t.year}';
String fmtTime(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

double? _avg(Iterable<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

/// One personal insight a week (D12), computed from this week vs last week.
({String key, Map<String, Object?> args})? weeklyInsight(AppState s, String pid) {
  final now = DateTime.now();
  final w1 = now.subtract(const Duration(days: 7)), w2 = now.subtract(const Duration(days: 14));
  List<double> vals(String type, DateTime from, DateTime to, {String? tag}) => s.readings
      .where((r) => r.profileId == pid && r.type == type && r.time.isAfter(from) && r.time.isBefore(to) && (tag == null || r.tag == tag))
      .map((r) => r.value)
      .toList();
  final gNow = _avg(vals('glucose', w1, now, tag: 'fasting')), gPrev = _avg(vals('glucose', w2, w1, tag: 'fasting'));
  if (gNow != null && gPrev != null && (gNow - gPrev).abs() >= 4) {
    return (key: gNow < gPrev ? 'ins_sugar_down' : 'ins_sugar_up', args: {'n': (gNow - gPrev).abs().round()});
  }
  final bNow = _avg(vals('bp', w1, now)), bPrev = _avg(vals('bp', w2, w1));
  if (bNow != null && bPrev != null && (bNow - bPrev).abs() >= 3) {
    return (key: bNow < bPrev ? 'ins_bp_down' : 'ins_bp_up', args: {'n': (bNow - bPrev).abs().round()});
  }
  final sNow = _avg(vals('steps', w1, now)), sPrev = _avg(vals('steps', w2, w1));
  if (sNow != null && sPrev != null && sPrev > 0 && ((sNow - sPrev) / sPrev).abs() >= 0.1) {
    return (key: sNow > sPrev ? 'ins_steps_up' : 'ins_steps_down', args: {'n': ((sNow - sPrev).abs() / sPrev * 100).round()});
  }
  final checks = s.activeDaysThisWeek(profileId: pid);
  if (checks > 0) return (key: checks == 1 ? 'ins_active_day_one' : 'ins_active_days', args: {'n': checks});
  return null;
}

/// Season alerts tied to the user's conditions (H5). Works offline from the calendar.
String? seasonalAlert(DateTime d, Profile p) {
  final m = d.month;
  if (m >= 5 && m <= 7) return p.age >= 60 || p.conditions.isNotEmpty ? 'season_heat_risk' : 'season_heat';
  if (m >= 8 && m <= 11) return 'season_dengue';
  if (m == 12 || m == 1) return 'season_smog';
  return null;
}

/// "Why did my sugar spike?" (B12): compares sugar on days with each tag/habit vs days without.
List<({String key, double diff, int days})> triggerFinder(AppState s, String pid) {
  final glucose = s.readings.where((r) => r.profileId == pid && r.type == 'glucose').toList();
  if (glucose.length < 14) return [];
  String day(DateTime t) => '${t.year}-${t.month}-${t.day}';
  final byDay = <String, List<double>>{};
  for (final g in glucose) {
    byDay.putIfAbsent(day(g.time), () => []).add(g.value);
  }
  final sleep = {for (final r in s.readings.where((r) => r.profileId == pid && r.type == 'sleep')) day(r.time): r.value};
  final steps = {for (final r in s.readings.where((r) => r.profileId == pid && r.type == 'steps')) day(r.time): r.value};
  final missedMed = {
    for (final d in s.diary.where((d) => d.profileId == pid && d.kind == 'checkin' && d.data['missed_medicine'] == true)) day(d.time): true
  };
  final sweets = {for (final d in s.diary.where((d) => d.profileId == pid && d.kind == 'meal' && d.data['sweet'] == true)) day(d.time): true};
  final out = <({String key, double diff, int days})>[];
  void test(String key, bool Function(String d) cond) {
    final yes = <double>[], no = <double>[];
    byDay.forEach((d, v) {
      final m = v.reduce((a, b) => a + b) / v.length;
      (cond(d) ? yes : no).add(m);
    });
    if (yes.length >= 3 && no.length >= 3) {
      final diff = _avg(yes)! - _avg(no)!;
      if (diff.abs() >= 8) out.add((key: key, diff: diff, days: yes.length));
    }
  }

  test('trig_short_sleep', (d) => (sleep[d] ?? 7) < 6);
  test('trig_few_steps', (d) => (steps[d] ?? 5000) < 3000);
  test('trig_missed_med', (d) => missedMed[d] == true);
  test('trig_sweets', (d) => sweets[d] == true);
  out.sort((a, b) => b.diff.abs().compareTo(a.diff.abs()));
  return out;
}
