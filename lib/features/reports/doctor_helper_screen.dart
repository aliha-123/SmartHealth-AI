import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import 'report_service.dart';

/// Doctor visit helper (C8): a one-page summary and 3 questions to ask, prepared before the clinic visit.
class DoctorHelperScreen extends StatelessWidget {
  const DoctorHelperScreen({super.key, required this.result});
  final ScreeningResult result;

  static List<String> questionsFor(ScreeningResult r) => switch (r.module) {
        Module.diabetes => ['dq_dm_1', 'dq_dm_2', 'dq_dm_3'],
        Module.bp => ['dq_bp_1', 'dq_bp_2', 'dq_bp_3'],
        Module.anemia => ['dq_an_1', 'dq_an_2', 'dq_an_3'],
        Module.jaundice => ['dq_jx_1', 'dq_jx_2', 'dq_jx_3'],
        Module.respiratory => ['dq_rs_1', 'dq_rs_2', 'dq_rs_3'],
        Module.checkin => ['dq_dm_1', 'dq_bp_1', 'dq_an_1'],
      };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profileById(result.profileId);
    final meds = s.medicines.where((m) => m.profileId == result.profileId).toList();
    final qs = questionsFor(result);
    final summary = [
      '${p?.name}, ${p?.age} ${context.tr('years')}',
      '${context.tr(moduleIconLabel(result.module))}: ${context.tr(result.headline)} (${result.score}/100, ${fmtDate(result.time)})',
      ...result.reasons.take(3).map((r) => '• ${context.tr(r.key)}${r.value == null ? '' : ': ${r.value}'}'),
      if (meds.isNotEmpty) '${context.tr('medicines')}: ${meds.map((m) => m.name).join(', ')}',
      '',
      context.tr('questions_to_ask'),
      for (var i = 0; i < qs.length; i++) '${i + 1}. ${context.tr(qs[i])}',
    ].join('\n');
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('doctor_helper'))),
      body: PageBody(maxWidth: 720, children: [
        GuideBubble(text: context.tr('doctor_helper_guide')),
        gap16,
        AppCard(child: Text(summary, style: context.tt.bodyLarge)),
        gap16,
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: summary)), icon: const Icon(Icons.share_rounded), label: Text(context.tr('share')))),
          gap12,
          Expanded(child: FilledButton.icon(onPressed: () => ReportService.shareResultPdf(context, result), icon: const Icon(Icons.picture_as_pdf_rounded), label: Text(context.tr('pdf_report')))),
        ]),
        gap16,
        InfoBanner(text: context.tr('bring_to_clinic')),
      ]),
    );
  }
}
