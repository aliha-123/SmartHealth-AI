import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../data/models.dart';

/// Smartwatch integration (A6): steps, heart rate, resting heart rate, sleep, blood oxygen and
/// (if the watch records them) blood pressure and glucose, from Apple HealthKit (iPhone) and
/// Health Connect (Android). Any watch that writes to these stores works (Samsung, Fitbit, Xiaomi,
/// Huawei via Health Connect, Apple Watch via HealthKit).
class HealthService {
  HealthService._();
  static final HealthService instance = HealthService._();
  final Health _health = Health();
  bool _configured = false;

  static const types = [
    HealthDataType.STEPS,
    HealthDataType.HEART_RATE,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
    HealthDataType.BLOOD_GLUCOSE,
    HealthDataType.WEIGHT,
  ];

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  Future<bool> connect() async {
    if (!supported) return false;
    try {
      await _configure();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final status = await _health.getHealthConnectSdkStatus();
        if (status != HealthConnectSdkStatus.sdkAvailable) {
          await _health.installHealthConnect();
          return false;
        }
      }
      final perms = types.map((_) => HealthDataAccess.READ).toList();
      return await _health.requestAuthorization(types, permissions: perms);
    } catch (_) {
      return false;
    }
  }

  /// Reads the last [days] days and converts them into app readings for [profileId].
  Future<List<Reading>> sync(String profileId, {int days = 7}) async {
    if (!supported) return [];
    final out = <Reading>[];
    try {
      await _configure();
      final now = DateTime.now();
      // daily steps
      for (var d = 0; d < days; d++) {
        final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: d));
        final end = d == 0 ? now : start.add(const Duration(days: 1));
        final steps = await _health.getTotalStepsInInterval(start, end);
        if (steps != null && steps > 0) {
          out.add(Reading(id: 'hs_steps_${start.millisecondsSinceEpoch}', profileId: profileId, type: 'steps', value: steps.toDouble(),
              time: start.add(const Duration(hours: 23)), source: DataSource.device));
        }
      }
      final points = await _health.getHealthDataFromTypes(
        types: types.where((t) => t != HealthDataType.STEPS).toList(),
        startTime: now.subtract(Duration(days: days)),
        endTime: now,
      );
      final clean = _health.removeDuplicates(points);
      final sleepByDay = <String, double>{};
      final sys = <DateTime, double>{}, dia = <DateTime, double>{};
      for (final p in clean) {
        final v = p.value;
        if (v is! NumericHealthValue) continue;
        final val = v.numericValue.toDouble();
        switch (p.type) {
          case HealthDataType.HEART_RATE:
          case HealthDataType.RESTING_HEART_RATE:
            out.add(Reading(id: 'hs_hr_${p.dateFrom.millisecondsSinceEpoch}', profileId: profileId, type: 'pulse', value: val,
                time: p.dateFrom, source: DataSource.device, tag: p.type == HealthDataType.RESTING_HEART_RATE ? 'resting' : null));
          case HealthDataType.SLEEP_ASLEEP:
            final key = '${p.dateTo.year}-${p.dateTo.month}-${p.dateTo.day}';
            sleepByDay[key] = (sleepByDay[key] ?? 0) + p.dateTo.difference(p.dateFrom).inMinutes / 60.0;
          case HealthDataType.BLOOD_OXYGEN:
            out.add(Reading(id: 'hs_o2_${p.dateFrom.millisecondsSinceEpoch}', profileId: profileId, type: 'spo2',
                value: val <= 1 ? val * 100 : val, time: p.dateFrom, source: DataSource.device));
          case HealthDataType.BLOOD_PRESSURE_SYSTOLIC:
            sys[p.dateFrom] = val;
          case HealthDataType.BLOOD_PRESSURE_DIASTOLIC:
            dia[p.dateFrom] = val;
          case HealthDataType.BLOOD_GLUCOSE:
            // HealthKit/Health Connect give mmol/L or mg/dL depending on the unit
            final mg = p.unit == HealthDataUnit.MILLIMOLES_PER_LITER ? val * 18.0 : val;
            out.add(Reading(id: 'hs_glu_${p.dateFrom.millisecondsSinceEpoch}', profileId: profileId, type: 'glucose', value: mg,
                time: p.dateFrom, source: DataSource.device, tag: 'random'));
          case HealthDataType.WEIGHT:
            out.add(Reading(id: 'hs_w_${p.dateFrom.millisecondsSinceEpoch}', profileId: profileId, type: 'weight', value: val,
                time: p.dateFrom, source: DataSource.device));
          default:
            break;
        }
      }
      sys.forEach((t, s) {
        final d = dia[t];
        if (d != null) {
          out.add(Reading(id: 'hs_bp_${t.millisecondsSinceEpoch}', profileId: profileId, type: 'bp', value: s, value2: d, time: t,
              source: DataSource.device));
        }
      });
      sleepByDay.forEach((k, h) {
        final parts = k.split('-').map(int.parse).toList();
        out.add(Reading(id: 'hs_sleep_$k', profileId: profileId, type: 'sleep', value: h, time: DateTime(parts[0], parts[1], parts[2], 7),
            source: DataSource.device));
      });
    } catch (_) {}
    return out;
  }

  /// Heart rate samples in a time window (heart-rate recovery test, I5; right-time check, I1).
  Future<List<(DateTime, double)>> heartRate(DateTime from, DateTime to) async {
    if (!supported) return [];
    try {
      await _configure();
      final pts = await _health.getHealthDataFromTypes(types: [HealthDataType.HEART_RATE], startTime: from, endTime: to);
      return [
        for (final p in pts)
          if (p.value is NumericHealthValue) (p.dateFrom, (p.value as NumericHealthValue).numericValue.toDouble())
      ]..sort((a, b) => a.$1.compareTo(b.$1));
    } catch (_) {
      return [];
    }
  }

  Future<int?> stepsBetween(DateTime from, DateTime to) async {
    if (!supported) return null;
    try {
      await _configure();
      return await _health.getTotalStepsInInterval(from, to);
    } catch (_) {
      return null;
    }
  }
}
