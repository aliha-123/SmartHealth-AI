import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// 30-second chair sit-to-stand test (I4): hold the phone to the chest; the motion sensor counts stands.
/// Norms: CDC STEADI 30-second chair stand (below-average thresholds by age and sex).
class SitStandScreen extends StatefulWidget {
  const SitStandScreen({super.key});
  @override
  State<SitStandScreen> createState() => _SitStandScreenState();
}

class _SitStandScreenState extends State<SitStandScreen> {
  StreamSubscription<UserAccelerometerEvent>? _sub;
  Timer? _timer;
  int _left = 30, _count = 0, _countdown = 0;
  bool _up = false;
  double _smooth = 0;
  final _manual = TextEditingController();

  /// CDC STEADI: below-average if fewer stands than this for age group.
  static int belowAverage(int age, bool male) {
    final t = male ? [14, 12, 12, 11, 10, 8, 7] : [12, 11, 10, 10, 9, 8, 4];
    final i = age < 65 ? 0 : math.min(6, (age - 60) ~/ 5);
    return t[i];
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _countdown = 3;
      _count = 0;
      _left = 30;
    });
    Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _countdown--);
      if (_countdown <= 0) {
        t.cancel();
        _go();
      }
    });
  }

  void _go() {
    HapticFeedback.heavyImpact();
    _sub = userAccelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
      // vertical movement when the phone is held upright against the chest
      _smooth = 0.8 * _smooth + 0.2 * e.y;
      if (!_up && _smooth > 1.6) {
        _up = true;
      } else if (_up && _smooth < -1.2) {
        _up = false;
        setState(() => _count++);
        HapticFeedback.selectionClick();
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        _sub?.cancel();
        _save(_count);
      }
    });
  }

  Future<void> _save(int n) async {
    final s = context.read<AppState>();
    await s.addReading(Reading(id: newId(), profileId: s.activeProfileId!, type: 'sit_stand', value: n.toDouble(), time: DateTime.now(), source: DataSource.device));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppState>().activeProfile!;
    final cut = belowAverage(p.age, p.sexMale);
    final done = _left <= 0;
    final running = _timer?.isActive == true;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('test_sit_stand'))),
      body: PageBody(maxWidth: 680, children: [
        GuideBubble(text: context.tr('sit_stand_guide')),
        gap24,
        Center(
          child: Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(shape: BoxShape.circle, color: context.cs.primaryContainer),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(_countdown > 0 ? '$_countdown' : '$_count', style: TextStyle(fontFamily: 'Poppins', fontSize: 64, fontWeight: FontWeight.w800, color: context.cs.primary)),
              Text(_countdown > 0 ? context.tr('get_ready') : context.tr('stands'), style: context.tt.titleSmall),
              if (running) Text('$_left s', style: context.tt.bodySmall),
            ]),
          ),
        ),
        gap24,
        if (!running && _countdown == 0 && !done && !kIsWeb) FilledButton.icon(onPressed: _start, icon: const Icon(Icons.play_arrow_rounded), label: Text(context.tr('start'))),
        if (kIsWeb || !running) ...[
          gap12,
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(context.tr('count_manually')),
            children: [
              Row(children: [
                Expanded(child: NumberField(label: context.tr('stands'), controller: _manual, decimal: false)),
                gap12,
                FilledButton(onPressed: () {
                  final n = int.tryParse(_manual.text);
                  if (n != null) {
                    _count = n;
                    _left = 0;
                    _save(n);
                  }
                }, child: Text(context.tr('save'))),
              ]),
            ],
          ),
        ],
        if (done) ...[
          gap12,
          AppCard(
            color: AppColors.triageBg(_count < cut ? Triage.yellow : Triage.green, context.theme.brightness),
            child: Text(context.tr(_count < cut ? 'sit_stand_low' : 'sit_stand_ok', {'n': _count, 'cut': cut}), style: context.tt.titleSmall),
          ),
        ],
        gap16,
        InfoBanner(text: context.tr('test_safety'), icon: Icons.health_and_safety_outlined, color: AppColors.amber),
      ]),
    );
  }
}
