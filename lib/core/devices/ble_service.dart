import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Bluetooth glucometer and BP cuff (A1/A2), using the official Bluetooth SIG health profiles,
/// so any standard device works (Accu-Chek Guide/Instant, Contour Next One, Omron, A&D, Beurer, etc.):
///   Glucose Service 0x1808, Glucose Measurement 0x2A18, Record Access Control Point 0x2A52
///   Blood Pressure Service 0x1810, Blood Pressure Measurement 0x2A35
class BleService {
  BleService._();
  static final BleService instance = BleService._();

  static final glucoseService = Guid('00001808-0000-1000-8000-00805f9b34fb');
  static final glucoseMeasurement = Guid('00002a18-0000-1000-8000-00805f9b34fb');
  static final racp = Guid('00002a52-0000-1000-8000-00805f9b34fb');
  static final bpService = Guid('00001810-0000-1000-8000-00805f9b34fb');
  static final bpMeasurement = Guid('00002a35-0000-1000-8000-00805f9b34fb');

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<bool> isOn() async {
    if (!supported) return false;
    try {
      if (!await FlutterBluePlus.isSupported) return false;
      return FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  Future<void> turnOn() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) await FlutterBluePlus.turnOn();
    } catch (_) {}
  }

  /// Scans for devices that advertise the glucose or blood pressure service.
  Stream<List<ScanResult>> scan({required bool glucose}) async* {
    if (!supported) return;
    await FlutterBluePlus.startScan(withServices: [glucose ? glucoseService : bpService], timeout: const Duration(seconds: 12));
    yield* FlutterBluePlus.scanResults;
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  /// Connects, asks the meter for its records and returns the glucose readings (mg/dL) with their time.
  Future<List<({double mgdl, DateTime time})>> readGlucose(BluetoothDevice d, {bool lastOnly = true}) async {
    final out = <({double mgdl, DateTime time})>[];
    await d.connect(timeout: const Duration(seconds: 15), autoConnect: false);
    try {
      final services = await d.discoverServices();
      final s = services.firstWhere((s) => s.uuid == glucoseService);
      final meas = s.characteristics.firstWhere((c) => c.uuid == glucoseMeasurement);
      final ctrl = s.characteristics.firstWhere((c) => c.uuid == racp);
      final done = Completer<void>();
      final sub = meas.onValueReceived.listen((v) {
        final r = parseGlucose(Uint8List.fromList(v));
        if (r != null) out.add(r);
      });
      final sub2 = ctrl.onValueReceived.listen((_) {
        if (!done.isCompleted) done.complete();
      });
      await meas.setNotifyValue(true);
      await ctrl.setNotifyValue(true);
      // op code 0x01 = report stored records; operator 0x06 = last record, 0x01 = all records
      await ctrl.write([0x01, lastOnly ? 0x06 : 0x01]);
      await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
      await sub.cancel();
      await sub2.cancel();
    } finally {
      await d.disconnect();
    }
    return out;
  }

  /// Connects and waits for the next blood pressure measurement the cuff sends.
  Future<({double sys, double dia, double? pulse, DateTime time})?> readBp(BluetoothDevice d) async {
    await d.connect(timeout: const Duration(seconds: 15), autoConnect: false);
    try {
      final services = await d.discoverServices();
      final s = services.firstWhere((s) => s.uuid == bpService);
      final meas = s.characteristics.firstWhere((c) => c.uuid == bpMeasurement);
      final c = Completer<({double sys, double dia, double? pulse, DateTime time})?>();
      final sub = meas.onValueReceived.listen((v) {
        final r = parseBp(Uint8List.fromList(v));
        if (r != null && !c.isCompleted) c.complete(r);
      });
      await meas.setNotifyValue(true);
      final r = await c.future.timeout(const Duration(seconds: 90), onTimeout: () => null);
      await sub.cancel();
      return r;
    } finally {
      await d.disconnect();
    }
  }

  /// IEEE-11073 16-bit SFLOAT.
  static double sfloat(int raw) {
    var mantissa = raw & 0x0FFF;
    var exponent = raw >> 12;
    if (exponent >= 0x8) exponent = -((0x0F + 1) - exponent);
    if (mantissa >= 0x800) mantissa = -((0x0FFF + 1) - mantissa);
    return mantissa * _pow10(exponent);
  }

  static double _pow10(int e) {
    var r = 1.0;
    if (e >= 0) {
      for (var i = 0; i < e; i++) {
        r *= 10;
      }
    } else {
      for (var i = 0; i < -e; i++) {
        r /= 10;
      }
    }
    return r;
  }

  static DateTime _time(ByteData b, int o) => DateTime(
      b.getUint16(o, Endian.little), b.getUint8(o + 2), b.getUint8(o + 3), b.getUint8(o + 4), b.getUint8(o + 5), b.getUint8(o + 6));

  /// Glucose Measurement characteristic (0x2A18).
  static ({double mgdl, DateTime time})? parseGlucose(Uint8List v) {
    if (v.length < 10) return null;
    final b = ByteData.sublistView(v);
    final flags = v[0];
    var o = 3; // flags + sequence number
    var time = _time(b, o);
    o += 7;
    if (flags & 0x01 != 0) {
      time = time.add(Duration(minutes: b.getInt16(o, Endian.little)));
      o += 2;
    }
    if (flags & 0x02 == 0 || v.length < o + 2) return null;
    final conc = sfloat(b.getUint16(o, Endian.little));
    // bit 2: 0 = kg/L, 1 = mol/L
    final mgdl = (flags & 0x04) != 0 ? conc * 1000 * 18.0 : conc * 100000;
    return (mgdl: mgdl, time: time);
  }

  /// Blood Pressure Measurement characteristic (0x2A35).
  static ({double sys, double dia, double? pulse, DateTime time})? parseBp(Uint8List v) {
    if (v.length < 7) return null;
    final b = ByteData.sublistView(v);
    final flags = v[0];
    final kpa = flags & 0x01 != 0;
    var sys = sfloat(b.getUint16(1, Endian.little));
    var dia = sfloat(b.getUint16(3, Endian.little));
    if (kpa) {
      sys *= 7.50062;
      dia *= 7.50062;
    }
    var o = 7;
    var time = DateTime.now();
    if (flags & 0x02 != 0 && v.length >= o + 7) {
      time = _time(b, o);
      o += 7;
    }
    double? pulse;
    if (flags & 0x04 != 0 && v.length >= o + 2) pulse = sfloat(b.getUint16(o, Endian.little));
    return (sys: sys, dia: dia, pulse: pulse, time: time);
  }
}
