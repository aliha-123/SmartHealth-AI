import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import '../emergency/sos_screen.dart';
import '../food/food_screen.dart';
import '../reports/doctor_helper_screen.dart';
import '../reports/qr_card_screen.dart';
import '../reports/report_service.dart';
import 'what_if.dart';

/// The result of a screening: score, green/yellow/red action, confidence, the reasons (explainable AI),
/// past vs current, what-if simulator, advice, and sharing.
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.result, this.fresh = true});
  final ScreeningResult result;
  final bool fresh;
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  ScreeningResult get r => widget.result;

  @override
  void initState() {
    super.initState();
    if (widget.fresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final s = context.read<AppState>();
        if (s.voiceGuide) TtsService.instance.speak('${context.tr(r.headline)}. ${context.tr('action_${r.triage.name}')}', context.lang);
        if (r.triage == Triage.red) _alertGuardians();
        if (r.triage != Triage.green) {
          // closed-loop referral reminder in 14 days (C7)
          await NotificationService.instance.once(r.id.hashCode & 0x7fffffff, context.tr('followup_title'),
              context.tr('followup_q', {'module': context.tr(moduleIconLabel(r.module))}), DateTime.now().add(const Duration(days: 14)));
        }
      });
    }
  }

  /// Danger reading -> offer to alert the family guardians (G2).
  Future<void> _alertGuardians() async {
    final s = context.read<AppState>();
    if (s.contacts.where((c) => c.guardian).isEmpty) return;
    final ok = await confirm(context, context.tr('alert_family_title'), context.tr('alert_family_body'), ok: context.tr('send_alert'));
    if (ok && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => SosScreen(autoSms: true, result: r)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profileById(r.profileId);
    final prev = s.resultsOf(module: r.module, profileId: r.profileId).where((e) => e.time.isBefore(r.time)).toList();
    final previous = prev.isEmpty ? null : prev.last;
    final c = AppColors.module[r.module]!;
    final wide = context.isWide;

    final left = <Widget>[
      AppCard(
        child: Column(children: [
          Row(children: [
            Hero(tag: 'mod_${r.module.name}', child: IconBubble(moduleIcon(r.module), color: c)),
            gap12,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(moduleIconLabel(r.module)), style: context.tt.titleMedium),
                Text('${p?.name ?? ''} • ${fmtDate(r.time)} ${fmtTime(r.time)}', style: context.tt.bodySmall),
              ]),
            ),
            SpeakButton('${context.tr(r.headline)}. ${context.tr('action_${r.triage.name}')}. ${r.advice.take(2).map(context.tr).join('. ')}'),
          ]),
          gap16,
          ScoreGauge(score: r.score, triage: r.triage),
          gap12,
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [TriagePill(r.triage, big: true), ConfidenceChip(r.confidence)]),
          gap16,
          Text(context.tr(r.headline), style: context.tt.headlineSmall, textAlign: TextAlign.center),
        ]),
      ),
      gap12,
      _ActionBanner(result: r),
      if (r.safety.isNotEmpty) ...[
        gap12,
        InfoBanner(text: context.tr('safety_override_note'), icon: Icons.shield_rounded, color: AppColors.red),
      ],
      if ((r.details['flags'] as List?)?.isNotEmpty == true) ...[
        gap12,
        for (final f in (r.details['flags'] as List).cast<String>())
          Padding(padding: const EdgeInsets.only(bottom: 8), child: InfoBanner(text: context.tr(f), icon: Icons.report_problem_outlined, color: AppColors.amber)),
      ],
      SectionHeader(context.tr('why_this_result'), subtitle: context.tr('why_sub')),
      AppCard(child: ReasonBars(reasons: r.reasons, max: 4)),
      _KeyNumbers(result: r),
      if (previous != null) ...[SectionHeader(context.tr('past_vs_now')), _Compare(prev: previous, now: r)],
    ];
    final right = <Widget>[
      SectionHeader(context.tr('what_to_do')),
      AppCard(
        child: Column(children: [
          for (final a in r.advice)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.check_circle_rounded, color: context.cs.primary, size: 22),
                gap12,
                Expanded(child: Text(context.tr(a), style: context.tt.bodyLarge)),
              ]),
            ),
        ]),
      ),
      if (p != null && (r.module == Module.diabetes || r.module == Module.bp)) ...[
        SectionHeader(context.tr('what_if_title'), subtitle: context.tr('what_if_sub')),
        WhatIfSimulator(result: r, profile: p),
      ],
      if (r.module == Module.diabetes || r.module == Module.bp || r.module == Module.anemia) ...[
        gap12,
        AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FoodScreen(focus: r.module))),
          child: Row(children: [
            const IconBubble(Icons.restaurant_menu_rounded, color: Color(0xFF1F7A45)),
            gap12,
            Expanded(child: Text(context.tr('see_meal_plan'), style: context.tt.titleSmall)),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ],
      SectionHeader(context.tr('share_save')),
      OptionGrid(minTile: 150, children: [
        _Act(Icons.picture_as_pdf_rounded, 'pdf_report', () => ReportService.shareResultPdf(context, r)),
        _Act(Icons.qr_code_2_rounded, 'qr_card', () => Navigator.push(context, MaterialPageRoute(builder: (_) => QrCardScreen(result: r)))),
        _Act(Icons.record_voice_over_rounded, 'voice_note', () => ReportService.shareVoiceNote(context, r)),
        _Act(Icons.medical_services_rounded, 'doctor_helper', () => Navigator.push(context, MaterialPageRoute(builder: (_) => DoctorHelperScreen(result: r)))),
        _Act(Icons.alarm_add_rounded, 'remind_recheck', () async {
          await NotificationService.instance.once(r.id.hashCode & 0x7fffffff ^ 7, context.tr(moduleIconLabel(r.module)), context.tr('recheck_reminder'),
              DateTime.now().add(Duration(days: r.triage == Triage.green ? 30 : 7)));
          if (context.mounted) toast(context, context.tr('reminder_set'));
        }),
      ]),
      gap16,
      InfoBanner(text: context.tr('disclaimer_short'), icon: Icons.medical_information_outlined),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('your_result'))),
      body: PageBody(maxWidth: 1180, children: [
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
            gap24,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
          ])
        else ...[
          ...left,
          ...right,
        ],
      ]),
    );
  }
}

class _Act extends StatelessWidget {
  const _Act(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(children: [IconBubble(icon, size: 42), gap8, Text(context.tr(label), textAlign: TextAlign.center, style: context.tt.titleSmall)]),
      );
}

/// Smart triage (B3): green = tip, yellow = clinic this week, red = go now.
class _ActionBanner extends StatelessWidget {
  const _ActionBanner({required this.result});
  final ScreeningResult result;
  @override
  Widget build(BuildContext context) {
    final t = result.triage;
    final c = AppColors.triage(t);
    final icon = switch (t) { Triage.green => Icons.thumb_up_alt_rounded, Triage.yellow => Icons.local_hospital_rounded, Triage.red => Icons.emergency_rounded };
    return AppCard(
      color: AppColors.triageBg(t, context.theme.brightness),
      border: c.withValues(alpha: 0.5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: c, size: 32),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('action_${t.name}'), style: context.tt.titleMedium?.copyWith(color: c)),
              Text(context.tr('action_${t.name}_sub'), style: context.tt.bodySmall),
            ]),
          ),
        ]),
        if (t == Triage.red) ...[
          gap12,
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SosScreen(result: result))),
            icon: const Icon(Icons.sos_rounded),
            label: Text(context.tr('get_help_now')),
          ),
        ],
      ]),
    );
  }
}

class _KeyNumbers extends StatelessWidget {
  const _KeyNumbers({required this.result});
  final ScreeningResult result;
  @override
  Widget build(BuildContext context) {
    final d = result.details;
    final items = <(String, String)>[];
    String pct(Object? v) => v == null ? '—' : '${((v as num) * 100).toStringAsFixed(1)}%';
    switch (result.module) {
      case Module.diabetes:
        items.add(('kn_future_risk', pct(d['p_future_3y'])));
        items.add(('kn_now_prob', pct(d['p_now'])));
        items.add(('kn_idrs', '${d['idrs']} (${context.tr('lvl_${d['idrs_level']}')})'));
        if (result.inputs['glucose'] != null) items.add(('kn_glucose', '${(result.inputs['glucose'] as num).round()} mg/dL'));
      case Module.bp:
        if (d['sys'] != null) items.add(('kn_bp_avg', '${(d['sys'] as num).round()}/${(d['dia'] as num).round()}'));
        if (d['category'] != null) items.add(('kn_bp_cat', context.tr('bpcat_${d['category']}')));
        if (d['home_sys'] != null) items.add(('kn_home_bp', '${(d['home_sys'] as num).round()}/${(d['home_dia'] as num).round()} (${d['home_n']})'));
        items.add(('kn_ml_bp', pct(d['p_ml'])));
      case Module.anemia:
        if (d['hb'] != null) items.add(('kn_hb', '${d['hb']} g/dL (< ${d['cutoff']})'));
        if (d['severity'] != null) items.add(('kn_severity', context.tr('sev_${d['severity']}')));
        if (d['rbc_type'] != null) items.add(('kn_rbc_type', context.tr('rbc_${d['rbc_type']}')));
        if (d['p_eyelid'] != null) items.add(('kn_eyelid', pct(d['p_eyelid'])));
      case Module.jaundice:
        if (d['bili_est'] != null) items.add(('kn_bili', '${(d['bili_est'] as num).toStringAsFixed(1)} mg/dL'));
        if (d['p_treat'] != null) items.add(('kn_treat', pct(d['p_treat'])));
      case Module.respiratory:
        if (d['rr'] != null) items.add(('kn_rr', '${(d['rr'] as num).round()}/min (≥ ${d['rr_cutoff']})'));
        if (d['spo2'] != null) items.add(('kn_spo2', '${(d['spo2'] as num).round()}%'));
        if (d['p_cough'] != null) items.add(('kn_cough', pct(d['p_cough'])));
        if (d['p_breath'] != null) items.add(('kn_breath', pct(d['p_breath'])));
        if (d['p_lung'] != null) items.add(('kn_lung', pct(d['p_lung'])));
      case Module.checkin:
        break;
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(children: [
          for (final (k, v) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(child: Text(context.tr(k), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant))),
                Text(v, style: context.tt.titleSmall, textDirection: TextDirection.ltr),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Past vs current (C2): last check vs this check, with an arrow and a status word.
class _Compare extends StatelessWidget {
  const _Compare({required this.prev, required this.now});
  final ScreeningResult prev, now;
  @override
  Widget build(BuildContext context) {
    final diff = now.score - prev.score;
    final better = diff < 0;
    final same = diff.abs() < 3;
    final c = same ? context.cs.onSurfaceVariant : (better ? AppColors.green : AppColors.red);
    Widget col(String label, ScreeningResult r) => Expanded(
          child: Column(children: [
            Text(label, style: context.tt.labelMedium),
            Text('${r.score}', style: const TextStyle(fontFamily: 'Poppins', fontSize: 28, fontWeight: FontWeight.w700)),
            TriagePill(r.triage),
            gap4,
            Text(fmtDate(r.time), style: context.tt.bodySmall),
          ]),
        );
    return AppCard(
      child: Column(children: [
        Row(children: [
          col(context.tr('last_time'), prev),
          Icon(same ? Icons.trending_flat_rounded : (better ? Icons.trending_down_rounded : Icons.trending_up_rounded), color: c, size: 40),
          col(context.tr('this_time'), now),
        ]),
        gap12,
        Text(context.tr(same ? 'cmp_same' : (better ? 'cmp_better' : 'cmp_worse'), {'n': diff.abs()}), style: context.tt.titleSmall?.copyWith(color: c)),
      ]),
    );
  }
}
