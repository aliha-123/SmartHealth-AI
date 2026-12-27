import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// All app data lives on the phone (privacy-first, B16) in Hive boxes, and is loaded into memory
/// at start-up. Nothing leaves the phone unless the user shares it.
class AppState extends ChangeNotifier {
  AppState(this._prefs);

  final SharedPreferences _prefs;
  late Box<String> _profiles, _readings, _results, _medicines, _supplies, _diary, _contacts, _tasks, _households;

  final List<Profile> profiles = [];
  final List<Reading> readings = [];
  final List<ScreeningResult> results = [];
  final List<Medicine> medicines = [];
  final List<Supply> supplies = [];
  final List<DiaryEntry> diary = [];
  final List<Contact> contacts = [];
  final List<CareTask> tasks = [];
  final List<Household> households = [];

  static Future<AppState> create() async {
    await Hive.initFlutter('smarthealth');
    final prefs = await SharedPreferences.getInstance();
    final s = AppState(prefs);
    await s._open();
    return s;
  }

  Future<void> _open() async {
    _profiles = await Hive.openBox<String>('profiles');
    _readings = await Hive.openBox<String>('readings');
    _results = await Hive.openBox<String>('results');
    _medicines = await Hive.openBox<String>('medicines');
    _supplies = await Hive.openBox<String>('supplies');
    _diary = await Hive.openBox<String>('diary');
    _contacts = await Hive.openBox<String>('contacts');
    _tasks = await Hive.openBox<String>('tasks');
    _households = await Hive.openBox<String>('households');
    Map<String, dynamic> dec(String s) => (jsonDecode(s) as Map).cast<String, dynamic>();
    profiles.addAll(_profiles.values.map((e) => Profile.fromJson(dec(e))));
    readings.addAll(_readings.values.map((e) => Reading.fromJson(dec(e))));
    readings.sort((a, b) => a.time.compareTo(b.time));
    results.addAll(_results.values.map((e) => ScreeningResult.fromJson(dec(e))));
    results.sort((a, b) => a.time.compareTo(b.time));
    medicines.addAll(_medicines.values.map((e) => Medicine.fromJson(dec(e))));
    supplies.addAll(_supplies.values.map((e) => Supply.fromJson(dec(e))));
    diary.addAll(_diary.values.map((e) => DiaryEntry.fromJson(dec(e))));
    diary.sort((a, b) => a.time.compareTo(b.time));
    contacts.addAll(_contacts.values.map((e) => Contact.fromJson(dec(e))));
    tasks.addAll(_tasks.values.map((e) => CareTask.fromJson(dec(e))));
    households.addAll(_households.values.map((e) => Household.fromJson(dec(e))));
  }

  // ------------------------------------------------------------------ settings
  String get localeCode => _prefs.getString('locale') ?? 'ur';
  set localeCode(String v) {
    _prefs.setString('locale', v);
    notifyListeners();
  }

  ThemeMode get themeMode => ThemeMode.values[_prefs.getInt('theme') ?? 0];
  set themeMode(ThemeMode v) {
    _prefs.setInt('theme', v.index);
    notifyListeners();
  }

  double get textScale => _prefs.getDouble('textScale') ?? 1.0;
  set textScale(double v) {
    _prefs.setDouble('textScale', v);
    notifyListeners();
  }

  bool flag(String key, {bool fallback = false}) => _prefs.getBool(key) ?? fallback;
  void setFlag(String key, bool v) {
    _prefs.setBool(key, v);
    notifyListeners();
  }

  String? str(String key) => _prefs.getString(key);
  void setStr(String key, String v) {
    _prefs.setString(key, v);
    notifyListeners();
  }

  /// Personal calibration (B11): factor from one lab / clinic reading vs the home device reading.
  double calibFactor(String type) => _prefs.getDouble('calib_$type') ?? 1.0;
  void setCalib(String type, double factor) {
    _prefs.setDouble('calib_$type', factor);
    notifyListeners();
  }

  bool get onboarded => flag('onboarded');
  set onboarded(bool v) => setFlag('onboarded', v);
  bool get voiceGuide => flag('voiceGuide', fallback: true);
  bool get lowDataMode => flag('lowData');
  bool get lhwMode => flag('lhwMode');
  bool get helperMode => flag('helperMode');
  bool get simpleMode => flag('simpleMode');

  // ------------------------------------------------------------------ profiles
  String? get activeProfileId => _prefs.getString('activeProfile') ?? (profiles.isEmpty ? null : profiles.first.id);
  Profile? get activeProfile {
    final id = activeProfileId;
    for (final p in profiles) {
      if (p.id == id) return p;
    }
    return profiles.isEmpty ? null : profiles.first;
  }

  void setActiveProfile(String id) {
    _prefs.setString('activeProfile', id);
    notifyListeners();
  }

  Profile? profileById(String id) {
    for (final p in profiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> saveProfile(Profile p) async {
    final i = profiles.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      profiles[i] = p;
    } else {
      profiles.add(p);
    }
    await _profiles.put(p.id, jsonEncode(p.toJson()));
    notifyListeners();
  }

  Future<void> deleteProfile(String id) async {
    profiles.removeWhere((e) => e.id == id);
    await _profiles.delete(id);
    if (activeProfileId == id && profiles.isNotEmpty) setActiveProfile(profiles.first.id);
    notifyListeners();
  }

  // ------------------------------------------------------------------ readings + results
  Future<void> addReading(Reading r) async {
    readings.add(r);
    readings.sort((a, b) => a.time.compareTo(b.time));
    await _readings.put(r.id, jsonEncode(r.toJson()));
    notifyListeners();
  }

  Future<void> deleteReading(String id) async {
    readings.removeWhere((e) => e.id == id);
    await _readings.delete(id);
    notifyListeners();
  }

  List<Reading> readingsOf(String type, {String? profileId, int? days}) {
    final pid = profileId ?? activeProfileId;
    final since = days == null ? null : DateTime.now().subtract(Duration(days: days));
    return readings.where((r) => r.profileId == pid && r.type == type && (since == null || r.time.isAfter(since))).toList();
  }

  Reading? lastReading(String type, {String? profileId}) {
    final l = readingsOf(type, profileId: profileId);
    return l.isEmpty ? null : l.last;
  }

  Future<void> addResult(ScreeningResult r) async {
    results.add(r);
    await _results.put(r.id, jsonEncode(r.toJson()));
    notifyListeners();
  }

  Future<void> updateResult(ScreeningResult r) async {
    await _results.put(r.id, jsonEncode(r.toJson()));
    notifyListeners();
  }

  List<ScreeningResult> resultsOf({Module? module, String? profileId}) {
    final pid = profileId ?? activeProfileId;
    return results.where((r) => r.profileId == pid && (module == null || r.module == module)).toList();
  }

  ScreeningResult? lastResult(Module m, {String? profileId}) {
    final l = resultsOf(module: m, profileId: profileId);
    return l.isEmpty ? null : l.last;
  }

  /// The result before the last one, for "past vs current" (C2).
  ScreeningResult? previousResult(Module m, {String? profileId}) {
    final l = resultsOf(module: m, profileId: profileId);
    return l.length < 2 ? null : l[l.length - 2];
  }

  // ------------------------------------------------------------------ other collections
  Future<void> saveMedicine(Medicine m) async {
    final i = medicines.indexWhere((e) => e.id == m.id);
    if (i >= 0) {
      medicines[i] = m;
    } else {
      medicines.add(m);
    }
    await _medicines.put(m.id, jsonEncode(m.toJson()));
    notifyListeners();
  }

  Future<void> deleteMedicine(String id) async {
    medicines.removeWhere((e) => e.id == id);
    await _medicines.delete(id);
    notifyListeners();
  }

  Future<void> saveSupply(Supply s) async {
    final i = supplies.indexWhere((e) => e.id == s.id);
    if (i >= 0) {
      supplies[i] = s;
    } else {
      supplies.add(s);
    }
    await _supplies.put(s.id, jsonEncode(s.toJson()));
    notifyListeners();
  }

  Future<void> deleteSupply(String id) async {
    supplies.removeWhere((e) => e.id == id);
    await _supplies.delete(id);
    notifyListeners();
  }

  Future<void> addDiary(DiaryEntry d) async {
    diary.add(d);
    diary.sort((a, b) => a.time.compareTo(b.time));
    await _diary.put(d.id, jsonEncode(d.toJson()));
    notifyListeners();
  }

  Future<void> deleteDiary(String id) async {
    diary.removeWhere((e) => e.id == id);
    await _diary.delete(id);
    notifyListeners();
  }

  List<DiaryEntry> diaryOf(String kind, {String? profileId, int? days}) {
    final pid = profileId ?? activeProfileId;
    final since = days == null ? null : DateTime.now().subtract(Duration(days: days));
    return diary.where((d) => d.profileId == pid && d.kind == kind && (since == null || d.time.isAfter(since))).toList();
  }

  Future<void> saveContact(Contact c) async {
    final i = contacts.indexWhere((e) => e.id == c.id);
    if (i >= 0) {
      contacts[i] = c;
    } else {
      contacts.add(c);
    }
    await _contacts.put(c.id, jsonEncode(c.toJson()));
    notifyListeners();
  }

  Future<void> deleteContact(String id) async {
    contacts.removeWhere((e) => e.id == id);
    await _contacts.delete(id);
    notifyListeners();
  }

  Future<void> saveTask(CareTask t) async {
    final i = tasks.indexWhere((e) => e.id == t.id);
    if (i >= 0) {
      tasks[i] = t;
    } else {
      tasks.add(t);
    }
    await _tasks.put(t.id, jsonEncode(t.toJson()));
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    tasks.removeWhere((e) => e.id == id);
    await _tasks.delete(id);
    notifyListeners();
  }

  Future<void> saveHousehold(Household h) async {
    final i = households.indexWhere((e) => e.id == h.id);
    if (i >= 0) {
      households[i] = h;
    } else {
      households.add(h);
    }
    await _households.put(h.id, jsonEncode(h.toJson()));
    notifyListeners();
  }

  // ------------------------------------------------------------------ habits
  /// Days (last 7) on which the active profile did at least one check or check-in (D4 forgiving streak).
  int activeDaysThisWeek({String? profileId}) {
    final pid = profileId ?? activeProfileId;
    final since = DateTime.now().subtract(const Duration(days: 7));
    final days = <String>{};
    for (final r in readings) {
      if (r.profileId == pid && r.time.isAfter(since) && r.source != DataSource.device) days.add(_day(r.time));
    }
    for (final r in results) {
      if (r.profileId == pid && r.time.isAfter(since)) days.add(_day(r.time));
    }
    for (final d in diary) {
      if (d.profileId == pid && d.time.isAfter(since)) days.add(_day(d.time));
    }
    return days.length;
  }

  /// Consecutive days with activity; one missed day per week is forgiven (free skip day).
  int streak({String? profileId}) {
    final pid = profileId ?? activeProfileId;
    final active = <String>{};
    for (final r in readings.where((e) => e.profileId == pid)) {
      active.add(_day(r.time));
    }
    for (final r in results.where((e) => e.profileId == pid)) {
      active.add(_day(r.time));
    }
    for (final d in diary.where((e) => e.profileId == pid)) {
      active.add(_day(d.time));
    }
    var count = 0, skipsUsed = 0;
    var day = DateTime.now();
    for (var k = 0; k < 365; k++) {
      if (active.contains(_day(day))) {
        count++;
      } else if (k == 0) {
        // today not done yet - don't break the streak
      } else if (skipsUsed < 1 + count ~/ 7) {
        skipsUsed++;
      } else {
        break;
      }
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  static String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';

  /// Days since the profile last did anything (G2 guardian "hasn't checked in" alert).
  int daysSinceLastActivity(String profileId) {
    DateTime? last;
    for (final r in readings.where((e) => e.profileId == profileId)) {
      if (last == null || r.time.isAfter(last)) last = r.time;
    }
    for (final r in results.where((e) => e.profileId == profileId)) {
      if (last == null || r.time.isAfter(last)) last = r.time;
    }
    for (final d in diary.where((e) => e.profileId == profileId)) {
      if (last == null || d.time.isAfter(last)) last = d.time;
    }
    return last == null ? 999 : DateTime.now().difference(last).inDays;
  }

  /// Wipe everything (Settings > delete my data).
  Future<void> deleteAll() async {
    for (final b in [_profiles, _readings, _results, _medicines, _supplies, _diary, _contacts, _tasks, _households]) {
      await b.clear();
    }
    for (final l in [profiles, readings, results, medicines, supplies, diary, contacts, tasks, households]) {
      l.clear();
    }
    await _prefs.clear();
    notifyListeners();
  }

  /// Load realistic demo data so the panel can see trends immediately.
  Future<void> loadDemoData() async {
    final me = activeProfile;
    if (me == null) return;
    final now = DateTime.now();
    final newReadings = <Reading>[];
    final newDiary = <DiaryEntry>[];
    for (var d = 29; d >= 0; d--) {
      final day = now.subtract(Duration(days: d));
      final morning = DateTime(day.year, day.month, day.day, 7, 30);
      final evening = DateTime(day.year, day.month, day.day, 20, 15);
      final drift = (29 - d) * -0.6;
      newReadings.add(Reading(id: newId(), profileId: me.id, type: 'glucose', value: 128 + drift + (d % 5) * 4.0 - (d % 3) * 3.0, time: morning, tag: 'fasting'));
      if (d % 2 == 0) {
        newReadings.add(Reading(id: newId(), profileId: me.id, type: 'glucose', value: 168 + drift + (d % 4) * 6.0, time: morning.add(const Duration(hours: 5)), tag: 'after_meal'));
      }
      newReadings.add(Reading(id: newId(), profileId: me.id, type: 'bp', value: 142 - (29 - d) * 0.3 + (d % 3) * 2.0, value2: 91 - (29 - d) * 0.15 + (d % 2) * 1.0, time: morning.add(const Duration(minutes: 10)), tag: 'morning'));
      newReadings.add(Reading(id: newId(), profileId: me.id, type: 'bp', value: 138 - (29 - d) * 0.3 + (d % 4) * 1.5, value2: 88 - (29 - d) * 0.1, time: evening, tag: 'evening'));
      newReadings.add(Reading(id: newId(), profileId: me.id, type: 'steps', value: 3200 + (29 - d) * 120.0 + (d % 4) * 500, time: DateTime(day.year, day.month, day.day, 23), source: DataSource.device));
      newReadings.add(Reading(id: newId(), profileId: me.id, type: 'sleep', value: 6.2 + (d % 3) * 0.5, time: DateTime(day.year, day.month, day.day, 6), source: DataSource.device));
      newReadings.add(Reading(id: newId(), profileId: me.id, type: 'pulse', value: 78 + (d % 5) * 2.0, time: morning, source: DataSource.device));
      if (d % 3 == 0) {
        newDiary.add(DiaryEntry(id: newId(), profileId: me.id, time: evening, kind: 'checkin', data: {'mood': 2 + d % 3, 'sleep': 2, 'water': 5 + d % 4, 'symptoms': <String>[]}));
      }
    }
    // write everything in one batch (much faster than one write + rebuild per reading)
    readings
      ..addAll(newReadings)
      ..sort((a, b) => a.time.compareTo(b.time));
    diary
      ..addAll(newDiary)
      ..sort((a, b) => a.time.compareTo(b.time));
    await _readings.putAll({for (final r in newReadings) r.id: jsonEncode(r.toJson())});
    await _diary.putAll({for (final d in newDiary) d.id: jsonEncode(d.toJson())});
    notifyListeners();
    setFlag('demoLoaded', true);
  }
}
