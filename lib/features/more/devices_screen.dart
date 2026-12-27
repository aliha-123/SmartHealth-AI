import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/devices/health_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../readings/device_reader.dart';

/// Devices: smartwatch (HealthKit / Health Connect), Bluetooth glucometer and BP cuff, and personal calibration (B11).
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  bool _busy = false;
  final _lab = TextEditingController(), _meter = TextEditingController();

  Future<void> _connectWatch() async {
    final s = context.read<AppState>();
    setState(() => _busy = true);
    final ok = await HealthService.instance.connect();
    if (ok) {
      s.setFlag('watchConnected', true);
      final list = await HealthService.instance.sync(s.activeProfileId!, days: 14);
      final have = s.readings.map((r) => r.id).toSet();
      for (final r in list) {
        if (!have.contains(r.id)) await s.addReading(r);
      }
      if (mounted) toast(context, context.tr('watch_synced', {'n': list.length}));
    } else if (mounted) {
      toast(context, context.tr('watch_not_connected'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final watch = s.flag('watchConnected');
    final factor = s.calibFactor('glucose');
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('devices'))),
      body: PageBody(maxWidth: 800, children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const IconBubble(Icons.watch_rounded, color: Color(0xFF2B7FD6), size: 52),
              gap16,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('smartwatch'), style: context.tt.titleMedium),
                  Text(context.tr(watch ? 'connected' : 'not_connected'), style: context.tt.bodySmall?.copyWith(color: watch ? AppColors.green : null)),
                ]),
              ),
            ]),
            gap12,
            Text(context.tr('watch_explain'), style: context.tt.bodyMedium),
            gap12,
            FilledButton.icon(
              onPressed: _busy || !HealthService.instance.supported ? null : _connectWatch,
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded),
              label: Text(context.tr(watch ? 'sync_now' : 'connect_watch')),
            ),
            if (!HealthService.instance.supported) ...[gap8, Text(context.tr('phone_only'), style: context.tt.bodySmall)],
          ]),
        ),
        gap12,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const IconBubble(Icons.bluetooth_rounded, color: Color(0xFF6C4CD8), size: 52),
              gap16,
              Expanded(child: Text(context.tr('ble_devices'), style: context.tt.titleMedium)),
            ]),
            gap8,
            Text(context.tr('ble_explain'), style: context.tt.bodyMedium),
            gap12,
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final r = await showDeviceReader(context, glucose: true);
                    if (r != null && context.mounted) {
                      await s.addReading(Reading(id: newId(), profileId: s.activeProfileId!, type: 'glucose', value: r['glucose']!, time: DateTime.now(), source: DataSource.device, tag: 'random'));
                      if (context.mounted) toast(context, '${context.tr('reading_saved')}: ${r['glucose']!.round()} mg/dL');
                    }
                  },
                  icon: const Icon(Icons.water_drop_outlined),
                  label: Text(context.tr('test_glucometer')),
                ),
              ),
              gap12,
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final r = await showDeviceReader(context, glucose: false);
                    if (r != null && context.mounted) {
                      await s.addReading(Reading(id: newId(), profileId: s.activeProfileId!, type: 'bp', value: r['sys']!, value2: r['dia'], time: DateTime.now(), source: DataSource.device));
                      if (context.mounted) toast(context, '${context.tr('reading_saved')}: ${r['sys']!.round()}/${r['dia']!.round()}');
                    }
                  },
                  icon: const Icon(Icons.speed_rounded),
                  label: Text(context.tr('test_bp_cuff')),
                ),
              ),
            ]),
            gap8,
            Text(context.tr('ble_supported_list'), style: context.tt.bodySmall),
          ]),
        ),
        SectionHeader(context.tr('personal_calibration'), subtitle: context.tr('personal_calibration_sub')),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: NumberField(label: context.tr('lab_value'), controller: _lab, unit: 'mg/dL')),
              gap12,
              Expanded(child: NumberField(label: context.tr('meter_value'), controller: _meter, unit: 'mg/dL')),
            ]),
            gap12,
            FilledButton(
              onPressed: () {
                final l = parseNum(_lab.text), m = parseNum(_meter.text);
                if (l == null || m == null || m <= 0) return;
                final f = (l / m).clamp(0.8, 1.2).toDouble();
                s.setCalib('glucose', f);
                toast(context, context.tr('calibrated', {'p': ((f - 1) * 100).toStringAsFixed(1)}));
              },
              child: Text(context.tr('calibrate')),
            ),
            gap8,
            Text(context.tr('current_calibration', {'p': ((factor - 1) * 100).toStringAsFixed(1)}), style: context.tt.bodySmall),
            if (factor != 1.0) TextButton(onPressed: () => s.setCalib('glucose', 1.0), child: Text(context.tr('reset'))),
          ]),
        ),
        gap12,
        InfoBanner(text: context.tr('works_without_devices'), icon: Icons.check_circle_outline_rounded, color: AppColors.green),
      ]),
    );
  }
}
