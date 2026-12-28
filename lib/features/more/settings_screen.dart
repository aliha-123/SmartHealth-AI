import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../care/ok_check.dart';

/// Settings: text size, voice guide, simple picture mode (F7), helper mode (I7), low-data mode (H8),
/// shake-to-SOS (H4), demo data.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget sw(String key, String flag, IconData icon, {String? sub, bool fallback = false}) => AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: SwitchListTile(
            value: s.flag(flag, fallback: fallback),
            onChanged: (v) => s.setFlag(flag, v),
            secondary: Icon(icon),
            title: Text(context.tr(key)),
            subtitle: sub == null ? null : Text(context.tr(sub)),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings'))),
      body: PageBody(maxWidth: 760, children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.text_fields_rounded), gap12, Text(context.tr('text_size'), style: context.tt.titleSmall), const Spacer(), Text('${(s.textScale * 100).round()}%')]),
            Slider(value: s.textScale, min: 0.85, max: 1.5, divisions: 13, onChanged: (v) => s.textScale = v),
            Text(context.tr('text_size_preview'), style: context.tt.bodyLarge),
          ]),
        ),
        gap8,
        sw('simple_mode', 'simpleMode', Icons.touch_app_rounded, sub: 'simple_mode_sub'),
        gap8,
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OkCheckSettingsScreen())),
          child: Row(children: [
            const Icon(Icons.thumb_up_alt_rounded),
            gap12,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('ok_title'), style: context.tt.titleSmall),
                Text(context.tr('ok_settings_sub'), style: context.tt.bodySmall),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
        gap8,
        sw('voice_guide', 'voiceGuide', Icons.record_voice_over_rounded, sub: 'voice_guide_sub', fallback: true),
        gap8,
        sw('helper_mode', 'helperMode', Icons.elderly_rounded, sub: 'helper_mode_sub'),
        gap8,
        sw('low_data_mode', 'lowData', Icons.network_cell_rounded, sub: 'low_data_mode_sub'),
        gap8,
        sw('shake_sos', 'shakeSos', Icons.vibration_rounded, sub: 'shake_sos_sub'),
        gap8,
        sw('lhw_mode', 'lhwMode', Icons.volunteer_activism_rounded, sub: 'lhw_mode_sub'),
        gap16,
        OutlinedButton.icon(
          onPressed: () async {
            await s.loadDemoData();
            if (context.mounted) toast(context, context.tr('demo_loaded'));
          },
          icon: const Icon(Icons.auto_graph_rounded),
          label: Text(context.tr('load_demo')),
        ),
        gap8,
        InfoBanner(text: context.tr('low_data_explain'), icon: Icons.wifi_off_rounded),
      ]),
    );
  }
}

/// Shake-to-SOS (H4, while the app is open): three strong shakes start a 10-second countdown, then SOS opens.
class ShakeSosListener extends StatefulWidget {
  const ShakeSosListener({super.key, required this.child, required this.onTrigger});
  final Widget child;
  final VoidCallback onTrigger;
  @override
  State<ShakeSosListener> createState() => _ShakeSosListenerState();
}

class _ShakeSosListenerState extends State<ShakeSosListener> {
  StreamSubscription<UserAccelerometerEvent>? _sub;
  final List<DateTime> _shakes = [];
  bool _counting = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _sub = userAccelerometerEventStream().listen((e) {
        if (!context.read<AppState>().flag('shakeSos') || _counting) return;
        final g = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
        if (g > 25) {
          final now = DateTime.now();
          _shakes.removeWhere((t) => now.difference(t).inMilliseconds > 1500);
          if (_shakes.isEmpty || now.difference(_shakes.last).inMilliseconds > 250) _shakes.add(now);
          if (_shakes.length >= 3) {
            _shakes.clear();
            _countdown();
          }
        }
      });
    }
  }

  Future<void> _countdown() async {
    _counting = true;
    var left = 10;
    var cancelled = false;
    Timer? t;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        t ??= Timer.periodic(const Duration(seconds: 1), (tm) {
          left--;
          if (left <= 0) {
            tm.cancel();
            Navigator.of(c).pop();
          } else {
            set(() {});
          }
        });
        return AlertDialog(
          title: Text(c.tr('shake_detected')),
          content: Text(c.tr('sos_in_seconds', {'n': left}), style: Theme.of(c).textTheme.titleLarge),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              onPressed: () {
                cancelled = true;
                t?.cancel();
                Navigator.of(c).pop();
              },
              child: Text(c.tr('im_ok')),
            ),
          ],
        );
      }),
    );
    t?.cancel();
    _counting = false;
    if (!cancelled && mounted) widget.onTrigger();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
