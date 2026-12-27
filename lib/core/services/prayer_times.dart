import 'dart:math' as math;

/// Offline prayer time calculation (D3: reminders after Fajr or before meals instead of fixed times).
/// Method: University of Islamic Sciences, Karachi (Fajr 18°, Isha 18°), Asr Hanafi (shadow factor 2),
/// as used across Pakistan.
class PrayerTimes {
  PrayerTimes({required this.lat, required this.lng, required this.tz});
  final double lat;
  final double lng;

  /// Time zone offset in hours (Pakistan = 5).
  final double tz;

  static const cities = {
    'Haripur': (33.9946, 72.9106),
    'Abbottabad': (34.1688, 73.2215),
    'Peshawar': (34.0151, 71.5249),
    'Mansehra': (34.3302, 73.1968),
    'Islamabad': (33.6844, 73.0479),
    'Rawalpindi': (33.5651, 73.0169),
    'Lahore': (31.5204, 74.3587),
    'Karachi': (24.8607, 67.0011),
    'Quetta': (30.1798, 66.9750),
    'Multan': (30.1575, 71.5249),
    'Faisalabad': (31.4504, 73.1350),
  };

  static double _d2r(double d) => d * math.pi / 180;
  static double _r2d(double r) => r * 180 / math.pi;
  static double _fix(double a, double b) {
    final r = a - b * (a / b).floorToDouble();
    return r < 0 ? r + b : r;
  }

  (double decl, double eqt) _sun(double jd) {
    final d = jd - 2451545.0;
    final g = _fix(357.529 + 0.98560028 * d, 360);
    final q = _fix(280.459 + 0.98564736 * d, 360);
    final l = _fix(q + 1.915 * math.sin(_d2r(g)) + 0.020 * math.sin(_d2r(2 * g)), 360);
    final e = 23.439 - 0.00000036 * d;
    final ra = _r2d(math.atan2(math.cos(_d2r(e)) * math.sin(_d2r(l)), math.cos(_d2r(l)))) / 15;
    final eqt = q / 15 - _fix(ra, 24);
    final decl = _r2d(math.asin(math.sin(_d2r(e)) * math.sin(_d2r(l))));
    return (decl, eqt);
  }

  double _julian(DateTime date) {
    var y = date.year, m = date.month;
    final d = date.day;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + d + b - 1524.5;
  }

  Map<String, DateTime> forDate(DateTime date) {
    final jd = _julian(date) - lng / (15 * 24);
    final (decl, eqt) = _sun(jd + 0.5);
    final noon = _fix(12 - eqt, 24);
    double t(double angle) {
      final v = (-math.sin(_d2r(angle)) - math.sin(_d2r(decl)) * math.sin(_d2r(lat))) /
          (math.cos(_d2r(decl)) * math.cos(_d2r(lat)));
      return _r2d(math.acos(v.clamp(-1.0, 1.0))) / 15;
    }

    double asr(int factor) {
      final a = -_r2d(math.atan(1 / (factor + math.tan(_d2r((lat - decl).abs())))));
      return noon + t(a);
    }

    final adj = tz - lng / 15;
    final times = {
      'fajr': noon - t(18) + adj,
      'sunrise': noon - t(0.833) + adj,
      'zuhr': noon + adj + 2 / 60,
      'asr': asr(2) + adj,
      'maghrib': noon + t(0.833) + adj + 2 / 60,
      'isha': noon + t(18) + adj,
    };
    return times.map((k, v) {
      final h = v.floor();
      final m = ((v - h) * 60).round();
      return MapEntry(k, DateTime(date.year, date.month, date.day, h, 0).add(Duration(minutes: m)));
    });
  }
}
