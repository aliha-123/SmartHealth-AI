import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/devices/health_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Walk-after-meal timer (D7): 10-minute walk after a meal; steps counted from the watch;
/// shows the effect on the after-meal sugar (walk days vs no-walk days).
class WalkTimerScreen extends StatefulWidget {
  const WalkTimerScreen({super.key});
  @override
  State<WalkTimerScreen> createState() => _WalkTimerScreenState();
}

class _WalkTimerScreenState extends State<WalkTimerScreen> {
  static const total = 600;
  int _left = total;
  Timer? _t;
  DateTime? _start;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _go() {
    _start = DateTime.now();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        _done();
      }
    });
    setState(() {});
  }

  Future<void> _done() async {
    final s = context.read<AppState>();
    final steps = _start == null ? null : await HealthService.instance.stepsBetween(_start!, DateTime.now());
    await s.addDiary(DiaryEntry(id: newId(), profileId: s.activeProfileId!, time: DateTime.now(), kind: 'walk', data: {'minutes': (total - _left) / 60, 'steps': steps}));
    if (mounted) toast(context, context.tr('walk_saved', {'steps': steps ?? '—'}));
  }

  /// Average after-meal sugar on days with a walk vs days without.
  ({double? walk, double? noWalk}) _effect(AppState s) {
    final walks = s.diaryOf('walk').map((d) => '${d.time.year}-${d.time.month}-${d.time.day}').toSet();
    final after = s.readingsOf('glucose').where((r) => r.tag == 'after_meal').toList();
    final w = <double>[], n = <double>[];
    for (final r in after) {
      (walks.contains('${r.time.year}-${r.time.month}-${r.time.day}') ? w : n).add(r.value);
    }
    double? avg(List<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    return (walk: avg(w), noWalk: avg(n));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final running = _t?.isActive == true;
    final mm = (_left ~/ 60).toString().padLeft(2, '0'), ss = (_left % 60).toString().padLeft(2, '0');
    final e = _effect(s);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('walk_timer'))),
      body: PageBody(maxWidth: 680, children: [
        GuideBubble(text: context.tr('walk_guide')),
        gap24,
        Center(
          child: SizedBox(
            width: 230,
            height: 230,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(child: CircularProgressIndicator(value: 1 - _left / total, strokeWidth: 14, color: AppColors.green, backgroundColor: context.cs.surfaceContainerHigh)),
              Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.directions_walk_rounded, size: 40, color: AppColors.green),
                Text('$mm:$ss', style: const TextStyle(fontFamily: 'Poppins', fontSize: 44, fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
        ),
        gap24,
        if (!running && _left == total) FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: AppColors.green), onPressed: _go, icon: const Icon(Icons.play_arrow_rounded), label: Text(context.tr('start_walk'))),
        if (running) OutlinedButton(onPressed: () { _t?.cancel(); _done(); setState(() {}); }, child: Text(context.tr('finish_early'))),
        if (!running && _left < total) FilledButton(onPressed: () => setState(() => _left = total), child: Text(context.tr('do_again'))),
        gap24,
        if (e.walk != null && e.noWalk != null)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('walk_effect_title'), style: context.tt.titleSmall),
              gap8,
              Text(context.tr('walk_effect', {'w': e.walk!.round(), 'n': e.noWalk!.round()}), style: context.tt.bodyLarge),
            ]),
          )
        else
          InfoBanner(text: context.tr('walk_effect_need_data')),
      ]),
    );
  }
}
