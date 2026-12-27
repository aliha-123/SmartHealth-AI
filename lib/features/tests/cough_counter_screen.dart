import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Night cough counter (I3): the phone beside the bed counts cough-like loud bursts on the device.
/// No audio is saved - only the count - and the nightly trend is shown.
class CoughCounterScreen extends StatefulWidget {
  const CoughCounterScreen({super.key});
  @override
  State<CoughCounterScreen> createState() => _CoughCounterScreenState();
}

class _CoughCounterScreenState extends State<CoughCounterScreen> {
  StreamSubscription<double>? _sub;
  int _count = 0;
  bool _on = false;
  DateTime? _since;
  DateTime _lastBurst = DateTime(2000);
  double _noise = 0.02;
  int _loudFrames = 0;

  @override
  void dispose() {
    _stop(save: false);
    super.dispose();
  }

  Future<void> _start() async {
    final stream = await MediaService.instance.loudnessStream();
    if (stream == null) {
      if (mounted) toast(context, context.tr('mic_failed'), error: true);
      return;
    }
    setState(() {
      _on = true;
      _count = 0;
      _since = DateTime.now();
    });
    _sub = stream.listen((peak) {
      // adaptive noise floor; a cough = short burst well above the floor, separated by >0.6 s
      _noise = 0.995 * _noise + 0.005 * peak;
      final now = DateTime.now();
      if (peak > _noise * 6 && peak > 0.15) {
        _loudFrames++;
      } else {
        if (_loudFrames >= 1 && _loudFrames <= 8 && now.difference(_lastBurst).inMilliseconds > 600) {
          _lastBurst = now;
          if (mounted) setState(() => _count++);
        }
        _loudFrames = 0;
      }
    });
  }

  Future<void> _stop({bool save = true}) async {
    await _sub?.cancel();
    _sub = null;
    await MediaService.instance.stopStream();
    if (save && _since != null && mounted) {
      final s = context.read<AppState>();
      await s.addReading(Reading(id: newId(), profileId: s.activeProfileId!, type: 'night_cough', value: _count.toDouble(), time: DateTime.now(), source: DataSource.audio,
          note: '${DateTime.now().difference(_since!).inMinutes} min'));
      setState(() => _on = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final hist = s.readingsOf('night_cough', days: 30);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('test_cough_counter'))),
      body: PageBody(maxWidth: 720, children: [
        GuideBubble(text: context.tr('cough_counter_guide')),
        gap24,
        Center(
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(shape: BoxShape.circle, color: (_on ? AppColors.navy : context.cs.primary).withValues(alpha: 0.12)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(_on ? Icons.nightlight_round : Icons.bedtime_outlined, size: 40, color: context.cs.primary),
              Text('$_count', style: const TextStyle(fontFamily: 'Poppins', fontSize: 52, fontWeight: FontWeight.w800)),
              Text(context.tr('coughs'), style: context.tt.titleSmall),
            ]),
          ),
        ),
        gap24,
        FilledButton.icon(
          onPressed: _on ? () => _stop() : _start,
          icon: Icon(_on ? Icons.stop_rounded : Icons.play_arrow_rounded),
          label: Text(context.tr(_on ? 'stop_save' : 'start_night')),
        ),
        gap12,
        InfoBanner(text: context.tr('cough_private'), icon: Icons.lock_outline_rounded),
        if (hist.length >= 2) ...[
          SectionHeader(context.tr('nightly_trend')),
          AppCard(
            child: SizedBox(
              height: 180,
              child: BarChart(BarChartData(
                borderData: FlBorderData(show: false),
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 30)),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, m) => SideTitleWidget(meta: m, child: Text(v.toInt() < hist.length ? fmtDate(hist[v.toInt()].time).substring(0, 5) : '', style: context.tt.labelSmall)))),
                ),
                barGroups: [
                  for (var i = 0; i < hist.length; i++)
                    BarChartGroupData(x: i, barRods: [BarChartRodData(toY: hist[i].value, color: context.cs.primary, width: 14, borderRadius: BorderRadius.circular(4))]),
                ],
              )),
            ),
          ),
        ],
      ]),
    );
  }
}
