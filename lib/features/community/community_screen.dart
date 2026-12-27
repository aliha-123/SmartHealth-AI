import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Community dashboard: anonymous village / mohalla scores (G6) and a simple outbreak signal (G5) built from
/// this phone's households plus sync files received from other health workers. No names leave any phone.
class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    // village -> list of (module, triage, time)
    final rows = <String, List<(String, String, DateTime)>>{};
    for (final h in s.households) {
      for (final pid in h.memberIds) {
        for (final r in s.resultsOf(profileId: pid)) {
          rows.putIfAbsent(h.village.isEmpty ? '—' : h.village, () => []).add((r.module.name, r.triage.name, r.time));
        }
      }
    }
    for (final imp in (jsonDecode(s.str('syncImports') ?? '[]') as List).cast<Map>()) {
      for (final h in (imp['households'] as List).cast<Map>()) {
        for (final m in (h['members'] as List).cast<Map>()) {
          for (final r in (m['results'] as List).cast<Map>()) {
            rows.putIfAbsent((h['village'] as String?)?.isNotEmpty == true ? h['village'] as String : '—', () => []).add((r['m'] as String, r['t'] as String, DateTime.parse(r['d'] as String)));
          }
        }
      }
    }
    final now = DateTime.now();
    // outbreak signal: breathing / jaundice concerns in the last 14 days vs the 14 days before
    final alerts = <String>[];
    rows.forEach((v, list) {
      for (final mod in ['respiratory', 'jaundice']) {
        final recent = list.where((e) => e.$1 == mod && e.$2 != 'green' && now.difference(e.$3).inDays < 14).length;
        final before = list.where((e) => e.$1 == mod && e.$2 != 'green' && now.difference(e.$3).inDays >= 14 && now.difference(e.$3).inDays < 28).length;
        if (recent >= 3 && recent >= 2 * (before == 0 ? 1 : before)) alerts.add(context.tr('outbreak_alert', {'v': v, 'm': context.tr('mod_$mod'), 'n': recent}));
      }
    });
    final total = rows.values.fold<int>(0, (a, l) => a + l.length);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('community_dashboard'))),
      body: PageBody(children: [
        InfoBanner(text: context.tr('community_note'), icon: Icons.privacy_tip_outlined),
        gap12,
        for (final a in alerts) ...[InfoBanner(text: a, icon: Icons.campaign_rounded, color: AppColors.red), gap8],
        if (total == 0)
          EmptyState(icon: Icons.map_rounded, title: context.tr('community_empty'), body: context.tr('community_empty_body'))
        else ...[
          SectionHeader(context.tr('village_scores')),
          for (final e in rows.entries) ...[
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const IconBubble(Icons.location_city_rounded),
                  gap12,
                  Expanded(child: Text(e.key, style: context.tt.titleMedium)),
                  Text(context.tr('screenings_n', {'n': e.value.length}), style: context.tt.labelMedium),
                ]),
                gap12,
                SizedBox(
                  height: 14,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Row(children: [
                      for (final t in ['green', 'yellow', 'red'])
                        if (e.value.any((x) => x.$2 == t))
                        Expanded(
                          flex: e.value.where((x) => x.$2 == t).length,
                          child: Container(color: AppColors.triage(Triage.values.byName(t))),
                        ),
                    ]),
                  ),
                ),
                gap8,
                Row(children: [
                  for (final t in Triage.values) ...[
                    TriagePill(t),
                    gap4,
                    Text('${e.value.where((x) => x.$2 == t.name).length}', style: context.tt.labelMedium),
                    gap12,
                  ],
                ]),
              ]),
            ),
            gap8,
          ],
          SectionHeader(context.tr('by_condition')),
          AppCard(
            child: SizedBox(
              height: 200,
              child: BarChart(BarChartData(
                borderData: FlBorderData(show: false),
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 34, getTitlesWidget: (v, m) {
                    final mods = ['diabetes', 'bp', 'anemia', 'jaundice', 'respiratory'];
                    return SideTitleWidget(meta: m, child: Icon(moduleIcon(Module.values.byName(mods[v.toInt()])), size: 18, color: AppColors.module[Module.values.byName(mods[v.toInt()])]));
                  })),
                ),
                barGroups: [
                  for (final (i, mod) in ['diabetes', 'bp', 'anemia', 'jaundice', 'respiratory'].indexed)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                        toY: rows.values.expand((l) => l).where((x) => x.$1 == mod && x.$2 != 'green').length.toDouble(),
                        color: AppColors.module[Module.values.byName(mod)],
                        width: 22,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ]),
                ],
              )),
            ),
          ),
          gap4,
          Text(context.tr('by_condition_note'), style: context.tt.bodySmall),
        ],
      ]),
    );
  }
}
