import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../core/utils/sugar_forecast.dart';
import '../../widgets/ui.dart';
import '../readings/add_reading_sheet.dart';
import '../reports/reports_screen.dart';

/// Trends (C1): a plain sentence first, a green normal band, 7/30/90-day switch, tap a day to see its story,
/// gaps for missing days, a dotted "if nothing changes" line (B13), and one action at the end.
class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key});
  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _Metric {
  const _Metric(this.type, this.label, this.unit, this.icon, this.lo, this.hi, this.color, {this.tag, this.higherIsBetter = false});
  final String type;
  final String label;
  final String unit;
  final IconData icon;
  final double lo, hi;
  final Color color;
  final String? tag;
  final bool higherIsBetter;
}

const _metrics = [
  _Metric('glucose', 'm_fasting_sugar', 'mg/dL', Icons.water_drop_rounded, 70, 100, Color(0xFF6C4CD8), tag: 'fasting'),
  _Metric('glucose', 'm_all_sugar', 'mg/dL', Icons.water_drop_outlined, 70, 140, Color(0xFF6C4CD8)),
  _Metric('bp', 'm_bp', 'mmHg', Icons.favorite_rounded, 90, 130, Color(0xFFE0565B)),
  _Metric('steps', 'steps', '', Icons.directions_walk_rounded, 7000, 15000, Color(0xFF1F7A45), higherIsBetter: true),
  _Metric('pulse', 'heart_rate', 'bpm', Icons.monitor_heart_rounded, 60, 100, Color(0xFFE0565B)),
  _Metric('sleep', 'sleep', 'h', Icons.bedtime_rounded, 7, 9, Color(0xFF6C4CD8)),
  _Metric('weight', 'weight', 'kg', Icons.monitor_weight_rounded, 0, 0, Color(0xFF0E7C86)),
  _Metric('hb', 'hb', 'g/dL', Icons.bloodtype_rounded, 12, 17, Color(0xFFC2185B), higherIsBetter: true),
  _Metric('spo2', 'SpO₂', '%', Icons.air_rounded, 95, 100, Color(0xFF2B7FD6), higherIsBetter: true),
];

class _TrendsScreenState extends State<TrendsScreen> {
  int _m = 0;
  int _days = 30;
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = _metrics[_m];
    var data = s.readingsOf(m.type, days: _days);
    if (m.tag != null) data = data.where((r) => r.tag == m.tag).toList();
    final story = _selected == null ? null : _dayStory(s, _selected!);
    final trig = m.type == 'glucose' ? triggerFinder(s, s.activeProfileId!) : const <({String key, double diff, int days})>[];
    final a1c = m.type == 'glucose' ? estimatedA1c(s.readingsOf('glucose', days: 90)) : null;
    final base = data.length >= 8 ? personalBaseline(data.sublist(0, data.length - 1), data.last.value) : null;

    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          gap8,
          Row(children: [
            Expanded(child: Text(context.tr('nav_trends'), style: context.tt.headlineMedium)),
            TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())), icon: const Icon(Icons.description_rounded), label: Text(context.tr('reports'))),
          ]),
          gap8,
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var i = 0; i < _metrics.length; i++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    avatar: Icon(_metrics[i].icon, size: 18),
                    label: Text(context.tr(_metrics[i].label)),
                    selected: _m == i,
                    onSelected: (_) => setState(() {
                      _m = i;
                      _selected = null;
                    }),
                  ),
                ),
            ]),
          ),
          gap12,
          Segmented<int>(values: const [7, 30, 90], labels: [context.tr('d7'), context.tr('d30'), context.tr('d90')], value: _days, onChanged: (v) => setState(() => _days = v)),
          gap16,
          if (data.isEmpty)
            AppCard(child: EmptyState(icon: m.icon, title: context.tr('no_data_yet'), body: context.tr('no_data_body'), action: context.tr('log_reading'), onAction: () => showAddReading(context, type: m.type)))
          else ...[
            AppCard(
              child: Row(children: [
                IconBubble(Icons.auto_awesome_rounded, color: m.color),
                gap12,
                Expanded(child: Text(_sentence(context, m, data), style: context.tt.titleSmall)),
                SpeakButton(_sentence(context, m, data), small: true),
              ]),
            ),
            if (m.type == 'glucose') ...[gap12, _ForecastCard(profileId: s.activeProfileId!)],
            gap12,
            AppCard(
              padding: const EdgeInsets.fromLTRB(8, 18, 16, 8),
              child: SizedBox(height: context.isTablet ? 320 : 250, child: _chart(context, m, data)),
            ),
            gap8,
            Row(children: [
              _legendDot(m.color, context.tr('your_readings')),
              gap16,
              _legendDot(AppColors.green.withValues(alpha: 0.4), context.tr('normal_band')),
              gap16,
              _legendDot(context.cs.onSurfaceVariant, context.tr('if_nothing_changes'), dashed: true),
            ]),
            gap4,
            Text(context.tr('tap_day_hint'), style: context.tt.bodySmall),
            if (story != null) ...[gap12, story],
            if (base != null && base.unusual) ...[
              gap12,
              InfoBanner(text: context.tr('unusual_for_you', {'v': data.last.value.round(), 'm': base.mean.round()}), icon: Icons.person_search_rounded, color: AppColors.amber),
            ],
            if (a1c != null) ...[
              gap12,
              AppCard(
                child: Row(children: [
                  const IconBubble(Icons.science_rounded, color: Color(0xFF6C4CD8)),
                  gap12,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.tr('est_a1c'), style: context.tt.labelMedium),
                      Text('≈ ${a1c.toStringAsFixed(1)}%', style: const TextStyle(fontFamily: 'Poppins', fontSize: 22, fontWeight: FontWeight.w700)),
                      Text(context.tr('est_a1c_note'), style: context.tt.bodySmall),
                    ]),
                  ),
                ]),
              ),
            ],
            if (trig.isNotEmpty) ...[
              SectionHeader(context.tr('trigger_finder'), subtitle: context.tr('trigger_finder_sub')),
              for (final t in trig)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      Icon(t.diff > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: t.diff > 0 ? AppColors.red : AppColors.green),
                      gap12,
                      Expanded(child: Text(context.tr(t.key, {'n': t.diff.abs().round(), 'd': t.days}), style: context.tt.bodyMedium)),
                    ]),
                  ),
                ),
            ] else if (m.type == 'glucose')
              Padding(padding: const EdgeInsets.only(top: 12), child: InfoBanner(text: context.tr('trigger_need_data'), icon: Icons.hourglass_bottom_rounded)),
            gap16,
            FilledButton.icon(onPressed: () => showAddReading(context, type: m.type), icon: const Icon(Icons.add_rounded), label: Text(context.tr(_action(m, data)))),
          ],
        ]),
      ),
    );
  }

  String _action(_Metric m, List<Reading> data) {
    final avg = data.map((e) => e.value).reduce((a, b) => a + b) / data.length;
    if (m.hi > 0 && !m.higherIsBetter && avg > m.hi) return 'action_more_readings_high';
    return 'log_reading';
  }

  Widget _legendDot(Color c, String t, {bool dashed = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: dashed ? 14 : 10, height: dashed ? 2 : 10, decoration: BoxDecoration(color: c, shape: dashed ? BoxShape.rectangle : BoxShape.circle)),
        gap4,
        Text(t, style: context.tt.labelSmall),
      ]);

  /// Plain-language summary: average, where it sits vs the normal band, and the direction.
  String _sentence(BuildContext context, _Metric m, List<Reading> d) {
    final avg = d.map((e) => e.value).reduce((a, b) => a + b) / d.length;
    final proj = projectTrend(d, daysAhead: 10);
    final dir = proj == null ? 'flat' : (proj.last - proj.first).abs() < avg * 0.02 ? 'flat' : (proj.last > proj.first ? 'up' : 'down');
    String status;
    if (m.hi == 0) {
      status = 'st_tracked';
    } else if (avg < m.lo) {
      status = m.higherIsBetter ? 'st_low_bad' : 'st_low';
    } else if (avg > m.hi) {
      status = m.higherIsBetter ? 'st_good' : 'st_high';
    } else {
      status = 'st_normal';
    }
    final v = m.type == 'bp' ? '${avg.round()}/${(d.map((e) => e.value2 ?? 0).reduce((a, b) => a + b) / d.length).round()}' : (m.type == 'sleep' || m.type == 'hb' ? avg.toStringAsFixed(1) : avg.round().toString());
    return context.tr('trend_sentence', {
      'metric': context.tr(m.label),
      'days': _days,
      'v': '$v ${m.unit}',
      'status': context.tr(status),
      'dir': context.tr('dir_$dir'),
    });
  }

  Widget _chart(BuildContext context, _Metric m, List<Reading> data) {
    final start = DateTime.now().subtract(Duration(days: _days));
    double x(DateTime t) => t.difference(start).inMinutes / 1440.0;
    // daily averages, with gaps (null spots) on missing days
    List<FlSpot> series(double Function(Reading) f) {
      final byDay = <int, List<double>>{};
      for (final r in data) {
        byDay.putIfAbsent(x(r.time).floor(), () => []).add(f(r));
      }
      final keys = byDay.keys.toList()..sort();
      final out = <FlSpot>[];
      for (var i = 0; i < keys.length; i++) {
        if (i > 0 && keys[i] - keys[i - 1] > 2) out.add(FlSpot.nullSpot);
        final v = byDay[keys[i]]!;
        out.add(FlSpot(keys[i] + 0.5, v.reduce((a, b) => a + b) / v.length));
      }
      return out;
    }

    final main = series((r) => r.value);
    final second = m.type == 'bp' ? series((r) => r.value2 ?? 0) : <FlSpot>[];
    final proj = projectTrend(data, daysAhead: 30);
    final projSpots = <FlSpot>[];
    if (proj != null && main.isNotEmpty) {
      final last = main.lastWhere((s) => s != FlSpot.nullSpot);
      for (var i = 0; i < proj.length; i++) {
        projSpots.add(FlSpot(last.x + i * 5, proj[i]));
      }
    }
    final allY = [...main.where((s) => s != FlSpot.nullSpot).map((s) => s.y), ...second.where((s) => s != FlSpot.nullSpot).map((s) => s.y), ...projSpots.map((s) => s.y), if (m.hi > 0) m.hi, if (m.lo > 0) m.lo];
    final minY = (allY.reduce(math.min) * 0.9).floorToDouble();
    final maxY = (allY.reduce(math.max) * 1.08).ceilToDouble();
    final grid = context.cs.outline.withValues(alpha: 0.5);
    LineChartBarData line(List<FlSpot> s, Color c, {bool dashed = false, bool fill = false}) => LineChartBarData(
          spots: s,
          isCurved: true,
          curveSmoothness: 0.25,
          preventCurveOverShooting: true,
          color: c,
          barWidth: dashed ? 2 : 3,
          dashArray: dashed ? [6, 5] : null,
          dotData: FlDotData(show: !dashed && s.length < 40, getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(radius: 3.5, color: c, strokeWidth: 2, strokeColor: context.cs.surface)),
          belowBarData: BarAreaData(show: fill, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.withValues(alpha: 0.22), c.withValues(alpha: 0)])),
        );
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: _days + (projSpots.isEmpty ? 0 : 30).toDouble(),
        minY: minY,
        maxY: maxY,
        clipData: const FlClipData.all(),
        rangeAnnotations: RangeAnnotations(horizontalRangeAnnotations: [
          if (m.hi > 0) HorizontalRangeAnnotation(y1: m.lo, y2: m.hi, color: AppColors.green.withValues(alpha: context.isDark ? 0.16 : 0.10)),
        ], verticalRangeAnnotations: [
          if (projSpots.isNotEmpty) VerticalRangeAnnotation(x1: _days.toDouble(), x2: _days + 30.0, color: context.cs.surfaceContainer.withValues(alpha: 0.6)),
        ]),
        gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: grid, strokeWidth: 1, dashArray: [4, 4])),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44, getTitlesWidget: (v, meta) {
            // hide the extra min/max label when it is not on the grid step (it overlaps the next label)
            final offStep = (v % meta.appliedInterval).abs() > 0.01 && (meta.appliedInterval - v % meta.appliedInterval).abs() > 0.01;
            if ((v == meta.max || v == meta.min) && offStep) return const SizedBox.shrink();
            return SideTitleWidget(meta: meta, child: Text(v.round().toString(), style: context.tt.labelSmall));
          })),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: _days / 4,
              getTitlesWidget: (v, meta) {
                final d = start.add(Duration(days: v.round()));
                return SideTitleWidget(meta: meta, child: Text(v > _days ? '+${(v - _days).round()}d' : '${d.day}/${d.month}', style: context.tt.labelSmall));
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchCallback: (e, r) {
            if (e is FlTapUpEvent && r?.lineBarSpots != null && r!.lineBarSpots!.isNotEmpty) {
              setState(() => _selected = start.add(Duration(days: r.lineBarSpots!.first.x.floor())));
            }
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => context.cs.secondary,
            getTooltipItems: (spots) => spots.map((s) => LineTooltipItem(s.y.round().toString(), const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))).toList(),
          ),
        ),
        lineBarsData: [
          line(main, m.color, fill: second.isEmpty),
          if (second.isNotEmpty) line(second, m.color.withValues(alpha: 0.55)),
          if (projSpots.isNotEmpty) line(projSpots, context.cs.onSurfaceVariant, dashed: true),
        ],
      ),
      duration: const Duration(milliseconds: 600),
    );
  }

  /// "Tap a day to see its story": readings, check-in, meals, walks of that day.
  Widget _dayStory(AppState s, DateTime day) {
    bool same(DateTime t) => t.year == day.year && t.month == day.month && t.day == day.day;
    final rs = s.readings.where((r) => r.profileId == s.activeProfileId && same(r.time)).toList();
    final ds = s.diary.where((d) => d.profileId == s.activeProfileId && same(d.time)).toList();
    final lines = <String>[
      for (final r in rs)
        '${fmtTime(r.time)}  ${context.tr('rtype_${r.type}')}: ${r.type == 'bp' ? '${r.value.round()}/${r.value2?.round()}' : (r.type == 'sleep' ? r.value.toStringAsFixed(1) : r.value.round().toString())}${r.tag == null ? '' : ' (${context.tr('tag_${r.tag}')})'}',
      for (final d in ds) '${fmtTime(d.time)}  ${context.tr('diary_${d.kind}')}${d.data['text'] != null ? ': ${d.data['text']}' : ''}',
    ];
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${context.tr('day_story')} • ${fmtDate(day)}', style: context.tt.titleMedium)),
          IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _selected = null)),
        ]),
        if (lines.isEmpty) Text(context.tr('nothing_that_day'), style: context.tt.bodySmall),
        for (final l in lines) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(l, style: context.tt.bodyMedium)),
      ]),
    );
  }
}


/// Tomorrow's fasting sugar, learned from this person's own days.
class _ForecastCard extends StatelessWidget {
  const _ForecastCard({required this.profileId});
  final String profileId;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = forecastTomorrow(s, profileId);
    if (f == null) {
      final have = s.readingsOf('glucose', profileId: profileId, days: 120).where((r) => r.tag == 'fasting').length;
      return AppCard(
        child: Row(children: [
          const IconBubble(Icons.wb_twilight_rounded, color: Color(0xFF7C5CD6)),
          gap12,
          Expanded(child: Text(context.tr('fc_need', {'n': (minDays - have).clamp(1, minDays)}), style: context.tt.bodyMedium)),
        ]),
      );
    }
    final col = f.value >= 126 ? AppColors.red : (f.value >= 100 ? AppColors.amber : AppColors.green);
    final tip = f.topFactor == null ? null : 'fc_tip_${f.topFactor}_${f.topEffect > 0 ? 'up' : 'down'}';
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBubble(Icons.wb_twilight_rounded, color: Color(0xFF7C5CD6)),
          gap12,
          Expanded(child: Text(context.tr('fc_title'), style: context.tt.titleSmall)),
          SpeakButton(context.tr('fc_say', {'v': f.value.round()}), small: true),
        ]),
        gap8,
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('${f.value.round()}', style: TextStyle(fontFamily: 'Poppins', fontSize: 34, fontWeight: FontWeight.w700, color: col)),
          const SizedBox(width: 6),
          Text('mg/dL  (${f.low.round()}-${f.high.round()})', style: context.tt.labelMedium),
        ]),
        if (tip != null) ...[gap4, Text(context.tr(tip, {'n': f.topEffect.abs().round()}), style: context.tt.bodyMedium)],
        gap4,
        Text(context.tr('fc_note', {'d': f.days}), style: context.tt.bodySmall),
      ]),
    );
  }
}
