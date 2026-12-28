import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import '../result/result_screen.dart';

/// All saved screenings, newest first, filterable by module.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Module? _filter;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = s.resultsOf(module: _filter).reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('history'))),
      body: PageBody(children: [
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: ChoiceChip(label: Text(context.tr('all')), selected: _filter == null, onSelected: (_) => setState(() => _filter = null))),
            for (final m in [Module.diabetes, Module.bp, Module.anemia, Module.jaundice, Module.respiratory])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(avatar: Icon(moduleIcon(m), size: 18), label: Text(context.tr(moduleIconLabel(m))), selected: _filter == m, onSelected: (_) => setState(() => _filter = m)),
              ),
          ]),
        ),
        gap12,
        if (list.isEmpty) EmptyState(icon: Icons.history_rounded, title: context.tr('no_history'), body: context.tr('no_history_body')),
        for (final r in list) ...[
          AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(result: r, fresh: false))),
            child: Row(children: [
              IconBubble(moduleIcon(r.module), color: AppColors.module[r.module]),
              gap12,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr(r.headline), style: context.tt.titleSmall, maxLines: 2),
                  Text('${context.tr(moduleIconLabel(r.module))} • ${fmtDate(r.time)} ${fmtTime(r.time)}', style: context.tt.bodySmall),
                ]),
              ),
              gap8,
              Column(children: [
                Text('${r.score}', style: const TextStyle(fontFamily: 'Poppins', fontSize: 20, fontWeight: FontWeight.w700)),
                TriagePill(r.triage, score: r.score),
              ]),
            ]),
          ),
          gap8,
        ],
      ]),
    );
  }
}
