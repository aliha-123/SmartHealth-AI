import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/prayer_times.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Ramadan safe-to-fast check (E5), based on the IDF-DAR 2021 risk categories (simplified).
/// The result is a conversation starter for the doctor, never a permission to fast.
class RamadanScreen extends StatefulWidget {
  const RamadanScreen({super.key});
  @override
  State<RamadanScreen> createState() => _RamadanScreenState();
}

class _RamadanScreenState extends State<RamadanScreen> {
  final Map<String, double> _answers = {};

  /// question key -> list of (option key, points)
  static const questions = <String, List<(String, double)>>{
    'rq_type': [('rq_type2', 0), ('rq_type1', 1)],
    'rq_duration': [('rq_dur_lt10', 0), ('rq_dur_ge10', 1)],
    'rq_hypo': [('rq_hypo_none', 0), ('rq_hypo_some', 1), ('rq_hypo_severe', 5.5)],
    'rq_hba1c': [('rq_a1c_lt75', 0), ('rq_a1c_75_9', 1), ('rq_a1c_gt9', 2)],
    'rq_treatment': [('rq_tr_diet', 0), ('rq_tr_metformin', 0), ('rq_tr_su', 1), ('rq_tr_basal', 2), ('rq_tr_multi', 3)],
    'rq_kidney': [('rq_kid_none', 0), ('rq_kid_mod', 2), ('rq_kid_severe', 6.5)],
    'rq_heart': [('rq_heart_no', 0), ('rq_heart_yes', 2)],
    'rq_pregnant': [('rq_preg_no', 0), ('rq_preg_yes', 6.5)],
    'rq_labour': [('rq_labour_no', 0), ('rq_labour_yes', 4)],
    'rq_previous': [('rq_prev_ok', 0), ('rq_prev_bad', 1)],
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final city = s.str('city') ?? 'Haripur';
    final (lat, lng) = PrayerTimes.cities[city]!;
    final t = PrayerTimes(lat: lat, lng: lng, tz: 5).forDate(DateTime.now());
    final done = _answers.length == questions.length;
    final score = _answers.values.fold(0.0, (a, b) => a + b);
    final level = score <= 3 ? 'low' : (score <= 6 ? 'moderate' : 'high');
    final color = level == 'low' ? AppColors.green : (level == 'moderate' ? AppColors.amber : AppColors.red);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('ramadan_check'))),
      body: PageBody(maxWidth: 760, children: [
        AppCard(
          child: Row(children: [
            Expanded(child: Column(children: [const Icon(Icons.wb_twilight_rounded), Text(context.tr('suhoor_ends'), style: context.tt.labelMedium), Text(fmtTime(t['fajr']!), style: context.tt.titleLarge)])),
            Expanded(child: Column(children: [const Icon(Icons.nights_stay_rounded), Text(context.tr('iftar'), style: context.tt.labelMedium), Text(fmtTime(t['maghrib']!), style: context.tt.titleLarge)])),
          ]),
        ),
        gap12,
        InfoBanner(text: context.tr('ramadan_intro'), icon: Icons.info_outline_rounded),
        for (final q in questions.entries) ...[
          SectionHeader(context.tr(q.key)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (opt, pts) in q.value)
              ChoiceChip(
                label: Text(context.tr(opt)),
                selected: _answers[q.key] == pts && _answerKey[q.key] == opt,
                onSelected: (_) => setState(() {
                  _answers[q.key] = pts;
                  _answerKey[q.key] = opt;
                }),
              ),
          ]),
        ],
        gap24,
        if (done)
          AppCard(
            color: color.withValues(alpha: 0.1),
            border: color,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('ramadan_risk_$level'), style: context.tt.titleLarge?.copyWith(color: color)),
              gap8,
              Text(context.tr('ramadan_advice_$level'), style: context.tt.bodyLarge),
              gap8,
              Text('${context.tr('score')}: ${score.toStringAsFixed(1)}', style: context.tt.labelMedium),
            ]),
          )
        else
          Text(context.tr('answer_all'), style: context.tt.bodySmall, textAlign: TextAlign.center),
        gap16,
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('break_fast_rules'), style: context.tt.titleMedium),
            gap8,
            for (final k in ['bf_1', 'bf_2', 'bf_3', 'bf_4'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.red), gap8, Expanded(child: Text(context.tr(k)))]),
              ),
          ]),
        ),
        gap12,
        InfoBanner(text: context.tr('ramadan_ask_doctor'), icon: Icons.medical_services_rounded, color: AppColors.amber),
      ]),
    );
  }

  final Map<String, String> _answerKey = {};
}
