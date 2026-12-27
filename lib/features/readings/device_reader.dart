import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../core/devices/ble_service.dart';
import '../../core/l10n/l10n.dart';
import '../../widgets/ui.dart';

/// Bottom sheet: scan for a Bluetooth glucometer / BP cuff, connect, and bring the reading into the app.
Future<Map<String, double>?> showDeviceReader(BuildContext context, {required bool glucose}) =>
    showModalBottomSheet<Map<String, double>>(context: context, isScrollControlled: true, builder: (_) => _DeviceReader(glucose: glucose));

class _DeviceReader extends StatefulWidget {
  const _DeviceReader({required this.glucose});
  final bool glucose;
  @override
  State<_DeviceReader> createState() => _DeviceReaderState();
}

class _DeviceReaderState extends State<_DeviceReader> {
  final _ble = BleService.instance;
  StreamSubscription<List<ScanResult>>? _sub;
  List<ScanResult> _found = [];
  String _status = 'ble_searching';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (!_ble.supported) {
      setState(() => _status = 'ble_not_supported');
      return;
    }
    if (!await _ble.isOn()) {
      await _ble.turnOn();
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!await _ble.isOn()) {
        setState(() => _status = 'ble_turn_on');
        return;
      }
    }
    setState(() => _status = 'ble_searching');
    _sub = _ble.scan(glucose: widget.glucose).listen((r) => setState(() => _found = r));
  }

  Future<void> _read(BluetoothDevice d) async {
    setState(() {
      _busy = true;
      _status = widget.glucose ? 'ble_reading_meter' : 'ble_start_cuff';
    });
    await _ble.stopScan();
    try {
      if (widget.glucose) {
        final r = await _ble.readGlucose(d);
        if (!mounted) return;
        if (r.isEmpty) {
          setState(() => _status = 'ble_no_record');
        } else {
          Navigator.pop(context, {'glucose': r.last.mgdl, 'time': r.last.time.millisecondsSinceEpoch.toDouble()});
        }
      } else {
        final r = await _ble.readBp(d);
        if (!mounted) return;
        if (r == null) {
          setState(() => _status = 'ble_no_record');
        } else {
          Navigator.pop(context, {'sys': r.sys, 'dia': r.dia, if (r.pulse != null) 'pulse': r.pulse!});
        }
      }
    } catch (_) {
      if (mounted) setState(() => _status = 'ble_failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ble.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconBubble(widget.glucose ? Icons.bloodtype_outlined : Icons.speed_rounded),
              gap12,
              Expanded(child: Text(context.tr(widget.glucose ? 'ble_glucometer' : 'ble_bp_cuff'), style: context.tt.titleLarge)),
            ]),
            gap16,
            Row(children: [
              if (_status == 'ble_searching' || _busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              if (_status == 'ble_searching' || _busy) gap12,
              Expanded(child: Text(context.tr(_status), style: context.tt.bodyMedium)),
            ]),
            gap12,
            if (!_busy)
              for (final r in _found)
                ListTile(
                  leading: const Icon(Icons.bluetooth_connected_rounded),
                  title: Text(r.device.platformName.isEmpty ? r.device.remoteId.str : r.device.platformName),
                  subtitle: Text('${r.rssi} dBm'),
                  trailing: FilledButton.tonal(onPressed: () => _read(r.device), child: Text(context.tr('connect'))),
                ),
            gap12,
            InfoBanner(text: context.tr(widget.glucose ? 'ble_tip_meter' : 'ble_tip_cuff')),
          ]),
        ),
      );
}
