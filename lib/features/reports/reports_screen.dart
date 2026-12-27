import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import 'qr_card_screen.dart';
import 'report_service.dart';

/// Reports hub: full PDF report (C4), QR health card (C5), weekly report card (D12), expiring doctor link (C6).
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final insight = weeklyInsight(s, s.activeProfileId!);
    final days = s.activeDaysThisWeek();
    final weekResults = s.resultsOf().where((r) => DateTime.now().difference(r.time).inDays < 7).toList();
    final card = [
      '📋 ${context.tr('weekly_card')} — ${s.activeProfile!.name}',
      '✅ ${context.tr('weekly_goal', {'days': days})}',
      '🔥 ${context.tr('day_streak')}: ${s.streak()}',
      for (final r in weekResults) '• ${context.tr(moduleIconLabel(r.module))}: ${r.score}/100 (${context.tr('triage_${r.triage.name}')})',
      if (insight != null) '💡 ${context.tr(insight.key, insight.args)}',
      '— SmartHealth AI',
    ].join('\n');
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('reports'))),
      body: PageBody(maxWidth: 820, children: [
        AppCard(
          onTap: () => ReportService.shareFullPdf(context),
          child: Row(children: [
            const IconBubble(Icons.picture_as_pdf_rounded, color: AppColors.red),
            gap16,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(context.tr('full_report'), style: context.tt.titleMedium), Text(context.tr('full_report_sub'), style: context.tt.bodySmall)])),
            const Icon(Icons.download_rounded),
          ]),
        ),
        gap12,
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QrCardScreen())),
          child: Row(children: [
            const IconBubble(Icons.qr_code_2_rounded),
            gap16,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(context.tr('qr_card'), style: context.tt.titleMedium), Text(context.tr('qr_card_sub'), style: context.tt.bodySmall)])),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
        SectionHeader(context.tr('weekly_card')),
        AppCard(
          gradient: const LinearGradient(colors: [AppColors.teal, AppColors.navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('weekly_card'), style: context.tt.titleLarge?.copyWith(color: Colors.white)),
            gap8,
            Text(card.split('\n').skip(1).join('\n'), style: context.tt.bodyLarge?.copyWith(color: Colors.white)),
            gap12,
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.teal),
              onPressed: () => SharePlus.instance.share(ShareParams(text: card)),
              icon: const Icon(Icons.share_rounded),
              label: Text(context.tr('share_with_family')),
            ),
          ]),
        ),
        SectionHeader(context.tr('doctor_link')),
        AppCard(
          child: Row(children: [
            const IconBubble(Icons.link_rounded, color: Color(0xFF5B6B7C)),
            gap16,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(context.tr('doctor_link_title'), style: context.tt.titleSmall), Text(context.tr('doctor_link_note'), style: context.tt.bodySmall)])),
          ]),
        ),
        gap16,
        if (s.resultsOf().isEmpty) InfoBanner(text: context.tr('no_history_body')),
        for (final m in [Module.diabetes, Module.bp, Module.anemia, Module.jaundice, Module.respiratory])
          if (s.lastResult(m) != null)
            ListTile(
              leading: Icon(moduleIcon(m), color: AppColors.module[m]),
              title: Text(context.tr(moduleIconLabel(m))),
              subtitle: Text(fmtDate(s.lastResult(m)!.time)),
              trailing: IconButton(icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: () => ReportService.shareResultPdf(context, s.lastResult(m)!)),
            ),
      ]),
    );
  }
}
